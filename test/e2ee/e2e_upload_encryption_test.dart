import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

class _Api extends Mock implements RcE2eApi {}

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
}
