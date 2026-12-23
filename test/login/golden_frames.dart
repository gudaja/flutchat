import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../packages/rc_ui/test/support/fonts.dart';
import 'entry_harness.dart';

/// Motywy goldenów, jak w komponentach `rc_ui`.
const goldenThemeIds = ['light', 'dark', 'high-contrast', 'black', 'canary'];

/// Fonty Inter i ikon z `rc_ui`, żeby goldeny wyglądały jak aplikacja.
Future<void> loadGoldenFonts() => loadRcFonts(fontsDir: 'packages/rc_ui/fonts');

/// Okno ekranu: desktop jak małe okno programu, dotyk jak telefon.
Size goldenFrame(RcInputProfile profile) => profile == RcInputProfile.desktop
    ? const Size(720, 800)
    : const Size(390, 900);

const _framesKey = ValueKey('ekrany');

/// Rysuje [screens] obok siebie, każdy w oknie [goldenFrame] z własnym nawigatorem
/// (okna modalne otwierają się w jego obrębie), i porównuje z goldenem [file].
/// [prepare] może jeszcze coś wpisać albo kliknąć przed porównaniem. [wholeView] porównuje
/// całe okno testu, razem z menu otwartymi w głównym nawigatorze.
Future<void> expectGoldenFrames(
  WidgetTester tester, {
  required RcThemeBundle theme,
  required List<Widget> screens,
  required String file,
  Future<void> Function()? prepare,
  bool wholeView = false,
}) async {
  final frame = goldenFrame(theme.metrics.profile);
  setView(tester, Size(frame.width * screens.length, frame.height));
  // Cienie są w testach domyślnie wyłączone; goldeny mają je pokazywać.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  await tester.pumpWidget(
    testApp(
      theme: theme,
      RepaintBoundary(
        key: _framesKey,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final screen in screens)
              SizedBox.fromSize(
                size: frame,
                child: ClipRect(
                  child: Builder(
                    builder: (context) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: frame),
                      child: Navigator(
                        onGenerateRoute: (_) => PageRouteBuilder<void>(
                          pageBuilder: (_, _, _) => screen,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await prepare?.call();
  await expectLater(
    wholeView ? find.byType(Overlay).first : find.byKey(_framesKey),
    matchesGoldenFile(file),
  );
}
