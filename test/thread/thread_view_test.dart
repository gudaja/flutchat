import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/thread_fakes.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _wide = Size(1100, 700);

void main() {
  late RoomPageDeps deps;
  late ThreadMessageRepository messages;
  late GoRouter router;

  final parent = message(
    'p1',
    text: 'Początek wątku',
  ).copyWith(threadCount: 2, threadParticipants: ['uBob456']);
  final replies = [
    message('t1', threadId: 'p1', text: 'Pierwsza odpowiedź', after: _minute),
    message(
      't2',
      author: me,
      threadId: 'p1',
      text: 'Druga odpowiedź',
      after: _minute * 2,
    ),
  ];

  setUp(() {
    messages = ThreadMessageRepository();
    deps = RoomPageDeps(messages: [parent], repository: messages);
    deps.threadData.snapshot = ThreadSnapshot(
      parent: parent,
      replies: replies,
      hasOlder: false,
      loaded: true,
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = _wide,
    double textScale = 1,
    String? location,
    RcInputProfile profile = RcInputProfile.desktop,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await deps.start();
    await tester.pumpWidget(
      roomApp(
        deps,
        location: location ?? Routes.roomPanel('r1', RoomPanelIds.thread, 'p1'),
        panels: roomPanels,
        theme: RcThemes.light(metrics: RcMetrics.forProfile(profile)),
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  final bar = find.byType(RcContextualBar);
  Finder inBar(Finder finder) => find.descendant(of: bar, matching: finder);
  final threadField = find.descendant(
    of: find.descendant(of: bar, matching: find.byType(RcComposer)),
    matching: find.byType(TextField),
  );
  final roomField = find.descendant(
    of: find.byType(RcComposer).first,
    matching: find.byType(TextField),
  );

  testWidgets('wiadomość początkowa, odpowiedzi i tytuł z jej treści', (
    tester,
  ) async {
    await pump(tester);
    expect(inBar(find.text('Początek wątku')), findsWidgets);
    expect(inBar(find.text('Pierwsza odpowiedź')), findsOneWidget);
    expect(inBar(find.text('Druga odpowiedź')), findsOneWidget);
    expect(deps.threadData.calls, contains('open r1 p1'));
    // Pod wiadomością początkową nie ma podsumowania wątku.
    expect(inBar(find.text('Zobacz wątek')), findsNothing);
    // Pole wątku obok pola pokoju.
    expect(find.byType(RcComposer), findsNWidgets(2));
  });

  testWidgets('separator dnia nad wiadomością początkową, jak w oryginale', (
    tester,
  ) async {
    await pump(tester);
    final divider = inBar(find.byType(RcDayDivider));
    expect(divider, findsOneWidget);
    final top = tester.getRect(divider).top;
    expect(
      top,
      lessThan(tester.getRect(inBar(find.text('Początek wątku')).last).top),
    );
  });

  testWidgets('odpowiedź na żywo', (tester) async {
    await pump(tester);
    deps.threadData.setSnapshot(
      ThreadSnapshot(
        parent: parent,
        replies: [
          ...replies,
          message('t3', threadId: 'p1', text: 'Nowa', after: _minute * 3),
        ],
        hasOlder: false,
        loaded: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(inBar(find.text('Nowa')), findsOneWidget);
  });

  testWidgets('wysyłka do wątku, „Wyślij też na kanał” po wysyłce gaśnie', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(inBar(find.text('Wyślij też na kanał')));
    await tester.pump();
    await tester.enterText(threadField, 'w wątku');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(messages.sent.single, (
      rid: 'r1',
      text: 'w wątku',
      threadId: 'p1',
      tshow: true,
    ));
    expect(
      tester.widget<RcCheckbox>(inBar(find.byType(RcCheckbox))).value,
      isFalse,
    );

    await tester.enterText(threadField, 'tylko w wątku');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(messages.sent.last.tshow, isFalse);
  });

  testWidgets('osobny szkic: pole wątku nie zmienia pola pokoju', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(threadField, 'szkic wątku');
    await tester.pump();
    expect(tester.widget<TextField>(roomField).controller!.text, isEmpty);
    await tester.enterText(roomField, 'szkic pokoju');
    await tester.pump();
    expect(
      tester.widget<TextField>(threadField).controller!.text,
      'szkic wątku',
    );

    // Po zamknięciu i otwarciu panelu szkic wątku wraca.
    router.go(Routes.room('r1'));
    await tester.pumpAndSettle();
    router.go(Routes.roomPanel('r1', RoomPanelIds.thread, 'p1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(threadField).controller!.text,
      'szkic wątku',
    );
  });

  testWidgets('obserwowanie: dzwonek przełącza', (tester) async {
    await pump(tester);
    final follow = inBar(find.bySemanticsLabel('Obserwuj wątek'));
    expect(follow, findsOneWidget);
    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(deps.threadData.calls, contains('follow p1 true'));
  });

  testWidgets('nieprzeczytany wątek na dole: oznaczenie jako przeczytany', (
    tester,
  ) async {
    deps = RoomPageDeps(
      rooms: [
        roomEntry().copyWith(
          subscription: roomEntry().subscription.copyWith(
            unreadThreads: ['p1'],
          ),
        ),
      ],
      messages: [parent],
      repository: messages,
    );
    deps.threadData.snapshot = ThreadSnapshot(
      parent: parent,
      replies: replies,
      hasOlder: false,
      loaded: true,
    );
    await pump(tester);
    deps.clock.advance(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(deps.threadData.calls, contains('read p1'));
  });

  testWidgets('wstecz: lista wątków', (tester) async {
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Wstecz'));
    await tester.pump();
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/pokoj/r1/watki',
    );
  });

  testWidgets('skok do odpowiedzi, która przychodzi po otwarciu', (
    tester,
  ) async {
    final reply = replies.first;
    deps.operations.found['t1'] = reply;
    deps.threadData.snapshot = ThreadSnapshot(
      parent: parent,
      replies: const [],
      hasOlder: false,
      loaded: false,
    );
    await tester.runAsync(() async {});
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = _wide;
    addTearDown(tester.view.reset);
    await deps.start();
    await tester.pumpWidget(
      roomApp(
        deps,
        location: Routes.withMessage(
          Routes.roomPanel('r1', RoomPanelIds.thread, 'p1'),
          't1',
        ),
        panels: roomPanels,
      ),
    );
    await tester.pump();
    await tester.pump();
    deps.threadData.setSnapshot(
      ThreadSnapshot(
        parent: parent,
        replies: replies,
        hasOlder: false,
        loaded: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RcMessageTile>(
            find.ancestor(
              of: find.text('Pierwsza odpowiedź'),
              matching: find.byType(RcMessageTile),
            ),
          )
          .highlighted,
      isTrue,
    );
    // Cały wątek się mieści: bez „Przejdź do najnowszych”.
    expect(inBar(find.text('Przejdź do najnowszych')), findsNothing);
  });

  for (final (width, scale) in [(320.0, 1.0), (1100.0, 1.5), (1100.0, 2.0)]) {
    testWidgets('szerokość $width, tekst ×$scale: bez przepełnień', (
      tester,
    ) async {
      await pump(tester, size: Size(width, 700), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('Pierwsza odpowiedź'), findsOneWidget);
      expect(threadField, findsOneWidget);
    });
  }

  testWidgets('semantyka: pole wiadomości wątku i przełącznik kanału', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(
      tester.getSemantics(inBar(find.byType(RcCheckbox))),
      matchesSemantics(
        label: 'Wyślij też na kanał',
        hasCheckedState: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });

  group('fokus po otwarciu panelu', () {
    final loading = deps0();

    Future<void> open(WidgetTester tester, {bool settle = true}) async {
      router.go(Routes.roomPanel('r1', RoomPanelIds.thread, 'p1'));
      if (settle) {
        await tester.pumpAndSettle();
        return;
      }
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    bool threadFieldFocused(WidgetTester tester) =>
        tester.widget<TextField>(threadField).focusNode!.hasFocus;

    testWidgets('z klawiatury: w polu wątku, nie na przycisku wstecz', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await pump(tester, location: Routes.room('r1'));
      await open(tester);
      expect(threadFieldFocused(tester), isTrue);
    });

    testWidgets('myszą: w polu wątku', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await pump(tester, location: Routes.room('r1'));
      await open(tester);
      expect(threadFieldFocused(tester), isTrue);
    });

    testWidgets('wątek wczytany po otwarciu: fokus przechodzi do pola', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      final ready = deps.threadData.snapshot;
      deps.threadData.snapshot = loading;
      await pump(tester, location: Routes.room('r1'));
      await open(tester, settle: false);
      expect(threadField, findsNothing);
      deps.threadData.setSnapshot(ready);
      await tester.pumpAndSettle();
      expect(threadFieldFocused(tester), isTrue);
    });

    testWidgets('dotyk: bez fokusu w polu (bez klawiatury ekranowej)', (
      tester,
    ) async {
      await pump(
        tester,
        location: Routes.room('r1'),
        profile: RcInputProfile.touch,
      );
      await open(tester);
      expect(threadFieldFocused(tester), isFalse);
    });
  });

  testWidgets('klawiatura: Tab dochodzi do pola wątku, Esc zamyka panel', (
    tester,
  ) async {
    await pump(tester);
    final field = tester.widget<TextField>(threadField);
    for (var i = 0; i < 30 && !field.focusNode!.hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(field.focusNode!.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/pokoj/r1');
  });

  testWidgets('wątek z archiwum: bez pola odpowiedzi i obserwowania', (
    tester,
  ) async {
    // Serwer nie ma już wiadomości początkowej: przyjąłby odpowiedź z `tmid`, której
    // nikt poza tym urządzeniem nie zobaczy.
    final archived = parent.copyWith(archivedAt: DateTime.utc(2026, 9));
    deps.threadData.snapshot = ThreadSnapshot(
      parent: archived,
      replies: replies,
      hasOlder: false,
      loaded: true,
    );
    await pump(tester);
    expect(inBar(find.text('Pierwsza odpowiedź')), findsOneWidget);
    expect(inBar(find.byType(RcComposer)), findsNothing);
    expect(inBar(find.text('Wyślij też na kanał')), findsNothing);
    expect(inBar(find.byIcon(RcIcons.bell)), findsNothing);
    expect(inBar(find.byIcon(RcIcons.bellOff)), findsNothing);
    expect(
      inBar(find.textContaining('Wątek jest tylko na tym urządzeniu')),
      findsOneWidget,
    );
  });

  group('komendy slash w wątku', () {
    late FakeCommandsApi api;

    setUp(() {
      api = FakeCommandsApi(
        serverCommands: const [
          SlashCommand(command: 'poll', appId: 'poll-app'),
        ],
      );
      deps.commands = api;
    });

    testWidgets('lista nad polem wątku i wykonanie z tmid wątku', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(threadField, '/po');
      await tester.pumpAndSettle();
      expect(find.textContaining('/poll'), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.enterText(threadField, '/poll Pytanie');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final call = api.runs.single;
      expect(
        (call.command, call.params.trim(), call.threadId),
        ('poll', 'Pytanie', 'p1'),
      );
      expect(tester.widget<TextField>(threadField).controller!.text, isEmpty);
      // Czas na odpowiedź aplikacji (UiKit) mija po 5 s.
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('nieznana komenda: komunikat tylko dla mnie w wątku', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(threadField, '/nieznana abc');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(api.runs, isEmpty);
      expect(inBar(find.text('Widoczne tylko dla Ciebie')), findsOneWidget);
      await tester.tap(inBar(find.widgetWithText(RcButton, 'Zamknij')));
      await tester.pumpAndSettle();
      expect(inBar(find.text('Widoczne tylko dla Ciebie')), findsNothing);
    });
  });
}

const _minute = Duration(minutes: 1);

/// Migawka wątku jeszcze bez danych (panel pokazuje wczytywanie).
ThreadSnapshot deps0() => const ThreadSnapshot(
  parent: null,
  replies: [],
  hasOlder: false,
  loaded: false,
);
