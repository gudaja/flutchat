@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_text_field_test.dart'
    show rcFieldGoldenStates, rcTextFieldGoldenRows;
import 'wzorzec.dart';

void main() {
  setUpAll(loadMaterialIcons);

  // Pole wygląda tak samo w obu profilach: golden tylko desktop.
  for (final id in goldenThemeIds) {
    testWidgets('RcTextField: $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_text_field',
        theme: goldenTheme(id, RcInputProfile.desktop),
        rows: rcTextFieldGoldenRows,
        states: rcFieldGoldenStates,
      );
    });
  }

  // Wycinek pole-tekstowe-fokus (580×95): etykieta, pole z fokusem i opis.
  for (final id in ['light', 'dark']) {
    testWidgets('RcTextField: wycinek wzorca, $id', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await expectWzorzecGolden(
        tester,
        component: 'rc_text_field',
        id: id,
        size: const Size(580, 95),
        builder: (context) => ColoredBox(
          color: RcColors.of(context).surfaceLight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
            child: RcTextField(
              focusNode: node,
              label: 'Name',
              isRequired: true,
              description: 'No spaces or special characters',
              trailing: const Icon(RcIcons.hashtag),
            ),
          ),
        ),
        interact: () async {
          node.requestFocus();
          await tester.pump();
        },
      );
    });
  }
}
