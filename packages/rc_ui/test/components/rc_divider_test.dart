import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';

void main() {
  testWidgets('pozioma: 1 px na całą szerokość, strokeExtraLight', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(RcThemes.dark(), const SizedBox(width: 200, child: RcDivider())),
    );
    expect(tester.getSize(find.byType(RcDivider)), const Size(200, 1));
    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox).last).color,
      rcPaletteDark.strokeExtraLight,
    );
  });

  testWidgets('pionowa: wysokość rodzica albo length', (tester) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const SizedBox(
          height: 40,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [RcDivider.vertical(), RcDivider.vertical(length: 20)],
          ),
        ),
      ),
    );
    final dividers = find.byType(RcDivider);
    expect(tester.getSize(dividers.first), const Size(1, 40));
    expect(tester.getSize(dividers.last), const Size(1, 20));
  });

  testWidgets('grubość się nie skaluje (ramka w px jak w CSS)', (tester) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(metrics: RcMetrics.desktop().scaled(1.5)),
        const SizedBox(width: 100, child: RcDivider()),
      ),
    );
    expect(tester.getSize(find.byType(RcDivider)).height, 1);
  });

  testWidgets('czytnik ekranu pomija linię', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      rcApp(RcThemes.light(), const SizedBox(width: 100, child: RcDivider())),
    );
    expect(find.byType(ExcludeSemantics), findsWidgets);
    expect(
      tester.getSemantics(find.byType(RcDivider)).getSemanticsData().label,
      isEmpty,
    );
    handle.dispose();
  });

  canaryTest(
    'RcDivider',
    rcDividerGoldenRows,
    states: const [GoldenState.normal],
  );
}

/// Wiersze siatki golden separatora (też dla testu kanarka).
final rcDividerGoldenRows = [
  GoldenRow(
    'horizontal',
    (_, _) => const SizedBox(width: 120, child: RcDivider()),
  ),
  GoldenRow('vertical', (_, _) => const RcDivider.vertical(length: 20)),
];
