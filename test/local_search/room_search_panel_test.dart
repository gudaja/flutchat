import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/jump_fakes.dart';
import '../helpers/local_search_fakes.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _wide = Size(1100, 700);

void main() {
  late RoomPageDeps deps;
  late FakeLocalSearch search;
  late GoRouter router;

  final archived = message(
    'old',
    text: 'Plan z marca, którego serwer już nie ma',
    ts: DateTime.utc(2026, 3, 12, 9, 30),
  ).copyWith(archivedAt: DateTime.utc(2026, 9));
  final local = message(
    's1',
    text: 'Plan na jutro',
    after: const Duration(hours: -1),
  );
  final server = message(
    's2',
    text: 'Plan B',
    after: const Duration(hours: -2),
  );

  void setUpDeps({bool encrypted = false}) {
    search = FakeLocalSearch([local, archived]);
    deps = RoomPageDeps(
      rooms: [roomEntry(encrypted: encrypted)],
      messages: conversation(3),
    )..localSearch = search;
    when(
      () => deps.api.searchMessages(
        'r1',
        'plan',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => (messages: [local, server], total: 2));
  }

  Future<void> pump(
    WidgetTester tester, {
    Size size = _wide,
    double textScale = 1,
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
        location: Routes.roomPanel('r1', RoomPanelIds.search),
        panels: roomPanels,
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  final bar = find.byType(RcContextualBar);
  Finder inBar(Finder finder) => find.descendant(of: bar, matching: finder);

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(inBar(find.byType(TextField)), text);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  List<String> ids(WidgetTester tester) => [
    for (final tile in tester.widgetList<SearchHitTile>(
      inBar(find.byType(SearchHitTile)),
    ))
      tile.message.id,
  ];

  testWidgets('najpierw wyniki z urządzenia, potem z serwera bez powtórzeń; '
      'wynik z archiwum prowadzi do wiadomości', (tester) async {
    setUpDeps();
    await pump(tester);
    expect(
      inBar(
        find.text(
          'Najpierw wyniki z tego urządzenia (od 12 marca 2026), potem z '
          'serwera.',
        ),
      ),
      findsOneWidget,
    );

    await type(tester, 'plan');
    expect(search.queries.last.rids, {'r1'});
    expect(ids(tester), ['s1', 'old', 's2']);
    final header = tester.getTopLeft(inBar(find.text('Z serwera')));
    expect(
      header.dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('old'))).dy),
    );
    expect(
      header.dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('s2'))).dy),
    );
    expect(inBar(find.byIcon(RcIcons.archive)), findsOneWidget);

    // Serwer już jej nie ma: skok bierze ją z urządzenia (okno historii).
    deps.operations
      ..found['old'] = archived
      ..window = FakeMessageWindow(
        rid: 'r1',
        targetId: 'old',
        snapshot: MessageWindowSnapshot(
          messages: [archived],
          hasOlder: false,
          hasNewer: true,
          joined: false,
        ),
      );
    await tester.tap(find.byKey(const ValueKey('old')));
    await tester.pumpAndSettle();
    expect(deps.operations.calls, contains('window r1 old'));
    final shown = find.ancestor(
      of: find.text(archived.text, findRichText: true),
      matching: find.byType(RcMessageTile),
    );
    expect(tester.widget<RcMessageTile>(shown).highlighted, isTrue);
    expect(
      router.routerDelegate.currentConfiguration.uri.toString(),
      Routes.roomPanel('r1', RoomPanelIds.search),
    );
  });

  testWidgets('pisanie z krótkimi przerwami nie pyta serwera o każdy znak', (
    tester,
  ) async {
    // `chat.search` ma limit żądań na minutę, jak w panelu bez szukania lokalnego.
    setUpDeps();
    when(
      () => deps.api.searchMessages(
        'r1',
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => (messages: <Message>[], total: 0));
    await pump(tester);
    for (final text in ['p', 'pl', 'pla']) {
      await tester.enterText(inBar(find.byType(TextField)), text);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
    }
    await type(tester, 'plan');
    verify(
      () => deps.api.searchMessages(
        'r1',
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).called(1);
  });

  testWidgets('pokój szyfrowany: tylko wyniki z urządzenia', (tester) async {
    setUpDeps(encrypted: true);
    await pump(tester);
    expect(inBar(find.textContaining('Pokój jest szyfrowany')), findsOneWidget);
    await type(tester, 'plan');
    expect(ids(tester), ['s1', 'old']);
    expect(inBar(find.text('Z serwera')), findsNothing);
    verifyNever(
      () => deps.api.searchMessages(
        any(),
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    );
  });

  testWidgets('bez sieci: wyniki z urządzenia i komunikat', (tester) async {
    setUpDeps();
    when(
      () => deps.api.searchMessages(
        'r1',
        'plan',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenThrow(const RcNetworkException('brak sieci'));
    await pump(tester);
    await type(tester, 'plan');
    expect(ids(tester), ['s1', 'old']);
    expect(
      inBar(find.text('Bez połączenia: wyniki tylko z tego urządzenia.')),
      findsOneWidget,
    );
  });

  testWidgets('przejście do szukania we wszystkich pokojach z tekstem', (
    tester,
  ) async {
    setUpDeps();
    await pump(tester);
    await type(tester, 'plan');
    await tester.tap(inBar(find.text('Szukaj we wszystkich pokojach')));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.toString(),
      Routes.searchMessages('plan'),
    );
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0)]) {
    testWidgets('okno $width, tekst ×$scale: bez przepełnień', (tester) async {
      setUpDeps();
      await pump(tester, size: Size(width, 700), textScale: scale);
      await type(tester, 'plan');
      expect(tester.takeException(), isNull);
      expect(find.byType(SearchHitTile), findsWidgets);
    });
  }
}
