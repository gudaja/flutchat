// Wspólne narzędzia testów komponentów podstawowych (ikona, badge, status,
// tag, dymek, separator, awatar).
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

/// Aplikacja z motywem [theme], komponent w lewym górnym rogu.
Widget rcApp(
  RcThemeBundle theme,
  Widget child, {
  double textScale = 1,
  bool nav = false,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildThemeData(theme),
  themeAnimationDuration: Duration.zero,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      // Material daje domyślny styl tekstu jak w aplikacji (bez żółtego
      // podkreślenia ostrzegawczego).
      child: Material(
        type: MaterialType.transparency,
        child: Align(
          alignment: Alignment.topLeft,
          child: nav ? RcNavScope(child: child) : child,
        ),
      ),
    ),
  ),
);

/// Podświetlenie fokusu jak po klawiaturze na czas testu. Trzeba wywołać
/// przed pierwszą budową: FocusableActionDetector czyta tryb na starcie.
void useKeyboardFocusHighlight() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

/// Mysz dodana w (0, 0), usuwana po teście.
Future<TestGesture> addMouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  return mouse;
}

/// Fokus na [node] i dwie klatki (zmiana fokusu dochodzi w mikrozadaniu).
Future<void> focus(WidgetTester tester, FocusNode node) async {
  node.requestFocus();
  await tester.pump();
  await tester.pump();
}

/// Test kanarka (§2.10): na ekranie tylko kolory motywu, a każdy kolor
/// zmienia się razem z motywem.
void canaryTest(
  String component,
  List<GoldenRow> rows, {
  List<GoldenState> states = GoldenState.values,
}) {
  testWidgets('$component: kanarek, tylko kolory motywu (§2.10)', (
    tester,
  ) async {
    final canary = RcThemes.canary();
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: canary,
      rows: rows,
      states: states,
    );
    final foreign = await foreignColors(tester, themeColors(canary));
    await cleanup();
    expect(foreign, isEmpty);
    final fixed = await colorsIgnoringTheme(
      tester,
      canary: canary,
      rows: rows,
      states: states,
    );
    expect(fixed, isEmpty);
  });
}

/// Font ikon Material z zasobów testu (dołącza go `uses-material-design`).
///
/// Bez niego ikony w goldenach są pustymi prostokątami. Font pochodzi z SDK
/// przypiętego w `.fvmrc`, więc obraz jest ten sam na każdej maszynie.
Future<void> loadMaterialIcons() async {
  final loader = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await loader.load();
}

/// Goldeny siatki [rows] w każdym motywie i w podanych profilach.
void goldenMatrixTests(
  String component,
  List<GoldenRow> rows, {
  List<GoldenState> states = GoldenState.values,
  List<RcInputProfile> profiles = RcInputProfile.values,
}) {
  setUpAll(loadMaterialIcons);
  for (final id in goldenThemeIds) {
    for (final profile in profiles) {
      testWidgets('$component: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: component,
          theme: goldenTheme(id, profile),
          rows: rows,
          states: states,
        );
      });
    }
  }
}

/// Węzeł fokusu zwalniany po teście.
FocusNode testFocusNode() {
  final node = FocusNode();
  addTearDown(node.dispose);
  return node;
}
