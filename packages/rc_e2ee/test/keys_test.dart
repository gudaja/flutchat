// E2E-01: klucze użytkownika, hasło E2E, nowe urządzenie, zmiana hasła, reset, stany.

import 'dart:async';
import 'dart:convert';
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

  setUp(() => server = FakeE2eServer());

  test(
    'pierwsze uruchomienie: nowe klucze, losowe hasło, zapis v2 na serwerze',
    () async {
      final store = MemoryE2eKeyStore();
      final client = fakeClient(server, 'alice', store: store);
      final states = <E2eState>[];
      client.states.listen(states.add);
      await client.start();

      expect(states, [E2eState.loadingKeys, E2eState.savePassword]);
      expect(client.isReady, isTrue);
      final password = client.passwordToSave!;
      expect(password.split(' '), hasLength(12));

      final keys = server.keys['alice']!;
      final stored = jsonDecode(keys.privateKey!) as Json;
      expect(
        stored.keys,
        containsAll(['iv', 'ciphertext', 'salt', 'iterations']),
      );
      expect(stored['iterations'], 100000);
      expect(stored['salt'], startsWith('v2:alice:'));
      expect(decodeBase64(stored['iv']! as String), hasLength(12));
      expect((jsonDecode(keys.publicKey!) as Json)['alg'], 'RSA-OAEP-256');

      // Klucz na serwerze odszyfrowuje się losowym hasłem.
      final private = await decryptPrivateKey(
        keys.privateKey!,
        password,
        'alice',
      );
      expect((jsonDecode(private) as Json)['d'], isA<String>());
      expect((await store.read())!.randomPassword, password);

      await client.confirmPasswordSaved();
      expect(client.state, E2eState.ready);
      expect(client.passwordToSave, isNull);
      expect((await store.read())!.randomPassword, isNull);
    },
  );

  test('wyłączone na serwerze albo bez secure context: disabled', () async {
    final off = fakeClient(server, 'alice', settings: const E2eSettings());
    await off.start();
    expect(off.state, E2eState.disabled);

    final insecure = E2eClient(
      api: server.api('alice'),
      store: MemoryE2eKeyStore(),
      secureContext: false,
    );
    await insecure.start();
    expect(insecure.state, E2eState.disabled);
    expect(server.keys, isEmpty);
  });

  test('nowe urządzenie: hasło, złe hasło nie zmienia stanu', () async {
    final (first, password) = await readyClient(server, 'alice');
    final store = MemoryE2eKeyStore();
    final second = fakeClient(server, 'alice', store: store);
    await second.start();
    expect(second.state, E2eState.enterPassword);
    expect(second.isReady, isFalse);

    await expectLater(
      second.enterPassword('zupełnie złe'),
      throwsA(isA<E2eWrongPasswordException>()),
    );
    expect(second.state, E2eState.enterPassword);

    await second.enterPassword(password);
    expect(second.state, E2eState.ready);
    expect((await store.read())!.publicKey, server.keys['alice']!.publicKey);
    expect(first.isReady, isTrue);
  });

  test('zmiana hasła: stare przestaje działać, nowe działa', () async {
    final (client, old) = await readyClient(server, 'alice');
    await client.changePassword('nowe haslo E2E');
    final device = fakeClient(server, 'alice');
    await device.start();
    await expectLater(
      device.enterPassword(old),
      throwsA(isA<E2eWrongPasswordException>()),
    );
    await device.enterPassword('nowe haslo E2E');
    expect(device.state, E2eState.ready);
  });

  test('zmiana hasła w stanie savePassword kończy go', () async {
    final client = fakeClient(server, 'alice');
    await client.start();
    expect(client.state, E2eState.savePassword);
    await client.changePassword('moje haslo');
    expect(client.state, E2eState.ready);
    expect(client.passwordToSave, isNull);
  });

  test('hasło spoza Latin-1 odrzucone przed wysłaniem', () async {
    final (client, _) = await readyClient(server, 'alice');
    final before = server.keys['alice']!.privateKey;
    await expectLater(
      client.changePassword('zażółć'),
      throwsA(isA<E2eInvalidPasswordException>()),
    );
    expect(server.keys['alice']!.privateKey, before);
  });

  test(r'odczyt klucza zapisanego w starym formacie v1 ($binary)', () async {
    final pair = await UserKeyPair.generate();
    // Zapis v1 jak stary klient web: PBKDF2(sól = userId, 1000), AES-256-CBC, iv ‖ ct.
    final derived = await pbkdf2Sha256(
      latin1Bytes('stare'),
      latin1Bytes('bob'),
      1000,
    );
    final iv = randomBytes(16);
    final ct = await aesCbcEncrypt(
      derived,
      iv,
      latin1Bytes(pair.privateKeyJwk),
    );
    server.keys['bob'] = E2eUserKeys(
      publicKey: pair.publicKey,
      privateKey: jsonEncode({
        r'$binary': base64.encode(Uint8List.fromList([...iv, ...ct])),
      }),
    );
    final client = fakeClient(server, 'bob');
    await client.start();
    expect(client.state, E2eState.enterPassword);
    await client.enterPassword('stare');
    expect(client.state, E2eState.ready);
  });

  test('lokalne klucze nieaktualne po resecie na innym urządzeniu', () async {
    final store = MemoryE2eKeyStore();
    await readyClient(server, 'alice', store: store);
    // Inne urządzenie zresetowało klucze i zapisało nowe.
    final other = await UserKeyPair.generate();
    server.keys['alice'] = E2eUserKeys(
      publicKey: other.publicKey,
      privateKey: jsonEncode(
        await encryptPrivateKey(other.privateKeyJwk, 'inne', 'alice'),
      ),
    );
    final client = fakeClient(server, 'alice', store: store);
    await client.start();
    expect(client.state, E2eState.enterPassword);
    expect(await store.read(), isNull);
    await client.enterPassword('inne');
    expect((await store.read())!.publicKey, other.publicKey);
  });

  test('reset na innym urządzeniu przy niezapisanym losowym haśle: nowe klucze, stare nie wracają na serwer', () async {
    // Losowe hasło niezapisane, więc po odrzuceniu tokenu klucze zostają na urządzeniu.
    final store = MemoryE2eKeyStore();
    final first = fakeClient(server, 'alice', store: store);
    await first.start();
    expect(first.state, E2eState.savePassword);
    final old = server.keys['alice']!.publicKey;
    // Reset w innym kliencie: serwer nie ma już kluczy (i wylogował sesje).
    server.keys.remove('alice');

    final client = fakeClient(server, 'alice', store: store);
    await client.start();
    expect(client.state, E2eState.savePassword);
    final now = server.keys['alice']!.publicKey;
    expect(now, isNot(old));
    expect((await store.read())!.publicKey, now);
  });

  test(
    'wyścig zapisu kluczy z innym urządzeniem: bierze klucze z serwera',
    () async {
      final api = server.api('alice');
      // Drugie urządzenie zapisuje klucze między fetchMyKeys a setUserPublicAndPrivateKeys.
      final other = await UserKeyPair.generate();
      final stored = jsonEncode(
        await encryptPrivateKey(other.privateKeyJwk, 'drugie', 'alice'),
      );
      var injected = false;
      final racing = _RacingApi(api, () {
        if (injected) return;
        injected = true;
        server.keys['alice'] = E2eUserKeys(
          publicKey: other.publicKey,
          privateKey: stored,
        );
      });
      final c = fakeClient(server, 'alice', api: racing);
      await c.start();
      expect(c.state, E2eState.enterPassword);
      await c.enterPassword('drugie');
      expect(c.state, E2eState.ready);
    },
  );

  test('serwer zawsze odpowiada error-keys-already-set bez kluczy: start się kończy', () async {
    final api = _AlwaysKeysSetApi(server.api('alice'));
    final client = fakeClient(server, 'alice', api: api);
    await client.start().timeout(const Duration(seconds: 20));
    expect(client.state, E2eState.error);
    expect(api.count('e2e.setUserPublicAndPrivateKeys'), lessThanOrEqualTo(2));
  });

  test('liczba iteracji PBKDF2 z serwera: ogromna odrzucona od razu', () async {
    final (_, password) = await readyClient(server, 'alice');
    final stored = jsonDecode(server.keys['alice']!.privateKey!) as Json;
    for (final iterations in [5000000, 1e9, 0, -5]) {
      final watch = Stopwatch()..start();
      await expectLater(
        decryptPrivateKey(
          jsonEncode({...stored, 'iterations': iterations}),
          password,
          'alice',
        ),
        throwsA(isA<E2eFormatException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
    }
    // Wartość standardowa (100 000) działa.
    expect(
      await decryptPrivateKey(jsonEncode(stored), password, 'alice'),
      contains('"d"'),
    );
  });

  test('błąd sieci przy starcie: stan error, ponowny start działa', () async {
    final api = server.api('alice')..offline = true;
    final client = fakeClient(server, 'alice', api: api);
    await client.start();
    expect(client.state, E2eState.error);
    api.offline = false;
    await client.start();
    expect(client.state, E2eState.savePassword);
  });

  group('start bez sieci z kluczami na urządzeniu (NAP-24)', () {
    /// Klucze alice zapisane w [store] przez wcześniejszą sesję, nowa sesja bez sieci.
    Future<(E2eClient, FakeE2eApi, String)> offlineRestart(
      MemoryE2eKeyStore store,
    ) async {
      final (_, password) = await readyClient(server, 'alice', store: store);
      final api = server.api('alice')..offline = true;
      final client = fakeClient(server, 'alice', store: store, api: api);
      await client.start();
      return (client, api, password);
    }

    test(
      'gotowe od razu, wiadomości czytelne, nic nie idzie na serwer',
      () async {
        final store = MemoryE2eKeyStore();
        final (bob, _) = await readyClient(server, 'bob');
        final (alice, _) = await readyClient(server, 'alice', store: store);
        server.createRoom('r1', ['alice', 'bob']);
        await syncAll(server, {'alice': alice, 'bob': bob});
        final sent = (await bob.sendText(
          id: newRcId(),
          rid: 'r1',
          text: 'hej',
        ))!;
        final before = server.traffic.length;

        final api = server.api('alice')..offline = true;
        final restarted = fakeClient(server, 'alice', store: store, api: api);
        await restarted.start();
        expect(restarted.state, E2eState.ready);
        // Pokoje i subskrypcje z pamięci konta (synchronizacja bez sieci).
        await syncClient(restarted, server, 'alice');
        expect(await decryptedText(restarted, sent), 'hej');
        expect(server.traffic.length, before);
      },
    );

    test('niezapisane losowe hasło: dalej do zapisania', () async {
      final store = MemoryE2eKeyStore();
      final first = fakeClient(server, 'alice', store: store);
      await first.start();
      final password = first.passwordToSave;
      final api = server.api('alice')..offline = true;
      final client = fakeClient(server, 'alice', store: store, api: api);
      await client.start();
      expect(client.state, E2eState.savePassword);
      expect(client.passwordToSave, password);
    });

    test('po powrocie sieci te same klucze: nic się nie zmienia', () async {
      final store = MemoryE2eKeyStore();
      final (client, api, _) = await offlineRestart(store);
      final onServer = server.keys['alice'];
      api.offline = false;
      await client.start();
      expect(client.state, E2eState.ready);
      expect(api.count('e2e.fetchMyKeys'), 1);
      expect(api.count('e2e.setUserPublicAndPrivateKeys'), 0);
      expect(server.keys['alice'], same(onServer));
      // Sprawdzone raz: kolejne połączenia już nie pytają.
      await client.start();
      expect(api.count('e2e.fetchMyKeys'), 1);
    });

    test('hasło zmienione na innym urządzeniu: klucze zostają', () async {
      final store = MemoryE2eKeyStore();
      final (client, api, _) = await offlineRestart(store);
      final other = fakeClient(
        server,
        'alice',
        store: MemoryE2eKeyStore(await store.read()),
      );
      await other.start();
      await other.changePassword('nowe haslo E2E');
      api.offline = false;
      await client.start();
      expect(client.state, E2eState.ready);
      expect(await store.read(), isNotNull);
    });

    test(
      'reset na innym urządzeniu: prośba o hasło, stare klucze usunięte',
      () async {
        final store = MemoryE2eKeyStore();
        final (client, api, _) = await offlineRestart(store);
        final other = fakeClient(server, 'alice');
        await other.resetKeys(twoFactor: TwoFactorCode.password('haslo konta'));
        await other.start();
        final newKeys = server.keys['alice'];
        api.offline = false;
        await client.start();
        expect(client.state, E2eState.enterPassword);
        expect(client.isReady, isFalse);
        expect(await store.read(), isNull);
        expect(server.keys['alice'], same(newKeys));
      },
    );

    test('klucze usunięte z serwera: zapis tych z urządzenia', () async {
      final store = MemoryE2eKeyStore();
      final (client, api, _) = await offlineRestart(store);
      final local = (await store.read())!;
      server.keys.remove('alice');
      api.offline = false;
      await client.start();
      expect(client.state, E2eState.savePassword);
      expect(server.keys['alice']!.publicKey, local.publicKey);
    });

    test('dalej bez sieci: sprawdzenie przy kolejnym połączeniu', () async {
      final store = MemoryE2eKeyStore();
      final (client, api, _) = await offlineRestart(store);
      await client.start();
      expect(client.state, E2eState.ready);
      server.keys.remove('alice');
      api.offline = false;
      await client.start();
      expect(client.state, E2eState.savePassword);
    });

    test('uszkodzony magazyn: błąd bez sieci, potem prośba o hasło', () async {
      final store = MemoryE2eKeyStore();
      await readyClient(server, 'alice', store: store);
      final onServer = server.keys['alice'];
      final local = (await store.read())!;
      final broken = MemoryE2eKeyStore(
        E2eLocalKeys(publicKey: local.publicKey, privateKey: '{"kty":"RSA"}'),
      );
      final api = server.api('alice')..offline = true;
      final client = fakeClient(server, 'alice', store: broken, api: api);
      await client.start();
      expect(client.state, E2eState.error);
      api.offline = false;
      await client.start();
      expect(client.state, E2eState.enterPassword);
      expect(api.count('e2e.setUserPublicAndPrivateKeys'), 0);
      expect(server.keys['alice'], same(onServer));
    });

    test('sieć nie odpowiada: klucze z urządzenia po krótkim czasie, nie po limicie żądania', () async {
      final store = MemoryE2eKeyStore();
      await readyClient(server, 'alice', store: store);
      final api = server.api('alice')..stall = Completer();
      final client = fakeClient(
        server,
        'alice',
        store: store,
        api: api,
        serverWait: const Duration(milliseconds: 50),
      );
      await client.start().timeout(const Duration(seconds: 2));
      expect(client.state, E2eState.ready);
      expect(client.isReady, isTrue);
    });

    test('spóźniona odpowiedź serwera: sprawdzenie kluczy bez czekania na kolejne połączenie', () async {
      final store = MemoryE2eKeyStore();
      await readyClient(server, 'alice', store: store);
      final stall = Completer<void>();
      final api = server.api('alice')..stall = stall;
      final client = fakeClient(
        server,
        'alice',
        store: store,
        api: api,
        serverWait: const Duration(milliseconds: 50),
      );
      await client.start().timeout(const Duration(seconds: 2));
      expect(client.state, E2eState.ready);
      // W tym czasie reset kluczy na innym urządzeniu; serwer odpowiada już po nim.
      final other = fakeClient(server, 'alice');
      await other.resetKeys(twoFactor: TwoFactorCode.password('haslo konta'));
      await other.start();
      stall.complete();
      await expectLater(client.states, emitsThrough(E2eState.enterPassword));
      expect(await store.read(), isNull);
      // Spóźniona odpowiedź i start od nowa; bez osobnego sprawdzenia.
      expect(api.count('e2e.fetchMyKeys'), 2);
    });

    test('wylogowanie bez sieci kończy oczekujące sprawdzenie', () async {
      final store = MemoryE2eKeyStore();
      final (client, api, _) = await offlineRestart(store);
      await client.stop();
      api.offline = false;
      await client.start();
      // Po wylogowaniu bez kluczy na urządzeniu: zwykły start z hasłem.
      expect(client.state, E2eState.enterPassword);
    });
  });

  test('reset kluczy: wymaga hasła konta, kasuje klucze, potem nowe', () async {
    final store = MemoryE2eKeyStore();
    final (client, _) = await readyClient(server, 'alice', store: store);
    final oldPublic = server.keys['alice']!.publicKey;
    await expectLater(
      client.resetKeys(),
      throwsA(isA<RcTwoFactorRequiredException>()),
    );
    expect(client.isReady, isTrue);
    await client.resetKeys(twoFactor: TwoFactorCode.password('haslo konta'));
    expect(client.state, E2eState.notStarted);
    expect(server.keys['alice'], isNull);
    expect(await store.read(), isNull);

    await client.start();
    expect(client.state, E2eState.savePassword);
    expect(server.keys['alice']!.publicKey, isNot(oldPublic));
  });

  test('wylogowanie usuwa klucze z urządzenia', () async {
    final store = MemoryE2eKeyStore();
    final (client, _) = await readyClient(server, 'alice', store: store);
    await client.stop();
    expect(client.state, E2eState.disabled);
    expect(await store.read(), isNull);
  });

  test('serwer podmienia mój klucz publiczny: nie szyfruję nim własnych kluczy pokoi', () async {
    final (_, password) = await readyClient(server, 'alice');
    // Złośliwy serwer zostawia prawdziwy zaszyfrowany klucz prywatny, ale podaje klucz
    // publiczny atakującego. Gdyby klient go przyjął, swój E2EKey nowego pokoju
    // zaszyfrowałby kluczem znanym serwerowi.
    final attacker = await UserKeyPair.generate();
    server.keys['alice'] = E2eUserKeys(
      publicKey: attacker.publicKey,
      privateKey: server.keys['alice']!.privateKey,
    );
    final api = server.api('alice');
    final store = MemoryE2eKeyStore();
    final device = fakeClient(server, 'alice', api: api, store: store);
    await device.start();
    expect(device.state, E2eState.enterPassword);
    await expectLater(
      device.enterPassword(password),
      throwsA(isA<E2eFormatException>()),
    );
    expect(device.isReady, isFalse);
    expect(await store.read(), isNull);

    server.createRoom('r1', ['alice']);
    await syncClient(device, server, 'alice');
    final mine = server.sub('r1', 'alice')!.e2eKey;
    if (mine != null) {
      await expectLater(attacker.unwrap(mine), throwsA(anything));
    }
    expect(api.count('e2e.updateGroupKey'), 0);
  });

  test('klucz publiczny niepasujący do prywatnego jest odrzucany', () async {
    final a = await UserKeyPair.generate();
    final b = await UserKeyPair.generate();
    await expectLater(
      UserKeyPair.load(publicKey: b.publicKey, privateKey: a.privateKeyJwk),
      throwsA(isA<E2eFormatException>()),
    );
    final ok = await UserKeyPair.load(
      publicKey: a.publicKey,
      privateKey: a.privateKeyJwk,
    );
    expect(ok.publicKey, a.publicKey);
  });

  test('wylogowanie w trakcie startu: klucze nie wracają na urządzenie ani na serwer', () async {
    final store = MemoryE2eKeyStore();
    final gate = Completer<void>();
    final api = _GatedApi(server.api('alice'), gate.future);
    final client = fakeClient(server, 'alice', store: store, api: api);
    final starting = client.start();
    await Future<void>.delayed(Duration.zero);
    expect(client.state, E2eState.loadingKeys);
    await client.stop();
    gate.complete();
    await starting;
    await client.idle();
    expect(client.state, E2eState.disabled);
    expect(client.isReady, isFalse);
    expect(client.passwordToSave, isNull);
    expect(await store.read(), isNull);
    expect(api.count('e2e.setUserPublicAndPrivateKeys'), 0);
  });

  test('wylogowanie w trakcie wpisywania hasła: klucz prywatny nie zostaje na urządzeniu', () async {
    final (_, password) = await readyClient(server, 'alice');
    final store = MemoryE2eKeyStore();
    final device = fakeClient(server, 'alice', store: store);
    await device.start();
    expect(device.state, E2eState.enterPassword);
    final entering = device.enterPassword(password);
    await device.stop();
    await expectLater(entering, throwsA(isA<E2eNotReadyException>()));
    expect(device.state, E2eState.disabled);
    expect(device.isReady, isFalse);
    expect(await store.read(), isNull);
  });

  for (final (name, halt) in [
    ('zamknięcie klienta', (E2eClient c) => c.dispose()),
    (
      'zatrzymanie bez usuwania kluczy',
      (E2eClient c) => c.stop(forgetLocalKeys: false),
    ),
  ]) {
    test(
      '$name w trakcie zapisu kluczy na serwerze: losowe hasło zostaje na urządzeniu',
      () async {
        final store = MemoryE2eKeyStore();
        final gate = Completer<void>();
        final api = _GatedSetKeysApi(server.api('alice'), gate.future);
        final client = fakeClient(server, 'alice', store: store, api: api);
        final starting = client.start();
        while (!api.waiting) {
          await Future<void>.delayed(Duration.zero);
        }
        await halt(client);
        gate.complete();
        await starting;
        // Serwer ma klucz prywatny zaszyfrowany losowym hasłem: bez lokalnej kopii hasła
        // nikt go już nie odszyfruje.
        final local = await store.read();
        expect(local?.randomPassword, isNotNull);
        final private = await decryptPrivateKey(
          server.keys['alice']!.privateKey!,
          local!.randomPassword!,
          'alice',
        );
        expect(private, local.privateKey);
      },
    );
  }

  // Emisje stanu po `await`: zamknięcie albo zatrzymanie w trakcie nie może skończyć się
  // `Bad state: Cannot add new events after calling close` ani nadpisać stanu po zatrzymaniu.
  for (final (name, halt, expected) in [
    ('zamknięcie klienta', (E2eClient c) => c.dispose(), E2eState.loadingKeys),
    ('wylogowanie', (E2eClient c) => c.stop(), E2eState.disabled),
  ]) {
    test(
      '$name w trakcie nieudanego startu: bez błędu i bez zmiany stanu',
      () async {
        final gate = Completer<void>();
        final api = _GatedApi(server.api('alice'), gate.future, fail: true);
        final client = fakeClient(server, 'alice', api: api);
        final states = <E2eState>[];
        client.states.listen(states.add);
        final starting = client.start();
        await Future<void>.delayed(Duration.zero);
        expect(client.state, E2eState.loadingKeys);
        await halt(client);
        gate.complete();
        await starting;
        expect(client.state, expected);
        expect(states, isNot(contains(E2eState.error)));
      },
    );
  }

  test('zamknięcie klienta w trakcie resetu kluczy: bez błędu', () async {
    final gate = Completer<void>();
    final gated = _GatedResetApi(server.api('alice'), gate.future);
    final c = fakeClient(server, 'alice', api: gated);
    await c.start();
    final resetting = c.resetKeys(
      twoFactor: TwoFactorCode.password('haslo konta'),
    );
    await Future<void>.delayed(Duration.zero);
    await c.dispose();
    gate.complete();
    await resetting;
  });

  test('zamknięcie klienta w trakcie wylogowania: bez błędu', () async {
    final store = _SlowDeleteStore();
    final c = fakeClient(server, 'alice', store: store);
    await c.start();
    store.slow = true;
    final stopping = c.stop();
    await c.dispose();
    store.release();
    await stopping;
    expect(await store.read(), isNull);
  });

  test(
    'wylogowanie w trakcie potwierdzania hasła: klucze nie wracają',
    () async {
      final store = _SlowReadStore();
      final c = fakeClient(server, 'alice', store: store);
      await c.start();
      expect(c.state, E2eState.savePassword);
      store.slow = true;
      final confirming = c.confirmPasswordSaved();
      await c.stop();
      store.release();
      await confirming;
      expect(await store.read(), isNull);
      expect(c.state, E2eState.disabled);
    },
  );

  test('hasło i klucz prywatny nie trafiają do logów, wyjątków ani toString', () async {
    final log = <String>[];
    final store = MemoryE2eKeyStore();
    final (client, password) = await readyClient(
      server,
      'alice',
      store: store,
      log: log,
    );
    final local = (await store.read())!;
    final d = (jsonDecode(local.privateKey) as Json)['d']! as String;

    final device = fakeClient(server, 'alice', log: log);
    await device.start();
    Object? error;
    try {
      await device.enterPassword('$password-zle');
    } on E2eException catch (e) {
      error = e;
    }
    final texts = [
      ...log,
      '$error',
      '$client',
      '$local',
      '$store',
      '${server.keys['alice']}',
      '${await UserKeyPair.load(publicKey: local.publicKey, privateKey: local.privateKey)}',
    ];
    for (final text in texts) {
      expect(text, isNot(contains(password)));
      expect(text, isNot(contains(d)));
    }
  });
}

/// Złośliwy serwer: nie ma kluczy, ale ich zapis zawsze kończy się `error-keys-already-set`.
final class _AlwaysKeysSetApi extends FakeE2eApi {
  _AlwaysKeysSetApi(FakeE2eApi inner) : super(inner.server, inner.userId);

  @override
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  }) async {
    calls['e2e.setUserPublicAndPrivateKeys'] =
        count('e2e.setUserPublicAndPrivateKeys') + 1;
    throw const RcApiException(
      'keys',
      code: E2eErrorCodes.keysAlreadySet,
      statusCode: 400,
    );
  }
}

/// `e2e.fetchMyKeys` czeka na [gate] (operacja w toku podczas wylogowania); z [fail] kończy
/// się potem błędem sieci.
final class _GatedApi extends FakeE2eApi {
  _GatedApi(FakeE2eApi inner, this.gate, {this.fail = false})
    : super(inner.server, inner.userId);

  final Future<void> gate;
  final bool fail;

  @override
  Future<E2eUserKeys> fetchMyKeys() async {
    await gate;
    if (fail) throw const RcNetworkException('brak sieci');
    return super.fetchMyKeys();
  }
}

/// `users.resetE2EKey` czeka na [gate].
final class _GatedResetApi extends FakeE2eApi {
  _GatedResetApi(FakeE2eApi inner, this.gate)
    : super(inner.server, inner.userId);

  final Future<void> gate;

  @override
  Future<void> resetOwnKeys({TwoFactorCode? twoFactor}) async {
    await gate;
    return super.resetOwnKeys(twoFactor: twoFactor);
  }
}

/// Magazyn, którego usuwanie czeka na [release], gdy [slow].
final class _SlowDeleteStore implements E2eKeyStore {
  final _inner = MemoryE2eKeyStore();
  bool slow = false;
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<E2eLocalKeys?> read() => _inner.read();

  @override
  Future<void> write(E2eLocalKeys keys) => _inner.write(keys);

  @override
  Future<void> delete() async {
    if (slow) await _gate.future;
    await _inner.delete();
  }
}

/// Zapis kluczy na serwerze wykonuje się dopiero po [gate].
final class _GatedSetKeysApi extends FakeE2eApi {
  _GatedSetKeysApi(FakeE2eApi inner, this.gate)
    : super(inner.server, inner.userId);

  final Future<void> gate;
  bool waiting = false;

  @override
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  }) async {
    waiting = true;
    await gate;
    return super.setUserKeys(
      publicKey: publicKey,
      privateKey: privateKey,
      force: force,
    );
  }
}

/// Magazyn, którego odczyt czeka na [release], gdy [slow].
final class _SlowReadStore implements E2eKeyStore {
  final _inner = MemoryE2eKeyStore();
  bool slow = false;
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<E2eLocalKeys?> read() async {
    final keys = await _inner.read();
    if (slow) await _gate.future;
    return keys;
  }

  @override
  Future<void> write(E2eLocalKeys keys) => _inner.write(keys);

  @override
  Future<void> delete() => _inner.delete();
}

/// Wywołuje [beforeSet] tuż przed zapisem kluczy (symulacja wyścigu dwóch urządzeń).
final class _RacingApi extends FakeE2eApi {
  _RacingApi(FakeE2eApi inner, this.beforeSet)
    : super(inner.server, inner.userId);

  final void Function() beforeSet;

  @override
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  }) {
    beforeSet();
    return super.setUserKeys(
      publicKey: publicKey,
      privateKey: privateKey,
      force: force,
    );
  }
}
