import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

Container _box(WidgetTester tester) => tester.widget<Container>(
  find.descendant(of: find.byType(RcTag), matching: find.byType(Container)),
);

BoxDecoration _decoration(WidgetTester tester) =>
    _box(tester).decoration! as BoxDecoration;

TextStyle _style(WidgetTester tester) =>
    tester.widget<Text>(find.byType(Text)).style!;

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('wys. 18, padding 2/4, micro, tekst na środku', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcTag(label: 'Owner')),
      );
      final tag = tester.getRect(find.byType(RcTag));
      expect(tag.height, 18);
      expect(
        _box(tester).padding,
        const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      );
      expect(tester.getCenter(find.byType(Text)).dy, tag.center.dy);
      expect(
        tester.getSize(find.byType(Text)).width + 8,
        moreOrLessEquals(tag.width),
      );
      expect(_style(tester).fontSize, 10);
      expect(_style(tester).fontWeight, FontWeight.w700);
      // Promień 2 jak w §3.1; wycinek wiadomosc-tag-roli ma w rogu tylko
      // dwa piksele wygładzenia, czyli też 2.
      expect(_decoration(tester).borderRadius, BorderRadius.circular(2));
    });

    testWidgets('długi tekst w wąskim miejscu: wielokropek', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const SizedBox(
            width: 60,
            child: Row(
              children: [
                Flexible(child: RcTag(label: 'Bardzo długa nazwa roli')),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RcTag)).width, 60);
    });

    testWidgets('skala tekstu 1,5: rośnie bez przepełnienia', (tester) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const SizedBox(width: 80, child: RcTag(label: 'Moderator')),
          textScale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RcTag)).height, greaterThan(18));
    });
  });

  testWidgets('warianty → tokeny', (tester) async {
    const c = rcPaletteLight;
    for (final (variant, background, foreground) in [
      (RcTagVariant.standard, c.secondary.background, c.secondary.font),
      (RcTagVariant.primary, c.statusBackgroundInfo, c.statusFontOnInfo),
      (RcTagVariant.secondary, c.secondary.background, c.statusFontOnInfo),
      (RcTagVariant.danger, c.statusBackgroundDanger, c.statusFontOnDanger),
      (RcTagVariant.warning, c.statusBackgroundWarning, c.statusFontOnWarning),
      (RcTagVariant.featured, c.surfaceFeatured, c.primary.font),
      (RcTagVariant.disabled, c.surfaceNeutral, c.fontSecondaryInfo),
    ]) {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), RcTag(label: 'x', variant: variant)),
      );
      expect(_decoration(tester).color, background, reason: '$variant');
      expect(_style(tester).color, foreground, reason: '$variant');
    }
  });

  group('klikalny', () {
    testWidgets('hover, wciśnięcie, fokus bez zmiany wymiarów, Enter', (
      tester,
    ) async {
      useKeyboardFocusHighlight();
      var taps = 0;
      final node = testFocusNode();
      await tester.pumpWidget(
        rcApp(
          RcThemes.dark(),
          RcTag(label: 'Owner', onPressed: () => taps++, focusNode: node),
        ),
      );
      final v = rcPaletteDark.secondary;
      final size = tester.getSize(find.byType(RcTag));
      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(find.byType(RcTag)));
      await tester.pump();
      expect(_decoration(tester).color, v.backgroundHover);
      await mouse.down(tester.getCenter(find.byType(RcTag)));
      await tester.pump();
      expect(_decoration(tester).color, v.backgroundPress);
      await mouse.up();
      expect(taps, 1);
      await mouse.moveTo(const Offset(600, 600));
      await focus(tester, node);
      final ring = _decoration(tester).boxShadow!.single;
      expect(ring.color, rcPaletteDark.shadowHighlight);
      final border =
          (_box(tester).foregroundDecoration! as BoxDecoration).border!
              as Border;
      expect(border.top.color, rcPaletteDark.strokeHighlight);
      expect(tester.getSize(find.byType(RcTag)), size);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 2);
    });

    testWidgets('niekliknięty nie jest przyciskiem ani celem fokusu', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcTag(label: 'Owner')),
      );
      expect(find.byType(RcTapTarget), findsNothing);
      expect(
        tester.getSemantics(find.byType(RcTag)),
        matchesSemantics(label: 'Owner'),
      );
      handle.dispose();
    });

    testWidgets('semanticLabel zastępuje tekst', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          RcTag(
            label: 'Owner',
            semanticLabel: 'Rola: właściciel',
            onPressed: () {},
          ),
        ),
      );
      expect(find.bySemanticsLabel('Rola: właściciel'), findsOneWidget);
      handle.dispose();
    });
  });

  canaryTest('RcTag', rcTagGoldenRows);
}

/// Wiersze siatki golden tagu (też dla testu kanarka).
final rcTagGoldenRows = [
  for (final v in RcTagVariant.values)
    GoldenRow(
      v.name,
      (s, node) => RcTag(
        label: 'Owner',
        variant: v,
        onPressed: s == GoldenState.disabled ? null : () {},
        focusNode: node,
      ),
    ),
];
