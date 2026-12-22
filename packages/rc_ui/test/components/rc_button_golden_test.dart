@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'rc_button_test.dart' show rcButtonGoldenRows;

void main() {
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcButton: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_button',
          theme: goldenTheme(id, profile),
          rows: rcButtonGoldenRows,
        );
      });
    }
  }

  // Ten sam układ co wycinek wzorce/przyciski-primary-secondary (190×60, tło
  // modala): do porównania kolorów skryptem tool/design/porownaj_wzorzec.py.
  for (final id in ['light', 'dark']) {
    testWidgets('RcButton: wycinek wzorca, $id', (tester) async {
      useFixedView(tester);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildThemeData(RcThemes.byId(id)!),
          home: Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) => RepaintBoundary(
                key: const ValueKey('wzorzec'),
                child: SizedBox(
                  width: 190,
                  height: 60,
                  child: ColoredBox(
                    color: RcColors.of(context).surfaceLight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        RcButton(
                          onPressed: () {},
                          variant: RcButtonVariant.secondary,
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        RcButton(onPressed: () {}, child: const Text('Create')),
                        // Prawy margines jak na wycinku: przyciski w tych samych
                        // kolumnach pikseli co we wzorcu.
                        const SizedBox(width: 11),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        find.byKey(const ValueKey('wzorzec')),
        matchesGoldenFile('../goldens/rc_button/wzorzec_$id.png'),
      );
    });
  }
}
