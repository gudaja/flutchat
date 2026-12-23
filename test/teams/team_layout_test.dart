import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../login/golden_frames.dart';
import '../room/room_page_harness.dart';
import 'team_harness.dart';

/// Ucinanie tekstów zespołu przy wąskim oknie. Z prawdziwymi fontami: zastępczy font testów
/// ma inne szerokości liter.
void main() {
  setUpAll(loadGoldenFonts);

  Future<void> pump(
    WidgetTester tester, {
    required String panel,
    required Size size,
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final deps = teamDeps();
    await deps.start();
    await tester.pumpWidget(
      roomApp(deps, location: Routes.roomPanel('r1', panel)),
    );
    await tester.pumpAndSettle();
  }

  bool truncated(WidgetTester tester, String text) {
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );
    return paragraph.didExceedMaxLines;
  }

  for (final scale in [1, 2]) {
    testWidgets(
      '320 px, tekst ${scale * 100}%: filtr „Wszystkie” bez ucięcia',
      (tester) async {
        await pump(
          tester,
          panel: RoomPanelIds.teamChannels,
          size: const Size(320, 640),
          textScale: scale.toDouble(),
        );
        expect(tester.takeException(), isNull);
        expect(truncated(tester, 'Wszystkie'), isFalse);
      },
    );
  }
}
