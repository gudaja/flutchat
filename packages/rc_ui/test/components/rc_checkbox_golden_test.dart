@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'rc_checkbox_test.dart' show rcCheckboxGoldenRows;

void main() {
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcCheckbox: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_checkbox',
          theme: goldenTheme(id, profile),
          rows: rcCheckboxGoldenRows,
        );
      });
    }
  }
}
