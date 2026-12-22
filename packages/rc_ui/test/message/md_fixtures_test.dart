import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart' show goldenThemeIds;
import 'support.dart';

/// Tekst drzewa w postaci, w jakiej pokazuje go renderer: wzmianki bez
/// `@` i `#`, kolor jako `#rrggbb`.
String _expected(List<MdBlock> blocks) {
  var text = plainText(blocks, formatTimestamp: testTime);
  for (final color in allNodes(blocks).whereType<MdColor>()) {
    text = text.replaceFirst('color:${color.hex}', color.hex);
  }
  return _shown(text);
}

String _shown(String text) =>
    normalizeText(text.replaceAll(RegExp('[@#]'), ''));

void main() {
  final fixtures = loadFixtureMessages();

  test('fixture są na miejscu', () {
    expect(fixtures.length, greaterThan(60));
  });

  for (final id in goldenThemeIds) {
    for (final (width, textScale) in [
      (280.0, 1.0),
      (800.0, 1.0),
      (280.0, 1.5),
    ]) {
      testWidgets(
        'każda wiadomość z fixture: $id, szer. $width, tekst ×$textScale',
        (tester) async {
          useView(tester, size: Size(width + 200, 800), textScale: textScale);
          final options = testOptions(
            onLinkTap: (_) {},
            onUserMentionTap: (_) {},
            onChannelMentionTap: (_) {},
            myUsername: 'r-features-u2',
          );
          await tester.pumpWidget(
            messageApp(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (name, message) in fixtures)
                    RcMessageBody(
                      key: ValueKey(name),
                      blocks: messageBlocks(message),
                      options: options,
                    ),
                ],
              ),
              theme: RcThemes.byId(id),
              width: width,
            ),
          );
          for (final (name, message) in fixtures) {
            final body = find.byKey(ValueKey(name));
            expect(tester.getSize(body).width, width, reason: name);
            expect(
              _shown(selectableText(tester, body)),
              _expected(messageBlocks(message)),
              reason: name,
            );
          }
        },
      );
    }
  }
}
