@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_action_sheet_test.dart' show rcActionSheetGoldenRows;

void main() {
  setUpAll(loadMaterialIcons);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcActionSheet: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_action_sheet',
          theme: goldenTheme(id, profile),
          rows: rcActionSheetGoldenRows,
          states: const [GoldenState.normal],
        );
      });
    }
  }
}
