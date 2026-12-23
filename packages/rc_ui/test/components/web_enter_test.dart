import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/components/rc_text_field.dart' show RcFieldButton;
import 'package:rc_ui/src/message/rc_pressable.dart';

import '../message/support.dart';
import 'podstawy_support.dart';

/// Na web Enter daje `ButtonActivateIntent`, nie `ActivateIntent`
/// (`WidgetsApp` na web): przyciski muszą obsłużyć oba. Klawisz B zamiast
/// Entera, bo w teście Enter i tak trafiłby do skrótów spoza web.
void main() {
  final cases = <String, Widget Function(VoidCallback onPressed)>{
    'RcButton': (onPressed) =>
        RcButton(onPressed: onPressed, child: const Text('Usuń')),
    'RcPressable': (onPressed) => RcPressable(
      onPressed: onPressed,
      semanticLabel: 'Zobacz wątek',
      builder: (context, state) => const Text('Zobacz wątek'),
    ),
    'RcCard': (onPressed) =>
        RcCard(onPressed: onPressed, title: const Text('Karta')),
    'RcFieldButton': (onPressed) => RcFieldButton(
      icon: RcIcons.eye,
      semanticLabel: 'Pokaż hasło',
      onPressed: onPressed,
    ),
    'RcMenuItemTile': (onPressed) => RcMenuItemTile(
      item: const RcMenuItem(value: 1, label: 'Kopiuj tekst'),
      onPressed: onPressed,
    ),
    'RcModal (zamknięcie)': (onPressed) => SizedBox(
      width: 600,
      child: RcModal(
        title: 'Okno',
        closeLabel: 'Zamknij',
        onClose: onPressed,
        child: const Text('treść'),
      ),
    ),
  };

  for (final MapEntry(key: name, value: build) in cases.entries) {
    testWidgets('$name: Enter na web aktywuje', (tester) async {
      var pressed = 0;
      await tester.pumpWidget(
        rcApp(
          RcThemes.light(),
          Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.keyB): ButtonActivateIntent(),
            },
            child: build(() => pressed++),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      expect(pressed, 1);
    });
  }

  testWidgets('link w treści: Enter na web otwiera', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.keyB): ButtonActivateIntent(),
          },
          child: RcMessageBody(
            blocks: const [
              MdParagraph([
                MdLink('https://example.com', [MdText('strona')]),
              ]),
            ],
            options: testOptions(onLinkTap: opened.add),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(opened, ['https://example.com']);
  });
}
