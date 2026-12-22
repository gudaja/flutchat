@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_tag_test.dart' show rcTagGoldenRows;

void main() {
  goldenMatrixTests('rc_tag', rcTagGoldenRows);

  // Ten sam układ co wycinek wzorce/wiadomosc-tag-roli (160×20, tag od x=44):
  // do porównania kolorów skryptem tool/design/porownaj_wzorzec.py.
  for (final id in ['light', 'dark']) {
    testWidgets('RcTag: wycinek wzorca, $id', (tester) async {
      useFixedView(tester);
      await tester.pumpWidget(
        rcApp(
          RcThemes.byId(id)!,
          Builder(
            builder: (context) {
              final c = RcColors.of(context);
              final t = RcTypography.of(context);
              return RepaintBoundary(
                key: const ValueKey('wzorzec'),
                child: SizedBox(
                  width: 160,
                  height: 20,
                  child: ColoredBox(
                    color: c.surfaceRoom,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Text(
                            'alice',
                            style: t.p2b.copyWith(color: c.fontTitlesLabels),
                          ),
                        ),
                        const Positioned(
                          left: 44,
                          top: 1,
                          child: RcTag(label: 'Owner'),
                        ),
                        Positioned(
                          left: 92,
                          top: 2,
                          child: Text(
                            '9:39 PM',
                            style: t.c1.copyWith(color: c.fontSecondaryInfo),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await expectLater(
        find.byKey(const ValueKey('wzorzec')),
        matchesGoldenFile('../goldens/rc_tag/wzorzec_$id.png'),
      );
    });
  }
}
