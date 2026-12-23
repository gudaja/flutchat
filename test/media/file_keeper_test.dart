import 'dart:async';

import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/local_search_fakes.dart';
import '../helpers/media_fakes.dart';

final _urls = ServerMediaUrls(Uri.parse('https://chat.example.com'));

Uri _url(String link) => _urls.file(link)!;

String _key(String link) => ServerMediaUrls.cacheKey(_url(link));

/// Wiadomość z dnia [day] z załącznikiem: obraz albo plik o [size] bajtach.
Message _message(String id, int day, {bool image = false, int? size}) =>
    Message(
      id: id,
      rid: 'r1',
      ts: DateTime.utc(2026, 1, day),
      author: const UserRef(id: 'u1'),
      attachments: [
        if (image)
          Attachment(type: 'file', imageUrl: '/file-upload/$id/a.png')
        else
          Attachment(
            type: 'file',
            titleLink: '/file-upload/$id/a.pdf',
            size: size,
          ),
      ],
    );

String _link(Message m) =>
    m.attachments.single.imageUrl ?? m.attachments.single.titleLink!;

void main() {
  late FakeArchive archive;
  late MemoryKeptFiles kept;
  late FakeMediaClient network;
  late StreamController<bool> metered;
  late FileKeeper keeper;

  setUp(() {
    archive = FakeArchive()
      ..enabled = true
      ..files = const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: null,
        maxFileBytes: null,
      );
    kept = MemoryKeptFiles();
    network = FakeMediaClient();
    metered = StreamController<bool>.broadcast();
  });

  tearDown(() async {
    await keeper.stop();
    await metered.close();
  });

  /// Wiadomości od najnowszej; treść pliku ma tyle bajtów, ile podano (domyślnie 10).
  void serve(List<Message> messages, {Map<String, int> sizes = const {}}) {
    archive.withFiles = messages;
    for (final m in messages) {
      network.serve(
        _url(_link(m)),
        FakeMedia(List.filled(sizes[m.id] ?? 10, 1)),
      );
    }
  }

  Future<void> settle() async {
    for (var i = 0; i < 500; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    for (var i = 0; i < 500 && !keeper.isIdle; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void start({int pageSize = 2, Stream<Object?>? changes}) {
    keeper = FileKeeper(
      archive: archive,
      kept: kept,
      network: network,
      urls: _urls,
      metered: metered.stream,
      changes: changes,
      delay: Duration.zero,
      pageSize: pageSize,
    )..start();
  }

  Set<String> keptIds() => {for (final f in kept.entries) f.messageId};

  test('kopiuje wszystkie pliki od najnowszych, stronami, '
      'z czasem wiadomości', () async {
    serve([_message('m3', 3), _message('m2', 2), _message('m1', 1)]);
    start();
    await settle();
    expect(network.requests, [
      for (final id in ['m3', 'm2', 'm1']) _url('/file-upload/$id/a.pdf'),
    ]);
    expect(keptIds(), {'m1', 'm2', 'm3'});
    final first = kept.entries.firstWhere((f) => f.messageId == 'm1');
    expect(first.ts, DateTime.utc(2026));
    expect(first.size, 10);
    expect(first.key, _key('/file-upload/m1/a.pdf'));
  });

  test('bez archiwum albo z wyłączonymi kopiami nic nie pobiera; tryb '
      'obrazów pomija inne pliki', () async {
    serve([_message('m2', 2, image: true), _message('m1', 1)]);
    archive.enabled = false;
    start();
    await settle();
    expect(network.requests, isEmpty);

    await archive.setEnabled(enabled: true);
    await archive.setFileSettings(const KeptFilesSettings());
    await settle();
    expect(network.requests, isEmpty);

    await archive.setFileSettings(
      const KeptFilesSettings(mode: KeptFilesMode.images),
    );
    await settle();
    expect(keptIds(), {'m2'});
  });

  test('limit pliku pomija większe; po przekroczeniu miejsca znikają kopie '
      'z najstarszych wiadomości', () async {
    serve(
      [_message('m3', 3), _message('m2', 2, size: 500), _message('m1', 1)],
      sizes: {'m3': 40, 'm2': 500, 'm1': 40},
    );
    archive.files = const KeptFilesSettings(
      mode: KeptFilesMode.all,
      maxBytes: 100,
      maxFileBytes: 50,
    );
    start();
    await settle();
    // Rozmiar m2 znany z wiadomości: bez pobierania.
    expect(network.requests, hasLength(2));
    expect(keptIds(), {'m3', 'm1'});

    // Nowsza wiadomość: najstarsza kopia ustępuje miejsca.
    final newest = _message('m4', 4);
    serve(
      [newest, ...archive.withFiles],
      sizes: {'m4': 40, 'm3': 40, 'm2': 500, 'm1': 40},
    );
    await archive.setFileSettings(archive.files.copyWith());
    await archive.setFileSettings(
      const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: 100,
        maxFileBytes: 60,
      ),
    );
    await settle();
    expect(keptIds(), {'m4', 'm3'});
    expect(kept.totalBytes, 80);

    // Mniejszy limit: od razu usuwa najstarsze.
    await archive.setFileSettings(
      const KeptFilesSettings(mode: KeptFilesMode.all, maxBytes: 50),
    );
    await settle();
    expect(keptIds(), {'m4'});
  });

  test('zmiana w bazie przegląda tylko najnowszą stronę, a całość co '
      'interwał: nowa wiadomość nie odczytuje wszystkich od nowa', () async {
    final changes = StreamController<Object?>.broadcast();
    addTearDown(changes.close);
    serve([for (var day = 5; day >= 1; day--) _message('m$day', day)]);
    start(changes: changes.stream);
    await settle();
    expect(keptIds(), hasLength(5));
    expect(archive.withFilesPages, 3);

    archive.withFilesPages = 0;
    serve([_message('m6', 6), ...archive.withFiles]);
    changes.add(null);
    await settle();
    expect(keptIds(), contains('m6'));
    expect(archive.withFilesPages, 1);
  });

  test('w sieci komórkowej czeka, potem kopiuje dalej', () async {
    serve([_message('m2', 2), _message('m1', 1)]);
    start();
    metered.add(true);
    await settle();
    expect(keeper.activity.value, KeeperActivity.waitingForUnmetered);
    expect(network.requests, isEmpty);

    metered.add(false);
    await settle();
    expect(keptIds(), {'m1', 'm2'});
    expect(keeper.activity.value, KeeperActivity.idle);
  });

  test('kopie wiadomości usuniętych ręcznie znikają; po ponownym starcie '
      'nic nie jest pobierane drugi raz', () async {
    serve([_message('m2', 2), _message('m1', 1)]);
    start();
    await settle();
    await keeper.stop();

    archive
      ..withFiles = [_message('m1', 1)]
      ..missing = {'m2'};
    network.requests.clear();
    start();
    await settle();
    expect(keptIds(), {'m1'});
    expect(network.requests, isEmpty);
  });

  test('kopie pokoju, którego historię usunięto z urządzenia, znikają '
      '(ARC-09)', () async {
    serve([_message('m2', 2), _message('m1', 1)]);
    start();
    await settle();
    await keeper.stop();

    archive
      ..withFiles = []
      ..missing = {'m1', 'm2'};
    start();
    await settle();
    expect(keptIds(), isEmpty);
  });

  test('zatrzymanie nie czeka na odpięcie od usługi sieci, które się '
      'nie kończy', () async {
    final hanging = StreamController<bool>(
      onCancel: () => Completer<void>().future,
    );
    keeper = FileKeeper(
      archive: archive,
      kept: kept,
      network: network,
      urls: _urls,
      metered: hanging.stream,
      delay: Duration.zero,
    )..start();
    await settle();
    await keeper.stop().timeout(const Duration(seconds: 5));
  });

  test(
    'plik, którego nie ma na serwerze, nie jest pobierany w kółko',
    () async {
      archive.withFiles = [_message('m1', 1)];
      start();
      await settle();
      expect(network.requests, hasLength(1));
      await archive.setEnabled(enabled: true);
      await settle();
      expect(network.requests, hasLength(1));
      expect(kept.entries, isEmpty);
    },
  );
}
