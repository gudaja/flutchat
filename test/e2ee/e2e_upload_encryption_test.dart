import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

class _Api extends Mock implements RcE2eApi {}

class _Client extends Mock implements E2eClient {}

/// Obraz PNG [width]×[height] narysowany przez silnik.
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF3366FF), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Decyzja „szyfrować plik czy nie” w [E2eUploadEncryption] na prawdziwym [E2eClient]: plik
/// do pokoju szyfrowanego nie idzie jawnie, gdy klient E2EE nie działa z powodu po stronie
/// aplikacji (ustawienia serwera nieznane, klient zatrzymany).
void main() {
  late _Api api;
  late E2eClient client;
  late E2eUploadEncryption encryption;

  const encryptedRoom = E2eRoomInfo(
    rid: 'r1',
    type: RoomType.privateGroup,
    encrypted: true,
  );
  const plainRoom = E2eRoomInfo(rid: 'r2', type: RoomType.privateGroup);

  setUp(() {
    api = _Api();
    when(() => api.userId).thenReturn('me');
    when(
      api.fetchMyKeys,
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    // Jak w `openAccount`: wyłączony, dopóki ustawienia serwera nie powiedzą inaczej.
    client = E2eClient(
      api: api,
      store: MemoryE2eKeyStore(),
      settings: E2eSettings.fromValues(const {}),
      secureContext: true,
      distributionInterval: Duration.zero,
    );
    client
      ..updateRoom(encryptedRoom)
      ..updateRoom(plainRoom);
    encryption = E2eUploadEncryption(client, api, transform: (m) async => m);
  });

  tearDown(() => client.dispose());

  Future<EncryptedUpload?> prepare(String rid) => encryption.prepare(
    rid,
    name: 'tajny-plik.txt',
    mimeType: 'text/plain',
    length: 3,
    read: () => Stream.value([1, 2, 3]),
  );

  Matcher blocked(E2eSendBlockReason reason) => throwsA(
    isA<RcE2eBlockedException>().having((e) => e.reason, 'reason', reason),
  );

  test(
    'przed startem E2EE (ustawienia serwera nieznane): pokój szyfrowany czeka',
    () async {
      expect(client.state, E2eState.notStarted);
      await expectLater(prepare('r1'), blocked(E2eSendBlockReason.notReady));
      // Zwykły pokój bez zmian.
      expect(await prepare('r2'), isNull);
    },
  );

  test('klient zatrzymany (odrzucony token): pokój szyfrowany nie dostaje jawnego pliku', () async {
    await client.start(settings: const E2eSettings(enabled: true));
    await client.stop(forgetLocalKeys: false);
    expect(client.state, E2eState.disabled);
    await expectLater(prepare('r1'), blocked(E2eSendBlockReason.notReady));
    expect(await prepare('r2'), isNull);
  });

  test(
    'serwer bez E2EE: plik idzie zwykłą wysyłką jak w kliencie web',
    () async {
      await client.start(
        settings: E2eSettings.fromValues(const {'E2E_Enable': false}),
      );
      expect(client.state, E2eState.disabled);
      expect(await prepare('r1'), isNull);
      verifyNever(api.fetchMyKeys);
    },
  );

  group('wymiary obrazu (image_dimensions)', () {
    const content = E2eEncryptedContent(
      algorithm: E2eEncryptedContent.v2,
      ciphertext: 'szyfrogram',
    );
    late _Client mocked;
    late List<Map<String, Object?>> encrypted;

    setUp(() {
      mocked = _Client();
      encrypted = [];
      when(() => mocked.prepareText('r1', ''))
          .thenAnswer((_) async => const E2eSendEncrypted(content, null));
      when(() => mocked.settings).thenReturn(const E2eSettings(enabled: true));
      when(() => mocked.encryptContent('r1', any())).thenAnswer((call) async {
        encrypted.add(call.positionalArguments[1] as Map<String, Object?>);
        return content;
      });
      when(
        () => api.confirmEncryptedMedia(
          'r1',
          'f1',
          content: content,
          fileContent: content,
        ),
      ).thenAnswer(
        (_) async => {
          '_id': 'm1',
          'rid': 'r1',
          'msg': '',
          't': 'e2e',
          'ts': '2026-12-23T12:00:00.000Z',
          'u': {'_id': 'me', 'username': 'ja'},
        },
      );
    });

    Future<Map<String, Object?>> send(
      String mimeType,
      List<int> bytes, {
      String? description,
    }) async {
      final encryption = E2eUploadEncryption(
        mocked,
        api,
        transform: (m) async => m,
      );
      final upload = await encryption.prepare(
        'r1',
        name: 'tajny.png',
        mimeType: mimeType,
        length: bytes.length,
        read: () => Stream.value(bytes),
      );
      await encryption.confirm(
        'r1',
        upload!,
        const UploadedFile(id: 'f1', url: '/file-upload/f1/x'),
        description: description,
      );
      final message = encrypted.last;
      return (message['attachments']! as List).single as Map<String, Object?>;
    }

    test(
      'obraz: wymiary w szyfrowanym załączniku jak w kliencie web',
      () async {
        final attachment = await send('image/png', await _png(7, 3));
        expect(attachment['image_dimensions'], {'width': 7, 'height': 3});
      },
    );

    test('opis obrazu jest podpisem jak w pokoju zwykłym i tekstem '
        'alternatywnym', () async {
      final attachment = await send(
        'image/png',
        await _png(7, 3),
        description: 'kot na płocie',
      );
      expect(attachment['description'], 'kot na płocie');
      expect(attachment['image_alt'], 'kot na płocie');
    });

    test('plik, który nie jest obrazem: bez wymiarów', () async {
      final attachment = await send('application/pdf', await _png(7, 3));
      expect(attachment.containsKey('image_dimensions'), isFalse);
    });

    test(
      'uszkodzony albo za duży obraz: bez wymiarów, wysyłka idzie',
      () async {
        expect(await readImageSize(3, () => Stream.value([1, 2, 3])), isNull);
        expect(
          await readImageSize(
            maxImageSizeProbe + 1,
            () => const Stream.empty(),
          ),
          isNull,
        );
        final attachment = await send('image/png', [1, 2, 3]);
        expect(attachment.containsKey('image_dimensions'), isFalse);
        expect(attachment['image_url'], '/file-upload/f1/x');
      },
    );
  });
}
