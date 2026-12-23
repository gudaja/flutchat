import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

const _listKey = ValueKey('lista');
const _contentKey = ValueKey('treść');

/// Treść z licznikiem: sprawdza, czy stan przetrwał zmianę układu.
class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => count++),
    child: Text('treść $count'),
  );
}

Widget _pane({
  bool open = false,
  VoidCallback? onDismiss,
  Widget list = const SizedBox.expand(key: _listKey),
  Widget content = const _Counter(key: _contentKey),
}) => RcRoomListPane(
  list: list,
  content: content,
  drawerOpen: open,
  onDismiss: onDismiss,
  dismissLabel: 'Zamknij listę',
);

Future<void> _pump(
  WidgetTester tester,
  Widget pane, {
  required Size size,
  RcThemeBundle? theme,
}) async {
  useFixedView(tester, size: size);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(theme ?? RcThemes.light()),
      home: Material(child: pane),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('obok treści (≥ 768)', () {
    for (final (width, expected) in [
      (768.0, 280.0),
      (1599.0, 280.0),
      (1600.0, 320.0),
      (1920.0, 336.0),
    ]) {
      testWidgets('okno $width: lista $expected', (tester) async {
        await _pump(tester, _pane(), size: Size(width, 600));
        expect(tester.getSize(find.byKey(_listKey)).width, expected);
        expect(tester.getTopLeft(find.byKey(_contentKey)).dx, expected);
        expect(
          RcRoomListPane.usesDrawer(tester.element(find.byKey(_listKey))),
          isFalse,
        );
      });
    }

    testWidgets('tło listy z palety nawigacji, bez zasłony', (tester) async {
      await _pump(tester, _pane(), size: const Size(1024, 600));
      final box = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.byKey(_listKey),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, rcPaletteNav.surfaceSidebar);
      expect(decoration.boxShadow, isNull);
      expect(find.bySemanticsLabel('Zamknij listę'), findsNothing);
    });

    testWidgets('skala 1,5 poszerza listę', (tester) async {
      await _pump(
        tester,
        _pane(),
        size: const Size(1024, 600),
        theme: RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
      );
      expect(tester.getSize(find.byKey(_listKey)).width, 420);
    });
  });

  testWidgets('Tab wychodzi z listy obok treści, a w szufladzie krąży', (
    tester,
  ) async {
    useKeyboardFocusHighlight();
    final last = testFocusNode();
    Widget app({required bool drawer}) => MaterialApp(
      theme: buildThemeData(RcThemes.light()),
      home: Material(
        child: Column(
          children: [
            TextButton(onPressed: () {}, child: const Text('menu')),
            Expanded(
              child: _pane(
                open: drawer,
                list: Column(
                  children: [
                    TextButton(onPressed: () {}, child: const Text('pokój 1')),
                    TextButton(
                      focusNode: last,
                      onPressed: () {},
                      child: const Text('pokój 2'),
                    ),
                  ],
                ),
                content: TextButton(
                  onPressed: () {},
                  child: const Text('treść'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    bool focused(String text) =>
        Focus.of(tester.element(find.text(text))).hasPrimaryFocus;

    useFixedView(tester, size: const Size(1024, 600));
    await tester.pumpWidget(app(drawer: false));
    await focus(tester, last);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(focused('treść'), isTrue);

    useFixedView(tester, size: const Size(400, 600));
    await tester.pumpWidget(app(drawer: true));
    await tester.pumpAndSettle();
    await focus(tester, last);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(focused('pokój 1'), isTrue);
  });

  group('szuflada (< 768)', () {
    testWidgets('zamknięta: lista poza drzewem, treść na całej szerokości', (
      tester,
    ) async {
      await _pump(tester, _pane(), size: const Size(400, 600));
      expect(find.byKey(_listKey), findsNothing);
      expect(tester.getTopLeft(find.byKey(_contentKey)).dx, 0);
    });

    testWidgets('otwarta: 280 z cieniem nad zasłoną, treść bez fokusu', (
      tester,
    ) async {
      var dismissed = 0;
      await _pump(
        tester,
        _pane(open: true, onDismiss: () => dismissed++),
        size: const Size(400, 600),
      );
      expect(tester.getRect(find.byKey(_listKey)).left, 0);
      expect(tester.getSize(find.byKey(_listKey)).width, 280);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: find.byKey(_listKey),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.boxShadow, RcThemes.dark().shadows.elevation2);
      final exclude = tester.widget<ExcludeFocus>(
        find
            .ancestor(
              of: find.byKey(_contentKey),
              matching: find.byType(ExcludeFocus),
            )
            .first,
      );
      expect(exclude.excluding, isTrue);

      // Klik w zasłonę obok szuflady zamyka.
      await tester.tapAt(const Offset(350, 300));
      expect(dismissed, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(dismissed, 2);
    });

    testWidgets('okno 320: szuflada 280 i pas zasłony', (tester) async {
      await _pump(tester, _pane(open: true), size: const Size(320, 600));
      expect(tester.getSize(find.byKey(_listKey)).width, 280);
      expect(tester.takeException(), isNull);
    });

    testWidgets('otwarcie i zamknięcie z animacją', (tester) async {
      await _pump(tester, _pane(), size: const Size(400, 600));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          home: Material(child: _pane(open: true)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      final middle = tester.getRect(find.byKey(_listKey)).left;
      expect(middle, inExclusiveRange(-280, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(_listKey)).left, 0);
    });

    testWidgets('po zamknięciu Esc fokus wraca na ekran', (tester) async {
      useKeyboardFocusHighlight();
      final back = testFocusNode();
      var open = false;
      useFixedView(tester, size: const Size(400, 600));
      // Jak w aplikacji: „wstecz” w pokoju (własny nawigator treści) zamienia
      // stronę i otwiera szufladę, więc fokus nie ma dokąd wrócić.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          home: Material(
            child: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  TextButton(onPressed: () {}, child: const Text('menu')),
                  Expanded(
                    child: _pane(
                      open: open,
                      onDismiss: () => setState(() => open = false),
                      list: TextButton(
                        onPressed: () {},
                        child: const Text('pokój'),
                      ),
                      content: Navigator(
                        pages: [
                          MaterialPage<void>(
                            key: ValueKey(open),
                            child: open
                                ? const SizedBox.expand()
                                : TextButton(
                                    focusNode: back,
                                    onPressed: () =>
                                        setState(() => open = true),
                                    child: const Text('wstecz'),
                                  ),
                          ),
                        ],
                        onDidRemovePage: (_) {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await focus(tester, back);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('pokój'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('pokój'), findsNothing);
      // Fokus na pierwszym elemencie ekranu, nie w pustym zakresie trasy.
      expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()));
      expect(
        Focus.of(tester.element(find.text('menu'))).hasPrimaryFocus,
        isTrue,
      );
    });

    testWidgets('semantyka: zasłona to przycisk zamknięcia', (tester) async {
      final handle = tester.ensureSemantics();
      var dismissed = 0;
      await _pump(
        tester,
        _pane(open: true, onDismiss: () => dismissed++),
        size: const Size(400, 600),
      );
      final scrim = find.bySemanticsLabel('Zamknij listę');
      expect(scrim, findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('Zamknij listę'));
      expect(dismissed, 1);
      // Treść pod zasłoną nie istnieje dla czytnika.
      expect(find.bySemanticsLabel('treść 0'), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('zmiana szerokości okna zachowuje stan treści', (tester) async {
    await _pump(tester, _pane(), size: const Size(1024, 600));
    await tester.tap(find.text('treść 0'));
    await tester.pump();
    tester.view.physicalSize = const Size(400, 600);
    await tester.pumpAndSettle();
    expect(find.text('treść 1'), findsOneWidget);
    tester.view.physicalSize = const Size(1024, 600);
    await tester.pumpAndSettle();
    expect(find.text('treść 1'), findsOneWidget);
  });

  canaryTest(
    'RcRoomListPane',
    rcRoomListPaneGoldenRows,
    states: const [GoldenState.normal],
  );
}

Widget _scene(Size size, {bool open = false}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(size: size),
    child: SizedBox.fromSize(
      size: Size(size.width, 160),
      child: RcRoomListPane(
        drawerOpen: open,
        list: Column(
          children: [
            const RcRoomGroupHeader(title: 'Kanały'),
            RcRoomTile(
              title: 'general',
              onTap: () {},
              icon: RcIcons.hash,
              avatarName: 'general',
              selected: true,
            ),
            RcRoomTile(
              title: 'random',
              onTap: () {},
              icon: RcIcons.hash,
              avatarName: 'random',
              unread: true,
              badge: '2',
            ),
          ],
        ),
        content: Builder(
          builder: (context) => ColoredBox(
            color: RcColors.of(context).surfaceRoom,
            child: Center(
              child: Text(
                'Treść',
                style: RcTypography.of(context).p2
                    .copyWith(color: RcColors.of(context).fontDefault),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

/// Wiersze siatki golden układu: obok treści i szuflada (otwarta).
final rcRoomListPaneGoldenRows = [
  GoldenRow('obok treści', (s, node) => _scene(const Size(800, 160))),
  GoldenRow('szuflada', (s, node) => _scene(const Size(400, 160), open: true)),
];
