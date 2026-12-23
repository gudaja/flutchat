@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_contextual_bar_test.dart' show rcContextualBarGoldenRows;
import 'wzorzec.dart';

void main() {
  goldenMatrixTests(
    'rc_contextual_bar',
    rcContextualBarGoldenRows,
    states: const [GoldenState.normal],
  );

  // Wycinek panel-kontekstowy (384×212): 4 px osi, potem panel wątku.
  for (final id in ['light', 'dark']) {
    testWidgets('RcContextualBar: wycinek wzorca, $id', (tester) async {
      await expectWzorzecGolden(
        tester,
        component: 'rc_contextual_bar',
        id: id,
        size: const Size(384, 212),
        builder: (context) => Material(
          color: RcColors.of(context).surfaceRoom,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: RcMetrics.of(context).spacing(4),
            ),
            child: RcContextualBar(
              title: 'Wątek startowy',
              onBack: () {},
              backLabel: 'Wstecz',
              onClose: () {},
              closeLabel: 'Zamknij',
              actions: [
                RcIconButton(
                  icon: RcIcons.bell,
                  semanticLabel: 'Obserwuj',
                  onPressed: () {},
                ),
              ],
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
    });
  }
}
