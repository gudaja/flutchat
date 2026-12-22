import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_menu_test.dart' show rcMenuSampleSections;

class _Screen extends StatelessWidget {
  const _Screen({required this.results, this.node, this.lines = 3});

  final List<String?> results;
  final FocusNode? node;
  final int lines;

  @override
  Widget build(BuildContext context) => Center(
    child: RcButton(
      focusNode: node,
      onPressed: () async => results.add(
        await showRcActionSheet<String>(
          context: context,
          semanticLabel: 'Akcje',
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < lines; i++)
                RcButton(
                  onPressed: () => Navigator.pop(context, 'wynik $i'),
                  child: Text('Akcja $i'),
                ),
            ],
          ),
        ),
      ),
      child: const Text('Otwórz'),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  RcMetrics? metrics,
  Size size = const Size(390, 844),
}) async {
  useFixedView(tester, size: size);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(RcThemes.light(metrics: metrics)),
      themeAnimationDuration: Duration.zero,
      home: Scaffold(body: screen),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Otwórz'));
  await tester.pumpAndSettle();
}

// Nowa, zmienna lista na każde wywołanie: ekran dopisuje do niej wyniki.
List<String?> _results() => <String?>[];

void main() {
  setUpAll(loadMaterialIcons);

  testWidgets('od dołu, na całą szerokość; wynik z Navigator.pop', (
    tester,
  ) async {
    final results = <String?>[];
    await _pump(tester, _Screen(results: results));
    await _open(tester);
    final sheet = tester.getRect(find.byType(RcActionSheet));
    expect(sheet.bottom, 844);
    expect(sheet.left, 0);
    expect(sheet.width, 390);
    await tester.tap(find.text('Akcja 1'));
    await tester.pumpAndSettle();
    expect(results, ['wynik 1']);
  });

  testWidgets('wygląd: surfaceLight, górne rogi 8, ramka i cień', (
    tester,
  ) async {
    await _pump(tester, _Screen(results: _results()));
    await _open(tester);
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(RcActionSheet),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final d = box.decoration as BoxDecoration;
    expect(d.color, rcPaletteLight.surfaceLight);
    expect(
      d.borderRadius,
      const BorderRadius.vertical(top: Radius.circular(8)),
    );
    expect(
      (d.border! as Border).top.color,
      rcPaletteLight.shadowElevationBorder,
    );
    expect(d.boxShadow, RcShadows.fromColors(rcPaletteLight).elevation2);
    // Zasłona w kolorze surfaceOverlay.
    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, rcPaletteLight.surfaceOverlay);
  });

  testWidgets('uchwyt 28 tylko na dotyku, na desktopie odstęp 8', (
    tester,
  ) async {
    double contentTop() {
      final sheet = tester.getRect(find.byType(RcActionSheet));
      final first = find.descendant(
        of: find.byType(RcActionSheet),
        matching: find.byType(RcButton),
      );
      return tester.getTopLeft(first.first).dy - sheet.top;
    }

    await _pump(tester, _Screen(results: _results()));
    await _open(tester);
    // Ramka 1 nad treścią.
    expect(contentTop(), 1 + 8);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await _pump(
      tester,
      _Screen(results: _results()),
      metrics: RcMetrics.touch(),
    );
    await _open(tester);
    expect(contentTop(), 1 + 28);
  });

  testWidgets('zasłona, Esc i przeciągnięcie w dół zamykają', (tester) async {
    final results = <String?>[];
    final node = FocusNode();
    addTearDown(node.dispose);
    await _pump(tester, _Screen(results: results, node: node));
    await _open(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(RcActionSheet), findsNothing);

    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(RcActionSheet), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(RcActionSheet), findsNothing);
    expect(node.hasPrimaryFocus, isTrue, reason: 'fokus wraca do przycisku');

    await _open(tester);
    await tester.drag(find.byType(RcActionSheet), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(RcActionSheet), findsNothing);
    expect(results, [null, null, null]);
  });

  testWidgets('wysoka treść przewija się, pasek górny zostaje widoczny', (
    tester,
  ) async {
    await _pump(tester, _Screen(results: _results(), lines: 60));
    await _open(tester);
    expect(tester.takeException(), isNull);
    final sheet = tester.getRect(find.byType(RcActionSheet));
    expect(sheet.top, greaterThanOrEqualTo(45));
    await tester.scrollUntilVisible(
      find.text('Akcja 59'),
      200,
      scrollable: find.descendant(
        of: find.byType(RcActionSheet),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Akcja 59').hitTestable(), findsOneWidget);
  });

  testWidgets('semantyka: nazwany obszar z treścią', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _Screen(results: _results()));
    await _open(tester);
    final data = tester
        .getSemantics(find.byType(RcActionSheet))
        .getSemanticsData();
    expect(data.label, 'Akcje');
    expect(data.flagsCollection.scopesRoute, isTrue);
    expect(data.flagsCollection.namesRoute, isTrue);
    handle.dispose();
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcActionSheetGoldenRows,
      states: const [GoldenState.normal],
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcActionSheetGoldenRows,
      states: const [GoldenState.normal],
    );
    expect(fixed, isEmpty);
  });
}

/// Arkusz z menu akcji na szerokość telefonu (też dla testu kanarka).
final rcActionSheetGoldenRows = [
  GoldenRow(
    'menu',
    (s, node) => SizedBox(
      width: 360,
      child: RcActionSheet(
        child: RcMenuList<String>(
          sections: rcMenuSampleSections,
          autofocus: false,
          onSelected: (_) {},
        ),
      ),
    ),
  ),
];
