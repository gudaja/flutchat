import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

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
  }) async {
    tester.view
      ..physicalSize = Size(width, 200)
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
          platform: TargetPlatform.linux,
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
            BlocProvider.value(
              value: peers ??= RoomListPeersCubit(
                rest: rest,
                realtime: realtime,
                registry: PresenceRegistry(realtime),
                myId: session.userId,
              ),
            ),
          ],
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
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
      expect(find.text('Ustawienia'), findsOneWidget);
      expect(find.text('Wyloguj'), findsOneWidget);
    },
  );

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
      );
      expect(tester.takeException(), isNull);
    });
  }
}
