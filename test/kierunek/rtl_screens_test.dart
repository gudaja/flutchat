import 'package:flutchat/src/rooms/keyboard_shortcuts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../login/entry_harness.dart';

void main() {
  testWidgets('skróty od prawej do lewej: kombinacja klawiszy jest wstawką '
      'od lewej („Shift + ?”, nie „? + Shift”)', (tester) async {
    Future<String> combo(TextDirection direction) async {
      await tester.pumpWidget(
        testApp(const KeyboardShortcutsDialog(), direction: direction),
      );
      await tester.pumpAndSettle();
      return tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .map((p) => p.text.toPlainText())
          .firstWhere((t) => t.contains('Shift') && t.contains('?'));
    }

    expect(await combo(TextDirection.ltr), 'Shift + ?');
    expect(await combo(TextDirection.rtl), '\u2066Shift + ?\u2069');
  });
}
