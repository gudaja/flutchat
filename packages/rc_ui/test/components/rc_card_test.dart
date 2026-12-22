import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildThemeData(RcThemes.light()),
  themeAnimationDuration: Duration.zero,
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: 347, child: child),
  ),
);

Finder get _box => find
    .descendant(of: find.byType(RcCard), matching: find.byType(Container))
    .first;

BoxDecoration _decoration(WidgetTester tester) =>
    tester.widget<Container>(_box).decoration! as BoxDecoration;

RcCard _homeCard({VoidCallback? onPressed, FocusNode? node}) => RcCard(
  onPressed: onPressed,
  focusNode: node,
  title: const Text('Utwórz kanały'),
  body: const Text(
    'Utwórz kanał publiczny, do którego dołączą nowi członkowie.',
  ),
  footer: RcButton(
    variant: RcButtonVariant.secondary,
    size: RcButtonSize.medium,
    onPressed: () {},
    child: const Text('Utwórz kanał'),
  ),
);

void main() {
  testWidgets('padding 20, części co 24, tło surfaceLight, promień 4', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_homeCard()));
    final card = tester.getRect(find.byType(RcCard));
    final title = tester.getRect(find.text('Utwórz kanały'));
    final body = tester.getRect(find.textContaining('kanał publiczny'));
    final button = tester.getRect(find.byType(RcButton));
    expect(title.topLeft - card.topLeft, const Offset(20, 20));
    expect(body.top - title.bottom, 24);
    expect(button.top - body.bottom, 24);
    expect(card.bottom - button.bottom, 20);
    // Jak wzorzec karta-home: 184 przy dwóch liniach treści.
    expect(card.height, 184);
    expect(_decoration(tester).color, rcPaletteLight.surfaceLight);
    expect(_decoration(tester).borderRadius, BorderRadius.circular(4));
    final titleStyle = tester.widget<DefaultTextStyle>(
      find
          .ancestor(
            of: find.text('Utwórz kanały'),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    );
    expect(titleStyle.style.fontSize, 16);
    expect(titleStyle.style.color, rcPaletteLight.fontTitlesLabels);
  });

  testWidgets('karta bez onPressed nie jest przyciskiem', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_homeCard()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getTopLeft(find.byType(RcCard)) + const Offset(5, 5),
    );
    await tester.pump();
    expect(_decoration(tester).color, rcPaletteLight.surfaceLight);
    expect(find.bySemanticsLabel('Utwórz kanały'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.text('Utwórz kanały'))
          .getSemanticsData()
          .flagsCollection
          .isHeader,
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('klikalna: jeden przycisk z treścią, bez flagi nagłówka', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        RcCard(
          onPressed: () {},
          title: const Text('Utwórz kanały'),
          body: const Text('Kanał publiczny.'),
        ),
      ),
    );
    final data = tester.getSemantics(find.byType(RcCard)).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.label, contains('Utwórz kanały'));
    expect(data.label, contains('Kanał publiczny.'));
    // Tytuł scala się z przyciskiem: nagłówkiem byłaby cała karta.
    expect(data.flagsCollection.isHeader, isFalse);
    handle.dispose();
  });

  testWidgets('klikalna: hover, fokus, dotknięcie i Enter', (tester) async {
    var taps = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.pumpWidget(
      _app(_homeCard(onPressed: () => taps++, node: node)),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final corner = tester.getTopLeft(find.byType(RcCard)) + const Offset(5, 5);
    await mouse.moveTo(corner);
    await tester.pump();
    expect(_decoration(tester).color, rcPaletteLight.surfaceHover);
    await tester.tapAt(corner);
    expect(taps, 1);

    node.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(
      _decoration(tester).boxShadow!.single.color,
      rcPaletteLight.shadowHighlight,
    );
    final ring =
        tester.widget<Container>(_box).foregroundDecoration! as BoxDecoration;
    expect((ring.border! as Border).top.color, rcPaletteLight.strokeHighlight);
    // Ramka fokusu nie przesuwa treści.
    expect(
      tester.getTopLeft(find.text('Utwórz kanały')) -
          tester.getTopLeft(find.byType(RcCard)),
      const Offset(20, 20),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 2);
  });

  testWidgets('skala 1,5 na wąskiej karcie: bez przepełnienia', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: SingleChildScrollView(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 160, child: _homeCard()),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('kanarek: na ekranie tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rcCardGoldenRows,
      states: rcCardGoldenStates,
      background: (c) => c.surfaceTint,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rcCardGoldenRows,
      states: rcCardGoldenStates,
    );
    expect(fixed, isEmpty);
  });
}

/// Wciśnięcie karty nie ma osobnego wyglądu.
const rcCardGoldenStates = [
  GoldenState.normal,
  GoldenState.hover,
  GoldenState.focus,
];

/// Karta statyczna i klikalna (też dla testu kanarka).
final rcCardGoldenRows = [
  for (final clickable in [false, true])
    GoldenRow(
      clickable ? 'klikalna' : 'statyczna',
      (s, node) => SizedBox(
        width: 260,
        child: RcCard(
          focusNode: node,
          onPressed: clickable ? () {} : null,
          title: const Text('Utwórz kanały'),
          body: const Text('Kanał publiczny dla nowych członków.'),
          footer: clickable
              ? null
              : RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: () {},
                  child: const Text('Utwórz kanał'),
                ),
        ),
      ),
    ),
];
