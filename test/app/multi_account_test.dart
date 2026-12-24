import 'dart:async';

import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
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
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/notification_fakes.dart';

const narrow = Size(400, 800);
const wide = Size(1200, 800);

/// Konta z osobnymi pokojami, ustawieniami i zdarzeniami (prawdziwe konta niczego nie dzielą).
class _SeparateAccounts extends FakeAccounts {
  final roomsByKey = <String, List<RoomEntry>>{};
  final settingsByKey = <String, ServerSettings>{};
  final eventsByKey = <String, StreamController<RealtimeEvent>>{};
  final byKey = <String, Account>{};

  @override
  Future<Account> call(
    Session session, {
    required void Function() onTokenRejected,
  }) async {
    final key = session.accountKey;
    rooms = FakeRoomRepository()..current = roomsByKey[key] ?? const [];
    settings = settingsByKey[key];
    final account = await super.call(session, onTokenRejected: onTokenRejected);
    final events = eventsByKey[key] ??= StreamController.broadcast();
    when(() => (account.realtime as MockRealtime).events)
        .thenAnswer((_) => events.stream);
    return byKey[key] = account;
  }
}

void main() {
  late MockServerApi api;
  late MemorySessionStore store;
  late _SeparateAccounts accounts;

  final firma = testSession();
  final dom = testSession(
    userId: 'u2',
    username: 'ania',
    baseUrl: Uri.parse('https://dom.example.org'),
  );
  // Drugie konto na serwerze pierwszego.
  final firma2 = testSession(userId: 'u3', username: 'bartek');

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    api = MockServerApi();
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => const ServerSettings({}));
    store = MemorySessionStore();
    accounts = _SeparateAccounts()
      ..roomsByKey[firma.accountKey] = [testRoom('r1', 'general')]
      ..roomsByKey[dom.accountKey] = [testRoom('r5', 'ogrod', unread: 3)]
      ..roomsByKey[firma2.accountKey] = [testRoom('r1', 'general')]
      ..settingsByKey[firma.accountKey] = const ServerSettings({
        'Site_Name': 'Firma',
      })
      ..settingsByKey[dom.accountKey] = const ServerSettings({
        'Site_Name': 'Dom',
      })
      ..settingsByKey[firma2.accountKey] = const ServerSettings({
        'Site_Name': 'Firma',
      });
  });

  Future<SharedPreferences> pumpApp(
    WidgetTester tester, {
    Size size = wide,
    Map<String, Object> prefs = const {},
    String initialLocation = Routes.rooms,
    AppNotifications? Function(SharedPreferences prefs)? notifications,
  }) async {
    SharedPreferences.setMockInitialValues({'jezyk': 'pl', ...prefs});
    final shared = await SharedPreferences.getInstance();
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
          sessionStore: store,
          settingsStore: SettingsStore(shared),
          accountFactory: accounts.call,
          notifications: notifications?.call(shared),
          autoAway: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return shared;
  }

  Finder tile(String title) => find.widgetWithText(RcRoomTile, title);
  Finder barItem(String letter) => find.descendant(
    of: find.byType(RcServerBar),
    matching: find.text(letter),
  );
  BuildContext appContext(WidgetTester tester) =>
      tester.element(find.byType(RcAppTopBar));
  Uri location(WidgetTester tester) =>
      GoRouter.of(appContext(tester)).routerDelegate.currentConfiguration.uri;
  SessionCubit session(WidgetTester tester) =>
      appContext(tester).read<SessionCubit>();

  testWidgets('jedno konto: bez paska i adresy bez konta', (tester) async {
    store = MemorySessionStore([firma]);
    await pumpApp(tester);

    expect(find.byType(RcServerBar), findsNothing);
    expect(tile('general'), findsOneWidget);
    expect(location(tester).queryParameters, isEmpty);
  });

  testWidgets('dwa konta: pasek, przełączenie bez danych poprzedniego konta', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    expect(find.byType(RcServerBar), findsOneWidget);
    expect(barItem('F'), findsOneWidget);
    expect(barItem('D'), findsOneWidget);
    expect(find.text('3'), findsOneWidget, reason: 'liczba wzmianek drugiego');
    expect(tile('general'), findsOneWidget);
    expect(
      location(tester).queryParameters[Routes.accountParam],
      accountRouteId(firma),
    );

    await tester.tap(barItem('D'));
    // Już pierwsza klatka po kliknięciu nie pokazuje listy poprzedniego konta.
    await tester.pump();
    expect(tile('general'), findsNothing);
    await tester.pumpAndSettle();
    expect(tile('ogrod'), findsOneWidget);
    expect(session(tester).state.account!.session, dom);
    expect(
      location(tester).queryParameters[Routes.accountParam],
      accountRouteId(dom),
    );
    expect(
      session(tester).state.openAccounts,
      hasLength(2),
      reason: 'pierwsze konto działa dalej',
    );
  });

  testWidgets('powrót na konto: ostatni pokój i wpisany tekst', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});
    await tester.tap(tile('general'));
    await tester.pumpAndSettle();
    final composer = find.descendant(
      of: find.byType(RcComposer),
      matching: find.byType(EditableText),
    );
    await tester.enterText(composer, 'zaczęta wiadomość');
    await tester.pump();

    await tester.tap(barItem('D'));
    await tester.pumpAndSettle();
    expect(tile('ogrod'), findsOneWidget);
    await tester.tap(barItem('F'));
    await tester.pumpAndSettle();

    expect(location(tester).path, Routes.room('r1'));
    expect(
      tester.widget<EditableText>(composer).controller.text,
      'zaczęta wiadomość',
    );
  });

  testWidgets('Ctrl+2 przechodzi na drugie konto', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(session(tester).state.account!.session, dom);
    expect(tile('ogrod'), findsOneWidget);
  });

  testWidgets('dwa konta na tym samym serwerze i ten sam pokój', (
    tester,
  ) async {
    store = MemorySessionStore([firma, firma2]);
    await pumpApp(
      tester,
      prefs: {'ostatnie_konto': firma.accountKey},
      initialLocation: Routes.room('r1'),
    );
    final first = session(tester).state.account;

    // Ten sam adres pokoju, ale drugie konto: pokój buduje się od nowa na jego danych.
    GoRouter.of(appContext(tester))
        .go(withAccount(Routes.room('r1'), accountRouteId(firma2)));
    await tester.pumpAndSettle();

    final active = session(tester).state.account!;
    expect(active.session, firma2);
    expect(identical(active, first), isFalse);
    expect(location(tester).path, Routes.room('r1'));
  });

  testWidgets('adres web z kontem otwiera to konto', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(
      tester,
      prefs: {'ostatnie_konto': firma.accountKey},
      initialLocation: withAccount(Routes.room('r5'), accountRouteId(dom)),
    );

    expect(session(tester).state.account!.session, dom);
    expect(find.text('ogrod'), findsWidgets);
  });

  testWidgets('wąskie okno: lista kont pod nazwą serwera', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(
      tester,
      size: narrow,
      prefs: {'ostatnie_konto': firma.accountKey},
    );
    expect(find.byType(RcServerBar), findsNothing);
    final header = find.bySemanticsLabel('Przełącz konto, teraz Firma');
    expect(header, findsOneWidget);

    await tester.tap(header);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Dom, ania')));
    await tester.pumpAndSettle();

    expect(session(tester).state.account!.session, dom);
    expect(find.bySemanticsLabel('Przełącz konto, teraz Dom'), findsOneWidget);
  });

  // Android (f28): nazwa serwera leżała pod paskiem stanu, a odstęp na pasek stanu brał
  // dopiero górny pasek listy pod nią.
  testWidgets('wąskie okno: nazwa serwera pod paskiem stanu, bez drugiego '
      'odstępu w górnym pasku', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(
      tester,
      size: narrow,
      prefs: {'ostatnie_konto': firma.accountKey},
    );
    final header = find.bySemanticsLabel('Przełącz konto, teraz Firma');
    final barHeight = tester.getSize(find.byType(RcAppTopBar)).height;

    tester.view.padding = const FakeViewPadding(top: 40);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(header).dy, greaterThanOrEqualTo(40));
    expect(tester.getSize(find.byType(RcAppTopBar)).height, barHeight);
    expect(
      tester.getTopLeft(find.byType(RcAppTopBar)).dy,
      tester.getBottomLeft(header).dy,
    );
  });

  testWidgets('szerokie okno: pasek kont pod paskiem stanu', (tester) async {
    store = MemorySessionStore([firma, dom]);
    tester.view.padding = const FakeViewPadding(top: 40);
    addTearDown(tester.view.resetPadding);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    expect(tester.getTopLeft(barItem('F')).dy, greaterThanOrEqualTo(40));
  });

  testWidgets('wylogowanie konta w tle z menu: aktywne działa dalej', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    await tester.tap(barItem('D'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj z tego serwera'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Wyloguj'));
    await tester.pumpAndSettle();

    expect(session(tester).state.accounts.map((e) => e.key), [
      firma.accountKey,
    ]);
    expect(session(tester).state.account!.session, firma);
    expect(find.byType(RcServerBar), findsNothing);
    expect(tile('general'), findsOneWidget);
    expect(store.sessions.keys, [firma.accountKey]);
    expect(location(tester).queryParameters, isEmpty);
  });

  testWidgets('wylogowanie aktywnego: następne konto bez jego pokoju', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(
      tester,
      prefs: {'ostatnie_konto': firma.accountKey},
      initialLocation: Routes.room('r1'),
    );

    await tester.runAsync(session(tester).logOut);
    await tester.pumpAndSettle();

    expect(session(tester).state.account!.session, dom);
    expect(location(tester).path, Routes.rooms);
    expect(tile('ogrod'), findsOneWidget);
  });

  testWidgets('wylogowanie z menu konta przy kilku kontach podaje konto', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    await tester.tap(find.byType(RcAccountButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj'));
    await tester.pumpAndSettle();

    expect(find.text('Wylogować się?'), findsOneWidget);
    expect(find.textContaining('(anna)'), findsOneWidget);
    await tester.tap(find.widgetWithText(RcButton, 'Wyloguj'));
    await tester.pumpAndSettle();
    expect(session(tester).state.account!.session, dom);
  });

  testWidgets('motyw serwera zmienia się z kontem (THM-04)', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(
      tester,
      prefs: {
        'ostatnie_konto': firma.accountKey,
        'motyw': 'light',
        'motywy_serwerow': ['dark ${serverThemeKey(dom.baseUrl)}'],
      },
    );
    expect(Theme.of(appContext(tester)).brightness, Brightness.light);

    await tester.tap(barItem('D'));
    await tester.pumpAndSettle();
    expect(Theme.of(appContext(tester)).brightness, Brightness.dark);

    await tester.tap(barItem('F'));
    await tester.pumpAndSettle();
    expect(Theme.of(appContext(tester)).brightness, Brightness.light);
  });

  testWidgets('motyw serwera i wyciszenie z menu konta', (tester) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    await tester.tap(barItem('F'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ciemny'));
    await tester.pumpAndSettle();
    expect(Theme.of(appContext(tester)).brightness, Brightness.dark);

    await tester.tap(barItem('D'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wycisz powiadomienia'));
    await tester.pumpAndSettle();
    expect(appContext(tester).read<SettingsCubit>().state.mutedAccounts, {
      dom.accountKey,
    });
  });

  testWidgets('dodanie konta: wybór serwera, powrót bez dodania', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    await tester.tap(find.bySemanticsLabel('Dodaj konto'));
    await tester.pumpAndSettle();
    expect(find.text('Połącz z serwerem'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Wróć do kont'));
    await tester.pumpAndSettle();
    expect(tile('general'), findsOneWidget);
    expect(session(tester).state.adding, isFalse);
  });

  testWidgets('jedno konto: drugie dodaje się z menu konta, pierwsze zostaje', (
    tester,
  ) async {
    store = MemorySessionStore([firma]);
    await pumpApp(tester, prefs: {'ostatni_serwer': 'https://firma.example'});

    await tester.tap(find.bySemanticsLabel(RegExp('^Konto: ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dodaj konto'));
    await tester.pumpAndSettle();
    expect(find.text('Połącz z serwerem'), findsOneWidget);
    // Puste pole adresu, jak w oryginale (bez adresu poprzedniego serwera).
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    final entry = tester
        .element(find.text('Połącz z serwerem'))
        .read<SessionCubit>()
        .state;
    expect(entry.adding, isTrue);
    expect(entry.openAccounts, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tile('general'), findsOneWidget);
    expect(session(tester).state.adding, isFalse);
  });

  testWidgets('powiadomienie z konta w tle: nazwa serwera i otwarcie konta', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    final platform = FakeNotificationPlatform();
    late AppNotifications notifications;
    await pumpApp(
      tester,
      prefs: {'ostatnie_konto': firma.accountKey},
      notifications: (prefs) => notifications = AppNotifications(
        platform: platform,
        prefs: prefs,
        activity: ValueNotifier(AppActivity.hidden),
      ),
    );
    expect(
      notifications.badges.value,
      const UnreadSummary(count: 3),
      reason: 'wspólny licznik kont',
    );

    accounts.eventsByKey[dom.accountKey]!.add(
      const NotificationReceived(
        rid: 'r5',
        title: '#ogrod',
        text: 'bob: cześć',
        messageId: 'm1',
        sender: UserRef(id: 'u9', username: 'bob'),
        roomType: RoomType.channel,
        messageText: 'cześć',
      ),
    );
    await tester.pumpAndSettle();
    expect(platform.shown.single.title, '#ogrod · Dom');

    platform.click(platform.shown.single);
    await tester.pumpAndSettle();
    expect(session(tester).state.account!.session, dom);
    expect(location(tester).path, Routes.room('r5'));
  });

  testWidgets('wyciszony serwer nie wlicza się do wspólnego licznika', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    late AppNotifications notifications;
    await pumpApp(
      tester,
      prefs: {
        'ostatnie_konto': firma.accountKey,
        'wyciszone_konta': [dom.accountKey],
      },
      notifications: (prefs) => notifications = AppNotifications(
        platform: FakeNotificationPlatform(),
        prefs: prefs,
      ),
    );

    expect(notifications.badges.value, UnreadSummary.none);
    // Pasek nadal pokazuje nieprzeczytane wyciszonego konta.
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('wygasła sesja konta w tle: znak na pasku, logowanie i powrót', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    stubDiscover(api);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    accounts.tokenRejected[dom.accountKey]!();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Sesja na dom.example.org wygasła'),
      findsOneWidget,
    );
    final bar = tester.widget<RcServerBar>(find.byType(RcServerBar));
    expect(bar.items.last.attention, RcServerAttention.expired);
    expect(tile('general'), findsOneWidget, reason: 'aktywne działa dalej');

    await tester.tap(barItem('D'));
    await tester.pumpAndSettle();
    expect(find.byType(RcServerBar), findsNothing);
    expect(find.bySemanticsLabel('Wróć do kont'), findsOneWidget);
    // Przycisk nie leży na komunikacie „Sesja wygasła” (na żywo zlewał się z jego ikoną).
    final back = tester.getRect(find.bySemanticsLabel('Wróć do kont'));
    final notices = find.byType(NoticeBar);
    expect(notices, findsWidgets);
    for (var i = 0; i < notices.evaluate().length; i++) {
      expect(back.overlaps(tester.getRect(notices.at(i))), isFalse);
    }

    await tester.tap(find.bySemanticsLabel('Wróć do kont'));
    await tester.pumpAndSettle();
    expect(tile('general'), findsOneWidget);
  });

  testWidgets(
    'wygasły wszystkie konta: komunikat konta w tle prowadzi do niego',
    (tester) async {
      // Na żywo: ekran logowania aktywnego konta bez paska kont mówił „wybierz to konto na
      // liście”, a listy ani przycisku powrotu nie było.
      store = MemorySessionStore([firma, dom]);
      stubDiscover(api);
      await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});
      final cubit = session(tester);

      accounts.tokenRejected[dom.accountKey]!();
      await tester.pumpAndSettle();
      accounts.tokenRejected[firma.accountKey]!();
      await tester.pumpAndSettle();
      expect(cubit.state.activeKey, firma.accountKey);
      expect(
        find.textContaining('Sesja na dom.example.org wygasła'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(RcButton, 'Zaloguj się'));
      await tester.pumpAndSettle();
      expect(cubit.state.activeKey, dom.accountKey);
      expect(
        find.textContaining('Sesja na ${firma.baseUrl.authority} wygasła'),
        findsOneWidget,
        reason: 'teraz konto Firma czeka w tle',
      );
    },
  );

  testWidgets('wygasła sesja: kafel zachowuje nazwę serwera i własny znak', (
    tester,
  ) async {
    store = MemorySessionStore([firma, firma2, dom]);
    stubDiscover(api);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    accounts.tokenRejected[firma2.accountKey]!();
    accounts.tokenRejected[dom.accountKey]!();
    await tester.pumpAndSettle();

    // Na żywo kafel odrzuconego konta dostawał sam host („127.0.0.1” → „1”) i pokazywał
    // ten sam znak co kafel innego serwera.
    final items = tester.widget<RcServerBar>(find.byType(RcServerBar)).items;
    expect([for (final item in items) item.name], ['Firma', 'Firma', 'Dom']);
    final letters = [
      for (final item in items) (item.mark ?? item.name)[0].toUpperCase(),
    ];
    expect(letters.toSet(), hasLength(3), reason: '$letters');
  });

  testWidgets('dwa serwery pod jednym hostem: dymek i komunikat podają port', (
    tester,
  ) async {
    // Na żywo: 127.0.0.1:3000 i 127.0.0.1:3100, ten sam użytkownik, dymek „anna · 127.0.0.1”.
    final other = testSession(
      userId: 'u4',
      baseUrl: Uri.parse('https://chat.example.com:8443'),
    );
    accounts
      ..roomsByKey[other.accountKey] = [testRoom('r7', 'inny')]
      ..settingsByKey[other.accountKey] = const ServerSettings({
        'Site_Name': 'Firma',
      });
    store = MemorySessionStore([firma, other]);
    stubDiscover(api);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});

    accounts.tokenRejected[other.accountKey]!();
    await tester.pumpAndSettle();

    final items = tester.widget<RcServerBar>(find.byType(RcServerBar)).items;
    expect(items.last.detail, 'anna · chat.example.com:8443');
    expect(items.first.detail, 'anna · chat.example.com');
    expect(
      find.textContaining('Sesja na chat.example.com:8443 wygasła'),
      findsOneWidget,
    );
  });

  testWidgets('ponowne logowanie konta z wygasłą sesją zostaje na tym koncie', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    stubDiscover(api);
    await pumpApp(tester, prefs: {'ostatnie_konto': firma.accountKey});
    final cubit = session(tester);

    accounts.tokenRejected[dom.accountKey]!();
    await tester.pumpAndSettle();
    await tester.tap(barItem('D'));
    await tester.pumpAndSettle();
    expect(cubit.state.activeKey, dom.accountKey);

    // To samo, co ekran logowania robi po udanym logowaniu.
    await cubit.signIn(dom);
    await tester.pumpAndSettle();

    expect(cubit.state.activeKey, dom.accountKey);
    expect(tile('ogrod'), findsOneWidget);
    expect(tile('general'), findsNothing);
  });
}

void stubDiscover(MockServerApi api) =>
    when(() => api.discover(any())).thenAnswer(
      (invocation) async => ServerInfo(
        baseUrl: Uri.parse(invocation.positionalArguments.first as String),
        version: '9.1',
      ),
    );
