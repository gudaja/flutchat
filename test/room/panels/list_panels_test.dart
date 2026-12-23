import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/message_lists/discussion_dialog.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import '../room_page_harness.dart';

const _wide = Size(1100, 700);

void main() {
  late RoomPageDeps deps;
  late GoRouter router;

  setUp(() {
    deps =
        RoomPageDeps(
            rooms: [
              roomEntry(roles: ['owner']),
            ],
            messages: conversation(10),
          )
          ..permissions = {
            'pin-message': {'owner'},
            'start-discussion': {'owner'},
          };
  });

  Future<void> pump(
    WidgetTester tester,
    String panel, {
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
        location: Routes.roomPanel('r1', panel),
        panels: roomPanels,
        router: (value) => router = value,
      ),
    );
    await tester.pumpAndSettle();
  }

  Uri location() => router.routerDelegate.currentConfiguration.uri;

  final bar = find.byType(RcContextualBar);
  Finder inBar(Finder finder) => find.descendant(of: bar, matching: finder);
  Finder barTile(String text) => find.ancestor(
    of: inBar(find.text(text, findRichText: true)),
    matching: find.byType(RcMessageTile),
  );

  Future<void> menu(WidgetTester tester, Finder tile, String item) async {
    final gesture = await tester.startGesture(
      tester.getCenter(tile),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  bool timelineHighlighted(WidgetTester tester, String text) => tester
      .widgetList<RcMessageTile>(
        find.ancestor(
          of: find.text(text),
          matching: find.byType(RcMessageTile),
        ),
      )
      .any((tile) => tile.highlighted);

  MessagePage page(List<Message> messages, {int? total}) =>
      (messages: messages, total: total ?? messages.length);

  group('przypięte', () {
    final pinned = message(
      'm3',
      text: 'Wiadomość 3',
      after: const Duration(minutes: 3),
    ).copyWith(pinned: true);

    setUp(() {
      when(
        () => deps.api.pinnedMessages(
          'r1',
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => page([pinned]));
    });

    testWidgets('odpięcie zdejmuje wiadomość z listy', (tester) async {
      await pump(tester, RoomPanelIds.pinned);
      expect(barTile('Wiadomość 3'), findsOneWidget);
      await menu(tester, barTile('Wiadomość 3'), 'Odepnij');
      expect(deps.operations.calls, contains('pin m3 false'));
      expect(barTile('Wiadomość 3'), findsNothing);
      expect(
        inBar(find.text('Nie ma przypiętych wiadomości.')),
        findsOneWidget,
      );
    });

    testWidgets('przejście do wiadomości: panel zostaje obok osi', (
      tester,
    ) async {
      deps.operations.found['m3'] = pinned;
      await pump(tester, RoomPanelIds.pinned);
      await menu(tester, barTile('Wiadomość 3'), 'Przejdź do wiadomości');
      expect(location().toString(), '/pokoj/r1/przypiete');
      expect(timelineHighlighted(tester, 'Wiadomość 3'), isTrue);
    });

    testWidgets('przejście na wąskim oknie: panel się zamyka', (tester) async {
      deps.operations.found['m3'] = pinned;
      await pump(tester, RoomPanelIds.pinned, size: const Size(320, 700));
      await menu(tester, barTile('Wiadomość 3'), 'Przejdź do wiadomości');
      expect(location().toString(), '/pokoj/r1');
      expect(bar, findsNothing);
      expect(timelineHighlighted(tester, 'Wiadomość 3'), isTrue);
    });

    for (final (width, scale) in [(320.0, 2.0), (1100.0, 1.5), (1100.0, 2.0)]) {
      testWidgets('szerokość $width, tekst ×$scale: bez przepełnień', (
        tester,
      ) async {
        await pump(
          tester,
          RoomPanelIds.pinned,
          size: Size(width, 700),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(barTile('Wiadomość 3'), findsOneWidget);
      });
    }
  });

  testWidgets('gwiazdki: zdjęcie gwiazdki', (tester) async {
    when(
      () => deps.api.starredMessages(
        'r1',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => page([
        message('m2', text: 'Wiadomość 2').copyWith(starred: [me]),
      ]),
    );
    await pump(tester, RoomPanelIds.starred);
    await menu(tester, barTile('Wiadomość 2'), 'Usuń gwiazdkę');
    expect(deps.operations.calls, contains('star m2 false'));
    expect(barTile('Wiadomość 2'), findsNothing);
  });

  testWidgets('gwiazdki: zmiany w pokoju poza panelem', (tester) async {
    List<Message> starred(String id) => [
      for (final m in deps.data.messages.timeline)
        if (m.id == id) m.copyWith(starred: [me]) else m,
    ];
    Message byId(String id) =>
        deps.data.messages.timeline.firstWhere((m) => m.id == id);
    var listed = <Message>[];
    when(
      () => deps.api.starredMessages(
        'r1',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => page(listed));
    deps.data.messages.timeline = starred('m2');
    listed = [byId('m2')];
    await pump(tester, RoomPanelIds.starred);
    expect(barTile('Wiadomość 2'), findsOneWidget);

    // Gwiazdka zdjęta z osi albo w innym oknie.
    deps.data.messages.setTimeline([
      for (final m in deps.data.messages.timeline) m.copyWith(starred: []),
    ]);
    await tester.pumpAndSettle();
    expect(barTile('Wiadomość 2'), findsNothing);

    deps.data.messages.setTimeline(starred('m5'));
    listed = [byId('m5')];
    await tester.pumpAndSettle();
    expect(barTile('Wiadomość 5'), findsOneWidget);
  });

  testWidgets('przejście z przypiętych na wzmianki: nowa lista', (
    tester,
  ) async {
    when(
      () => deps.api.pinnedMessages(
        'r1',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => page([message('x2', text: 'Przypięta')]));
    when(
      () => deps.api.mentionedMessages(
        'r1',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => page([message('x1', text: 'Hej @anna')]));
    await pump(tester, RoomPanelIds.pinned);
    expect(barTile('Przypięta'), findsOneWidget);
    router.go(Routes.roomPanel('r1', RoomPanelIds.mentions));
    await tester.pumpAndSettle();
    expect(barTile('Przypięta'), findsNothing);
    expect(barTile('Hej @anna'), findsOneWidget);
  });

  testWidgets('wzmianki: lista i pusta lista', (tester) async {
    when(
      () => deps.api.mentionedMessages(
        'r1',
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => page([message('x1', text: 'Hej @anna')]));
    await pump(tester, RoomPanelIds.mentions);
    expect(barTile('Hej @anna'), findsOneWidget);
  });

  group('szukanie', () {
    testWidgets('wynik z wyróżnionym trafieniem', (tester) async {
      when(
        () => deps.api.searchMessages(
          'r1',
          'plan',
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer(
        (_) async => page([message('s1', text: 'Mamy Plan na jutro')]),
      );
      await pump(tester, RoomPanelIds.search);
      expect(inBar(find.textContaining('wyrażeniem regularnym')), findsOne);
      await tester.enterText(inBar(find.byType(TextField)), 'plan');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final colors = RcThemes.light().colors;
      final spans = <TextSpan>[];
      for (final text in tester.widgetList<RichText>(
        find.descendant(
          of: barTile('Mamy Plan na jutro'),
          matching: find.byType(RichText),
        ),
      )) {
        text.text.visitChildren((span) {
          if (span is TextSpan) spans.add(span);
          return true;
        });
      }
      final hit = spans.where(
        (s) => s.style?.backgroundColor == colors.statusBackgroundWarning,
      );
      expect(hit.map((s) => s.text), ['Plan']);
    });

    testWidgets('otwarcie z nagłówka: fokus w polu szukania', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = _wide;
      addTearDown(tester.view.reset);
      await deps.start();
      await tester.pumpWidget(
        roomApp(deps, panels: roomPanels, router: (value) => router = value),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RcRoomHeader),
          matching: find.bySemanticsLabel('Szukaj wiadomości'),
        ),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(location().path, '/pokoj/r1/szukaj');
      final field = tester.widget<TextField>(inBar(find.byType(TextField)));
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('z innego panelu z fokusem: fokus w polu szukania', (
      tester,
    ) async {
      await pump(tester, RoomPanelIds.threads);
      await tester.tap(
        inBar(find.byType(TextField)),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RcRoomHeader),
          matching: find.bySemanticsLabel('Szukaj wiadomości'),
        ),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(location().path, '/pokoj/r1/szukaj');
      final field = tester.widget<TextField>(inBar(find.byType(TextField)));
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('pusty wynik', (tester) async {
      await pump(tester, RoomPanelIds.search);
      await tester.enterText(inBar(find.byType(TextField)), 'nic');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(inBar(find.text('Brak wyników.')), findsOneWidget);
    });
  });

  group('wątki', () {
    final parent = message(
      'p1',
      text: 'Pytanie o wdrożenie',
    ).copyWith(threadCount: 3, threadLastReplyAt: t0);

    void stubThreads(ThreadFilter filter, MessagePage result, {int? offset}) =>
        when(
          () => deps.api.threads(
            'r1',
            filter: filter,
            text: any(named: 'text'),
            count: any(named: 'count'),
            offset: offset ?? any(named: 'offset'),
          ),
        ).thenAnswer((_) async => result);

    testWidgets('wiersz otwiera wątek', (tester) async {
      stubThreads(ThreadFilter.all, page([parent]));
      await pump(tester, RoomPanelIds.threads);
      expect(inBar(find.text('Pytanie o wdrożenie')), findsOneWidget);
      expect(inBar(find.textContaining('3 odpowiedzi')), findsOneWidget);
      await tester.tap(inBar(find.text('Pytanie o wdrożenie')));
      await tester.pump();
      expect(location().path, '/pokoj/r1/watek/p1');
    });

    testWidgets('filtr: obserwowane', (tester) async {
      stubThreads(ThreadFilter.all, page([parent]));
      stubThreads(ThreadFilter.following, page(const []));
      await pump(tester, RoomPanelIds.threads);
      await tester.tap(inBar(find.bySemanticsLabel('Filtr: Wszystkie')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Obserwowane').last);
      await tester.pumpAndSettle();
      verify(
        () => deps.api.threads(
          'r1',
          filter: ThreadFilter.following,
          text: any(named: 'text'),
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).called(1);
      expect(inBar(find.text('Nie ma wątków.')), findsOneWidget);
    });

    testWidgets('strony: przewinięcie do końca doczytuje następną', (
      tester,
    ) async {
      List<Message> threads(int from, int count) => [
        for (var i = from; i < from + count; i++)
          message('p$i', text: 'Wątek $i').copyWith(threadCount: 1),
      ];
      stubThreads(ThreadFilter.all, page(threads(0, 25), total: 30));
      stubThreads(
        ThreadFilter.all,
        page(threads(25, 5), total: 30),
        offset: 25,
      );
      await pump(tester, RoomPanelIds.threads);
      expect(inBar(find.text('Wątek 29')), findsNothing);
      await tester.fling(
        inBar(find.byType(ListView)),
        const Offset(0, -3000),
        3000,
      );
      await tester.pumpAndSettle();
      await tester.fling(
        inBar(find.byType(ListView)),
        const Offset(0, -3000),
        3000,
      );
      await tester.pumpAndSettle();
      expect(inBar(find.text('Wątek 29')), findsOneWidget);
    });
  });

  group('dyskusje', () {
    final discussion = Room(
      id: 'd1',
      type: RoomType.privateGroup,
      name: 'dyskusja-1',
      friendlyName: 'Dyskusja o planie',
      parentRoomId: 'r1',
      creator: bob,
      lastMessageAt: t0,
    );

    setUp(() {
      when(
        () => deps.api.discussions(
          'r1',
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => (discussions: [discussion], total: 1));
    });

    testWidgets('wiersz otwiera dyskusję jak pokój', (tester) async {
      await pump(tester, RoomPanelIds.discussions);
      expect(inBar(find.text('Dyskusja o planie')), findsOneWidget);
      await tester.tap(inBar(find.text('Dyskusja o planie')));
      await tester.pump();
      expect(location().path, '/pokoj/d1');
    });

    testWidgets('szukanie po nazwie', (tester) async {
      await pump(tester, RoomPanelIds.discussions);
      await tester.enterText(inBar(find.byType(TextField)), 'plan');
      await tester.pump();
      expect(inBar(find.text('Dyskusja o planie')), findsOneWidget);
      await tester.enterText(inBar(find.byType(TextField)), 'budżet');
      await tester.pump();
      expect(inBar(find.text('Dyskusja o planie')), findsNothing);
      expect(inBar(find.text('Brak wyników.')), findsOneWidget);
    });

    testWidgets('„Nowa dyskusja” otwiera okno z pokojem nadrzędnym', (
      tester,
    ) async {
      await pump(tester, RoomPanelIds.discussions);
      await tester.tap(inBar(find.text('Nowa dyskusja')));
      await tester.pumpAndSettle();
      expect(find.byType(CreateDiscussionForm), findsOneWidget);
    });

    testWidgets('bez uprawnienia nie ma „Nowa dyskusja”', (tester) async {
      deps.permissions = const {};
      await pump(tester, RoomPanelIds.discussions);
      expect(inBar(find.text('Nowa dyskusja')), findsNothing);
    });
  });

  group('pliki', () {
    final files = [
      RoomFile(
        id: 'f1',
        name: 'raport.pdf',
        size: 2048,
        type: 'application/pdf',
        url: '/file-upload/f1/raport.pdf',
        user: bob,
        uploadedAt: t0,
      ),
      RoomFile(
        id: 'f2',
        name: 'zdjecie.png',
        size: 10,
        type: 'image/png',
        url: '/file-upload/f2/zdjecie.png',
        user: me,
        uploadedAt: t0,
      ),
    ];

    setUp(() => deps.roomOperations.fileLists['r1'] = files);

    testWidgets('wiersze z rozmiarem, autorem i pobieraniem', (tester) async {
      await pump(tester, RoomPanelIds.files);
      expect(inBar(find.text('raport.pdf')), findsOneWidget);
      expect(inBar(find.textContaining('2 KB · bob')), findsOneWidget);
      expect(inBar(find.bySemanticsLabel('Pobierz')), findsNWidgets(2));
    });

    testWidgets('filtr rodzaju i szukanie po nazwie', (tester) async {
      await pump(tester, RoomPanelIds.files);
      await tester.tap(inBar(find.bySemanticsLabel('Filtr: Wszystkie')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Obrazy').last);
      await tester.pumpAndSettle();
      expect(deps.roomOperations.calls, contains('files r1 image  0'));
      expect(inBar(find.text('raport.pdf')), findsNothing);
      expect(inBar(find.text('zdjecie.png')), findsOneWidget);
    });

    testWidgets('obraz otwiera podgląd', (tester) async {
      await pump(tester, RoomPanelIds.files);
      await tester.tap(inBar(find.text('zdjecie.png')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
    });
  });

  testWidgets('dyskusja: pokój nadrzędny w nagłówku prowadzi do niego', (
    tester,
  ) async {
    final entry = roomEntry(rid: 'd1');
    deps = RoomPageDeps(
      rooms: [
        roomEntry(),
        entry.copyWith(room: entry.room!.copyWith(parentRoomId: 'r1')),
      ],
    );
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = _wide;
    addTearDown(tester.view.reset);
    await deps.start();
    await tester.pumpWidget(
      roomApp(deps, rid: 'd1', router: (value) => router = value),
    );
    await tester.pumpAndSettle();
    final parent = find.descendant(
      of: find.byType(RcRoomHeader),
      matching: find.byType(RcTag),
    );
    expect(
      find.descendant(of: parent, matching: find.text('r1')),
      findsOneWidget,
    );
    await tester.tap(parent);
    await tester.pumpAndSettle();
    expect(location().path, '/pokoj/r1');
  });
}
