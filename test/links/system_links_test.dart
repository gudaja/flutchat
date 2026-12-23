import 'dart:async';

import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/system_links.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

class _Source implements LinkSource {
  final controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get links => controller.stream;
}

/// Pamięć sesji, której odczyt kończy się dopiero na żądanie testu (zimny start).
class _SlowStore extends MemorySessionStore {
  _SlowStore(super.sessions);

  final gate = Completer<void>();

  @override
  Future<List<Session>> readAll() async {
    await gate.future;
    return super.readAll();
  }
}

final general = testRoom('r1', 'general');

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late MockServerApi api;
  late FakeAccounts accounts;
  late _Source source;
  late LinkHub hub;
  late SessionCubit session;
  late ServerCubit server;
  late InviteFlow flow;
  late GoRouter router;
  late List<Uri> launched;
  late bool launchResult;

  setUp(() {
    api = MockServerApi();
    accounts = FakeAccounts()..rooms.current = [general];
    launched = [];
    launchResult = true;
    when(() => api.discover(any())).thenAnswer((invocation) async {
      final address = invocation.positionalArguments.first as String;
      return ServerInfo(baseUrl: Uri.parse(address), version: '9.1');
    });
    when(() => api.validateInviteToken(any(), any()))
        .thenAnswer((_) async => true);
  });

  /// Aplikacja z [SystemLinks]; [store] decyduje, czy jest konto.
  /// Źródło i kolejka w strefie testu (utworzone w `setUp` nie dostałyby zdarzeń w
  /// sztucznym czasie).
  void createHub() {
    source = _Source();
    hub = LinkHub(source: source);
  }

  Future<void> pump(
    WidgetTester tester, {
    SessionStore? store,
    bool hubReady = false,
    bool awaitRestore = true,
    AccountFactory? accountFactory,
  }) async {
    if (!hubReady) createHub();
    final sessions = store ?? MemorySessionStore();
    session = SessionCubit(
      store: sessions,
      accountFactory: accountFactory ?? accounts.call,
    );
    server = ServerCubit(api);
    flow = InviteFlow(api: api);
    addTearDown(server.close);
    addTearDown(flow.close);
    addTearDown(hub.close);
    Widget page(String text) => Scaffold(body: Text(text));
    router = GoRouter(
      initialLocation: Routes.rooms,
      routes: [
        GoRoute(path: Routes.rooms, builder: (_, _) => page('pokoje')),
        GoRoute(path: Routes.login, builder: (_, _) => page('logowanie')),
        GoRoute(path: Routes.invite, builder: (_, _) => page('zaproszenie')),
        GoRoute(
          path: '/pokoj/:rid',
          builder: (_, state) => page('pokój ${state.pathParameters['rid']}'),
          routes: [
            GoRoute(
              path: ':panel/:param',
              builder: (_, state) => page(
                'pokój ${state.pathParameters['rid']} '
                '${state.pathParameters['panel']} '
                '${state.pathParameters['param']}',
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: session),
          BlocProvider.value(value: server),
          BlocProvider.value(value: flow),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: buildThemeData(RcThemes.light()),
          themeAnimationDuration: Duration.zero,
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          routerConfig: router,
          builder: (context, child) => SystemLinks(
            hub: hub,
            router: router,
            sessionStore: sessions,
            launch: (url) async {
              launched.add(url);
              return launchResult;
            },
            child: child!,
          ),
        ),
      ),
    );
    final restoring = session.restore();
    if (!awaitRestore) return;
    await restoring;
    await tester.pumpAndSettle();
  }

  MemorySessionStore signedIn() => MemorySessionStore([testSession()]);

  Future<void> open(WidgetTester tester, String link) async {
    source.controller.add(Uri.parse(link));
    await tester.pumpAndSettle();
  }

  String location() =>
      router.routerDelegate.currentConfiguration.uri.toString();

  Finder button(String text) => find.widgetWithText(RcButton, text);

  group('pokój', () {
    testWidgets('zimny start: link czeka na odczyt sesji i otwiera pokój', (
      tester,
    ) async {
      final store = _SlowStore([testSession()]);
      createHub();
      // Link przychodzi, zanim aplikacja wie o jakimkolwiek serwerze.
      source.controller.add(
        Uri.parse(
          'rocketchat://room?host=chat.example.com&path=channel/general',
        ),
      );
      await pump(tester, store: store, hubReady: true, awaitRestore: false);
      await tester.pump();
      expect(find.text('Otworzyć link z innego serwera?'), findsNothing);
      store.gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Otworzyć link z innego serwera?'), findsNothing);
      expect(location(), Routes.room('r1'));
    });

    testWidgets('po rid, z wątkiem i z wiadomością w wątku', (tester) async {
      await pump(tester, store: signedIn());
      await open(tester, 'rocketchat://room?host=chat.example.com&rid=R7');
      expect(location(), Routes.room('R7'));

      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/general/thread/T1',
      );
      expect(location(), '/pokoj/r1/watek/T1');

      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/general/thread/T9'
        '&messageId=m2',
      );
      expect(location(), '/pokoj/r1/watek/T9?msg=m2');

      // Bez wątku w linku: pokój z `?msg=`; odpowiedź w wątku otworzy ekran pokoju.
      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/general&messageId=m4',
      );
      expect(location(), '/pokoj/r1?msg=m4');
    });

    testWidgets('wiadomość niedostępna: pokój otwiera się mimo to', (
      tester,
    ) async {
      await pump(tester, store: signedIn());
      final rest = accounts.created.single.api as MockRestApi;
      when(() => rest.message('m3'))
          .thenThrow(const RcForbiddenException('brak dostępu'));
      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/general&messageId=m3',
      );
      // Wątek i brak wiadomości rozpoznaje ekran pokoju po `?msg=` (jak adres web).
      expect(location(), '/pokoj/r1?msg=m3');
    });

    testWidgets('rozmowa bezpośrednia przez serwer', (tester) async {
      await pump(tester, store: signedIn());
      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=direct/ola',
      );
      expect(location(), Routes.room('dm'));
    });

    testWidgets('rozmowa bezpośrednia po rid (adres klienta web)', (
      tester,
    ) async {
      // Klient web i odnośniki do wiadomości mają `direct/<rid>`, nie login.
      accounts.rooms.current = [
        general,
        testRoom('Dola1', 'ola', type: RoomType.direct),
      ];
      await pump(tester, store: signedIn());
      await open(tester, 'https://chat.example.com/direct/Dola1');
      expect(location(), Routes.room('Dola1'));
    });

    testWidgets('nieznany pokój: komunikat', (tester) async {
      await pump(tester, store: signedIn());
      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/brak',
      );
      expect(
        find.text('Nie należysz do tego pokoju albo on nie istnieje.'),
        findsOneWidget,
      );
      expect(location(), Routes.rooms);
    });

    testWidgets('bez konta: logowanie na serwerze linku, potem pokój', (
      tester,
    ) async {
      await pump(tester);
      server.check('https://chat.example.com').ignore();
      await tester.pumpAndSettle();
      await open(
        tester,
        'rocketchat://room?host=chat.example.com&path=channel/general',
      );
      expect(
        find.text('Zaloguj się na chat.example.com, aby otworzyć link.'),
        findsOneWidget,
      );
      expect(location(), Routes.login);

      await session.signIn(testSession());
      await tester.pumpAndSettle();
      expect(location(), Routes.room('r1'));
    });

    testWidgets('inny serwer niż konto: dodanie konta obok obecnego (KS-06)', (
      tester,
    ) async {
      await pump(tester, store: signedIn());
      final first = session.state.account;
      await open(
        tester,
        'rocketchat://room?host=obcy.example.org:8443&path=channel/general',
      );
      expect(find.text('Otworzyć link z innego serwera?'), findsOneWidget);
      // Adres w osobnym wierszu (z miejscami łamania), czytany bez nich.
      expect(find.bySemanticsLabel('obcy.example.org:8443'), findsOneWidget);
      await tester.tap(button('Otwórz'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Zaloguj się na obcy.example.org:8443, aby otworzyć link. Konto dojdzie '
          'do listy kont',
        ),
        findsOneWidget,
      );
      expect(session.state.adding, isTrue);
      expect(session.state.account, same(first), reason: 'obecne zostaje');
      expect(location(), Routes.login);
      expect(hub.queue.state.requests.single.step, LinkStep.waitingForLogin);

      await session.signIn(
        testSession(
          userId: 'u2',
          baseUrl: Uri.parse('https://obcy.example.org:8443'),
        ),
      );
      await tester.pumpAndSettle();
      expect(session.state.accounts, hasLength(2));
      expect(location(), Routes.room('r1'));
      expect(hub.queue.state.requests, isEmpty);
    });

    testWidgets('serwer jednego z kont: pokój na tym koncie (KS-06)', (
      tester,
    ) async {
      final other = testSession(
        userId: 'u2',
        baseUrl: Uri.parse('https://drugi.example.org'),
      );
      await pump(tester, store: MemorySessionStore([testSession(), other]));
      session.activate(testSession().accountKey);
      await open(
        tester,
        'rocketchat://room?host=drugi.example.org&path=channel/general',
      );
      await tester.pumpAndSettle();
      expect(find.text('Otworzyć link z innego serwera?'), findsNothing);
      expect(location(), Routes.room('r1'));
    });
  });

  group('zimny start z kilkoma kontami', () {
    final other = testSession(
      userId: 'u2',
      baseUrl: Uri.parse('https://drugi.example.org'),
    );

    testWidgets(
      'konto z linku jeszcze się otwiera: czekanie, bez dodawania konta',
      (tester) async {
        final gate = Completer<void>();
        await pump(
          tester,
          store: MemorySessionStore([testSession(), other]),
          awaitRestore: false,
          accountFactory: (s, {required onTokenRejected}) async {
            if (s.accountKey == other.accountKey) await gate.future;
            return accounts.call(s, onTokenRejected: onTokenRejected);
          },
        );
        // Odtwarzanie czeka na drugie konto, więc bez `await` na nim.
        await tester.pumpAndSettle();
        expect(
          session.state.entry(other.accountKey)!.status,
          AccountEntryStatus.opening,
        );
        await open(
          tester,
          'rocketchat://room?host=drugi.example.org&path=channel/general',
        );
        expect(session.state.adding, isFalse, reason: 'konto już jest');
        expect(location(), Routes.rooms);
        expect(find.textContaining('Konto dojdzie'), findsNothing);

        gate.complete();
        await tester.pumpAndSettle();
        // Przełączenie konta robi AccountSwitcher (poza tym testem); tu sam adres.
        expect(location(), Routes.room('r1'));
        expect(hub.queue.state.requests, isEmpty);
      },
    );

    testWidgets('konto z linku ma odrzucony token: ponowne logowanie na nim', (
      tester,
    ) async {
      await pump(tester, store: MemorySessionStore([testSession(), other]));
      session.activate(testSession().accountKey);
      accounts.tokenRejected[other.accountKey]!();
      await tester.pumpAndSettle();
      expect(
        session.state.entry(other.accountKey)!.status,
        AccountEntryStatus.rejected,
      );
      await open(
        tester,
        'rocketchat://room?host=drugi.example.org&path=channel/general',
      );
      expect(session.state.adding, isFalse, reason: 'bez drugiego wpisu');
      expect(session.state.activeKey, other.accountKey);
      expect(find.textContaining('Konto dojdzie'), findsNothing);
      expect(hub.queue.state.requests.single.step, LinkStep.waitingForLogin);
    });
  });

  group('okna zgody', () {
    testWidgets('odmowa usuwa link', (tester) async {
      await pump(tester, store: signedIn());
      await open(
        tester,
        'rocketchat://room?host=obcy.example.org&path=channel/a',
      );
      await tester.tap(button('Anuluj'));
      await tester.pumpAndSettle();
      expect(find.text('Otworzyć link z innego serwera?'), findsNothing);
      expect(hub.queue.state.requests, isEmpty);
    });

    testWidgets('Esc to odmowa', (tester) async {
      await pump(tester, store: signedIn());
      await open(
        tester,
        'rocketchat://room?host=obcy.example.org&path=channel/a',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(hub.queue.state.requests, isEmpty);
    });

    testWidgets('pytanie nieaktualne (serwer stał się znany) zamyka okno', (
      tester,
    ) async {
      await pump(tester);
      await open(
        tester,
        'rocketchat://room?host=obcy.example.org&path=channel/a',
      );
      expect(find.text('Otworzyć link z innego serwera?'), findsOneWidget);
      // Użytkownik wybrał ten serwer na ekranie logowania w innym oknie.
      await server.check('https://obcy.example.org');
      await tester.pumpAndSettle();
      expect(find.text('Otworzyć link z innego serwera?'), findsNothing);
      expect(hub.queue.state.requests.single.step.name, 'waitingForLogin');
    });

    testWidgets('okno usunięte przez przekierowanie wraca, link zostaje', (
      tester,
    ) async {
      await pump(tester);
      await open(
        tester,
        'rocketchat://room?host=obcy.example.org&path=channel/a',
      );
      expect(find.text('Otworzyć link z innego serwera?'), findsOneWidget);
      // Jak przekierowanie przy starcie: nowa strona zastępuje tę pod oknem.
      router.go(Routes.login);
      await tester.pumpAndSettle();
      expect(location(), Routes.login);
      expect(hub.queue.state.requests, hasLength(1));
      expect(find.text('Otworzyć link z innego serwera?'), findsOneWidget);
    });

    testWidgets('punycode bez zamiany', (tester) async {
      await pump(tester, store: signedIn());
      await open(
        tester,
        'rocketchat://room?host=xn--pple-43d.com&path=channel/a',
      );
      expect(find.bySemanticsLabel('xn--pple-43d.com'), findsOneWidget);
    });
  });

  group('logowanie linkiem', () {
    const link =
        'rocketchat://auth?host=chat.example.com&token=tokentoken&userId=u1';

    testWidgets('bez konta: pytanie, potem ekran logowania z linkiem', (
      tester,
    ) async {
      await pump(tester);
      await open(tester, link);
      expect(find.text('Zalogować się z linku?'), findsOneWidget);
      expect(find.text('Tego serwera nie ma w aplikacji.'), findsOneWidget);
      await tester.tap(button('Zaloguj'));
      await tester.pumpAndSettle();
      expect(location(), Routes.login);
      expect(
        server.state.server?.baseUrl,
        Uri.parse('https://chat.example.com'),
      );
      expect(hub.pendingLogin.value, isA<AuthDeepLink>());
    });

    testWidgets('320 px, tekst 200%: ostrzeżenie widoczne bez przewijania', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await pump(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(
        tester,
        'rocketchat://auth?host=xn--czat-dugi-adres-firmowy-9kc.example.org:8443'
        '/rocket/chat&token=tokentoken&userId=u1',
      );
      expect(tester.takeException(), isNull);
      final warning = tester.getRect(
        find.text('Tego serwera nie ma w aplikacji.'),
      );
      final buttons = tester.getRect(button('Zaloguj'));
      expect(warning.top, greaterThanOrEqualTo(0));
      expect(warning.bottom, lessThan(buttons.top));
    });

    testWidgets('serwer z linku nie odpowiada: token zapomniany, komunikat', (
      tester,
    ) async {
      when(() => api.discover(any()))
          .thenThrow(const RcNetworkException('brak sieci'));
      await pump(tester);
      await open(tester, link);
      await tester.tap(button('Zaloguj'));
      await tester.pumpAndSettle();
      // Bez tego token czekałby w pamięci i zalogował po cichu przy późniejszym ręcznym
      // wyborze tego serwera.
      expect(hub.pendingLogin.value, isNull);
      expect(find.text('Nie udało się otworzyć linku.'), findsOneWidget);
    });

    testWidgets(
      'Enter i spacja nie potwierdzają okna, które właśnie wyskoczyło',
      (tester) async {
        // Użytkownik pisał (np. wysyłał wiadomość Enterem), gdy cudza strona otworzyła link.
        await pump(tester);
        await open(tester, link);
        expect(find.text('Zalogować się z linku?'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
        await tester.pumpAndSettle();
        expect(find.text('Zalogować się z linku?'), findsOneWidget);
        expect(hub.queue.state.prompt?.step, LinkStep.confirmLogin);
        expect(hub.pendingLogin.value, isNull);
      },
    );

    testWidgets('z otwartym kontem: logowanie dodaje konto (KS-06)', (
      tester,
    ) async {
      await pump(tester, store: signedIn());
      await open(tester, link);
      expect(find.text('Ten serwer jest już w aplikacji.'), findsOneWidget);
      await tester.tap(button('Zaloguj'));
      await tester.pumpAndSettle();
      expect(session.state.adding, isTrue);
      expect(session.state.account, isNotNull, reason: 'obecne konto zostaje');
      expect(hub.pendingLogin.value, isNotNull);
      expect(location(), Routes.login);
    });
  });

  testWidgets('zaproszenie: ekran zaproszenia bez drugiego pytania', (
    tester,
  ) async {
    await pump(tester);
    await open(
      tester,
      'rocketchat://invite?host=obcy.example.org&path=invite/tok123',
    );
    await tester.tap(button('Otwórz'));
    await tester.pumpAndSettle();
    expect(location(), Routes.invite);
    expect(flow.state.accept?.state.status, InviteAcceptStatus.valid);
    verify(
      () => api.validateInviteToken(
        Uri.parse('https://obcy.example.org'),
        'tok123',
      ),
    ).called(1);
  });

  testWidgets('konferencja w przeglądarce, błąd otwarcia z komunikatem', (
    tester,
  ) async {
    await pump(tester, store: signedIn());
    await open(
      tester,
      'rocketchat://conference?host=chat.example.com&path=conference/c1',
    );
    expect(launched, [Uri.parse('https://chat.example.com/conference/c1')]);

    launchResult = false;
    await open(
      tester,
      'rocketchat://conference?host=chat.example.com&path=conference/c2',
    );
    expect(find.text('Nie udało się otworzyć linku.'), findsOneWidget);
  });

  testWidgets('zły link: komunikat', (tester) async {
    await pump(tester, store: signedIn());
    await open(
      tester,
      'rocketchat://room?host=chat.example.com&path=admin/users',
    );
    expect(find.text('Nieprawidłowy link.'), findsOneWidget);
  });
}
