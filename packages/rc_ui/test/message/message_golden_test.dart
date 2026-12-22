@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart';

void main() {
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      final theme = goldenTheme(id, profile);
      final suffix = '$id, ${profile.name}';

      for (final (component, fixtures) in [
        ('rc_message_body', goldenInlineFixtures),
        ('rc_message_body_bloki', goldenBlockFixtures),
      ]) {
        testWidgets('$component: $suffix', (tester) async {
          await expectGoldenMatrix(
            tester,
            component: component,
            theme: theme,
            rows: messageBodyGoldenRows(fixtures),
            states: const [GoldenState.normal, GoldenState.hover],
          );
        });
      }

      testWidgets('RcReactionChip: $suffix', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_reaction_chip',
          theme: theme,
          rows: reactionGoldenRows,
        );
      });

      testWidgets('RcLinkPreviewCard: $suffix', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_link_preview_card',
          theme: theme,
          rows: linkPreviewGoldenRows,
          states: const [
            GoldenState.normal,
            GoldenState.hover,
            GoldenState.focus,
            GoldenState.disabled,
          ],
        );
      });

      testWidgets('RcThreadSummaryRow: $suffix', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_thread_summary_row',
          theme: theme,
          rows: threadSummaryGoldenRows,
          states: const [
            GoldenState.normal,
            GoldenState.focus,
            GoldenState.disabled,
          ],
        );
      });
    }
  }

  // Ten sam układ co wycinek wzorce/reakcja (60×32): do porównania kolorów
  // skryptem tool/design/porownaj_wzorzec.py.
  for (final id in ['light', 'dark']) {
    Future<void> crop(
      WidgetTester tester,
      String file,
      Size size,
      EdgeInsets padding,
      Widget child,
    ) async {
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
                child: SizedBox.fromSize(
                  size: size,
                  child: ColoredBox(
                    color: RcColors.of(context).surfaceRoom,
                    child: Padding(
                      padding: padding,
                      child: Align(alignment: Alignment.topLeft, child: child),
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
        matchesGoldenFile('../goldens/$file'),
      );
    }

    testWidgets('RcReactionChip: wycinek wzorca, $id', (tester) async {
      await crop(
        tester,
        'rc_reaction_chip/wzorzec_$id.png',
        const Size(60, 32),
        const EdgeInsets.only(left: 8, top: 6),
        RcReactionChip(
          shortCode: ':thumbsup:',
          count: 1,
          label: 'alice',
          emojiResolver: goldenEmoji,
          onPressed: () {},
        ),
      );
    });
  }
}
