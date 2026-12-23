@Tags(['golden'])
library;

import 'package:flutchat/src/app/room_not_found.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';

void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('nieznany pokój: $id, ${profile.name}', (tester) async {
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: const [RoomNotFoundPage()],
          file: 'goldens/pokoj-nieznany/${id}_${profile.name}.png',
        );
      });
    }
  }
}
