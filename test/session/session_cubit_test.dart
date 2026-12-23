import 'dart:async';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MemorySessionStore store;
  late FakeAccounts accounts;
  late List<String?> remembered;

  setUp(() {
    store = MemorySessionStore();
    accounts = FakeAccounts();
    remembered = [];
  });

  SessionCubit build({String? preferred}) => SessionCubit(
    store: store,
    accountFactory: accounts.call,
    preferredAccount: preferred,
    onAccountChanged: remembered.add,
  );

  TypeMatcher<SessionState> hasStatus(
    SessionStatus status, {
    bool persistent = true,
  }) => isA<SessionState>()
      .having((s) => s.status, 'status', status)
      .having((s) => s.persistent, 'persistent', persistent);

  FakeAccountRepository dataOf(Account account) =>
      account.data as FakeAccountRepository;

  test('zaczyna od odczytu zapamiętanej sesji', () {
    expect(build().state.status, SessionStatus.restoring);
  });

  blocTest<SessionCubit, SessionState>(
    'bez zapamiętanej sesji: wylogowany',
    build: build,
    act: (cubit) => cubit.restore(),
    expect: () => [hasStatus(SessionStatus.loggedOut)],
  );

  blocTest<SessionCubit, SessionState>(
    'z zapamiętaną sesją: zalogowany i synchronizacja ruszyła',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) => cubit.restore(),
    expect: () => [hasStatus(SessionStatus.loggedIn)],
    verify: (cubit) {
      expect(cubit.state.account!.session, testSession());
      expect(dataOf(cubit.state.account!).calls.first, 'start');
      expect(remembered, [testSession().accountKey]);
    },
  );

  blocTest<SessionCubit, SessionState>(
    'z kilku sesji wybiera ostatnio używane konto',
    setUp: () => store = MemorySessionStore([
      testSession(),
      testSession(userId: 'u2', username: 'bartek'),
    ]),
    build: () => build(preferred: testSession(userId: 'u2').accountKey),
    act: (cubit) => cubit.restore(),
    verify: (cubit) =>
        expect(cubit.state.account!.session.me.username, 'bartek'),
  );

  blocTest<SessionCubit, SessionState>(
    'błąd odczytu magazynu: wylogowany z informacją',
    setUp: () => store = MemorySessionStore([testSession()])..failReads = true,
    build: build,
    act: (cubit) => cubit.restore(),
    expect: () => [
      hasStatus(SessionStatus.loggedOut)
          .having((s) => s.failure, 'failure', SessionFailure.storage),
    ],
  );

  blocTest<SessionCubit, SessionState>(
    'nieudane otwarcie konta: wylogowany z informacją',
    setUp: () {
      store = MemorySessionStore([testSession()]);
      accounts.error = Exception('baza');
    },
    build: build,
    act: (cubit) => cubit.restore(),
    expect: () => [
      hasStatus(SessionStatus.loggedOut)
          .having((s) => s.failure, 'failure', SessionFailure.accountOpen),
    ],
  );

  blocTest<SessionCubit, SessionState>(
    'magazyn tylko w pamięci: stan niesie brak trwałości',
    setUp: () => store = MemorySessionStore()..isPersistent = false,
    build: build,
    act: (cubit) => cubit.signIn(testSession()),
    expect: () => [hasStatus(SessionStatus.loggedIn, persistent: false)],
  );

  blocTest<SessionCubit, SessionState>(
    'logowanie zapisuje sesję i otwiera konto',
    build: build,
    act: (cubit) async => expect(await cubit.signIn(testSession()), isTrue),
    expect: () => [hasStatus(SessionStatus.loggedIn)],
    verify: (_) => expect(store.sessions.values, [testSession()]),
  );

  blocTest<SessionCubit, SessionState>(
    'logowanie z nieudanym otwarciem konta zwraca fałsz',
    setUp: () => accounts.error = const RcNetworkException('brak'),
    build: build,
    act: (cubit) async => expect(await cubit.signIn(testSession()), isFalse),
    expect: () => [hasStatus(SessionStatus.loggedOut)],
  );

  blocTest<SessionCubit, SessionState>(
    'wylogowanie: koniec sesji na serwerze, dane i token usunięte',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) async {
      await cubit.restore();
      await cubit.logOut();
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.loggedOut),
    ],
    verify: (cubit) {
      final account = accounts.created.single;
      verify(account.api.logout).called(1);
      expect(dataOf(account).calls, [
        'start',
        'stop',
        'wipe',
        'wipe media',
        'close',
        // Baza przeglądarki konta znika dopiero po zamknięciu (NAP-16).
        'delete database',
      ]);
      expect(store.sessions, isEmpty);
      expect(remembered.last, isNull);
    },
  );

  test('wylogowanie czyści pamięć plików otwartego konta', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();
    final media = cubit.state.account!.media;
    await media.cache.write('k', CachedMedia(Uint8List.fromList([1])));

    await cubit.logOut();

    expect(await media.cache.read('k'), isNull);
    expect(
      dataOf(accounts.created.single).calls,
      isNot(contains('wipe media')),
    );
    await cubit.close();
  });

  blocTest<SessionCubit, SessionState>(
    'wylogowanie bez sieci i tak usuwa dane lokalne',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) async {
      await cubit.restore();
      when(accounts.created.single.api.logout)
          .thenThrow(const RcNetworkException('brak sieci'));
      await cubit.logOut();
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.loggedOut),
    ],
    verify: (_) {
      expect(dataOf(accounts.created.single).calls, contains('wipe'));
      expect(store.sessions, isEmpty);
    },
  );

  test('usunięcie konta: 401 w trakcie nie przerywa, potem wylogowanie z danymi', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();
    final statuses = <SessionStatus>[];
    final subscription = cubit.stream.listen((s) => statuses.add(s.status));

    final started = await cubit.deleteAccount(() async {
      // Serwer usunął konto: token przestaje działać jeszcze przed odpowiedzią.
      accounts.tokenRejected[testSession().accountKey]!();
    });
    expect(started, isTrue);
    await subscription.cancel();

    expect(statuses, [SessionStatus.loggedOut]);
    expect(dataOf(accounts.created.single).calls, contains('wipe'));
    expect(store.sessions, isEmpty);
    await cubit.close();
  });

  test('odrzucony token zostawia bazę konta', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();

    accounts.tokenRejected[testSession().accountKey]!();
    await Future<void>.delayed(Duration.zero);
    await cubit.close();

    expect(
      dataOf(accounts.created.single).calls,
      isNot(contains('delete database')),
    );
  });

  test(
    'usunięcie konta w trakcie wylogowania: jasny wynik, bez żądania',
    () async {
      store = MemorySessionStore([testSession()]);
      final closing = accounts.closing = Completer<void>();
      final cubit = build();
      await cubit.restore();
      // Wylogowanie czeka na zamknięcie konta; w tym czasie ktoś prosi o usunięcie.
      when(accounts.created.single.api.logout)
          .thenAnswer((_) => Future.delayed(const Duration(milliseconds: 10)));
      final logout = cubit.logOut();
      var called = false;

      final started = await cubit.deleteAccount(() async => called = true);

      expect(started, isFalse);
      expect(called, isFalse);
      closing.complete();
      await logout;
      expect(
        await cubit.deleteAccount(() async => called = true),
        isFalse,
        reason: 'po wylogowaniu nie ma konta',
      );
      expect(called, isFalse);
      await cubit.close();
    },
  );

  test('nowe imię i awatar trafiają do zapamiętanej sesji (NAP-15)', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();
    final account = cubit.state.account!;
    // Najpierw odświeżenie po połączeniu, żeby nie nadpisało zmiany.
    await pumpEventQueue();

    account.me.value = account.me.value.copyWith(
      name: 'Anna Nowak',
      avatarETag: 'e2',
    );
    await Future<void>.delayed(Duration.zero);

    final saved = store.sessions.values.single.me;
    expect(saved.name, 'Anna Nowak');
    expect(saved.avatarETag, 'e2');
    await cubit.close();
  });

  test('drugie zamknięcie (Zakończ, potem koniec aplikacji) nie zamyka konta '
      'ponownie', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();
    final data = dataOf(cubit.state.account!);

    await cubit.close();
    await cubit.close();

    expect(data.calls.where((c) => c == 'close'), hasLength(1));
  });

  test('usunięcie konta odrzucone przez serwer zostawia sesję', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();

    await expectLater(
      cubit.deleteAccount(
        () async =>
            throw const RcApiException('x', code: 'error-invalid-password'),
      ),
      throwsA(isA<RcApiException>()),
    );

    expect(cubit.state.status, SessionStatus.loggedIn);
    expect(cubit.state.account, isNotNull);
    expect(dataOf(accounts.created.single).calls, isNot(contains('wipe')));
    await cubit.close();
  });

  blocTest<SessionCubit, SessionState>(
    'token odrzucony podczas pracy: zatrzymanie, usunięcie tokenu, bez kasowania danych',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) async {
      await cubit.restore();
      accounts.tokenRejected[testSession().accountKey]!();
      // Drugie zgłoszenie tego samego tokenu nic nie zmienia.
      accounts.tokenRejected[testSession().accountKey]!();
      await Future<void>.delayed(Duration.zero);
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.tokenRejected)
          .having((s) => s.rejected, 'rejected', testSession())
          .having((s) => s.account, 'account', isNull),
    ],
    verify: (_) {
      expect(dataOf(accounts.created.single).calls, ['start', 'close']);
      expect(store.sessions, isEmpty);
    },
  );

  blocTest<SessionCubit, SessionState>(
    'token odrzucony przy starcie synchronizacji',
    setUp: () {
      store = MemorySessionStore([testSession()]);
      accounts = _RejectingAccounts();
    },
    build: build,
    act: (cubit) async {
      await cubit.restore();
      await Future<void>.delayed(Duration.zero);
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.tokenRejected),
    ],
  );

  blocTest<SessionCubit, SessionState>(
    'inny błąd startu synchronizacji nie wylogowuje',
    setUp: () {
      store = MemorySessionStore([testSession()]);
      accounts = _RejectingAccounts(const RcNetworkException('offline'));
    },
    build: build,
    act: (cubit) async {
      await cubit.restore();
      await Future<void>.delayed(Duration.zero);
    },
    expect: () => [hasStatus(SessionStatus.loggedIn)],
  );

  blocTest<SessionCubit, SessionState>(
    'ponowne zalogowanie po odrzuconym tokenie',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) async {
      await cubit.restore();
      accounts.tokenRejected[testSession().accountKey]!();
      await Future<void>.delayed(Duration.zero);
      await cubit.signIn(testSession(token: 'nowy'));
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.tokenRejected),
      hasStatus(SessionStatus.loggedIn),
    ],
    verify: (_) =>
        expect(store.sessions[testSession().accountKey]!.authToken, 'nowy'),
  );

  test(
    'spóźnione odrzucenie od poprzedniego konta nie dotyka nowej sesji',
    () async {
      store = MemorySessionStore([testSession()]);
      final cubit = build();
      await cubit.restore();
      final previous = accounts.tokenRejected[testSession().accountKey]!;
      previous();
      await Future<void>.delayed(Duration.zero);
      await cubit.signIn(testSession(token: 'nowy'));

      // Np. żądanie REST starego konta, które wróciło z 401 już po ponownym logowaniu.
      previous();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.status, SessionStatus.loggedIn);
      expect(cubit.state.account, same(accounts.created.last));
      expect(store.sessions[testSession().accountKey]!.authToken, 'nowy');
      expect(dataOf(accounts.created.last).calls, ['start']);
      await cubit.close();
    },
  );

  test('podwójne wylogowanie kończy sesję i kasuje dane tylko raz', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();

    await Future.wait([cubit.logOut(), cubit.logOut()]);

    final account = accounts.created.single;
    verify(account.api.logout).called(1);
    expect(dataOf(account).calls, [
      'start',
      'stop',
      'wipe',
      'wipe media',
      'close',
      'delete database',
    ]);
    expect(cubit.state.status, SessionStatus.loggedOut);
  });

  blocTest<SessionCubit, SessionState>(
    'odrzucony token przy wylogowaniu nie przełącza na ponowne logowanie',
    setUp: () => store = MemorySessionStore([testSession()]),
    build: build,
    act: (cubit) async {
      await cubit.restore();
      final account = accounts.created.single;
      when(account.api.logout).thenAnswer((_) async {
        accounts.tokenRejected[testSession().accountKey]!();
        throw const RcUnauthorizedException('401');
      });
      await cubit.logOut();
    },
    expect: () => [
      hasStatus(SessionStatus.loggedIn),
      hasStatus(SessionStatus.loggedOut),
    ],
  );

  test('nowe konto czeka na zamknięcie poprzedniego', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();
    accounts.closing = Completer();
    accounts.tokenRejected[testSession().accountKey]!();
    await Future<void>.delayed(Duration.zero);

    // Ten sam plik bazy: dopóki poprzednie konto go nie zwolni, nowe się nie otwiera.
    final signedIn = cubit.signIn(testSession(token: 'nowy'));
    await Future<void>.delayed(Duration.zero);
    expect(accounts.created, hasLength(1));

    accounts.closing!.complete();
    expect(await signedIn, isTrue);
    expect(accounts.created, hasLength(2));
    expect(store.sessions[testSession().accountKey]!.authToken, 'nowy');
    await cubit.close();
  });

  test('zamknięcie zatrzymuje synchronizację konta', () async {
    store = MemorySessionStore([testSession()]);
    final cubit = build();
    await cubit.restore();

    await cubit.close();

    expect(dataOf(accounts.created.single).calls, ['start', 'close']);
  });
}

class _RejectingAccounts extends FakeAccounts {
  _RejectingAccounts([this.startError = const RcUnauthorizedException('401')]);

  final Exception startError;

  @override
  Future<Account> call(
    Session session, {
    required void Function() onTokenRejected,
  }) async {
    final account = await super.call(session, onTokenRejected: onTokenRejected);
    (account.data as FakeAccountRepository).startError = startError;
    return account;
  }
}
