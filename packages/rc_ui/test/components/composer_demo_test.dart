import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Przykład nie ma własnego pubspec, więc nie da się go zaimportować przez package:.
// ignore: avoid_relative_lib_imports
import '../../example/lib/composer_demo.dart';
import 'podstawy_support.dart';

void main() {
  setUpAll(loadMaterialIcons);

  testWidgets('strona przykładu: wysłanie, edycja ostatniej i blokada', (
    tester,
  ) async {
    await tester.pumpWidget(
      rcApp(
        RcThemes.light(),
        const SizedBox(width: 640, child: ComposerDemo()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'cześć');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('cześć'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(find.text('Editing message'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Editing message'), findsNothing);

    await tester.tap(find.byType(RcToggle));
    await tester.pump();
    expect(find.text('This room is read only'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
