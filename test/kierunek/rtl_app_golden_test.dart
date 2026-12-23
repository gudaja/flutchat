@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';
import 'rtl_app_harness.dart';

/// Cienie jak w aplikacji, bez wstęgi „DEBUG”.
void _goldenSetup() {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  WidgetsApp.debugAllowBannerOverride = false;
  addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final theme in ['light', 'dark']) {
    testWidgets('aplikacja od prawej do lewej, szeroka z panelem: $theme', (
      tester,
    ) async {
      _goldenSetup();
      await pumpRtlApp(tester, theme: theme);
      await tester.tap(find.textContaining('general').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(RcIcons.infoCircled));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/aplikacja_szeroka_$theme.png'),
      );
    });

    testWidgets('aplikacja od prawej do lewej, wąska z szufladą: $theme', (
      tester,
    ) async {
      _goldenSetup();
      await pumpRtlApp(tester, size: rtlNarrow, theme: theme);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/aplikacja_waska_$theme.png'),
      );
    });
  }
}
