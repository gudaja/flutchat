import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_cache_io.dart' show DiskMediaCache;
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/media_fakes.dart';

const _account = 'anna@https://a.pl';

KeptFile _file(String key, {int day = 1, String id = 'm1'}) => KeptFile(
  key: key,
  messageId: id,
  rid: 'r1',
  ts: DateTime.utc(2026, 1, day),
);

Stream<List<int>> _body(int length, [int value = 7]) => Stream.fromIterable([
  Uint8List(length ~/ 2)..fillRange(0, length ~/ 2, value),
  Uint8List(length - length ~/ 2)..fillRange(0, length - length ~/ 2, value),
]);

Future<List<int>> _read(MediaResponse response) async => [
  for (final chunk in await response.body.toList()) ...chunk,
];

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('flutchat_kept');
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  DiskMediaCache open() =>
      openMediaCache(_account, root: root.path, maxBytes: 100)
          as DiskMediaCache;

  test('kopia: zapis strumieniem, odczyt, ścieżka i spis po ponownym '
      'otwarciu', () async {
    final kept = open().kept;
    await kept.load();
    final saved = await kept.keep(
      _file('https://a.pl/file-upload/F/a.pdf'),
      _body(300),
      contentType: 'application/pdf',
    );
    expect(saved.size, 300);
    expect(kept.totalBytes, 300);
    final response = kept.open('https://a.pl/file-upload/F/a.pdf')!;
    expect(response.length, 300);
    expect(response.contentType, 'application/pdf');
    expect(await _read(response), List.filled(300, 7));
    expect(
      File(kept.path('https://a.pl/file-upload/F/a.pdf')!).lengthSync(),
      300,
    );

    final again = open().kept;
    await again.load();
    expect(again.entries.single, saved);
    expect(again.has('https://a.pl/file-upload/F/a.pdf'), isTrue);
    expect(again.has('https://a.pl/inny'), isFalse);
  });

  test('kopie mają własny limit: pamięć podręczna ich nie usuwa', () async {
    final cache = open();
    await cache.kept.keep(_file('k1'), _body(500));
    for (var i = 0; i < 5; i++) {
      await cache.write('obraz$i', CachedMedia(Uint8List(40)));
    }
    expect(cache.kept.has('k1'), isTrue);
    expect(await _read(cache.kept.open('k1')!), hasLength(500));
  });

  test('za duży plik przerywa zapis i nic nie zostaje', () async {
    final kept = open().kept;
    await expectLater(
      kept.keep(_file('k1'), _body(300), maxBytes: 200),
      throwsA(isA<KeptFileTooLarge>()),
    );
    expect(kept.entries, isEmpty);
    expect(kept.directory.listSync(), isEmpty);
  });

  test('przerwany zapis (treść bez opisu) i obce pliki znikają przy '
      'wczytaniu', () async {
    final kept = open().kept;
    await kept.keep(_file('k1'), _body(10));
    File('${kept.directory.path}/zz.bin').writeAsBytesSync([1]);
    File('${kept.directory.path}/yy.123.part').writeAsBytesSync([1]);
    File('${kept.directory.path}/xx.json').writeAsStringSync('{"key": 1}');
    final again = open().kept;
    await again.load();
    expect([for (final f in again.entries) f.key], ['k1']);
    expect(again.directory.listSync(), hasLength(2));
  });

  test('usunięcie wybranych i wszystkich kopii', () async {
    final kept = open().kept;
    await kept.keep(_file('k1'), _body(10));
    await kept.keep(_file('k2', id: 'm2'), _body(20));
    var notified = 0;
    kept.addListener(() => notified++);
    await kept.remove(['k1', 'nieznany']);
    expect([for (final f in kept.entries) f.key], ['k2']);
    expect(kept.totalBytes, 20);
    expect(kept.open('k1'), isNull);
    await kept.clear();
    expect(kept.entries, isEmpty);
    expect(kept.directory.listSync(), isEmpty);
    expect(notified, 2);
  });

  test('wylogowanie usuwa kopie razem z pamięcią konta', () async {
    final cache = open();
    await cache.kept.keep(_file('k1'), _body(10));
    await cache.wipe();
    // Zostaje najwyżej wspólny katalog kopii wszystkich kont, pusty.
    expect(
      Directory(root.path).listSync(recursive: true).whereType<File>(),
      isEmpty,
    );
    expect(cache.directory.existsSync(), isFalse);
    expect(cache.keptDirectory.existsSync(), isFalse);
    await expectLater(
      cache.kept.keep(_file('k2'), _body(10)),
      throwsA(isA<RcCancelledException>()),
    );
  });

  test('klient plików najpierw sięga po kopię, potem do sieci', () async {
    final network = FakeMediaClient();
    final url = Uri.parse('https://chat.example.com/file-upload/F/a.pdf');
    network.serve(url, FakeMedia([1, 2, 3], contentType: 'application/pdf'));
    final kept = MemoryKeptFiles();
    final client = KeptMediaClient(network, kept);
    expect(await _read(await client.open(url)), [1, 2, 3]);
    expect(network.requests, [url]);

    kept.put(_file(ServerMediaUrls.cacheKey(url)), [9, 9]);
    expect(await _read(await client.open(url)), [9, 9]);
    expect(network.requests, [url]);
    expect(client.isTrusted(url), isTrue);
  });

  group('pliki z wiadomości', () {
    const image = Attachment(
      type: 'file',
      imageUrl: '/file-upload/T/thumb.jpg',
      titleLink: '/file-upload/I/zdjecie.jpg',
      size: 5000,
    );
    const pdf = Attachment(
      type: 'file',
      titleLink: '/file-upload/P/raport.pdf',
      size: 300,
    );
    const audio = Attachment(
      type: 'file',
      titleLink: '/file-upload/A/nagranie.m4a',
      audioUrl: '/file-upload/A/nagranie.m4a',
    );
    const quote = Attachment(
      type: 'file',
      titleLink: '/file-upload/Q/cytat.pdf',
      messageLink: 'https://a.pl/x',
    );

    test('tryb: obrazy (podgląd i oryginał) albo wszystkie pliki', () {
      const all = [image, pdf, audio, quote];
      expect(keptLinks(all, KeptFilesMode.off), isEmpty);
      expect(
        [for (final l in keptLinks(all, KeptFilesMode.images)) l.link],
        ['/file-upload/T/thumb.jpg', '/file-upload/I/zdjecie.jpg'],
      );
      expect(
        [for (final l in keptLinks(all, KeptFilesMode.all)) (l.link, l.size)],
        [
          ('/file-upload/T/thumb.jpg', null),
          ('/file-upload/I/zdjecie.jpg', 5000),
          ('/file-upload/P/raport.pdf', 300),
          ('/file-upload/A/nagranie.m4a', null),
        ],
      );
    });

    test('pliki usunięte przez serwer pokazane tylko z kopiami', () {
      final urls = ServerMediaUrls(Uri.parse('https://chat.example.com'));
      final message = Message(
        id: 'm1',
        rid: 'r1',
        ts: DateTime.utc(2026),
        author: const UserRef(id: 'u1'),
        attachments: const [Attachment(type: 'removed-file')],
        prunedAttachments: const [pdf],
      );
      final kept = MemoryKeptFiles();
      expect(keptAttachments(message, kept, urls), isNull);
      expect(keptAttachments(message, null, urls), isNull);
      kept.put(_file(ServerMediaUrls.cacheKey(urls.file(pdf.titleLink!)!)), [
        1,
      ]);
      expect(keptAttachments(message, kept, urls), [pdf]);
      expect(
        keptAttachments(message.copyWith(prunedAttachments: null), kept, urls),
        isNull,
      );
    });
  });
}
