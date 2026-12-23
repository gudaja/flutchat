import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Przykład nie ma własnego pubspec, więc nie da się go zaimportować przez package:.
// ignore: avoid_relative_lib_imports
import '../../example/lib/message_tile_demo.dart';
import 'support.dart';

void main() {
  for (final id in [...RcThemes.ids, 'canary']) {
    testWidgets('strona przykładu z kafelkami w 320 px: $id', (tester) async {
      useView(tester, size: const Size(1000, 1400), textScale: 2);
      await tester.pumpWidget(
        messageApp(
          const MessageTileDemo(),
          theme: RcThemes.byId(id),
          width: 320,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(RcMessageTile), findsNWidgets(7));
    });
  }

  testWidgets('prawy przycisk otwiera menu, a wybór trafia do strony', (
    tester,
  ) async {
    useView(tester, size: const Size(1000, 1400));
    await tester.pumpWidget(messageApp(const MessageTileDemo()));
    final tile = find.byType(RcMessageTile).first;
    await tester.tapAt(
      tester.getCenter(tile),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<RcMessageTile>(tile).menuOpen, isTrue);
    await tester.tap(find.text('Przypnij'));
    await tester.pumpAndSettle();
    expect(find.text('Ostatnia akcja: menu: pin'), findsOneWidget);
    expect(tester.widget<RcMessageTile>(tile).menuOpen, isFalse);

    await tester.tap(find.text('Ponów'));
    await tester.pump();
    expect(find.text('Ostatnia akcja: ponów'), findsOneWidget);
  });
}
