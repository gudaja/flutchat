// E2E-04: pliki szyfrowane.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';

void main() {
  late FakeE2eServer server;
  late E2eClient alice;
  late E2eClient bob;

  setUp(() async {
    server = FakeE2eServer();
    (alice, _) = await readyClient(server, 'alice');
    (bob, _) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob']);
    await syncAll(server, {'alice': alice, 'bob': bob});
  });

  Stream<List<int>> Function() reader(List<int> data, {int chunk = 4096}) =>
      () async* {
        for (var i = 0; i < data.length; i += chunk) {
          yield data.sublist(i, min(i + chunk, data.length));
        }
      };

  test(
    'wysłanie: szyfrogram, nazwa-skrót, metadane i treść zaszyfrowane',
    () async {
      final data = Uint8List.fromList(
        List.generate(300000, (i) => (i * 31 + 7) % 256),
      );
      final message = await E2eFiles(alice, server.api('alice')).send(
        'r1',
        name: 'raport tajny.pdf',
        mimeType: 'application/pdf',
        length: data.length,
        read: reader(data),
        text: 'w załączniku',
      );

      final fileId = (message['file']! as Json)['_id']! as String;
      final uploaded = server.uploads[fileId]!;
      expect(uploaded, hasLength(data.length));
      expect(uploaded, isNot(data));
      final media = jsonDecode(
        server.traffic.firstWhere((r) => r.endpoint == 'rooms.media').body,
      ) as Json;
      expect(media['fileName'], await sha256HexOfText('raport tajny.pdf'));
      expect((media['content']! as Json)['algorithm'], 'rc.v2.aes-sha2');
      final confirm = jsonDecode(
        server.traffic
            .firstWhere((r) => r.endpoint == 'rooms.mediaConfirm')
            .body,
      ) as Json;
      expect(confirm['msg'], '');
      expect(confirm['t'], 'e2e');
      expect(confirm['fileContent'], media['content']);

      // Odbiorca: odszyfrowana wiadomość z załącznikiem jak z klienta web.
      final decrypted = await bob.decryptMessage(message);
      expect(decrypted, isA<E2eDecrypted>());
      final m = decrypted.message;
      expect(m['msg'], 'w załączniku');
      final attachment = (m['attachments']! as List).single as Json;
      expect(attachment['title'], 'raport tajny.pdf');
      expect(attachment['type'], 'file');
      expect(
        attachment['title_link'],
        '/file-upload/$fileId/${media['fileName']}',
      );
      expect(attachment['title_link_download'], isTrue);
      expect(attachment['format'], 'PDF');
      expect(attachment['size'], data.length);
      expect(
        (attachment['hashes']! as Json)['sha256'],
        hex(await sha256(data)),
      );
      expect(
        ((attachment['encryption']! as Json)['key']! as Json)['alg'],
        'A256CTR',
      );
      expect(m['file'], {
        '_id': fileId,
        'name': 'raport tajny.pdf',
        'type': 'application/pdf',
        'size': data.length,
        'format': 'PDF',
      });
      expect(Message.fromJson(m).attachments.single.title, 'raport tajny.pdf');

      final secret = await E2eFileSecret.fromJson(attachment);
      expect(await decryptFileBytes(uploaded, secret), data);
      final streamed = await decryptFileStream(
        reader(uploaded, chunk: 1000)(),
        secret,
      ).expand((c) => c).toList();
      expect(streamed, data);

      // Metadane z listy plików pokoju (`groups.files` zwraca `content`).
      final record = {'_id': fileId, 'content': server.uploadContents[fileId]};
      final meta = await E2eFiles(
        bob,
        server.api('bob'),
      ).decryptFileRecord('r1', record);
      expect(meta!['name'], 'raport tajny.pdf');
      expect(meta['type'], 'application/pdf');
      expect(meta['typeGroup'], 'application');
    },
  );

  test('obraz: image_url, image_type, image_size, wymiary i opis', () async {
    final data = utf8.encode('nie całkiem PNG');
    final message = await E2eFiles(alice, server.api('alice')).send(
      'r1',
      name: 'kot.png',
      mimeType: 'image/png',
      length: data.length,
      read: reader(data),
      imageDimensions: {'width': 10, 'height': 20},
      description: 'kot na płocie',
    );
    final attachment =
        ((await bob.decryptMessage(message)).message['attachments']! as List)
                .single
            as Json;
    expect(attachment['image_url'], attachment['title_link']);
    expect(attachment['image_type'], 'image/png');
    expect(attachment['image_size'], data.length);
    expect(attachment['image_dimensions'], {'width': 10, 'height': 20});
    expect(attachment['image_alt'], 'kot na płocie');
    expect(attachment.containsKey('format'), isFalse);
  });

  test('zmieniony plik albo skrót: E2eFileIntegrityException', () async {
    final data = utf8.encode('dokładnie te bajty' * 100);
    final message = await E2eFiles(alice, server.api('alice')).send(
      'r1',
      name: 'a.txt',
      mimeType: 'text/plain',
      length: data.length,
      read: reader(data),
    );
    final attachment =
        ((await bob.decryptMessage(message)).message['attachments']! as List)
                .single
            as Json;
    final secret = await E2eFileSecret.fromJson(attachment);
    final fileId = attachment['fileId']! as String;
    final tampered = List<int>.of(server.uploads[fileId]!)..[5] ^= 0x20;

    await expectLater(
      decryptFileBytes(tampered, secret),
      throwsA(isA<E2eFileIntegrityException>()),
    );
    await expectLater(
      decryptFileStream(Stream.value(tampered), secret).drain<void>(),
      throwsA(isA<E2eFileIntegrityException>()),
    );
    final wrongHash = await E2eFileSecret.fromJson({
      ...attachment,
      'hashes': {'sha256': '00' * 32},
    });
    await expectLater(
      decryptFileBytes(server.uploads[fileId]!, wrongHash),
      throwsA(isA<E2eFileIntegrityException>()),
    );
    await expectLater(
      E2eFileSecret.fromJson({
        'encryption': {'key': 'zly'},
      }),
      throwsA(isA<E2eFormatException>()),
    );
  });

  test('przerwane czytanie strumienia nie zostawia wiszących zadań', () async {
    final key = await FileKey.generate();
    final data = Uint8List(100000);
    final encrypted = await key.encryptBytes(data);
    final secret = await E2eFileSecret.fromJson({
      'encryption': key.encryption,
      'hashes': {'sha256': hex(await sha256(data))},
    });
    final first = await decryptFileStream(
      reader(encrypted, chunk: 1000)(),
      secret,
    ).first;
    expect(first, isNotEmpty);
  });

  test(
    'pokój bez klucza albo pliki wyłączone: blokada przed wysłaniem',
    () async {
      server.createRoom('r2', ['bob', 'alice']).e2eKeyId = 'czyjś-klucz';
      await syncClient(bob, server, 'bob');
      expect(bob.roomState('r2'), E2eRoomState.waitingKeys);
      final data = utf8.encode('x');
      await expectLater(
        E2eFiles(bob, server.api('bob')).send(
          'r2',
          name: 'a',
          mimeType: 'text/plain',
          length: 1,
          read: reader(data),
        ),
        throwsA(
          isA<E2eBlockedException>().having(
            (e) => e.reason,
            'reason',
            E2eBlockReason.waitingForKey,
          ),
        ),
      );
      final noFiles = E2eClient(
        api: server.api('alice'),
        store: MemoryE2eKeyStore(),
        settings: const E2eSettings(enabled: true, encryptFiles: false),
        secureContext: true,
        distributionInterval: Duration.zero,
      );
      await expectLater(
        E2eFiles(noFiles, server.api('alice')).send(
          'r1',
          name: 'a',
          mimeType: 'text/plain',
          length: 1,
          read: reader(data),
        ),
        throwsA(
          isA<E2eBlockedException>().having(
            (e) => e.reason,
            'reason',
            E2eBlockReason.filesDisabled,
          ),
        ),
      );
      expect(server.traffic.where((r) => r.endpoint == 'rooms.media'), isEmpty);
    },
  );

  test('rozszerzenie jak w kliencie web', () {
    expect(fileExtension('a.tar.gz'), 'GZ');
    expect(fileExtension('README'), 'file');
    expect(fileExtension('.bashrc'), 'file');
    expect(fileExtension('x.'), 'file');
  });
}
