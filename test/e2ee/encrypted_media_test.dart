import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/download.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';

/// SHA-256 napisu „abc” (wektor testowy FIPS 180-2).
const _abcSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

void main() {
  final urls = ServerMediaUrls(testServerUrl);
  final encryption = <String, Object?>{
    'key': {
      'kty': 'oct',
      'k': base64Url
          .encode(List.generate(32, (i) => i * 7 % 256))
          .replaceAll('=', ''),
      'alg': 'A256CTR',
      'ext': true,
      'key_ops': ['encrypt', 'decrypt'],
    },
    'iv': base64.encode(List.generate(16, (i) => 255 - i)),
  };
  late FakeMediaClient client;
  late MemoryMediaCache cache;
  late MediaLoader loader;
  late Uint8List ciphertext;

  Attachment attachment({String? sha256 = _abcSha256}) => Attachment(
    imageUrl: '/file-upload/F1/skrot',
    imageType: 'image/png',
    encryption: encryption,
    hashes: sha256 == null ? null : {'sha256': sha256},
  );

  setUp(() async {
    client = FakeMediaClient();
    cache = MemoryMediaCache();
    loader = MediaLoader(
      accountKey: 'anna@https://chat.example.com',
      client: client,
      cache: cache,
    );
    // AES-CTR: zaszyfrowanie to to samo przekształcenie co odszyfrowanie.
    final noHash = (await attachmentSecret(attachment(sha256: null)))!;
    ciphertext = await decryptFileBytes(utf8.encode('abc'), noHash);
  });

  test('obraz szyfrowany: w pamięci podręcznej szyfrogram, treść po sprawdzeniu skrótu', () async {
    final url = urls.file('/file-upload/F1/skrot')!;
    client.serve(
      url,
      FakeMedia(ciphertext, contentType: 'application/octet-stream'),
    );
    final secret = (await attachmentSecret(attachment()))!;
    final media = await loader.loadDecrypted(
      url,
      secret,
      contentType: 'image/png',
    );
    expect(utf8.decode(media.bytes), 'abc');
    expect(media.contentType, 'image/png');
    final cached = await cache.read(ServerMediaUrls.cacheKey(url));
    expect(cached!.bytes, ciphertext);
    expect(utf8.decode(cached.bytes, allowMalformed: true), isNot('abc'));
  });

  test('obraz z innym skrótem nie jest pokazany', () async {
    final url = urls.file('/file-upload/F1/skrot')!;
    client.serve(url, FakeMedia(ciphertext));
    final secret = (await attachmentSecret(attachment(sha256: 'ab' * 32)))!;
    await expectLater(
      loader.loadDecrypted(url, secret),
      throwsA(isA<E2eFileIntegrityException>()),
    );
  });

  test('zwykły załącznik nie ma klucza pliku', () async {
    expect(
      await attachmentSecret(const Attachment(imageUrl: '/file-upload/x')),
      isNull,
    );
  });

  group('pobieranie do pliku', () {
    late Directory dir;

    setUp(() async => dir = await Directory.systemTemp.createTemp('e2e_dl'));
    tearDown(() => dir.delete(recursive: true));

    test('odszyfrowany plik pojawia się dopiero po sprawdzeniu skrótu, strumieniowo', () async {
      final url = urls.file('/file-upload/F1/skrot')!;
      client
        ..chunkSize = 1
        ..serve(url, FakeMedia(ciphertext));
      final path = '${dir.path}/${safeFileName('notatka\u202Etxt.exe')}';
      final progress = <int>[];
      await downloadDecryptedToFile(
        client,
        url,
        path,
        (await attachmentSecret(attachment()))!,
        onProgress: (p) => progress.add(p.received),
      );
      expect(File(path).readAsStringSync(), 'abc');
      expect(path, endsWith('/notatkatxt.exe'));
      expect(progress, [1, 2, 3]);
      expect(dir.listSync(), hasLength(1));
    });

    test('zły skrót: nie zostaje żaden plik', () async {
      final url = urls.file('/file-upload/F1/skrot')!;
      client.serve(url, FakeMedia(ciphertext));
      final path = '${dir.path}/plik.txt';
      await expectLater(
        downloadDecryptedToFile(
          client,
          url,
          path,
          (await attachmentSecret(attachment(sha256: 'ab' * 32)))!,
        ),
        throwsA(isA<E2eFileIntegrityException>()),
      );
      expect(dir.listSync(), isEmpty);
    });
  });
}
