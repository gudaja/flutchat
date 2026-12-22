@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_search_field_test.dart' show rcSearchFieldGoldenRows;
import 'rc_text_field_test.dart' show rcFieldGoldenStates;

void main() {
  setUpAll(loadMaterialIcons);

  // Pole wygląda tak samo w obu profilach: golden tylko desktop.
  for (final id in goldenThemeIds) {
    testWidgets('RcSearchField: $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_search_field',
        theme: goldenTheme(id, RcInputProfile.desktop),
        rows: rcSearchFieldGoldenRows,
        states: rcFieldGoldenStates,
      );
    });
  }
}
