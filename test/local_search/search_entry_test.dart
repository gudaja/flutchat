import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/local_search/local_search_page.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/local_search_fakes.dart';
import 'local_search_harness.dart';

void main() {
  late FakeAccounts accounts;

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    accounts = FakeAccounts()
      ..rooms.current = [testRoom('r1', 'general'), testRoom('r2', 'wyjazdy')]
      ..localSearch = FakeLocalSearch(searchMessages())
      ..archive = FakeArchive();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1200, 800),
    String initialLocation = Routes.rooms,
  }) async {
    SharedPreferences.setMockInitialValues({'jezyk': 'pl'});
    final shared = await SharedPreferences.getInstance();
    final api = MockServerApi();
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => const ServerSettings({}));
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FlutchatApp(
        initialLocation: initialLocation,
        externalLogin: ExternalLoginFactory(
          api: FakeExternalAuthApi(),
          authenticator: FakeWebAuthenticator(),
        ),
        dependencies: AppDependencies(
          serverApi: api,
          sessionStore: MemorySessionStore([testSession()]),
          settingsStore: SettingsStore(shared),
          accountFactory: accounts.call,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Uri location(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(RcAppTopBar)))
          .routerDelegate
          .currentConfiguration
          .uri;

  final roomSearch = find.descendant(
    of: find.byType(RcAppTopBar),
    matching: find.byType(TextField),
  );
  Finder messageSearch() => find.descendant(
    of: find.byType(LocalSearchPage),
    matching: find.byType(TextField),
  );
  final entry = find.byKey(const ValueKey('szukaj w wiadomościach'));

  /// Fokus w polu tekstowym strony szukania wiadomości.
  bool searchFocused() {
    final context = FocusManager.instance.primaryFocus?.context;
    return context?.findAncestorWidgetOfExactType<EditableText>() != null &&
        context?.findAncestorWidgetOfExactType<LocalSearchPage>() != null;
  }

  testWidgets('pozycja „Szukaj w wiadomościach” nad wynikami szukania pokoi '
      'otwiera wyniki z tym tekstem', (tester) async {
    await pumpApp(tester);
    expect(entry, findsNothing);
    await tester.enterText(roomSearch, 'raport');
    await tester.pumpAndSettle();
    expect(find.text('Szukaj w wiadomościach: „raport”'), findsOneWidget);
    // Pierwsza na liście, także gdy żaden pokój nie pasuje.
    expect(find.text('Brak pokoi pasujących do „raport”.'), findsNothing);

    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(location(tester).toString(), Routes.searchMessages('raport'));
    expect(find.byType(SearchHitTile), findsNWidgets(3));
    expect(
      tester.widget<TextField>(messageSearch()).controller!.text,
      'raport',
    );
    // Pole szukania pokoi wyczyszczone: lista pokoi znów pełna.
    expect(tester.widget<TextField>(roomSearch).controller!.text, isEmpty);
    expect(searchFocused(), isTrue);
  });

  testWidgets('pozycja jest też przy braku pasujących pokoi', (tester) async {
    await pumpApp(tester);
    await tester.enterText(roomSearch, 'zolc');
    await tester.pumpAndSettle();
    expect(find.text('Szukaj w wiadomościach: „zolc”'), findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(SearchHitTile), findsOneWidget);
  });

  testWidgets('Ctrl+Shift+F z pokoju otwiera szukanie z fokusem w polu', (
    tester,
  ) async {
    await pumpApp(tester, initialLocation: Routes.room('r1'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(location(tester).path, Routes.messageSearch);
    expect(searchFocused(), isTrue);

    // Zamknięcie wraca do listy pokoi.
    await tester.tap(find.bySemanticsLabel('Zamknij').last);
    await tester.pumpAndSettle();
    expect(location(tester).path, Routes.rooms);
  });

  testWidgets('konto bez szukania lokalnego: bez pozycji i skrótu', (
    tester,
  ) async {
    accounts
      ..localSearch = null
      ..archive = null;
    await pumpApp(tester);
    await tester.enterText(roomSearch, 'raport');
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(location(tester).path, Routes.rooms);
  });

  testWidgets('menu konta prowadzi do historii na urządzeniu', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byType(RcAccountButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historia na tym urządzeniu'));
    await tester.pumpAndSettle();
    expect(location(tester).path, Routes.deviceHistory);
    expect(
      find.text('Zachowuj wiadomości usuwane przez serwer po terminie'),
      findsOneWidget,
    );
  });

  testWidgets('konto bez archiwum: menu konta bez historii na urządzeniu', (
    tester,
  ) async {
    accounts
      ..localSearch = null
      ..archive = null;
    await pumpApp(tester);
    await tester.tap(find.byType(RcAccountButton));
    await tester.pumpAndSettle();
    expect(find.text('Preferencje'), findsOneWidget);
    expect(find.text('Historia na tym urządzeniu'), findsNothing);
  });

  testWidgets('historia na urządzeniu w ustawieniach konta', (tester) async {
    await pumpApp(tester, initialLocation: Routes.deviceHistory);
    expect(find.text('Historia na tym urządzeniu'), findsWidgets);
    expect(
      find.text('Zachowuj wiadomości usuwane przez serwer po terminie'),
      findsOneWidget,
    );
  });
}
