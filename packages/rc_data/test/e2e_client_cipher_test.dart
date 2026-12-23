import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:test/test.dart';

class _Api extends Mock implements RcE2eApi {}

/// [E2eClientCipher] na prawdziwym [E2eClient]: decyzja wysyłki, gdy klient nie działa
/// z powodu po stronie aplikacji.
void main() {
  late _Api api;
  late E2eClient client;
  late E2eClientCipher cipher;

  setUp(() {
    api = _Api();
    when(() => api.userId).thenReturn('me');
    when(
      api.fetchMyKeys,
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    client = E2eClient(
      api: api,
      store: MemoryE2eKeyStore(),
      settings: E2eSettings.fromValues(const {}),
      secureContext: true,
      distributionInterval: Duration.zero,
    );
    cipher = E2eClientCipher(
      client,
      api: api,
      siteUrl: Uri.parse('https://chat.example'),
    );
    cipher
      ..updateRoom(
        const E2eRoomInfo(
          rid: 'r1',
          type: RoomType.privateGroup,
          encrypted: true,
        ),
      )
      ..updateRoom(const E2eRoomInfo(rid: 'r2', type: RoomType.privateGroup));
  });

  tearDown(() async {
    await cipher.close();
    await client.dispose();
  });

  test('przed startem: pokój szyfrowany czeka, zwykły jawnie', () async {
    expect(
      await cipher.prepareText('r1', 'tajne'),
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.notReady,
      ),
    );
    expect(await cipher.prepareText('r2', 'jawne'), isA<E2eSendPlain>());
  });

  test('klient zatrzymany (odrzucony token): pokój szyfrowany czeka, nie „wyłączony”', () async {
    await client.start(settings: const E2eSettings(enabled: true));
    await client.stop(forgetLocalKeys: false);
    expect(
      await cipher.prepareText('r1', 'tajne'),
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.notReady,
      ),
    );
    expect(await cipher.prepareText('r2', 'jawne'), isA<E2eSendPlain>());
  });

  test(
    'serwer bez E2EE: jawnie (zamiar szyfrowania pilnuje kolejka)',
    () async {
      await client.start(
        settings: E2eSettings.fromValues(const {'E2E_Enable': false}),
      );
      expect(await cipher.prepareText('r1', 'x'), isA<E2eSendPlain>());
    },
  );
}
