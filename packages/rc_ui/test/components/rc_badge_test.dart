import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

BoxDecoration _decoration(WidgetTester tester) {
  final boxes = find.descendant(
    of: find.byType(RcBadge),
    matching: find.byWidgetPredicate(
      (w) =>
          (w is Container && w.decoration != null) ||
          (w is DecoratedBox && w.decoration is BoxDecoration),
    ),
  );
  final w = tester.widget(boxes.first);
  return (w is Container ? w.decoration : (w as DecoratedBox).decoration)!
      as BoxDecoration;
}

Color _textColor(WidgetTester tester) =>
    tester.widget<Text>(find.byType(Text)).style!.color!;

void main() {
  group('wymiary (§3.1)', () {
    testWidgets('jedna cyfra: 16×16, pigułka, micro', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcBadge(label: '1')),
      );
      expect(tester.getSize(find.byType(RcBadge)), const Size(16, 16));
      expect(_decoration(tester).borderRadius, BorderRadius.circular(9999));
      final style = tester.widget<Text>(find.byType(Text)).style!;
      expect(style.fontSize, 10);
      expect(style.fontWeight, FontWeight.w700);
    });

    testWidgets('dłuższy tekst: szerszy, padding 2/4', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcBadge(label: '99+')),
      );
      final size = tester.getSize(find.byType(RcBadge));
      expect(size.height, 16);
      expect(size.width, greaterThan(16));
      expect(
        tester.getSize(find.byType(Text)).width + 8,
        moreOrLessEquals(size.width),
      );
    });

    testWidgets('small: kropka 8×8 bez tekstu', (tester) async {
      await tester.pumpWidget(rcApp(RcThemes.light(), const RcBadge.small()));
      expect(tester.getSize(find.byType(RcBadge)), const Size(8, 8));
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('skala tekstu 1,5: rośnie, bez przepełnienia', (tester) async {
      await tester.pumpWidget(
        rcApp(RcThemes.light(), const RcBadge(label: '7'), textScale: 1.5),
      );
      expect(tester.getSize(find.byType(RcBadge)).height, greaterThan(16));
      expect(tester.takeException(), isNull);
    });

    testWidgets('wąskie miejsce: wielokropek zamiast przepełnienia', (
      tester,
    ) async {
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const SizedBox(width: 20, child: RcBadge(label: '1234567')),
          textScale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RcBadge)).width, 20);
    });
  });

  group('warianty → tokeny', () {
    for (final theme in [RcThemes.light(), RcThemes.highContrast()]) {
      testWidgets('${theme.id}: tła badgeLevel1–4, tekst z ról', (
        tester,
      ) async {
        final c = theme.colors;
        final roles = theme.components;
        for (final (variant, background, foreground) in [
          (RcBadgeVariant.secondary, c.badgeLevel1, roles.badgeFont),
          (RcBadgeVariant.primary, c.badgeLevel2, roles.badgeFont),
          (RcBadgeVariant.warning, c.badgeLevel3, roles.badgeWarningFont),
          (RcBadgeVariant.danger, c.badgeLevel4, roles.badgeFont),
        ]) {
          await tester.pumpWidget(
            rcApp(theme, RcBadge(label: '3', variant: variant)),
          );
          expect(_decoration(tester).color, background, reason: '$variant');
          expect(_textColor(tester), foreground, reason: '$variant');
          await tester.pumpWidget(
            rcApp(theme, RcBadge.small(variant: variant)),
          );
          expect(_decoration(tester).color, background, reason: '$variant');
        }
      });
    }

    test('tekst warning w jasnym ma kontrast AA (§4.3)', () {
      final light = RcThemes.light();
      expect(
        contrastRatio(
          light.components.badgeWarningFont,
          light.colors.badgeLevel3,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });
  });

  group('semantyka', () {
    testWidgets('etykieta zastępuje tekst; kropka bez etykiety pominięta', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          const Column(
            children: [
              RcBadge(label: '3', semanticLabel: '3 nieprzeczytane'),
              RcBadge(label: '5'),
              RcBadge.small(),
              RcBadge.small(semanticLabel: 'nowe w wątku'),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('3 nieprzeczytane'), findsOneWidget);
      expect(find.bySemanticsLabel('3'), findsNothing);
      expect(find.bySemanticsLabel('5'), findsOneWidget);
      expect(find.bySemanticsLabel('nowe w wątku'), findsOneWidget);
      final dot = tester.getSemantics(find.byType(RcBadge).at(2));
      expect(dot.label, isNot('nowe w wątku'));
      handle.dispose();
    });
  });

  canaryTest('RcBadge', rcBadgeGoldenRows, states: const [GoldenState.normal]);
}

/// Wiersze siatki golden badge (też dla testu kanarka).
final rcBadgeGoldenRows = [
  for (final v in RcBadgeVariant.values)
    GoldenRow(
      v.name,
      (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          RcBadge(label: '1', variant: v),
          RcBadge(label: '27', variant: v),
          RcBadge(label: '99+', variant: v),
          RcBadge.small(variant: v),
        ],
      ),
    ),
];
