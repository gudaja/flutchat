@Tags(['golden'])
library;

import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import 'room_info_harness.dart';

/// Panel powiadomień pokoju z wyborem dźwięku (NOT-05).
const _size = Size(1000, 720);
const _key = ValueKey('ekran');

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('powiadomienia pokoju: $id, ${profile.name}', (tester) async {
        final deps = roomInfoDeps();
        deps.data.messages.hasOlder = false;
        await deps.start();
        setView(tester, _size);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        await tester.pumpWidget(
          testApp(
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile)),
            RepaintBoundary(
              key: _key,
              child: deps.page(panel: RoomPanelIds.notifications),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile('goldens/powiadomienia/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
