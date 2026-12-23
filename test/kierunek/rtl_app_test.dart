import 'package:flutchat/src/app/debug_direction.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import 'rtl_app_harness.dart';

TextDirection _direction(WidgetTester tester) =>
    Directionality.of(tester.element(find.byType(RcRoomListPane)));

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  testWidgets('ukryty przełącznik debug: Ctrl+Alt+Shift+R odwraca kierunek '
      'całej aplikacji', (tester) async {
    await pumpRtlApp(tester, direction: TextDirection.ltr);
    debugTextDirection.value = null;
    await tester.pump();
    expect(_direction(tester), TextDirection.ltr);
    Future<void> shortcut() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    await shortcut();
    expect(_direction(tester), TextDirection.rtl);
    await shortcut();
    expect(_direction(tester), TextDirection.ltr);
    // Samo R bez modyfikatorów nic nie zmienia.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(_direction(tester), TextDirection.ltr);
  });

  testWidgets('szeroko od prawej do lewej: pasek serwerów i lista po prawej, '
      'panel pokoju po lewej od rozmowy', (tester) async {
    await pumpRtlApp(tester);
    await tester.tap(find.textContaining('general').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(RcIcons.infoCircled));
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(RcServerBar));
    final list = tester.getRect(find.byType(RcRoomTile).first);
    final panel = tester.getRect(find.byType(RcContextualBar));
    final composer = tester.getRect(find.byType(RcComposer));
    expect(bar.right, rtlWide.width);
    expect(list.right, lessThanOrEqualTo(bar.left));
    expect(composer.right, lessThanOrEqualTo(list.left));
    expect(panel.right, lessThanOrEqualTo(composer.left));
    expect(panel.left, 0);
  });

  testWidgets('wąsko od prawej do lewej: szuflada wysuwa się z prawej', (
    tester,
  ) async {
    await pumpRtlApp(tester, size: rtlNarrow);
    final list = tester.getRect(find.byType(RcRoomTile).first);
    expect(list.right, closeTo(rtlNarrow.width, 1));
    expect(list.left, greaterThan(0));
  });
}
