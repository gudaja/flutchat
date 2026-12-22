import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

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
    store = MemorySessionStore();
    accounts = FakeAccounts()..rooms.current = [general, lodz, news];
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = narrow,
    Map<String, Object> prefs = const {'jezyk': 'pl'},
    String initialLocation = Routes.rooms,
    bool settle = true,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final settings = SettingsStore(await SharedPreferences.getInstance());
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FlutchatApp(
        initialLocation: initialLocation,
        dependencies: AppDependencies(
          serverApi: api,
          sessionStore: store,
          settingsStore: settings,
          accountFactory: accounts.call,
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

  Finder field(String label) => find.widgetWithText(TextField, label);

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

      // Lista pokoi z sekcją nieprzeczytanych.
      expect(find.text('Pokoje'), findsOneWidget);
      expect(find.text('Nieprzeczytane'), findsOneWidget);
      expect(find.text('Pozostałe'), findsOneWidget);
      expect(find.text('nowosci'), findsOneWidget);
      expect(store.sessions.values, [testSession()]);

      // Filtr po nazwie.
      await tester.enterText(field('Szukaj pokoju'), 'LODZ');
      await tester.pumpAndSettle();
      expect(find.text('Łódź'), findsOneWidget);
      expect(find.text('general'), findsNothing);

      // Pokój na wąskim oknie zastępuje listę; powrót przyciskiem.
      await tester.tap(find.text('Łódź'));
      await tester.pumpAndSettle();
      expect(find.text('Widok rozmowy jest w przygotowaniu.'), findsOneWidget);
      expect(find.text('Pokoje'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Pokoje'), findsOneWidget);
      expect(find.text('general'), findsNothing, reason: 'filtr przetrwał');

      // Wylogowanie z potwierdzeniem.
      await tester.tap(find.byTooltip('Wyloguj'));
      await tester.pumpAndSettle();
      expect(find.text('Wylogować się?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Wyloguj'));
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

    expect(find.text('Pokoje'), findsOneWidget);
    expect(find.text('nowosci'), findsOneWidget);
  });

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
    // Dalej przycisk pokazania hasła i przycisk logowania.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusedWithin(find.widgetWithText(RcButton, 'Zaloguj')), isTrue);
  });

  testWidgets('zapamiętana sesja: od razu lista pokoi', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    expect(find.text('Pokoje'), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
    verifyNever(() => api.discover(any()));
  });

  testWidgets('link do pokoju działa po przywróceniu sesji', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));

    expect(find.text('Łódź'), findsOneWidget);
    expect(find.text('Widok rozmowy jest w przygotowaniu.'), findsOneWidget);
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

    expect(find.text('Pokoje'), findsOneWidget);
    expect(find.text('Wybierz pokój z listy.'), findsOneWidget);

    await tester.tap(find.text('Łódź'));
    await tester.pumpAndSettle();

    expect(find.text('Pokoje'), findsOneWidget);
    expect(find.text('Widok rozmowy jest w przygotowaniu.'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    final tile = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Łódź'));
    expect(tile.selected, isTrue);
  });

  testWidgets('zmiana szerokości okna przełącza układ', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, size: wide, initialLocation: Routes.room('r2'));
    expect(find.text('Pokoje'), findsOneWidget);

    tester.view.physicalSize = narrow;
    await tester.pumpAndSettle();
    expect(find.text('Pokoje'), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('Esc w pokoju na wąskim oknie wraca do listy', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester, initialLocation: Routes.room('r2'));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('Pokoje'), findsOneWidget);
  });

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

  testWidgets('zmiana motywu i języka w ustawieniach', (tester) async {
    store = MemorySessionStore([testSession()]);
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Ustawienia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ciemny'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Motyw'))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(SettingsStore(prefs).read().themeMode, AppThemeMode.dark);
    expect(SettingsStore(prefs).read().languageCode, 'en');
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
