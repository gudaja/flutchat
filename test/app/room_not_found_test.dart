import 'package:flutchat/src/app/room_not_found.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';

void main() {
  for (final scale in [1.5, 2.0]) {
    testWidgets('skala tekstu $scale i okno 320 bez przepełnień', (
      tester,
    ) async {
      setView(tester, const Size(320, 480), textScale: scale);
      await tester.pumpWidget(testApp(const RoomNotFoundPage()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Strona główna'));
      expect(find.text('Strona główna').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('semantyka: nagłówek i przycisk osiągalny klawiaturą', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(testApp(const RoomNotFoundPage()));

    expect(
      tester.getSemantics(find.text('Nie odnaleziono pokoju')),
      isSemantics(label: 'Nie odnaleziono pokoju', isHeader: true),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.ancestor(
        of: find.byElementPredicate((e) => e == focused),
        matching: find.widgetWithText(RcButton, 'Strona główna'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
