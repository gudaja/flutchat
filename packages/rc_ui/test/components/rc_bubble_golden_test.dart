@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_bubble_test.dart' show rcBubbleGoldenRows;

void main() {
  goldenMatrixTests('rc_bubble', rcBubbleGoldenRows);

  // Ten sam układ co wycinek wzorce/separator-dnia (1120×36, linie 1 px na
  // y=18, dymek od x=498): do porównania kolorów skryptem
  // tool/design/porownaj_wzorzec.py.
  for (final id in ['light', 'dark']) {
    testWidgets('RcBubble: wycinek wzorca, $id', (tester) async {
      useFixedView(tester);
      await tester.pumpWidget(
        rcApp(
          RcThemes.byId(id)!,
          Builder(
            builder: (context) => RepaintBoundary(
              key: const ValueKey('wzorzec'),
              child: SizedBox(
                width: 1120,
                height: 36,
                child: ColoredBox(
                  color: RcColors.of(context).surfaceRoom,
                  child: const Stack(
                    children: [
                      Positioned(
                        left: 20,
                        top: 18,
                        width: 469,
                        child: RcDivider(),
                      ),
                      Positioned(
                        left: 498,
                        top: 8,
                        child: RcBubble(label: 'December 22nd, 2026'),
                      ),
                      Positioned(
                        left: 631,
                        top: 18,
                        right: 20,
                        child: RcDivider(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        find.byKey(const ValueKey('wzorzec')),
        matchesGoldenFile('../goldens/rc_bubble/wzorzec_$id.png'),
      );
    });
  }
}
