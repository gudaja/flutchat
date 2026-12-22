@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'rc_tooltip_test.dart' show rcTooltipGoldenRows;

void main() {
  // Dymek wygląda tak samo w obu profilach: golden tylko desktop.
  for (final id in goldenThemeIds) {
    testWidgets('RcTooltip: $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_tooltip',
        theme: goldenTheme(id, RcInputProfile.desktop),
        rows: rcTooltipGoldenRows,
        states: const [GoldenState.normal],
      );
    });
  }
}
