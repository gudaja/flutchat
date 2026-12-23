import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutchat/src/room/text/system_messages.dart';
import 'package:flutchat/src/rooms/keyboard_shortcuts.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../login/entry_harness.dart';
import '../room/text/helpers.dart';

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

  test('zdania systemowe i „pisze…”: nazwy jako wstawki w układzie '
      'od prawej, od lewej bez zmian', () {
    final joined = message(
      type: 'uj',
      author: const UserRef(id: 'u', username: 'jan_k.'),
    );
    expect(systemMessageText(pl, joined), 'jan_k. dołącza do kanału');
    expect(
      systemMessageText(pl, joined, direction: TextDirection.ltr),
      'jan_k. dołącza do kanału',
    );
    expect(
      systemMessageText(pl, joined, direction: TextDirection.rtl),
      '\u2068jan_k.\u2069 dołącza do kanału',
    );
    expect(
      typingText(pl, ['anna', 'ewa'], direction: TextDirection.rtl),
      '\u2068anna\u2069 i \u2068ewa\u2069 piszą…',
    );
    expect(
      typingText(pl, ['anna', 'ewa'], direction: TextDirection.ltr),
      'anna i ewa piszą…',
    );
    // Imię pisane od prawej w polskim interfejsie też jest wstawką.
    expect(
      typingText(pl, ['דנה'], direction: TextDirection.ltr),
      '\u2068דנה\u2069 pisze…',
    );
  });
}
