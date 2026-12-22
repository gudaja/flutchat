@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'rc_toggle_test.dart' show rcToggleGoldenRows;
import 'wzorzec.dart';

void main() {
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcToggle: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_toggle',
          theme: goldenTheme(id, profile),
          rows: rcToggleGoldenRows,
        );
      });
    }
  }

  // Wycinek toggle (52×34): włączony przełącznik na tle okna, 8 px od rogu.
  for (final id in ['light', 'dark']) {
    testWidgets('RcToggle: wycinek wzorca, $id', (tester) async {
      await expectWzorzecGolden(
        tester,
        component: 'rc_toggle',
        id: id,
        size: const Size(52, 34),
        builder: (context) => ColoredBox(
          color: RcColors.of(context).surfaceLight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: Alignment.topLeft,
              child: RcToggle(value: true, onChanged: (_) {}),
            ),
          ),
        ),
      );
    });
  }
}
