@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'podstawy_support.dart';
import 'rc_composer_test.dart'
    show ComposerSample, composerGoldenRows, composerGoldenStates;
import 'wzorzec.dart';

void main() {
  goldenMatrixTests(
    'rc_composer',
    composerGoldenRows,
    states: composerGoldenStates,
  );

  canaryTest('RcComposer', composerGoldenRows, states: composerGoldenStates);

  final typingRows = [
    GoldenRow(
      'pisze',
      (s, n) => const SizedBox(
        width: 280,
        child: RcTypingIndicator(text: 'anna i jan piszą…'),
      ),
    ),
    GoldenRow(
      'długie',
      (s, n) => const SizedBox(
        width: 160,
        child: RcTypingIndicator(text: 'anna, jan i jeszcze 5 osób piszą…'),
      ),
    ),
  ];
  // Wiersz wygląda tak samo w obu profilach.
  goldenMatrixTests(
    'rc_typing_indicator',
    typingRows,
    states: const [GoldenState.normal],
    profiles: const [RcInputProfile.desktop],
  );

  // Wycinki wzorców (DPR 1): ramka 24 od lewej, pierścień fokusu od y = 4.
  for (final (name, size, focused) in [
    ('kompozytor-fokus', const Size(1120, 116), true),
    ('kompozytor', const Size(740, 116), false),
  ]) {
    for (final id in ['light', 'dark']) {
      testWidgets('RcComposer: wycinek $name, $id', (tester) async {
        final node = testFocusNode();
        await expectWzorzecGolden(
          tester,
          component: 'rc_composer',
          id: id,
          size: size,
          prefix: name,
          builder: (context) => ColoredBox(
            color: RcColors.of(context).surfaceRoom,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: Align(
                alignment: Alignment.topLeft,
                child: ComposerSample(focusNode: node, width: size.width - 48),
              ),
            ),
          ),
          interact: () async {
            if (focused) await focus(tester, node);
          },
        );
      });
    }
  }
}
