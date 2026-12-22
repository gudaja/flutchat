import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

Container _box(WidgetTester tester) => tester.widget<Container>(
  find.descendant(of: find.byType(RcBubble), matching: find.byType(Container)),
);

BoxDecoration _decoration(WidgetTester tester) =>
    _box(tester).decoration! as BoxDecoration;

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('wys. 20, padding 2/8, pigułka, c2', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcBubble(label: 'December 22nd, 2026')),
      );
      final bubble = tester.getRect(find.byType(RcBubble));
      expect(bubble.height, 20);
      expect(
        _box(tester).padding,
        const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
      );
      expect(
        tester.getSize(find.byType(Text)).width + 16,
        moreOrLessEquals(bubble.width),
      );
      expect(tester.getCenter(find.byType(Text)).dy, bubble.center.dy);
      expect(_decoration(tester).borderRadius, BorderRadius.circular(9999));
      final style = tester.widget<Text>(find.byType(Text)).style!;
      expect((style.fontSize, style.fontWeight), (12, FontWeight.w700));
    });

    testWidgets('wąsko i skala 1,5: wielokropek, bez przepełnienia', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const SizedBox(
            width: 70,
            child: RcBubble(label: 'Wednesday, December 22nd, 2026'),
          ),
          textScale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RcBubble)).width, 70);
      expect(tester.getSize(find.byType(RcBubble)).height, greaterThan(20));
    });
  });

  testWidgets('kolory secondary (próbka: light #e4e7ea/#1f2329)', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(RcThemes.light(), const RcBubble(label: 'x')),
    );
    expect(_decoration(tester).color, rcPaletteLight.secondary.background);
    expect(
      tester.widget<Text>(find.byType(Text)).style!.color,
      rcPaletteLight.secondary.font,
    );
  });

  testWidgets('klikalny: hover, wciśnięcie, fokus, Enter', (tester) async {
    useKeyboardFocusHighlight();
    var taps = 0;
    final node = testFocusNode();
    await tester.pumpWidget(
      rcApp(
        RcThemes.dark(),
        RcBubble(label: 'Nowe', onPressed: () => taps++, focusNode: node),
      ),
    );
    final v = rcPaletteDark.secondary;
    final size = tester.getSize(find.byType(RcBubble));
    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(RcBubble)));
    await tester.pump();
    expect(_decoration(tester).color, v.backgroundHover);
    await mouse.down(tester.getCenter(find.byType(RcBubble)));
    await tester.pump();
    expect(_decoration(tester).color, v.backgroundPress);
    await mouse.up();
    await mouse.moveTo(const Offset(600, 600));
    await focus(tester, node);
    expect(
      _decoration(tester).boxShadow!.single.color,
      rcPaletteDark.shadowHighlight,
    );
    expect(tester.getSize(find.byType(RcBubble)), size);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(taps, 2);
  });

  testWidgets('semantyka: tekst albo semanticLabel', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const Column(
          children: [
            RcBubble(label: 'Dziś'),
            RcBubble(label: '22.12', semanticLabel: '22 grudnia'),
          ],
        ),
      ),
    );
    expect(find.bySemanticsLabel('Dziś'), findsOneWidget);
    expect(find.bySemanticsLabel('22 grudnia'), findsOneWidget);
    expect(find.bySemanticsLabel('22.12'), findsNothing);
    handle.dispose();
  });

  canaryTest('RcBubble', rcBubbleGoldenRows);
}

/// Wiersze siatki golden dymka (też dla testu kanarka).
final rcBubbleGoldenRows = [
  for (final (name, label) in [
    ('krótki', 'Dziś'),
    ('data', 'December 22nd, 2026'),
  ])
    GoldenRow(
      name,
      (s, node) => RcBubble(
        label: label,
        onPressed: s == GoldenState.disabled ? null : () {},
        focusNode: node,
      ),
    ),
];
