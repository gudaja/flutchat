import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import '../room_page_harness.dart';

const _wide = Size(1100, 700);
const _medium = Size(800, 700);
const _narrow = Size(390, 700);

const _anna = Me(id: meId, username: 'anna', roles: ['user']);

final _panels = panelsWithContent(
  roomPanels,
  body: (context, panel, args) => Column(
    children: [
      const TextField(),
      Text('treść ${panel.id} ${args.param}'),
      TextButton(
        onPressed: () => args.open(RoomPanelIds.members),
        child: const Text('do członków'),
      ),
    ],
  ),
);

/// Rejestr bez treści paneli: wtedy panele są niewidoczne.
final _withoutContent = [
  for (final panel in roomPanels)
    RoomPanel(
      id: panel.id,
      icon: panel.icon,
      label: panel.label,
      order: panel.order,
      section: panel.section,
      visible: panel.visible,
      badge: panel.badge,
      builder: null,
    ),
];

RoomEntry _direct({List<String> uids = const [meId, 'uBob456']}) =>
    roomEntry(rid: 'd1', type: RoomType.direct, uids: uids);

RoomRules _rules(
  RoomEntry entry, {
  Permissions permissions = const Permissions({}),
  MessageEditSettings settings = const MessageEditSettings(),
}) => RoomRules(
  me: _anna,
  entry: entry,
  permissions: permissions,
  settings: settings,
);

List<String> _header(RoomRules rules, [List<RoomPanel>? panels]) => [
  for (final panel in headerRoomPanels(panels ?? _panels, rules)) panel.id,
];

void main() {
  group('rejestr', () {
    test('panel bez treści jest niewidoczny', () {
      final rules = _rules(roomEntry());
      expect(_header(rules, _withoutContent), isEmpty);
      for (final panel in _withoutContent) {
        expect(availableRoomPanel(_withoutContent, panel.id, rules), isNull);
      }
    });

    test('kanał: akcje w kolejności oryginału', () {
      expect(_header(_rules(roomEntry())), [
        RoomPanelIds.info,
        RoomPanelIds.threads,
        RoomPanelIds.discussions,
        RoomPanelIds.search,
        RoomPanelIds.mentions,
        RoomPanelIds.members,
        RoomPanelIds.files,
        RoomPanelIds.pinned,
        RoomPanelIds.starred,
        RoomPanelIds.notifications,
      ]);
    });

    test('rozmowa z jedną osobą: rozmówca zamiast informacji i członków', () {
      expect(_header(_rules(_direct())), [
        RoomPanelIds.user,
        RoomPanelIds.threads,
        RoomPanelIds.discussions,
        RoomPanelIds.search,
        RoomPanelIds.files,
        RoomPanelIds.pinned,
        RoomPanelIds.starred,
        RoomPanelIds.notifications,
      ]);
    });

    test('rozmowa z kilkoma osobami: członkowie, bez rozmówcy', () {
      final ids = _header(
        _rules(_direct(uids: const [meId, 'uBob456', 'uCecylia'])),
      );
      expect(ids, contains(RoomPanelIds.members));
      expect(ids, isNot(contains(RoomPanelIds.user)));
      expect(ids, isNot(contains(RoomPanelIds.info)));
      expect(ids, isNot(contains(RoomPanelIds.mentions)));
    });

    test('ustawienia serwera chowają wątki, dyskusje i przypięte', () {
      final rules = _rules(
        roomEntry(),
        settings: const MessageEditSettings(
          threadsEnabled: false,
          discussionEnabled: false,
          allowPinning: false,
        ),
      );
      final ids = _header(rules);
      expect(ids, isNot(contains(RoomPanelIds.threads)));
      expect(ids, isNot(contains(RoomPanelIds.discussions)));
      expect(ids, isNot(contains(RoomPanelIds.pinned)));
      expect(availableRoomPanel(_panels, RoomPanelIds.thread, rules), isNull);
    });

    test('dyskusja nie ma listy dyskusji', () {
      final entry = roomEntry();
      final discussion = entry.copyWith(
        room: entry.room!.copyWith(parentRoomId: 'r0'),
      );
      expect(
        _header(_rules(discussion)),
        isNot(contains(RoomPanelIds.discussions)),
      );
    });

    test('rozgłoszenie: członkowie tylko z view-broadcast-member-list', () {
      final entry = roomEntry();
      final broadcast = entry.copyWith(
        room: entry.room!.copyWith(broadcast: true),
      );
      expect(_header(_rules(broadcast)), isNot(contains(RoomPanelIds.members)));
      expect(
        _header(
          _rules(
            broadcast,
            permissions: const Permissions({
              'view-broadcast-member-list': {'user'},
            }),
          ),
        ),
        contains(RoomPanelIds.members),
      );
    });

    test(
      'edycja i dodawanie członków według uprawnień, bez miejsca w nagłówku',
      () {
        final plain = _rules(roomEntry());
        expect(availableRoomPanel(_panels, RoomPanelIds.edit, plain), isNull);
        expect(
          availableRoomPanel(_panels, RoomPanelIds.addMembers, plain),
          isNull,
        );
        final owner = _rules(
          roomEntry(roles: const ['owner']),
          permissions: const Permissions({
            'edit-room': {'owner'},
            'add-user-to-joined-room': {'owner'},
          }),
        );
        expect(
          availableRoomPanel(_panels, RoomPanelIds.edit, owner),
          isNotNull,
        );
        expect(
          availableRoomPanel(_panels, RoomPanelIds.addMembers, owner),
          isNotNull,
        );
        expect(_header(owner), isNot(contains(RoomPanelIds.edit)));
        expect(availableRoomPanel(_panels, 'nieznany', owner), isNull);
      },
    );
  });

  group('ekran pokoju', () {
    late RoomPageDeps deps;
    late GoRouter router;

    setUp(() {
      deps = RoomPageDeps(
        rooms: [
          roomEntry(),
          roomEntry(rid: 'r2'),
          _direct(),
        ],
        messages: conversation(30),
      );
    });

    Future<void> pump(
      WidgetTester tester, {
      Size size = _wide,
      double textScale = 1,
      String? location,
      List<RoomPanel>? panels,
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
          location: location,
          panels: panels ?? _panels,
          router: (value) => router = value,
        ),
      );
      await tester.pumpAndSettle();
    }

    String location() => router.routerDelegate.currentConfiguration.uri.path;

    final header = find.byType(RcRoomHeader);
    Finder action(String label) =>
        find.descendant(of: header, matching: find.bySemanticsLabel(label));
    final bar = find.byType(RcContextualBar);
    final timeline = find.byType(CustomScrollView);

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> escape(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

    bool focusInside(Finder finder) {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return false;
      final targets = finder.evaluate().toSet();
      var inside = targets.contains(focused);
      (focused as Element).visitAncestorElements((element) {
        inside = inside || targets.contains(element);
        return !inside;
      });
      return inside;
    }

    bool panelFocused() {
      final focused = FocusManager.instance.primaryFocus;
      return focused != null &&
          [
            focused,
            ...focused.ancestors,
          ].any((node) => node.debugLabel == 'Panel boczny pokoju');
    }

    bool timelineHidden(WidgetTester tester) => tester
        .widgetList<ExcludeSemantics>(
          find.ancestor(of: timeline, matching: find.byType(ExcludeSemantics)),
        )
        .any((widget) => widget.excluding);

    testWidgets('szerokie okno: sześć akcji w nagłówku, reszta w menu', (
      tester,
    ) async {
      await pump(tester);
      for (final label in [
        'Informacje o pokoju',
        'Wątki',
        'Dyskusje',
        'Szukaj wiadomości',
        'Wzmianki',
        'Członkowie',
        'Opcje',
      ]) {
        expect(action(label), findsOneWidget, reason: label);
      }
      expect(action('Pliki'), findsNothing);
      await tap(tester, action('Opcje'));
      for (final label in [
        'Pliki',
        'Przypięte wiadomości',
        'Wiadomości z gwiazdką',
        'Ustawienia powiadomień',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Wątki'), findsNothing);
    });

    testWidgets('węższe okno: wszystkie akcje w menu', (tester) async {
      await pump(tester, size: _medium);
      expect(action('Wątki'), findsNothing);
      await tap(tester, action('Opcje'));
      expect(find.text('Informacje o pokoju'), findsOneWidget);
      expect(find.text('Wiadomości z gwiazdką'), findsOneWidget);
    });

    testWidgets('bez treści paneli nagłówek nie ma akcji', (tester) async {
      await pump(tester, panels: _withoutContent, location: '/pokoj/r1/watki');
      expect(action('Opcje'), findsNothing);
      expect(action('Wątki'), findsNothing);
      expect(bar, findsNothing);
    });

    testWidgets('akcja otwiera panel obok osi, w adresie; druga zamyka', (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, action('Wątki'));
      expect(location(), '/pokoj/r1/watki');
      expect(find.text('treść watki null'), findsOneWidget);
      expect(tester.getSize(bar).width, RcMetrics.desktop().contextPanelWidth);
      expect(
        tester.getRect(timeline).right,
        lessThanOrEqualTo(_wide.width - 380),
      );
      expect(timelineHidden(tester), isFalse);
      expect(
        tester
            .widget<RcIconButton>(
              find.ancestor(
                of: action('Wątki'),
                matching: find.byType(RcIconButton),
              ),
            )
            .active,
        isTrue,
      );
      await tap(tester, action('Wątki'));
      expect(location(), '/pokoj/r1');
      expect(bar, findsNothing);
    });

    testWidgets('Esc zamyka panel i oddaje fokus przyciskowi', (tester) async {
      await pump(tester);
      await tap(tester, action('Członkowie'));
      expect(panelFocused(), isTrue);
      await escape(tester);
      expect(bar, findsNothing);
      expect(location(), '/pokoj/r1');
      expect(focusLabel(), 'Akcja pokoju ${RoomPanelIds.members}');
      // Esc bez panelu na szerokim oknie nic nie robi.
      await escape(tester);
      expect(location(), '/pokoj/r1');
    });

    testWidgets('z klawiatury fokus staje na pierwszym elemencie panelu', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await pump(tester);
      await tap(tester, action('Wątki'));
      expect(
        focusInside(
          find.descendant(of: bar, matching: find.byType(RcIconButton)),
        ),
        isTrue,
      );
    });

    testWidgets('panel z menu: po zamknięciu fokus na przycisku menu', (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, action('Opcje'));
      await tap(tester, find.text('Pliki'));
      expect(location(), '/pokoj/r1/pliki');
      await tap(tester, find.bySemanticsLabel('Zamknij'));
      expect(bar, findsNothing);
      expect(focusLabel(), 'Więcej akcji pokoju');
    });

    testWidgets('panel otwiera inny panel w swoim miejscu', (tester) async {
      await pump(tester);
      await tap(tester, action('Wątki'));
      await tap(tester, find.text('do członków'));
      expect(location(), '/pokoj/r1/czlonkowie');
      await escape(tester);
      expect(focusLabel(), 'Akcja pokoju ${RoomPanelIds.threads}');
    });

    testWidgets('adres otwiera panel zależny od wczytanego pokoju', (
      tester,
    ) async {
      await pump(tester, location: '/pokoj/r1/czlonkowie');
      expect(find.text('treść czlonkowie null'), findsOneWidget);
    });

    testWidgets('adres z parametrem otwiera wątek', (tester) async {
      await pump(tester, location: '/pokoj/r1/watek/m5');
      expect(find.text('treść watek m5'), findsOneWidget);
    });

    testWidgets('wątek z menu wiadomości otwiera panel wątku', (tester) async {
      await pump(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Wiadomość 28')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Odpowiedz w wątku').last);
      expect(location(), '/pokoj/r1/watek/m28');
      expect(find.text('treść watek m28'), findsOneWidget);
    });

    testWidgets('cytat z otwartym panelem: fokus w polu wiadomości', (
      tester,
    ) async {
      await pump(tester, location: '/pokoj/r1/szukaj');
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Wiadomość 28')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Cytuj').last);
      expect(focusInside(find.byType(RcComposer)), isTrue);
      expect(bar, findsOneWidget);
    });

    testWidgets('panel niedostępny w pokoju się nie otwiera', (tester) async {
      await pump(tester, location: '/pokoj/d1/wzmianki');
      expect(bar, findsNothing);
      expect(timeline, findsOneWidget);
    });

    testWidgets('zmiana adresu zamyka panel, oś i pole zostają', (
      tester,
    ) async {
      await pump(tester, location: '/pokoj/r1/watki');
      await tester.enterText(find.byType(TextField).last, 'szkic');
      router.go('/pokoj/r1');
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(find.text('szkic'), findsNothing);

      router.go('/pokoj/r1/watki');
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(RcComposer),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, 'mój szkic');
      final scrollable = find.descendant(
        of: timeline,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      position.jumpTo(position.pixels + 200);
      await tester.pumpAndSettle();
      final offset = position.pixels;

      router.go('/pokoj/r1');
      await tester.pumpAndSettle();
      expect(find.text('mój szkic'), findsOneWidget);
      expect(tester.state<ScrollableState>(scrollable).position.pixels, offset);
    });

    testWidgets('zmiana pokoju zamyka panel', (tester) async {
      await pump(tester, location: '/pokoj/r1/watki');
      expect(bar, findsOneWidget);
      router.go('/pokoj/r2');
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(
        find.descendant(of: header, matching: find.text('r2')),
        findsOneWidget,
      );
    });

    testWidgets('systemowe „wstecz” najpierw zamyka panel', (tester) async {
      await pump(tester);
      await tap(tester, action('Wątki'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(location(), '/pokoj/r1');
    });

    testWidgets('wąskie okno: panel na całym ekranie, oś ukryta i zachowana', (
      tester,
    ) async {
      await pump(tester, size: _narrow);
      final field = find.descendant(
        of: find.byType(RcComposer),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, 'szkic');
      await tap(tester, action('Opcje'));
      await tap(tester, find.text('Wątki'));
      expect(tester.getSize(bar).width, _narrow.width);
      expect(timelineHidden(tester), isTrue);
      expect(panelFocused(), isTrue);

      // Pierwszy Esc zamyka panel, drugi wraca do listy.
      await escape(tester);
      expect(bar, findsNothing);
      expect(timelineHidden(tester), isFalse);
      expect(find.text('szkic'), findsOneWidget);
      expect(focusLabel(), 'Więcej akcji pokoju');
      await escape(tester);
      expect(find.text('lista pokoi'), findsOneWidget);
    });

    testWidgets('nieprzeczytane wątki na akcji, wzmianka na czerwono', (
      tester,
    ) async {
      final entry = roomEntry();
      deps = RoomPageDeps(
        rooms: [
          entry.copyWith(
            subscription: entry.subscription.copyWith(
              unreadThreads: const ['t1', 't2'],
              unreadThreadMentions: const ['t2'],
            ),
          ),
        ],
      );
      await pump(tester);
      final badge = tester.widget<RcBadge>(
        find.descendant(of: header, matching: find.byType(RcBadge)),
      );
      expect(badge.label, '2');
      expect(badge.variant, RcBadgeVariant.danger);
      expect(
        find.descendant(
          of: header,
          matching: find.bySemanticsLabel(RegExp('2 nieprzeczytane wątki')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('wątki w menu: plakietka na przycisku „Opcje”', (tester) async {
      final entry = roomEntry();
      deps = RoomPageDeps(
        rooms: [
          entry.copyWith(
            subscription: entry.subscription.copyWith(
              unreadThreads: const ['t1', 't2', 't3'],
            ),
          ),
        ],
      );
      await pump(tester, size: _medium);
      expect(action('Wątki'), findsNothing);
      final options = find.ancestor(
        of: find.byType(RcBadge),
        matching: find.byWidgetPredicate(
          (w) => w is RcIconButton && w.semanticLabel == 'Opcje',
        ),
      );
      expect(options, findsOneWidget);
      expect(tester.widget<RcBadge>(find.byType(RcBadge)).label, '3');
    });

    for (final textScale in [1.5, 2.0]) {
      for (final size in [const Size(320, 700), _wide]) {
        testWidgets(
          'skala $textScale, szerokość ${size.width}: panel bez przepełnień',
          (tester) async {
            await pump(
              tester,
              size: size,
              textScale: textScale,
              location: '/pokoj/r1/watki',
            );
            expect(bar, findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
