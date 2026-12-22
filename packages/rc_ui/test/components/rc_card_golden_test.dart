@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'rc_card_test.dart' show rcCardGoldenRows, rcCardGoldenStates;
import 'wzorzec.dart';

void main() {
  // Karta wygląda tak samo w obu profilach: golden tylko desktop.
  for (final id in goldenThemeIds) {
    testWidgets('RcCard: $id', (tester) async {
      await expectGoldenMatrix(
        tester,
        component: 'rc_card',
        theme: goldenTheme(id, RcInputProfile.desktop),
        rows: rcCardGoldenRows,
        states: rcCardGoldenStates,
        background: (c) => c.surfaceTint,
      );
    });
  }

  // Wycinek karta-home (355×192): karta 347×184 na tle strony, 4 px od rogu.
  for (final id in ['light', 'dark']) {
    testWidgets('RcCard: wycinek wzorca, $id', (tester) async {
      await expectWzorzecGolden(
        tester,
        component: 'rc_card',
        id: id,
        size: const Size(355, 192),
        builder: (context) => ColoredBox(
          color: RcColors.of(context).surfaceTint,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 347,
                child: RcCard(
                  title: const Text('Create channels'),
                  body: const Text(
                    'Create a public channel that new workspace members can '
                    'join.',
                  ),
                  footer: RcButton(
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.medium,
                    onPressed: () {},
                    child: const Text('Create channel'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
