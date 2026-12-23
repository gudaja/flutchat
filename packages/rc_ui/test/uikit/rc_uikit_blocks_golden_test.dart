@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'uikit_rows.dart';

GoldenRow _row(String label, List<UiKitBlock> blocks) => GoldenRow(
  label,
  (state, focusNode) => SizedBox(
    width: 420,
    child: Builder(
      builder: (context) => RcUiKitBlocks(
        blocks: blocks,
        scope: testScope(context, busy: state == GoldenState.disabled),
      ),
    ),
  ),
);

final _rows = [
  _row('sekcja', sectionBlocks),
  _row('akcje', actionBlocks),
  _row('inne', otherBlocks),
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

void main() {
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
