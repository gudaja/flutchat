import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../e2ee/e2ee_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/focus_helpers.dart';
import '../helpers/local_search_fakes.dart';
import '../preferences/status_harness.dart';

void main() {
  late FakeRoomRepository rooms;
  RoomListCubit? list;
  RoomListPeersCubit? peers;

  setUpAll(() => registerFallbackValue(<String>{}));

  setUp(() {
    rooms = FakeRoomRepository();
    list = null;
    peers = null;
  });

  tearDown(() {
    unawaited(list?.close());
    unawaited(peers?.close());
  });

  Future<void> pumpBar(
    WidgetTester tester, {
    VoidCallback? onNewChat,
    VoidCallback? onToggleList,
    VoidCallback? onHome,
    bool home = false,
    void Function(BuildContext button)? onCreate,
    VoidCallback? onDirectory,
    bool directory = false,
    double width = 800,
    double textScale = 1,
    double height = 200,
    VoidCallback? onPreferences,
    VoidCallback? onProfile,
    ValueChanged<Map<String, Object?>>? onPreferenceChange,
    StatusCubit? status,
    TargetPlatform platform = TargetPlatform.linux,
    double fontScale = 1,
    E2eeCubit? e2ee,
    SessionCubit? sessionCubit,
    List<RcMenuItem<Object>> Function()? userApps,
    ValueChanged<Object>? onUserApp,
  }) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rest = MockRestApi();
    final realtime = MockRealtime();
    when(() => realtime.statusChanges)
        .thenAnswer((_) => Stream.value(RealtimeStatus.connected));
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(() => rest.presence(any()))
        .thenAnswer((_) async => {'uAbC123': UserPresence.busy});
    final session = testSession();
    await tester.pumpWidget(
      MaterialApp(
        theme: themesFor(
          AppThemeMode.light,
          platform: platform,
          fontScale: fontScale,
        ).theme,
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(
              value: list ??= RoomListCubit(
                FakeAccountRepository(rooms: rooms),
              ),
            ),
            if (sessionCubit != null) BlocProvider.value(value: sessionCubit),
            BlocProvider.value(
              value: peers ??= RoomListPeersCubit(
                realtime: realtime,
                registry: PresenceRegistry(realtime, rest: rest),
                myId: session.userId,
              ),
            ),
          ],
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale * fontScale,
            maxScaleFactor: textScale * fontScale,
            child: Scaffold(
              body: Column(
                children: [
                  RoomListTopBar(
                    me: session.me,
                    media: testMedia(session),
                    search: const RcSearchField(
                      clearLabel: 'Wyczyść',
                      placeholder: 'Szukaj pokoju (Ctrl+K)',
                      size: RcTextFieldSize.small,
                    ),
                    onToggleList: onToggleList,
                    onNewChat: onNewChat,
                    onHome: onHome,
                    home: home,
                    onCreate: onCreate,
                    onDirectory: onDirectory,
                    directory: directory,
                    onPreferences: onPreferences,
                    onProfile: onProfile,
                    onPreferenceChange: onPreferenceChange,
                    status: status,
                    e2ee: e2ee,
                    userApps: userApps,
                    onUserApp: onUserApp,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    peers!.track(const []);
    await tester.pumpAndSettle();
  }

  Finder newChat() => find.bySemanticsLabel('Nowa rozmowa');
  Finder showList() => find.bySemanticsLabel('Pokaż listę pokoi');

  testWidgets('„Nowa rozmowa” tylko z onNewChat', (tester) async {
    await pumpBar(tester);
    expect(newChat(), findsNothing);

    var calls = 0;
    await pumpBar(tester, onNewChat: () => calls++);
    // „+” jak „Create new” w pasku oryginału (wzorzec navbar).
    expect(
      tester
          .widget<RcIconButton>(
            find.ancestor(of: newChat(), matching: find.byType(RcIconButton)),
          )
          .icon,
      RcIcons.plus,
    );
    await tester.tap(newChat());
    expect(calls, 1);
  });

  testWidgets('„Utwórz nowe” zastępuje „Nową rozmowę” i dostaje przycisk', (
    tester,
  ) async {
    BuildContext? anchor;
    await pumpBar(
      tester,
      onNewChat: () {},
      onCreate: (button) => anchor = button,
    );
    expect(newChat(), findsNothing);

    await tester.tap(find.bySemanticsLabel('Utwórz nowe'));
    // Menu otwiera się pod przyciskiem „+”.
    expect(
      tester.getRect(find.byWidget(anchor!.widget)),
      tester.getRect(find.bySemanticsLabel('Utwórz nowe')),
    );
  });

  testWidgets('katalog przed „+”, wciśnięty, gdy jest otwarty', (tester) async {
    var opened = 0;
    await pumpBar(
      tester,
      onCreate: (_) {},
      onDirectory: () => opened++,
      directory: true,
    );
    final directory = find.bySemanticsLabel('Katalog');
    expect(
      tester.getRect(directory).right,
      lessThanOrEqualTo(
        tester.getRect(find.bySemanticsLabel('Utwórz nowe')).left,
      ),
    );
    expect(
      tester
          .widget<RcIconButton>(
            find.ancestor(of: directory, matching: find.byType(RcIconButton)),
          )
          .active,
      isTrue,
    );
    await tester.tap(directory);
    expect(opened, 1);
  });

  testWidgets('przycisk listy z sumą nieprzeczytanych', (tester) async {
    rooms.current = [
      testRoom('a', 'a', unread: 2),
      testRoom('b', 'b', unread: 3, userMentions: 1),
      testRoom('c', 'c'),
    ];
    var toggles = 0;
    await pumpBar(tester, onToggleList: () => toggles++);

    final badge = tester.widget<RcBadge>(
      find.descendant(
        of: find.byType(RcIconButton),
        matching: find.byType(RcBadge),
      ),
    );
    expect(badge.label, '5');
    await tester.tap(showList());
    expect(toggles, 1);
  });

  testWidgets('lista, kreska, strona główna i „+” po lewej od szukania', (
    tester,
  ) async {
    var homes = 0;
    await pumpBar(
      tester,
      onToggleList: () {},
      onHome: () => homes++,
      home: true,
      onNewChat: () {},
    );
    final home = find.bySemanticsLabel('Strona główna');
    final search = tester.getRect(find.byType(RcSearchField));
    final list = tester.getRect(showList());
    final homeRect = tester.getRect(home);
    final plus = tester.getRect(newChat());
    expect(list.right, lessThan(homeRect.left));
    expect(homeRect.right, lessThanOrEqualTo(plus.left));
    expect(plus.right, lessThanOrEqualTo(search.left));
    // Kreska 1 × 20 między przyciskiem listy a stroną główną (zrzut 03).
    final line = find.byWidgetPredicate(
      (widget) =>
          widget is ColoredBox &&
          widget.color ==
              RcNavTheme.of(tester.element(showList())).colors.strokeMedium,
    );
    final lineRect = tester.getRect(line);
    expect(lineRect.size, const Size(1, 20));
    expect(lineRect.left, greaterThan(list.right));
    expect(lineRect.right, lessThan(homeRect.left));
    expect(
      tester
          .widget<RcIconButton>(
            find.ancestor(of: home, matching: find.byType(RcIconButton)),
          )
          .active,
      isTrue,
    );
    await tester.tap(home);
    expect(homes, 1);
  });

  testWidgets('bez onHome nie ma strony głównej', (tester) async {
    await pumpBar(tester, onNewChat: () {});
    expect(find.bySemanticsLabel('Strona główna'), findsNothing);
  });

  testWidgets('bez onToggleList nie ma przycisku listy', (tester) async {
    await pumpBar(tester);
    expect(showList(), findsNothing);
  });

  testWidgets(
    'awatar konta: własna obecność, menu z ustawieniami i wylogowaniem',
    (tester) async {
      await pumpBar(tester);

      final button = tester.widget<RcAccountButton>(
        find.byType(RcAccountButton),
      );
      expect(button.presence, RcPresence.busy);
      expect(button.semanticLabel, 'Konto: Anna Nowak');
      final image = button.image! as ServerImage;
      expect(image.url.path, '/avatar/anna');
      // Token nie trafia do adresu (poza web dane logowania idą w cookie).
      expect(image.url.query, isNot(contains('rc_token')));
      // Inicjał i kolor z loginu, jak w awatarze serwera.
      expect(button.name, 'anna');

      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      expect(find.text('Preferencje'), findsNothing);
      expect(find.text('Wyloguj'), findsOneWidget);
    },
  );

  group('menu konta', () {
    late MemoryPreferences preferences;
    late StatusCubit status;

    setUp(() {
      preferences = MemoryPreferences(testSession().me);
      status = StatusCubit(preferences: preferences);
    });

    tearDown(() => status.close());

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
    }

    testWidgets('statusy z zaznaczonym bieżącym i preferencje', (tester) async {
      var opened = 0;
      await pumpBar(
        tester,
        status: status,
        onPreferences: () => opened++,
        height: 900,
      );
      await openMenu(tester);

      expect(find.text('Własny status…'), findsOneWidget);
      for (final name in ['Online', 'Zaraz wracam', 'Nie przeszkadzać']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.text('Online')),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      expect(
        tester.getSemantics(find.text('Zaraz wracam')),
        isSemantics(isChecked: false, hasCheckedState: true),
      );

      await tester.tap(find.text('Nie przeszkadzać'));
      await tester.pumpAndSettle();
      expect(preferences.status.presence, UserPresence.busy);
      expect(preferences.status.text, '');

      await openMenu(tester);
      await tester.tap(find.text('Preferencje'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    // Web 9.1.2 ma w menu konta sekcję „Aplikacje” z przyciskami userDropdownAction.
    testWidgets('przyciski aplikacji w menu konta', (tester) async {
      Object? chosen;
      await pumpBar(
        tester,
        status: status,
        height: 900,
        userApps: () => const [
          RcMenuItem(value: 'btn', label: 'F14 menu użytkownika'),
        ],
        onUserApp: (value) => chosen = value,
      );
      await openMenu(tester);
      expect(find.text('Aplikacje'), findsOneWidget);
      await tester.tap(find.text('F14 menu użytkownika'));
      await tester.pumpAndSettle();
      expect(chosen, 'btn');
    });

    testWidgets('bez przycisków aplikacji menu konta bez sekcji', (
      tester,
    ) async {
      await pumpBar(tester, status: status, height: 900);
      await openMenu(tester);
      expect(find.text('Aplikacje'), findsNothing);
    });

    testWidgets('profil także bez zmiany profilu: tam wylogowanie z innych '
        'miejsc i usunięcie konta', (tester) async {
      list = RoomListCubit(
        FakeAccountRepository(
          rooms: rooms,
          settings: const ServerSettings({
            'Accounts_AllowUserProfileChange': false,
          }),
        ),
      );
      var opened = 0;
      await pumpBar(
        tester,
        status: status,
        onProfile: () => opened++,
        height: 900,
      );
      await openMenu(tester);

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets(
      'pierwsze otwarcie menu: statusy administratora i czas wygaśnięcia',
      (tester) async {
        final until = DateTime.now().add(const Duration(hours: 1));
        final api = FakeStatusApi(
          custom: [
            const CustomUserStatus(
              id: 's1',
              name: 'Na urlopie',
              presence: UserPresence.away,
            ),
          ],
          expiresAt: until,
        );
        await preferences.setStatus(UserPresence.busy, text: 'Spotkanie');
        final withApi = StatusCubit(preferences: preferences, api: api);
        addTearDown(() => unawaited(withApi.close()));
        await pumpBar(tester, status: withApi, height: 900);
        await tester.pumpAndSettle();
        await openMenu(tester);

        expect(find.text('Na urlopie'), findsOneWidget);
        expect(find.textContaining('Spotkanie · do '), findsOneWidget);
      },
    );

    testWidgets('statusy w kolejności oryginału; serwer zabrania niewidocznego '
        'i własnego opisu: tych pozycji nie ma', (tester) async {
      await pumpBar(tester, status: status, height: 900);
      await openMenu(tester);
      final order = [
        for (final name in [
          'Online',
          'Zaraz wracam',
          'Nie przeszkadzać',
          'Offline',
        ])
          tester.getTopLeft(find.text(name)).dy,
      ];
      expect(order, [...order]..sort());
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      unawaited(list!.close());
      list = RoomListCubit(
        FakeAccountRepository(
          rooms: rooms,
          settings: const ServerSettings({
            'Accounts_AllowInvisibleStatusOption': false,
            'Accounts_AllowUserStatusMessageChange': false,
          }),
        ),
      );
      final restricted = StatusCubit(
        preferences: preferences,
        api: FakeStatusApi(
          custom: [
            const CustomUserStatus(
              id: 's1',
              name: 'Na urlopie',
              presence: UserPresence.away,
            ),
          ],
        ),
      );
      addTearDown(() => unawaited(restricted.close()));
      await tester.pumpWidget(const SizedBox());
      await pumpBar(tester, status: restricted, height: 900);
      await openMenu(tester);
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Offline'), findsNothing);
      expect(find.text('Własny status…'), findsNothing);
      expect(find.text('Na urlopie'), findsNothing);
    });

    testWidgets('własny status z opisem; opis widać w menu', (tester) async {
      await pumpBar(tester, status: status, height: 900);
      await openMenu(tester);
      await tester.tap(find.text('Własny status…'));
      await tester.pumpAndSettle();

      expect(find.text('Ustaw status'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(EditableText),
        ),
        'Na spotkaniu',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Ustaw status'), findsNothing);
      expect(preferences.status.text, 'Na spotkaniu');

      await openMenu(tester);
      expect(
        tester.getSemantics(find.text('Na spotkaniu')),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
    });
  });

  testWidgets('menu „Wyświetlanie”: gęstość, sortowanie i grupowanie', (
    tester,
  ) async {
    final changes = <Map<String, Object?>>[];
    await pumpBar(tester, onPreferenceChange: changes.add, height: 900);

    await tester.tap(find.byIcon(RcIcons.sort));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Aktywności')),
      isSemantics(isChecked: true, hasCheckedState: true),
    );
    expect(
      tester.getSemantics(find.text('Nazwy')),
      isSemantics(isChecked: false, hasCheckedState: true),
    );
    await tester.tap(find.text('Nazwy'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(RcIcons.sort));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Typy'));
    await tester.pumpAndSettle();

    expect(changes, [
      {'sidebarSortby': 'alphabetical'},
      {'sidebarGroupByType': false},
    ]);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px bez przepełnienia', (tester) async {
      rooms.current = [testRoom('a', 'a', unread: 1200)];
      await pumpBar(
        tester,
        width: 320,
        textScale: scale,
        onNewChat: () {},
        onToggleList: () {},
        onHome: () {},
        onPreferenceChange: (_) {},
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'ciasny pasek (dotyk, 320 px, czcionka 150%): akcje w jednym menu, '
    'pole szukania pod przyciskami',
    (tester) async {
      final changes = <Map<String, Object?>>[];
      var homes = 0;
      var newChats = 0;
      await pumpBar(
        tester,
        width: 320,
        height: 600,
        platform: TargetPlatform.android,
        fontScale: 1.5,
        onToggleList: () {},
        onHome: () => homes++,
        onNewChat: () => newChats++,
        onPreferenceChange: changes.add,
      );
      expect(tester.takeException(), isNull);
      expect(find.byIcon(RcIcons.home), findsNothing);
      expect(
        tester.getTopLeft(find.byType(RcSearchField)).dy,
        greaterThan(tester.getBottomLeft(find.byType(RcAccountButton)).dy),
      );
      expect(
        tester.getSize(find.byType(RcSearchField)).width,
        greaterThan(200),
      );

      Future<void> choose(String label) async {
        await tester.tap(find.bySemanticsLabel('Więcej akcji'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await choose('Strona główna');
      await choose('Nowa rozmowa');
      expect((homes, newChats), (1, 1));

      await choose('Wyświetlanie');
      // Menu wyższe niż okno przewija się.
      await tester.ensureVisible(find.text('Nazwy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nazwy'));
      await tester.pumpAndSettle();
      expect(changes, [
        {'sidebarSortby': 'alphabetical'},
      ]);
    },
  );

  testWidgets('szeroki pasek: akcje osobno, pole szukania w wierszu', (
    tester,
  ) async {
    await pumpBar(
      tester,
      onToggleList: () {},
      onHome: () {},
      onNewChat: () {},
      onPreferenceChange: (_) {},
    );
    expect(find.bySemanticsLabel('Więcej akcji'), findsNothing);
    expect(find.byIcon(RcIcons.home), findsOneWidget);
    expect(
      tester.getCenter(find.byType(RcSearchField)).dy,
      moreOrLessEquals(
        tester.getCenter(find.byType(RcAccountButton)).dy,
        epsilon: 1,
      ),
    );
  });

  group('szyfrowanie w menu konta', () {
    Future<List<String>> menuLabels(WidgetTester tester) async {
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      final labels = [
        for (final label in [
          'Zapisz hasło szyfrowania',
          'Podaj hasło szyfrowania',
          'Uruchom szyfrowanie ponownie',
          'Zmień hasło szyfrowania',
          'Resetuj hasło szyfrowania',
        ])
          if (find.text(label).evaluate().isNotEmpty) label,
      ];
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      return labels;
    }

    for (final (state, expected) in [
      (E2eState.notStarted, <String>[]),
      (E2eState.loadingKeys, <String>[]),
      (E2eState.disabled, <String>[]),
      (
        E2eState.savePassword,
        [
          'Zapisz hasło szyfrowania',
          'Zmień hasło szyfrowania',
          'Resetuj hasło szyfrowania',
        ],
      ),
      (
        E2eState.enterPassword,
        ['Podaj hasło szyfrowania', 'Resetuj hasło szyfrowania'],
      ),
      (E2eState.error, ['Uruchom szyfrowanie ponownie']),
      (
        E2eState.ready,
        ['Zmień hasło szyfrowania', 'Resetuj hasło szyfrowania'],
      ),
    ]) {
      testWidgets('pozycje w stanie ${state.name}', (tester) async {
        final e2ee = FakeE2eeCubit(E2eeStatus(state: state));
        addTearDown(e2ee.close);
        await pumpBar(tester, height: 900, e2ee: e2ee);
        expect(await menuLabels(tester), expected);
        if (expected.isNotEmpty) {
          await tester.tap(find.byType(RcAccountButton));
          await tester.pumpAndSettle();
          expect(find.text('Szyfrowanie end-to-end'), findsOneWidget);
        }
      });
    }

    testWidgets('zmiana hasła z menu: różne hasła, potem zmiana', (
      tester,
    ) async {
      final e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
      addTearDown(e2ee.close);
      await pumpBar(tester, height: 900, e2ee: e2ee);
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zmień hasło szyfrowania'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(RcModal),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'Nowe-Haslo-Szyfrowania-2026-abc!');
      await tester.enterText(fields.at(1), 'Inne-Haslo-Szyfrowania-2026-abc!');
      await tester.tap(find.text('Zapisz zmiany'));
      await tester.pumpAndSettle();
      expect(find.text('Hasła się różnią'), findsOneWidget);
      expect(e2ee.calls, isEmpty);

      await tester.enterText(fields.at(1), 'Nowe-Haslo-Szyfrowania-2026-abc!');
      await tester.enterText(fields.at(0), 'Nowe-Hasło-Szyfrowania-2026-abc!');
      await tester.enterText(fields.at(1), 'Nowe-Hasło-Szyfrowania-2026-abc!');
      await tester.tap(find.text('Zapisz zmiany'));
      await tester.pumpAndSettle();
      // „ł” spoza Latin-1: klient web by go nie przyjął.
      expect(find.textContaining('alfabetu łacińskiego'), findsOneWidget);

      await tester.enterText(fields.at(0), 'Nowe-Haslo-Szyfrowania-2026-abc!');
      await tester.enterText(fields.at(1), 'Nowe-Haslo-Szyfrowania-2026-abc!');
      await tester.tap(find.text('Zapisz zmiany'));
      await tester.pumpAndSettle();
      expect(e2ee.calls, ['changePassword:32']);
      expect(find.text('Hasło szyfrowania zostało zmienione'), findsOneWidget);
    });

    testWidgets('reset z menu konta pyta o kod i ostrzega o skutkach', (
      tester,
    ) async {
      final e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready))
        ..resetChallenge = const RcTwoFactorRequiredException(
          'totp-required',
          method: TwoFactorMethod.totp,
        );
      addTearDown(e2ee.close);
      await pumpBar(tester, height: 900, e2ee: e2ee);
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resetuj hasło szyfrowania'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('wyloguje cię na wszystkich urządzeniach'),
        findsOneWidget,
      );
      await tester.tap(find.text('Resetuj'));
      await tester.pumpAndSettle();
      expect(
        find.text('Wpisz kod z aplikacji uwierzytelniającej.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.byType(TextField),
        ),
        '123 456',
      );
      await tester.tap(find.text('Resetuj'));
      await tester.pumpAndSettle();
      expect(e2ee.lastTwoFactor?.code, '123456');
      expect(find.text('Resetuj hasło szyfrowania'), findsNothing);
    });
  });

  group('wylogowanie', () {
    late FakeAccounts accounts;
    late SessionCubit session;

    setUp(() async {
      accounts = FakeAccounts();
      session = SessionCubit(
        store: MemorySessionStore([testSession()]),
        accountFactory: accounts.call,
      );
    });

    tearDown(() => session.close());

    Future<void> openLogout(WidgetTester tester, E2eeCubit? e2ee) async {
      await tester.runAsync(session.restore);
      await pumpBar(tester, height: 900, e2ee: e2ee, sessionCubit: session);
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wyloguj'));
      await tester.pumpAndSettle();
    }

    testWidgets('niezapisane hasło E2E: ostrzeżenie z hasłem i kopiowaniem', (
      tester,
    ) async {
      final e2ee = FakeE2eeCubit.savePassword();
      addTearDown(e2ee.close);
      accounts.e2ee = () => e2ee;
      await openLogout(tester, e2ee);
      expect(find.text('Wylogować się?'), findsOneWidget);
      expect(
        find.textContaining('Hasło szyfrowania nie jest zapisane'),
        findsOneWidget,
      );
      expect(find.text(testE2eePassword), findsOneWidget);
      expect(find.text('Kopiuj hasło'), findsOneWidget);
      // Nic nie ginie bez pytania: anulowanie zostawia konto.
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      verifyNever(accounts.created.single.api.logout);

      // Ponownie: potwierdzenie mówi wprost, że to wylogowanie mimo ostrzeżeń.
      await tester.tap(find.byType(RcAccountButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wyloguj'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(RcButton, 'Wyloguj mimo to'), findsOneWidget);
    });

    testWidgets('bez ryzyka zwykłe potwierdzenie', (tester) async {
      final e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
      addTearDown(e2ee.close);
      accounts.e2ee = () => e2ee;
      await openLogout(tester, e2ee);
      expect(find.textContaining('nie jest zapisane'), findsNothing);
      expect(find.textContaining('Kopia historii'), findsNothing);
      expect(find.widgetWithText(RcButton, 'Wyloguj'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      expect(find.text('Wyloguj mimo to'), findsNothing);
    });

    testWidgets('kopia historii na urządzeniu: okno mówi, że też zniknie', (
      tester,
    ) async {
      accounts.archive = FakeArchive()..enabled = true;
      await openLogout(tester, null);
      expect(
        find.textContaining('Kopia historii na tym urządzeniu też zostanie'),
        findsOneWidget,
      );
      expect(find.widgetWithText(RcButton, 'Wyloguj mimo to'), findsOneWidget);
    });

    test('kopia historii: włączona, zachowane wiadomości albo opuszczone '
        'pokoje', () async {
      expect(await hasDeviceHistory(null), isFalse);
      expect(await hasDeviceHistory(FakeArchive()), isFalse);
      expect(await hasDeviceHistory(FakeArchive()..enabled = true), isTrue);
      expect(
        await hasDeviceHistory(
          FakeArchive()
            ..usageValue = const LocalStorageUsage(
              messages: 5,
              archived: 2,
              bytes: 1,
            ),
        ),
        isTrue,
      );
      final left = FakeArchive()
        ..left = [
          LeftRoom(
            entry: testRoom('r1', 'general'),
            leftAt: DateTime.utc(2026),
            messages: 3,
          ),
        ];
      expect(await hasDeviceHistory(left), isTrue);
    });
  });
}
