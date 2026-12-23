import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../packages/rc_ui/test/support/fonts.dart';
import 'entry_harness.dart';

/// Motywy goldenów, jak w komponentach `rc_ui`.
const goldenThemeIds = ['light', 'dark', 'high-contrast', 'black', 'canary'];

/// Motywy goldenów od prawej do lewej (I18N-03): jasny i ciemny.
const rtlGoldenThemeIds = ['light', 'dark'];

/// Warianty goldenów głównych ekranów: wszystkie motywy od lewej do prawej
/// i [rtlGoldenThemeIds] od prawej do lewej.
final goldenVariants = <({String id, TextDirection? direction})>[
  for (final id in goldenThemeIds) (id: id, direction: null),
  for (final id in rtlGoldenThemeIds) (id: id, direction: TextDirection.rtl),
];

/// Plik goldenu w katalogu [dir]; od prawej do lewej z przedrostkiem `rtl_`.
String goldenPath(
  String dir,
  String id,
  RcInputProfile profile, {
  TextDirection? direction,
  String prefix = '',
}) =>
    'goldens/$dir/$prefix${direction == null ? '' : 'rtl_'}'
    '${id}_${profile.name}.png';

/// Dopisek do nazwy testu wariantu od prawej do lewej.
String rtlSuffix(TextDirection? direction) =>
    direction == null ? '' : ', od prawej do lewej';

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
/// całe okno testu, razem z menu otwartymi w głównym nawigatorze. [direction] wymusza
/// kierunek interfejsu (goldeny od prawej do lewej).
Future<void> expectGoldenFrames(
  WidgetTester tester, {
  required RcThemeBundle theme,
  required List<Widget> screens,
  required String file,
  Future<void> Function()? prepare,
  bool wholeView = false,
  TextDirection? direction,
}) async {
  final frame = goldenFrame(theme.metrics.profile);
  setView(tester, Size(frame.width * screens.length, frame.height));
  // Cienie są w testach domyślnie wyłączone; goldeny mają je pokazywać.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  await tester.pumpWidget(
    testApp(
      theme: theme,
      direction: direction,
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
