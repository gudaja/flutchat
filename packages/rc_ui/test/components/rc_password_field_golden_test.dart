@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_password_field_test.dart' show rcPasswordFieldGoldenRows;
import 'rc_text_field_test.dart' show rcFieldGoldenStates;

void main() {
  setUpAll(loadMaterialIcons);

  // Pole wygląda tak samo w obu profilach: golden tylko desktop.
  for (final id in goldenThemeIds) {
    testWidgets('RcPasswordField: $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_password_field',
        theme: goldenTheme(id, RcInputProfile.desktop),
        rows: rcPasswordFieldGoldenRows,
        states: rcFieldGoldenStates,
      );
    });
  }
}
