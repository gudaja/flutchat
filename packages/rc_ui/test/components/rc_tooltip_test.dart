import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

Future<void> _pump(
  WidgetTester tester, {
  FocusNode? node,
  String message = 'Szukaj wiadomości',
  RcMetrics? metrics,
}) async {
  useFixedView(tester, size: const Size(400, 300));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(RcThemes.light(metrics: metrics)),
      themeAnimationDuration: Duration.zero,
      home: Center(
        child: RcTooltip(
          message: message,
          child: RcButton(
            focusNode: node,
            onPressed: () {},
            child: const Text('Q'),
          ),
        ),
      ),
    ),
  );
}

Finder get _bubble => find.byType(RcTooltipBubble);

void main() {
  testWidgets('najechanie myszą pokazuje dymek po opóźnieniu pod elementem', (
    tester,
  ) async {
    await _pump(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(RcButton)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_bubble, findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(_bubble, findsOneWidget);
    final button = tester.getRect(find.byType(RcButton));
    final bubble = tester.getRect(_bubble);
    expect(bubble.top, button.bottom + 4);
    expect(bubble.center.dx, closeTo(button.center.dx, 0.5));

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(_bubble, findsNothing);
  });

  testWidgets('fokus z klawiatury pokazuje dymek, Esc go chowa', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await _pump(tester, node: node);
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(_bubble, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);

    node.requestFocus();
    node.unfocus();
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);
  });

  testWidgets('dotyk: przytrzymanie pokazuje dymek', (tester) async {
    await _pump(tester, metrics: RcMetrics.touch());
    await tester.longPress(find.byType(RcButton));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_bubble, findsOneWidget);
  });

  testWidgets('semantyka: podpowiedź przy elemencie', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    final data = tester.getSemantics(find.byType(RcButton)).getSemanticsData();
    expect(data.tooltip, 'Szukaj wiadomości');
    handle.dispose();
  });

  testWidgets('wygląd: surfaceDark, c1 fontWhite, padding 4/8, promień 4', (
    tester,
  ) async {
    useFixedView(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.dark()),
        home: const Center(child: RcTooltipBubble(message: 'Pomoc')),
      ),
    );
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: _bubble, matching: find.byType(DecoratedBox)),
    );
    final d = box.decoration as BoxDecoration;
    expect(d.color, rcPaletteDark.surfaceDark);
    expect(d.borderRadius, BorderRadius.circular(4));
    final style = tester
        .widget<DefaultTextStyle>(
          find
              .descendant(of: _bubble, matching: find.byType(DefaultTextStyle))
              .first,
        )
        .style;
    expect(style.color, rcPaletteDark.fontWhite);
    expect(style.fontSize, 12);
    expect(
      tester.getSize(_bubble).height,
      16 + 2 * 4,
      reason: 'linia c1 16 i padding 4',
    );
  });

  testWidgets('długi tekst zawija się w 240 i mieści na ekranie', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final node = FocusNode();
    addTearDown(node.dispose);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await _pump(
      tester,
      node: node,
      message: List.filled(10, 'długa podpowiedź').join(' '),
    );
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final bubble = tester.getRect(_bubble);
    expect(bubble.width, lessThanOrEqualTo(240));
    expect(
      const Rect.fromLTWH(0, 0, 400, 300).contains(bubble.topLeft),
      isTrue,
    );
    expect(bubble.bottom, lessThanOrEqualTo(300));
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcTooltipGoldenRows,
      states: const [GoldenState.normal],
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcTooltipGoldenRows,
      states: const [GoldenState.normal],
    );
    expect(fixed, isEmpty);
  });
}

/// Dymki krótki i zawinięty (też dla testu kanarka).
final rcTooltipGoldenRows = [
  GoldenRow('krótki', (_, _) => const RcTooltipBubble(message: 'Szukaj')),
  GoldenRow(
    'długi',
    (_, _) => const RcTooltipBubble(
      message: 'Wiadomości z tego kanału są widoczne dla wszystkich członków zespołu',
    ),
  ),
];
