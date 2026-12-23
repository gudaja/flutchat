@Tags(['golden'])
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'uikit_rows.dart';

GoldenRow _row(String label, List<UiKitBlock> blocks, {bool message = false}) =>
    GoldenRow(
      label,
      (state, focusNode) => SizedBox(
        width: 420,
        child: Builder(
          builder: (context) => RcUiKitBlocks(
            blocks: blocks,
            message: message,
            scope: testScope(context, busy: state == GoldenState.disabled),
          ),
        ),
      ),
    );

final _rows = [
  _row('sekcja', sectionBlocks),
  _row('akcje', actionBlocks),
  _row('inne', otherBlocks),
  // Wiadomość: bloki najwyżej na szerokość bloku wiadomości (368 z 420).
  _row('NAP-31', blocks(nap31Json), message: true),
  GoldenRow(
    'załącznik',
    (state, focusNode) => Builder(
      builder: (context) => RcAttachmentActions(
        actions: parseAttachmentActions(const [
          {
            'type': 'button',
            'text': 'Wyślij',
            'msg': 'a',
            'msg_in_chat_window': true,
          },
          {'type': 'button', 'text': 'Strona', 'url': 'https://example.com'},
        ]),
        busy: state == GoldenState.disabled,
        image: (_) => testScope(context).image(Uri()),
        onPressed: (_) {},
      ),
    ),
  ),
];

/// Bloki NAP-31 w wiadomości na wąskim ekranie albo z fokusem z klawiatury.
Future<void> _pumpNarrow(
  WidgetTester tester, {
  required RcInputProfile profile,
  required Size size,
  double textScale = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final theme = goldenTheme('light', profile);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(theme),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: RepaintBoundary(
              key: const ValueKey('nap31'),
              child: Builder(
                builder: (context) => RcUiKitBlocks(
                  blocks: blocks(nap31Json),
                  message: true,
                  scope: testScope(context),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final profile in RcInputProfile.values) {
    testWidgets('NAP-31: 320 px, tekst 200%, ${profile.name}', (tester) async {
      await _pumpNarrow(
        tester,
        profile: profile,
        size: const Size(320, 1400),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('nap31')),
        matchesGoldenFile(
          '../goldens/rc_uikit_blocks/nap31_320_tekst200_${profile.name}.png',
        ),
      );
    });
  }

  testWidgets('NAP-31: fokus klawiatury na skali', (tester) async {
    await _pumpNarrow(
      tester,
      profile: RcInputProfile.desktop,
      size: const Size(420, 700),
    );
    // Callout: „Szczegóły”, potem przyciski skali 0…3.
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pump();
    await expectLater(
      find.byKey(const ValueKey('nap31')),
      matchesGoldenFile('../goldens/rc_uikit_blocks/nap31_fokus.png'),
    );
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcUiKitBlocks: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_uikit_blocks',
          theme: goldenTheme(id, profile),
          rows: _rows,
          states: const [GoldenState.normal, GoldenState.disabled],
        );
      });
    }
  }
}
