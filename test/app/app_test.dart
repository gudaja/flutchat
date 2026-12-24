import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/catalog/catalog_page.dart';
import 'package:flutchat/src/directory/new_chat_dialog.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/room/room_header.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../e2ee/e2ee_fakes.dart';
import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/notification_fakes.dart';

const narrow = Size(400, 800);
const wide = Size(1200, 800);

void main() {
  late MockServerApi api;
  late MemorySessionStore store;
  late FakeAccounts accounts;

  final general = testRoom('r1', 'general');
  final lodz = testRoom('r2', 'lodz', friendlyName: 'Łódź');
  final news = testRoom('r3', 'nowosci', unread: 2);

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    api = MockServerApi();
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => const ServerSettings({}));
    store = MemorySessionStore();
    accounts = FakeAccounts()..rooms.current = [general, lodz, news];
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = narrow,
    Map<String, Object> prefs = const {'jezyk': 'pl'},
    String initialLocation = Routes.rooms,
    bool settle = true,
    AppNotifications? Function(SharedPreferences prefs)? notifications,
    LinkHub? links,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final shared = await SharedPreferences.getInstance();
    final settings = SettingsStore(shared);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FlutchatApp(
        initialLocation: initialLocation,
        links: links,
        externalLogin: ExternalLoginFactory(
          api: FakeExternalAuthApi(),
          authenticator: FakeWebAuthenticator(),
        ),
        dependencies: AppDependencies(
          serverApi: api,
          sessionStore: store,
          settingsStore: settings,
          accountFactory: accounts.call,
          notifications: notifications?.call(shared),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  void stubServer() =>
      when(() => api.discover(any())).thenAnswer((_) async => testServer);

  void stubLoginWithTotp() =>
      when(
        () => api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenAnswer((invocation) async {
        final password = invocation.namedArguments[#password] as String;
        final code = invocation.namedArguments[#twoFactorCode] as String?;
        if (password != 'haslo') throw const RcUnauthorizedException('401');
        return switch (code) {
          null => throw const RcTwoFactorRequiredException(
            'totp',
            method: TwoFactorMethod.totp,
          ),
          '123456' => testSession(),
          _ => throw const RcTwoFactorRequiredException(
            'zły kod',
            method: TwoFactorMethod.totp,
            invalidCode: true,
          ),
        };
      });

  final search = find.descendant(
    of: find.byType(RcSearchField),
    matching: find.byType(TextField),
  );
  Finder tile(String title) => find.widgetWithText(RcRoomTile, title);
  bool searchFocused(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: search, matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;
  final roomList = find.byType(RcRoomTile);

  Future<void> openAccountMenu(WidgetTester tester) async {
    await tester.tap(find.byType(RcAccountButton));
    await tester.pumpAndSettle();
  }

  /// „+” w górnym pasku, potem „Wiadomość bezpośrednia” w menu „Utwórz nowe”.
  Future<void> openNewChat(
    WidgetTester tester, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    await tester.tap(find.bySemanticsLabel('Utwórz nowe'), kind: kind);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wiadomość bezpośrednia'), kind: kind);
    await tester.pumpAndSettle();
  }

  /// Pole ekranów wejścia: etykieta [RcTextField] leży nad polem, nie w nim.
  Finder entry(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is RcTextField && w.label == label),
    matching: find.byType(TextField),
  );

  testWidgets(
    'cała droga: serwer, logowanie z 2FA, lista, pokój, wylogowanie',
    (tester) async {
      stubServer();
      stubLoginWithTotp();
      await pumpApp(tester);

      // Serwer.
      expect(find.text('Połącz z serwerem'), findsOneWidget);
      await tester.enterText(entry('Adres serwera'), 'chat.example.com');
      await tester.tap(find.text('Dalej'));
      await tester.pumpAndSettle();
      verify(() => api.discover('chat.example.com')).called(1);

      // Logowanie: najpierw złe hasło.
      expect(find.text('Przykład'), findsOneWidget);
      await tester.enterText(entry('Nazwa użytkownika lub e-mail'), 'anna');
      await tester.enterText(entry('Hasło'), 'zle');
      await tester.tap(find.text('Zaloguj'));
      await tester.pumpAndSettle();
      expect(
        find.text('Nieprawidłowa nazwa użytkownika lub hasło.'),
        findsOneWidget,
      );

      await tester.enterText(entry('Hasło'), 'haslo');
      await tester.tap(find.text('Zaloguj'));
      await tester.pumpAndSettle();

      // 2FA: błędny kod, potem dobry.
      expect(find.text('Weryfikacja dwuetapowa'), findsOneWidget);
      await tester.enterText(entry('Kod'), '000000');
      await tester.tap(find.text('Zweryfikuj'));
      await tester.pumpAndSettle();
      expect(find.text('Nieprawidłowy kod. Spróbuj ponownie.'), findsOneWidget);
      expect(
        tester.widget<TextField>(entry('Kod')).controller!.text,
        isEmpty,
        reason: 'po błędnym kodzie pole jest czyszczone',
      );

      await tester.enterText(entry('Kod'), '123456');
      await tester.tap(find.text('Zweryfikuj'));
      await tester.pumpAndSettle();

      // Lista pokoi w szufladzie otwartej od razu, w grupie kanałów.
      expect(find.text('Kanały'), findsOneWidget);
      expect(tile('nowosci'), findsOneWidget);
      expect(store.sessions.values, [testSession()]);

      // Filtr po nazwie.
      await tester.enterText(search, 'LODZ');
      await tester.pumpAndSettle();
      expect(tile('Łódź'), findsOneWidget);
      expect(tile('general'), findsNothing);

      // Pokój na wąskim oknie zamyka szufladę; powrót przyciskiem ją otwiera.
      await tester.tap(tile('Łódź'));
      await tester.pumpAndSettle();
      expect(
        find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
        findsOneWidget,
      );
      expect(roomList, findsNothing);
      await tester.tap(find.bySemanticsLabel('Pokaż listę pokoi'));
      await tester.pumpAndSettle();
      expect(tile('Łódź'), findsOneWidget);
      expect(tile('general'), findsNothing, reason: 'filtr przetrwał');

      // Wylogowanie z menu konta, z potwierdzeniem.
      await openAccountMenu(tester);
      await tester.tap(find.text('Wyloguj'));
      await tester.pumpAndSettle();
      expect(find.text('Wylogować się?'), findsOneWidget);
      await tester.tap(find.widgetWithText(RcButton, 'Wyloguj'));
      await tester.pumpAndSettle();

      final account = accounts.created.single;
      verify(account.api.logout).called(1);
      expect(
        (account.data as FakeAccountRepository).calls,
        containsAllInOrder(['start', 'stop', 'wipe']),
      );
      expect(store.sessions, isEmpty);
      expect(find.text('Zaloguj się'), findsOneWidget);
    },
  );

  testWidgets('logowanie samą klawiaturą', (tester) async {
    stubServer();
    stubLoginWithTotp();
    await pumpApp(tester);

    // Pole adresu ma fokus od startu, Enter zatwierdza.
    tester.testTextInput.enterText('chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();

    tester.testTextInput.enterText('anna');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText('haslo');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    tester.testTextInput.enterText('123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(tile('nowosci'), findsOneWidget);
  });

  testWidgets('linki z karty logowania prowadzą do rejestracji i resetu', (
    tester,
  ) async {
    when(() => api.publicSettings(any())).thenAnswer(
      (_) async => const ServerSettings({
        'Accounts_RegistrationForm': 'Public',
        'Accounts_PasswordReset': true,
      }),
    );
    stubServer();
    await pumpApp(tester);
    await tester.enterText(entry('Adres serwera'), 'chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Załóż konto'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Załóż konto'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nie pamiętasz hasła?'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Wyślij link'), findsOneWidget);
    await tester.tap(find.widgetWithText(RcButton, 'Wróć do logowania'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RcButton, 'Zaloguj'), findsOneWidget);
  });

  testWidgets(
    'ograniczenie ruchu: ekrany wejścia zmieniają się bez przejścia',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      when(() => api.publicSettings(any())).thenAnswer(
        (_) async =>
            const ServerSettings({'Accounts_RegistrationForm': 'Public'}),
      );
      stubServer();
      await pumpApp(tester);
      await tester.enterText(entry('Adres serwera'), 'chat.example.com');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Załóż konto'));
      await tester.pump();
      await tester.pump();
      // Bez przejścia poprzednia strona od razu znika z ekranu.
      expect(find.widgetWithText(RcButton, 'Zaloguj'), findsNothing);
      expect(find.widgetWithText(RcButton, 'Załóż konto'), findsOneWidget);
    },
  );

  testWidgets('bez zgody serwera nie ma linków rejestracji i resetu', (
    tester,
  ) async {
    when(() => api.publicSettings(any())).thenAnswer(
      (_) async => const ServerSettings({
        'Accounts_RegistrationForm': 'Disabled',
        'Accounts_RegistrationForm_LinkReplacementText': '',
        'Accounts_PasswordReset': false,
      }),
    );
    stubServer();
    await pumpApp(tester);
    await tester.enterText(entry('Adres serwera'), 'chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(RcButton, 'Zaloguj'), findsOneWidget);
    expect(find.text('Załóż konto'), findsNothing);
    expect(find.text('Nie pamiętasz hasła?'), findsNothing);
  });

  testWidgets(
    'zaproszenie: logowanie i powrót do zaproszenia dołącza do pokoju',
    (tester) async {
      stubServer();
      when(
        () => api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenAnswer((_) async => testSession());
      when(() => api.validateInviteToken(any(), any()))
          .thenAnswer((_) async => true);
      accounts
        ..rooms.current = [general, testRoom('r9', 'projekt')]
        ..stubApi = (rest) => when(() => rest.useInvite(any())).thenAnswer(
          (_) async => const InviteRoom(
            rid: 'r9',
            type: RoomType.channel,
            name: 'projekt',
          ),
        );
      await pumpApp(tester);

      final context = tester.element(find.byType(Scaffold).first);
      context.read<InviteFlow>().start(
        InviteLink(server: testServerUrl, token: 'tok123'),
        serverConfirmed: true,
      );
      GoRouter.of(context).go(Routes.invite);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Zaloguj się i dołącz'));
      await tester.pumpAndSettle();

      await tester.enterText(entry('Nazwa użytkownika lub e-mail'), 'anna');
      await tester.enterText(entry('Hasło'), 'haslo');
      await tester.tap(find.widgetWithText(RcButton, 'Zaloguj'));
      await tester.pumpAndSettle();

      verify(() => accounts.created.single.api.useInvite('tok123')).called(1);
      expect(find.text('projekt'), findsWidgets);
      expect(
        find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'zaproszenie: rejestracja dostaje token, ale nie ma go w adresie',
    (tester) async {
      // Token zaproszenia działa jak sekret rejestracji (tryb Secret URL): na web adres
      // trafiłby do historii przeglądarki i logów serwera aplikacji.
      stubServer();
      when(() => api.validateInviteToken(any(), any()))
          .thenAnswer((_) async => true);
      when(() => api.publicSettings(any())).thenAnswer(
        (_) async =>
            const ServerSettings({'Accounts_RegistrationForm': 'Secret URL'}),
      );
      await pumpApp(tester);
      await tester.enterText(entry('Adres serwera'), 'chat.example.com');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(Scaffold).first);
      context.read<InviteFlow>().start(
        InviteLink(server: testServerUrl, token: 'tok123'),
        serverConfirmed: true,
      );
      final router = GoRouter.of(context);
      router.go(Routes.invite);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Załóż konto i dołącz'));
      await tester.pumpAndSettle();

      final page = tester.widget<RegistrationPage>(
        find.byType(RegistrationPage),
      );
      expect(page.secret, 'tok123');
      final uri = router.routerDelegate.currentConfiguration.uri;
      expect(uri.path, Routes.register);
      expect(uri.toString(), isNot(contains('tok123')));
    },
  );

  testWidgets('Tab przechodzi po polach logowania i przycisku', (tester) async {
    stubServer();
    await pumpApp(tester);
    await tester.enterText(entry('Adres serwera'), 'chat.example.com');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();

    bool focusedWithin(Finder finder) => find
        .descendant(
          of: finder,
          matching: find.byElementPredicate(
            (element) => element == FocusManager.instance.primaryFocus?.context,
          ),
        )
        .evaluate()
        .isNotEmpty;

    expect(focusedWithin(entry('Nazwa użytkownika lub e-mail')), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusedWithin(entry('Hasło')), isTrue);
    // Dalej przycisk pokazania hasła, link „Nie pamiętasz hasła?” i przycisk logowania.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusedWithin(find.widgetWithText(RcButton, 'Zaloguj')), isTrue);
  });

  testWidgets('zapamiętana sesja: od razu lista pokoi', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    expect(tile('general'), findsOneWidget);
    verifyNever(() => api.discover(any()));
  });

  testWidgets('link do pokoju działa po przywróceniu sesji', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));

    expect(find.text('Łódź'), findsOneWidget);
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
  });

  group('linki klienta web', () {
    Uri location(WidgetTester tester) =>
        GoRouter.of(tester.element(find.byType(RcAppTopBar)))
            .routerDelegate
            .currentConfiguration
            .uri;

    testWidgets('/channel/<nazwa>?msg= otwiera kanał przy wiadomości', (
      tester,
    ) async {
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, initialLocation: '/channel/lodz?msg=m1');

      // Pokój przechodzi do wiadomości i zdejmuje ją z adresu.
      expect(location(tester).toString(), '/pokoj/r2');
      final operations =
          accounts.created.single.operations as FakeMessageOperations;
      expect(operations.calls, ['find m1']);
      expect(find.text('Łódź'), findsOneWidget);
    });

    testWidgets('/group/<rid> i /direct/<login>', (tester) async {
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, initialLocation: '/group/r3');
      expect(location(tester).path, '/pokoj/r3');

      GoRouter.of(tester.element(find.byType(RcAppTopBar))).go('/direct/bob');
      await tester.pumpAndSettle();
      // Rozmowy z bobem nie ma na liście: otwiera ją serwer.
      expect(location(tester).path, '/pokoj/dm');
    });

    testWidgets('nieznana ścieżka (np. wpisana na web): lista pokoi', (
      tester,
    ) async {
      // Bez obsługi go_router pokazuje surowy, angielski ekran „GoException…”.
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, initialLocation: '/invite/abc');
      expect(find.textContaining('GoException'), findsNothing);
      expect(location(tester).path, Routes.rooms);
    });

    testWidgets('kanał spoza listy: pokój z wyszukiwarki serwera', (
      tester,
    ) async {
      store = MemorySessionStore([testSession()]);
      accounts.spotlightRooms = const [
        Room(id: 'r9', type: RoomType.privateGroup, name: 'obcy'),
        Room(id: 'r8', type: RoomType.channel, name: 'obcy'),
      ];
      await pumpApp(tester, initialLocation: '/channel/obcy?msg=m1');
      expect(location(tester).path, '/pokoj/r8');
    });

    testWidgets('nieznany kanał: komunikat jak w oryginale i powrót', (
      tester,
    ) async {
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, size: wide, initialLocation: '/channel/brak');
      expect(location(tester).path, Routes.roomNotFound);
      expect(find.text('Nie odnaleziono pokoju'), findsOneWidget);
      expect(
        find.text(
          'Ten pokój nie istnieje albo możesz nie mieć do niego dostępu.',
        ),
        findsOneWidget,
      );
      expect(roomList, findsNWidgets(3));

      await tester.tap(find.widgetWithText(RcButton, 'Strona główna'));
      await tester.pumpAndSettle();
      expect(location(tester).path, Routes.rooms);
    });
  });

  testWidgets(
    'licznik w tytule bez przebudowy motywu, napisy powiadomień bez zmian',
    (tester) async {
      store = MemorySessionStore([testSession()]);
      late AppNotifications notifications;
      await pumpApp(
        tester,
        size: wide,
        notifications: (prefs) => notifications = AppNotifications(
          platform: FakeNotificationPlatform(),
          prefs: prefs,
        ),
      );
      final theme = Theme.of(tester.element(find.byType(RcAppTopBar)));
      var textChanges = 0;
      notifications.texts.addListener(() => textChanges++);

      notifications.badges.set('inne', const UnreadSummary(count: 3));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1100, 800);
      await tester.pumpAndSettle();

      expect(
        tester.widgetList<Title>(find.byType(Title)).last.title,
        '(5) flutchat',
      );
      expect(
        identical(Theme.of(tester.element(find.byType(RcAppTopBar))), theme),
        isTrue,
      );
      expect(textChanges, 0);
    },
  );

  testWidgets(
    'zasobnik i powiadomienia: statusy z serwera, język bez ponownego startu',
    (tester) async {
      store = MemorySessionStore([testSession()]);
      accounts.settings = const ServerSettings({
        'Accounts_AllowInvisibleStatusOption': false,
      });
      final platform = FakeNotificationPlatform();
      late AppNotifications notifications;
      await pumpApp(
        tester,
        size: wide,
        prefs: {'jezyk': 'pl', 'powiadomienia.ukryj_tresc': true},
        notifications: (prefs) => notifications = AppNotifications(
          platform: platform,
          prefs: prefs,
          activity: ValueNotifier(AppActivity.hidden),
        ),
      );
      expect(notifications.statuses.value, [
        UserPresence.online,
        UserPresence.away,
        UserPresence.busy,
      ]);

      await tester
          .element(find.byType(RcAppTopBar))
          .read<SettingsCubit>()
          .setLanguage('en');
      await tester.pumpAndSettle();
      accounts.events.add(
        const NotificationReceived(
          rid: 'lodz',
          title: '#lodz',
          text: 'bob: cześć',
          messageId: 'm1',
          sender: UserRef(id: 'u2', username: 'bob'),
          roomType: RoomType.channel,
        ),
      );
      await tester.pumpAndSettle();

      expect(platform.texts?.channelName, 'Messages');
      expect(platform.shown.single.body, 'New message');
    },
  );

  testWidgets('Zakończ z zasobnika zamyka konto przed końcem procesu', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    late AppNotifications notifications;
    await pumpApp(
      tester,
      notifications: (prefs) => notifications = AppNotifications(
        platform: FakeNotificationPlatform(),
        prefs: prefs,
      ),
    );

    await tester.runAsync(() => notifications.closeAccounts!());

    final account = accounts.created.single;
    expect((account.data as FakeAccountRepository).calls, contains('close'));
    expect(
      store.sessions,
      isNotEmpty,
      reason: 'sesja zostaje na następny start',
    );
  });

  testWidgets('link systemowy z zimnego startu otwiera pokój', (tester) async {
    store = MemorySessionStore([testSession()]);
    final source = StreamController<Uri>.broadcast();
    final links = LinkHub(source: _StreamSource(source.stream));
    addTearDown(links.close);
    source.add(
      Uri.parse('rocketchat://room?host=chat.example.com&path=channel/lodz'),
    );
    await pumpApp(tester, links: links);

    expect(find.text('Łódź'), findsWidgets);
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
  });

  testWidgets('nieznany pokój', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('brak'));

    expect(
      find.text('Nie znaleziono pokoju albo nie należysz do niego.'),
      findsOneWidget,
    );
  });

  testWidgets('szerokie okno: lista i pokój obok siebie', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide);

    expect(roomList, findsNWidgets(3));
    expect(find.text('Wybierz pokój z listy.'), findsOneWidget);

    await tester.tap(tile('Łódź'));
    await tester.pumpAndSettle();

    expect(roomList, findsNWidgets(3));
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Pokaż listę pokoi'), findsNothing);
    expect(tester.widget<RcRoomTile>(tile('Łódź')).selected, isTrue);
    expect(tester.widget<RcRoomTile>(tile('general')).selected, isFalse);
  });

  testWidgets('zmiana szerokości okna przełącza układ', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide, initialLocation: Routes.room('r2'));
    expect(roomList, findsNWidgets(3));

    tester.view.physicalSize = narrow;
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);
    expect(find.bySemanticsLabel('Pokaż listę pokoi'), findsOneWidget);
  });

  testWidgets('adres panelu otwiera pokój (panel bez treści ukryty)', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(
      tester,
      size: wide,
      initialLocation: Routes.roomPanel('r2', 'nieznany'),
    );
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
    expect(find.byType(RcContextualBar), findsNothing);
  });

  testWidgets('Esc w pokoju na wąskim oknie wraca do listy', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(roomList, findsNWidgets(3));
  });

  testWidgets('Esc zamyka szufladę, a Tab dalej przenosi fokus', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    // Esc w pokoju wraca do listy w szufladzie, drugi Esc ją zamyka.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);

    final before = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final after = FocusManager.instance.primaryFocus;
    expect(after, isNot(same(before)), reason: 'Tab nie może utknąć');
    expect(after, isNot(isA<FocusScopeNode>()));

    // Fokus jest w oknie, więc Ctrl+K działa: przenosi do pola w górnym pasku.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(searchFocused(tester), isTrue);
  });

  testWidgets('pokój wybrany klawiaturą z szuflady: Esc wraca do listy', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);
    // Pole szukania, nagłówek grupy, pierwszy pokój.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(roomList, findsNWidgets(3));
  });

  for (final from in [Routes.rooms, Routes.room('r2')]) {
    testWidgets('wąskie okno: katalog z $from nie jest pod szufladą', (
      tester,
    ) async {
      store = MemorySessionStore([testSession()]);
      registerFallbackValue(DirectoryType.channels);
      registerFallbackValue(DirectorySort.byName);
      await pumpApp(tester, initialLocation: from);
      if (from == Routes.rooms) expect(roomList, findsNWidgets(3));
      when(
        () => accounts.created.last.api.directory(
          any(),
          text: any(named: 'text'),
          sort: any(named: 'sort'),
          offset: any(named: 'offset'),
          count: any(named: 'count'),
        ),
      ).thenAnswer((_) async => (entries: <DirectoryEntry>[], total: 0));

      // Na telefonie strony są w jednym menu, a „+” zostaje na pasku.
      expect(find.bySemanticsLabel('Utwórz nowe'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Więcej akcji'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Katalog'));
      await tester.pumpAndSettle();
      expect(roomList, findsNothing);
      expect(find.byType(CatalogPage), findsOneWidget);
    });
  }

  testWidgets('wąskie okno: szuflada z listy w pokoju, zasłona ją zamyka', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    expect(roomList, findsNothing);

    await tester.tap(find.bySemanticsLabel('Pokaż listę pokoi'));
    await tester.pumpAndSettle();
    expect(roomList, findsNWidgets(3));

    // Zasłona widać obok szuflady, przy prawej krawędzi okna.
    await tester.tapAt(Offset(narrow.width - 10, narrow.height / 2));
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
  });

  testWidgets('wąskie okno: pole szukania w górnym pasku, pisanie otwiera '
      'szufladę z wynikami', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    // Skrót działa, gdy fokus jest w oknie aplikacji (tu na przycisku listy).
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(searchFocused(tester), isTrue);
    expect(roomList, findsNothing);
    // Pole stoi w górnym pasku, nie w szufladzie.
    expect(
      find.descendant(
        of: find.byType(RcAppTopBar),
        matching: find.byType(RcSearchField),
      ),
      findsOneWidget,
    );

    await tester.enterText(search, 'gen');
    await tester.pumpAndSettle();
    expect(roomList, findsOneWidget);
    expect(tile('general'), findsOneWidget);
    // Fokus zostaje w polu: można pisać dalej.
    expect(searchFocused(tester), isTrue);

    await tester.tap(tile('general'));
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);
  });

  testWidgets('Alt+↑ i Alt+↓ przełączają pokoje, także z pola wiadomości', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide, initialLocation: Routes.room('r2'));
    bool selected(String title) =>
        tester.widget<RcRoomTile>(tile(title)).selected;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(selected('nowosci'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(selected('nowosci'), isTrue, reason: 'ostatni pokój');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(selected('general'), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Enter w polu szukania otwiera pierwszy wynik', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    await tester.enterText(search, 'gen');
    await tester.pumpAndSettle();
    expect(tile('general'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);
    expect(find.text('Wiadomość do #general'), findsOneWidget);
    // Jak w oryginale: wybór czyści szukanie, lista wraca do pełnej.
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    await tester.tap(find.bySemanticsLabel('Pokaż listę pokoi'));
    await tester.pumpAndSettle();
    expect(roomList, findsNWidgets(3));
  });

  testWidgets('wąskie okno: Esc w polu szukania czyści je, potem zamyka '
      'szufladę z wynikami', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    await tester.tap(search);
    await tester.enterText(search, 'gen');
    await tester.pumpAndSettle();
    expect(roomList, findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(roomList, findsNWidgets(3), reason: 'najpierw czyści pole');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(roomList, findsNothing);
    expect(searchFocused(tester), isTrue);
  });

  testWidgets('systemowe „wstecz” najpierw zamyka szufladę', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));
    await tester.tap(find.bySemanticsLabel('Pokaż listę pokoi'));
    await tester.pumpAndSettle();
    expect(roomList, findsNWidgets(3));

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();

    expect(roomList, findsNothing);
    expect(
      find.text('Nie ma tu jeszcze wiadomości. Napisz pierwszą.'),
      findsOneWidget,
    );
  });

  // Android: strony konta, katalog i szukanie otwiera `go`, więc bez obsługi „wstecz”
  // w powłoce system zamykał całą aplikację zamiast wrócić do listy pokoi.
  for (final (size, label) in [(narrow, 'wąskie'), (wide, 'szerokie')]) {
    // Katalog i profil idą tą samą drogą, ale wymagają atrap katalogu i profilu.
    for (final path in [Routes.preferences, Routes.messageSearch]) {
      testWidgets('$label okno: „wstecz” z $path wraca do listy pokoi', (
        tester,
      ) async {
        store = MemorySessionStore([testSession()]);
        await pumpApp(tester, size: size, initialLocation: path);
        final router = GoRouter.of(tester.element(find.byType(RcAppTopBar)));

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          Routes.rooms,
        );
        expect(roomList, findsNWidgets(3));
      });
    }
  }

  // Android (f28): telefon w poziomie i podział ekranu. Klawiatura zostawiała mniej miejsca
  // niż górne paski i nagłówek pokoju razem, więc pole wiadomości lądowało pod klawiaturą.
  for (final size in [const Size(800, 400), const Size(400, 500)]) {
    testWidgets('okno $size z klawiaturą: paski chowają się, pole widoczne', (
      tester,
    ) async {
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, size: size, initialLocation: Routes.room('r2'));
      final composer = find.descendant(
        of: find.byType(RcComposer),
        matching: find.byType(EditableText),
      );
      await tester.enterText(composer, 'szkic');
      const keyboard = 250.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(find.byType(RcAppTopBar), findsNothing);
      expect(find.byType(RoomHeaderBar), findsNothing);
      final field = tester.getRect(composer);
      expect(field.top, greaterThanOrEqualTo(0));
      expect(field.bottom, lessThanOrEqualTo(size.height - keyboard));
      expect(tester.widget<EditableText>(composer).focusNode.hasFocus, isTrue);
      expect(find.text('szkic'), findsOneWidget);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(RcAppTopBar), findsOneWidget);
      expect(find.byType(RoomHeaderBar), findsOneWidget);
      expect(find.text('szkic'), findsOneWidget);
    });
  }

  testWidgets('niskie okno z klawiaturą w polu szukania: górny pasek zostaje', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    // Wyższe okno: pod klawiaturą zostaje mniej niż próg, ale pokój mieści się pod paskiem.
    await pumpApp(
      tester,
      size: const Size(800, 600),
      initialLocation: Routes.room('r2'),
    );
    await tester.tap(search);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(find.byType(RcAppTopBar), findsOneWidget);
    expect(searchFocused(tester), isTrue);
  });

  // Android (f28): po zalogowaniu ikony paska stanu były ciemne na ciemnym nagłówku listy.
  testWidgets('ikony paska stanu ciemne na jasnym ekranie wejścia', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(RcAppTopBar), findsNothing, reason: 'ekran wejścia');
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('ikony paska stanu jasne nad ciemnym nagłówkiem listy', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);
    expect(find.byType(RcAppTopBar), findsOneWidget);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('„wstecz” z oknem nad otwartą szufladą zamyka najpierw okno', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    // Bez wybranego pokoju szuflada jest od razu otwarta.
    await pumpApp(tester);
    expect(roomList, findsNWidgets(3));
    await openNewChat(tester);
    expect(find.byType(NewChatDialog), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();

    expect(find.byType(NewChatDialog), findsNothing);
    expect(roomList, findsNWidgets(3));
  });

  testWidgets('anulowane wylogowanie zostawia konto', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide);

    await openAccountMenu(tester);
    await tester.tap(find.text('Wyloguj'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
    await tester.pumpAndSettle();

    verifyNever(accounts.created.single.api.logout);
    expect(roomList, findsNWidgets(3));
  });

  testWidgets('„Nowa rozmowa” z menu „Utwórz nowe” otwiera okno', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide);
    expect(find.bySemanticsLabel('Pokaż listę pokoi'), findsNothing);

    await openNewChat(tester);

    expect(find.byType(NewChatDialog), findsOneWidget);
  });

  testWidgets(
    'po zamknięciu „Nowej rozmowy” otwartej myszą fokus wraca do pola',
    (tester) async {
      store = MemorySessionStore([testSession()]);
      await pumpApp(tester, size: wide, initialLocation: Routes.room('r2'));
      final composer = find.descendant(
        of: find.byType(RcComposer),
        matching: find.byType(EditableText),
      );
      bool composerFocused() =>
          tester.widget<EditableText>(composer).focusNode.hasFocus;
      expect(composerFocused(), isTrue);

      await openNewChat(tester, kind: PointerDeviceKind.mouse);
      expect(find.byType(NewChatDialog), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(NewChatDialog), findsNothing);
      expect(composerFocused(), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('odrzucony token: logowanie na tym samym serwerze', (
    tester,
  ) async {
    stubServer();
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    accounts.tokenRejected[testSession().accountKey]!();
    await tester.pumpAndSettle();

    verify(() => api.discover(testServerUrl.toString())).called(1);
    expect(find.text('Sesja wygasła. Zaloguj się ponownie.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(entry('Nazwa użytkownika lub e-mail'))
          .controller!
          .text,
      'anna',
    );
  });

  testWidgets('reset kluczy E2EE wylogowuje: komunikat o resecie (NAP-25)', (
    tester,
  ) async {
    stubServer();
    final e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
    accounts.e2ee = () => e2ee;
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    await accounts.created.single.e2ee!.resetKeys();
    // Serwer wylogował wszystkie sesje konta.
    accounts.tokenRejected[testSession().accountKey]!();
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Klucze szyfrowania zostały zresetowane'),
      findsOneWidget,
    );
    expect(find.text('Sesja wygasła. Zaloguj się ponownie.'), findsNothing);
  });

  testWidgets('wylogowanie po przywróceniu sesji: logowanie na tym serwerze', (
    tester,
  ) async {
    stubServer();
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide);
    verifyNever(() => api.discover(any()));

    await openAccountMenu(tester);
    await tester.tap(find.text('Wyloguj'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Wyloguj'));
    await tester.pumpAndSettle();

    verify(() => api.discover(testServerUrl.toString())).called(1);
    expect(find.text('Zaloguj się'), findsOneWidget);
  });

  testWidgets('nowe imię z innego urządzenia od razu w pasku konta (NAP-15)', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide);
    expect(find.bySemanticsLabel('Konto: Anna Nowak'), findsOneWidget);

    final account = accounts.created.single;
    account.me.value = account.me.value.copyWith(name: 'Anna Kowal');
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Konto: Anna Kowal'), findsOneWidget);
    expect(find.bySemanticsLabel('Konto: Anna Nowak'), findsNothing);
  });

  testWidgets('brak magazynu haseł: ostrzeżenie na liście', (tester) async {
    store = MemorySessionStore([testSession()])..isPersistent = false;
    await pumpApp(tester);

    expect(
      find.textContaining('Systemowy magazyn haseł jest niedostępny'),
      findsOneWidget,
    );
  });

  testWidgets('motyw i język z ustawień już w pierwszej klatce', (
    tester,
  ) async {
    await pumpApp(
      tester,
      prefs: {'motyw': 'black', 'jezyk': 'en'},
      settle: false,
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.darkTheme!.colorScheme.surface, const Color(0xFF000000));
    expect(app.locale, const Locale('en'));
  });

  testWidgets('motyw własny już w pierwszej klatce, bez mignięcia (THM-03)', (
    tester,
  ) async {
    await pumpApp(
      tester,
      prefs: {
        'motyw': 'light',
        'jezyk': 'pl',
        'motyw_wlasny': 'w1',
        'motywy_wlasne': [
          jsonEncode({
            'id': 'w1',
            'format': 'flutchat-theme',
            'version': 1,
            'name': 'Nocny',
            'base': 'dark',
            'colors': {'surface-room': '#101820'},
          }),
        ],
      },
      settle: false,
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(
      app.darkTheme!.extension<RcColors>()!.surfaceRoom,
      const Color(0xFF101820),
    );
    expect(app.theme, same(app.darkTheme));
  });

  testWidgets('obszary na żywo ogłaszane w całej aplikacji (A11Y-01)', (
    tester,
  ) async {
    await pumpApp(tester, settle: false);
    expect(find.byType(RcLiveRegionAnnouncer), findsOneWidget);
  });

  testWidgets('zmiana motywu, czcionki i języka w preferencjach konta', (
    tester,
  ) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    await openAccountMenu(tester);
    await tester.tap(find.text('Preferencje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ciemny'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Motyw'))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.bySemanticsLabel('Rozmiar czcionki: 100%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('125%').last);
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('Motyw'))).scale(10),
      12.5,
    );

    await tester.ensureVisible(find.text('Język'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Język'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.bySemanticsLabel('Język: Polski'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Język: Polski'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    final saved = SettingsStore(prefs).read();
    expect(saved.themeMode, AppThemeMode.dark);
    expect(saved.fontScale, 1.25);
    expect(saved.languageCode, 'en');
    // Motyw i czcionka idą też na serwer, do preferencji konta.
    final preferences = accounts.created.single.preferences.preferences;
    expect(preferences.themeAppearance, 'dark');
    expect(preferences['fontSize'], '125%');
  });

  testWidgets('błąd sprawdzania serwera jest czytelny', (tester) async {
    when(() => api.discover(any()))
        .thenThrow(const RcNotAServerException('html'));
    await pumpApp(tester);

    await tester.enterText(entry('Adres serwera'), 'example.com');
    await tester.tap(find.text('Dalej'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pod tym adresem nie działa serwer Rocket.Chat.'),
      findsOneWidget,
    );
  });
}

class _StreamSource implements LinkSource {
  _StreamSource(this.links);

  @override
  final Stream<Uri> links;
}
