@Tags(['golden'])
library;

import 'package:flutchat/src/first_sync/first_sync_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';

void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('błąd pierwszej synchronizacji: $id, ${profile.name}', (
        tester,
      ) async {
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            Scaffold(
              body: FirstSyncFailed(
                server: Uri.parse('https://chat.example.com'),
                onRetry: () {},
                onLogout: () {},
              ),
            ),
          ],
          file: 'goldens/pierwsza-synchronizacja/${id}_${profile.name}.png',
        );
      });
    }
  }
}
