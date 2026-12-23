import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutchat/src/e2ee/secure_e2e_key_store.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

import '../helpers/fakes.dart';

/// Klient REST z punktami `e2e.*`, który zapisuje każde ich wywołanie.
class _E2eRest extends Mock implements RcRestApi, RcE2eApi {
  final e2eCalls = <String>[];

  static const _e2eMethods = {
    #fetchMyKeys,
    #setUserKeys,
    #requestSubscriptionKeys,
    #setRoomKeyId,
    #updateGroupKey,
    #usersOfRoomWithoutKey,
    #usersWaitingForGroupKey,
    #provideSuggestedGroupKeys,
    #acceptSuggestedGroupKey,
    #rejectSuggestedGroupKey,
    #resetRoomKey,
    #resetOwnKeys,
    #roomInfo,
    #subscriptionKeys,
    #setRoomEncrypted,
    #rawMessage,
    #sendEncryptedMessage,
    #updateEncryptedMessage,
    #uploadEncryptedMedia,
    #confirmEncryptedMedia,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (_e2eMethods.contains(invocation.memberName)) {
      e2eCalls.add(invocation.memberName.toString());
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  late MockServerApi serverApi;
  late _E2eRest rest;
  late MockRealtime realtime;
  late StreamController<RealtimeStatus> status;
  late MemoryE2eKeyStore keys;
  late int rejected;

  const storedKeys = E2eLocalKeys(publicKey: 'pub', privateKey: 'tajny');

  setUp(() {
    serverApi = MockServerApi();
    rest = _E2eRest();
    realtime = MockRealtime();
    status = StreamController.broadcast();
    keys = MemoryE2eKeyStore(storedKeys);
    rejected = 0;
    when(() => rest.session).thenReturn(testSession());
    when(() => rest.userId).thenReturn(testSession().userId);
    when(rest.subscriptions).thenAnswer(
      (_) async => (updated: <Subscription>[], removedIds: <String>[]),
    );
    when(rest.rooms)
        .thenAnswer((_) async => (updated: <Room>[], removedIds: <String>[]));
    when(
      rest.fetchMyKeys,
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    when(() => realtime.statusChanges).thenAnswer((_) => status.stream);
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(realtime.stop).thenAnswer((_) async {});
    // Przygotowanie atrapy (`when`) też przechodzi przez [_E2eRest.noSuchMethod].
    rest.e2eCalls.clear();
  });

  Future<Account> open({NativeDatabase? executor, E2eKeyStore? store}) =>
      openAccount(
        testSession(),
        serverApi: serverApi,
        onTokenRejected: () => rejected++,
        rest: rest,
        realtime: realtime,
        executor: executor ?? NativeDatabase.memory(),
        e2eKeys: store ?? keys,
      );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  void serverSettings(Map<String, Object?> values) =>
      when(() => serverApi.publicSettings(testServerUrl))
          .thenAnswer((_) async => ServerSettings(values));

  test('serwer bez E2EE: klient wyłączony, żadnych zapytań e2e.*', () async {
    // Serwer zawsze podaje `E2E_Enable` w ustawieniach publicznych.
    serverSettings({'UI_Use_Real_Name': false, 'E2E_Enable': false});
    final account = await open();
    await account.data.start();
    status.add(RealtimeStatus.connected);
    await settle();
    expect(account.e2ee!.state.state, E2eState.disabled);
    expect(rest.e2eCalls, isEmpty);
    expect(await keys.read(), isNotNull);
    await account.close();
  });

  test('zanim przyjdą ustawienia serwera, E2EE nie jest „wyłączone”: pokój '
      'szyfrowany czeka zamiast proponować wysyłkę jawną', () async {
    when(
      () => serverApi.publicSettings(testServerUrl),
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    final account = await open();
    await account.data.start();
    status.add(RealtimeStatus.connected);
    await settle();
    expect(account.e2ee!.state.state, E2eState.notStarted);
    expect(rest.e2eCalls, isEmpty);

    serverSettings({'E2E_Enable': true});
    status.add(RealtimeStatus.connected);
    await settle();
    expect(rest.e2eCalls, ['Symbol("fetchMyKeys")']);
    await account.close();
  });

  test(
    'serwer z E2EE: start po pobraniu ustawień, ponowienie po błędzie',
    () async {
      serverSettings({'E2E_Enable': true});
      final account = await open();
      await account.data.start();
      expect(rest.e2eCalls, isEmpty);
      status.add(RealtimeStatus.connected);
      await settle();
      expect(rest.e2eCalls, ['Symbol("fetchMyKeys")']);
      final e2ee = account.e2ee!;
      expect(e2ee.state.state, E2eState.error);
      await e2ee.retry();
      expect(rest.e2eCalls, hasLength(2));
      await account.close();
    },
  );

  test('bez systemowego magazynu haseł ekrany wiedzą, że klucze są tylko w '
      'pamięci', () async {
    serverSettings({'E2E_Enable': true});
    final account = await open(
      store: SecureE2eKeyStore('konto', systemStoreUsable: () async => false),
    );
    final e2ee = account.e2ee!;
    expect(e2ee.state.keysPersistent, isTrue);
    await account.data.start();
    status.add(RealtimeStatus.connected);
    await settle();
    expect(e2ee.state.state, E2eState.error);
    expect(e2ee.state.keysPersistent, isFalse);
    expect(e2ee.state.toString(), contains('persistent: false'));
    await account.close();
  });

  test('magazyn trwały: klucze nie są oznaczone jako ulotne', () async {
    serverSettings({'E2E_Enable': true});
    final account = await open();
    await account.data.start();
    status.add(RealtimeStatus.connected);
    await settle();
    expect(account.e2ee!.state.keysPersistent, isTrue);
    await account.close();
  });

  test('liczy niewysłane wiadomości we wszystkich pokojach (ostrzeżenie przy '
      'wylogowaniu)', () async {
    serverSettings({});
    final account = await open();
    expect(await countUnsentMessages(account.data), 0);
    // Bez sieci wiadomości czekają w kolejce.
    when(
      () => rest.sendMessage(
        id: any(named: 'id'),
        rid: any(named: 'rid'),
        text: any(named: 'text'),
        threadId: any(named: 'threadId'),
        showInChannel: any(named: 'showInChannel'),
      ),
    ).thenAnswer((_) => Future.error(const RcNetworkException('brak sieci')));
    await account.data.messages.send('r1', 'pierwsza');
    await account.data.messages.send('r2', 'druga');
    await settle();
    expect(await countUnsentMessages(account.data), 2);
    final risks = await logoutRisks(account);
    expect(risks.unsentMessages, 2);
    expect(risks.unsavedPassword, isNull);
    expect(risks.any, isTrue);
    await account.close();
  });

  group('baza na dysku', () {
    late Directory dir;
    late File file;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      dir = await Directory.systemTemp.createTemp('flutchat_e2ee');
      file = File('${dir.path}/konto.sqlite');
    });

    tearDown(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
      await dir.delete(recursive: true);
    });

    test(
      'po restarcie E2EE startuje z zapamiętanych ustawień, bez sieci',
      () async {
        serverSettings({'E2E_Enable': true});
        final first = await open(executor: NativeDatabase(file));
        await first.data.start();
        status.add(RealtimeStatus.connected);
        await settle();
        await first.close();
        rest.e2eCalls.clear();

        final second = await open(executor: NativeDatabase(file));
        await settle();
        expect(rest.e2eCalls, ['Symbol("fetchMyKeys")']);
        await second.close();
      },
    );
  });

  test('wylogowanie usuwa klucze E2EE z urządzenia', () async {
    serverSettings({});
    final account = await open();
    await account.wipe();
    expect(await keys.read(), isNull);
    await account.close();
  });

  test('wylogowanie przez serwer (odrzucony token) usuwa klucze', () async {
    serverSettings({});
    final account = await open();
    status.add(RealtimeStatus.unauthorized);
    await settle();
    expect(rejected, 1);
    expect(await keys.read(), isNull);
    await account.close();
  });

  test(
    'odrzucony token nie usuwa niezapisanego losowego hasła (jedyna kopia)',
    () async {
      const unsaved = E2eLocalKeys(
        publicKey: 'pub',
        privateKey: 'tajny',
        randomPassword: 'losowe hasło',
      );
      keys = MemoryE2eKeyStore(unsaved);
      serverSettings({});
      final account = await open();
      status.add(RealtimeStatus.unauthorized);
      await settle();
      expect(rejected, 1);
      expect((await keys.read())?.randomPassword, 'losowe hasło');
      expect(account.e2ee!.state.state, E2eState.disabled);
      await account.close();
    },
  );

  test(
    'zgłoszenie po zamknięciu konta nie usuwa kluczy nowego logowania',
    () async {
      serverSettings({});
      final account = await open();
      await account.close();
      await keys.write(storedKeys);
      status.add(RealtimeStatus.unauthorized);
      await settle();
      expect(await keys.read(), isNotNull);
    },
  );

  test('klient REST bez punktów e2e.*: konto bez E2EE', () async {
    final plain = MockRestApi();
    when(() => plain.session).thenReturn(testSession());
    serverSettings({});
    final account = await openAccount(
      testSession(),
      serverApi: serverApi,
      onTokenRejected: () {},
      rest: plain,
      realtime: realtime,
      executor: NativeDatabase.memory(),
      e2eKeys: keys,
    );
    expect(account.e2ee, isNull);
    await account.close();
  });
}
