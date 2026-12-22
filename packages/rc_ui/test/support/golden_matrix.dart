// Siatka golden: stany komponentu × wiersze (warianty) w jednym motywie
// i profilu, jeden PNG na komponent, motyw i profil (§4.2 specyfikacji).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../theme/generated/rc_colors_fields.g.dart';

/// Stany ustawiane przez [pumpGoldenMatrix] prawdziwą interakcją.
enum GoldenState {
  normal,

  /// Mysz nad komponentem (osobne urządzenie myszy na każdą komórkę).
  hover,

  /// `FocusNode.requestFocus` przy podświetleniu fokusu jak z klawiatury.
  focus,

  /// Wciśnięty przycisk myszy bez puszczenia.
  pressed,

  /// Komponent buduje się wyłączony; [GoldenRow.builder] dostaje ten stan.
  disabled,
}

/// Jeden wiersz siatki: wariant komponentu we wszystkich stanach.
final class GoldenRow {
  const GoldenRow(this.label, this.builder);

  final String label;

  /// Buduje komponent dla stanu; węzeł fokusu trzeba przekazać komponentowi.
  final Widget Function(GoldenState state, FocusNode focusNode) builder;
}

/// Motywy, w których powstają goldeny każdego komponentu.
const goldenThemeIds = ['light', 'dark', 'high-contrast', 'black', 'canary'];

const _matrixKey = ValueKey('golden-matrix');

ValueKey<String> _cellKey(int row, GoldenState s) =>
    ValueKey('golden-cell-$row-${s.name}');

ValueKey<String> _targetKey(int row, GoldenState s) =>
    ValueKey('golden-target-$row-${s.name}');

/// Motyw wbudowany albo kanarek w podanym profilu.
RcThemeBundle goldenTheme(String id, RcInputProfile profile) =>
    RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!;

/// Ustawia stały widok (DPR 1, tekst bez skalowania) na czas testu.
void useFixedView(WidgetTester tester, {Size size = const Size(1200, 900)}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Buduje siatkę i ustawia stany. Zwraca funkcję sprzątającą wskaźniki,
/// którą trzeba wywołać po porównaniu.
Future<Future<void> Function()> pumpGoldenMatrix(
  WidgetTester tester, {
  required RcThemeBundle theme,
  required List<GoldenRow> rows,
  List<GoldenState> states = GoldenState.values,
  Color Function(RcColors colors)? background,
}) async {
  useFixedView(tester);
  // Cienie są w testach domyślnie wyłączone; goldeny mają je pokazywać.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);

  // Każda komórka ma własny węzeł: jednego węzła nie da się podpiąć dwa razy.
  final focusNodes = [
    for (final r in rows)
      {
        for (final s in states)
          s: FocusNode(debugLabel: '${r.label} ${s.name}'),
      },
  ];
  addTearDown(() {
    for (final row in focusNodes) {
      for (final n in row.values) {
        n.dispose();
      }
    }
  });
  final focusImages = ValueNotifier<Map<int, ui.Image>>({});
  addTearDown(() {
    for (final image in focusImages.value.values) {
      image.dispose();
    }
    focusImages.dispose();
  });

  // Fokus pokazujemy jak po klawiaturze. Strategię ustawiamy przed budową,
  // bo FocusableActionDetector czyta tryb podświetlenia przy pierwszej klatce.
  final manager = FocusManager.instance;
  manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => manager.highlightStrategy = FocusHighlightStrategy.automatic,
  );

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(theme),
      themeAnimationDuration: Duration.zero,
      home: Align(
        alignment: Alignment.topLeft,
        child: ValueListenableBuilder(
          valueListenable: focusImages,
          builder: (context, images, _) => _Matrix(
            rows: rows,
            states: states,
            focusNodes: focusNodes,
            focusImages: images,
            background: background,
          ),
        ),
      ),
    ),
  );

  // Tylko jeden węzeł może mieć fokus: komórki fokusu zapisujemy po kolei
  // jako obrazy i wstawiamy je do siatki.
  if (states.contains(GoldenState.focus)) {
    final images = <int, ui.Image>{};
    for (var r = 0; r < rows.length; r++) {
      focusNodes[r][GoldenState.focus]!.requestFocus();
      // Zmiana fokusu dochodzi w mikrozadaniu; przebudowa w drugiej klatce.
      await tester.pump();
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_cellKey(r, GoldenState.focus)),
      );
      images[r] = (await tester.runAsync(boundary.toImage))!;
    }
    manager.primaryFocus?.unfocus();
    focusImages.value = images;
    await tester.pump();
  }

  final hovering = <TestGesture>[];
  final pressing = <TestGesture>[];
  // Każda mysz to osobne urządzenie; MouseTracker śledzi je niezależnie.
  var device = 0;
  TestGesture mouse() {
    device++;
    return TestGesture(
      dispatcher: tester.sendEventToBinding,
      kind: PointerDeviceKind.mouse,
      device: 1000 + device,
      pointer: 1000 + device,
    );
  }

  for (var r = 0; r < rows.length; r++) {
    if (states.contains(GoldenState.hover)) {
      final g = mouse();
      await g.addPointer(location: Offset.zero);
      await g.moveTo(
        tester.getCenter(find.byKey(_targetKey(r, GoldenState.hover))),
      );
      hovering.add(g);
    }
    if (states.contains(GoldenState.pressed)) {
      final g = mouse();
      await g.addPointer(location: Offset.zero);
      await g.down(
        tester.getCenter(find.byKey(_targetKey(r, GoldenState.pressed))),
      );
      pressing.add(g);
    }
  }
  await tester.pump();

  return () async {
    for (final g in pressing) {
      await g.cancel();
    }
    for (final g in [...hovering, ...pressing]) {
      await g.removePointer();
    }
    await tester.pump();
  };
}

/// Siatka jako golden `<goldensDir>/<component>/<motyw>_<profil>.png`.
///
/// [goldensDir] jest względny do pliku testu (testy komponentów leżą
/// w `test/components/`, a goldeny w `test/goldens/`).
Future<void> expectGoldenMatrix(
  WidgetTester tester, {
  required String component,
  required RcThemeBundle theme,
  required List<GoldenRow> rows,
  List<GoldenState> states = GoldenState.values,
  Color Function(RcColors colors)? background,
  String goldensDir = '../goldens',
}) async {
  final cleanup = await pumpGoldenMatrix(
    tester,
    theme: theme,
    rows: rows,
    states: states,
    background: background,
  );
  await expectLater(
    find.byKey(_matrixKey),
    matchesGoldenFile(
      '$goldensDir/$component/${theme.id}_${theme.metrics.profile.name}.png',
    ),
  );
  await cleanup();
}

/// Wszystkie kolory motywu, których może użyć komponent.
Set<Color> themeColors(RcThemeBundle b) {
  final c = b.colors;
  return {
    c.surfaceLight,
    c.surfaceTint,
    c.surfaceRoom,
    c.surfaceNeutral,
    c.surfaceDisabled,
    c.surfaceHover,
    c.surfaceSelected,
    c.surfaceDark,
    c.surfaceFeatured,
    c.surfaceFeaturedHover,
    c.surfaceOverlay,
    c.surfaceSidebar,
    c.strokeExtraLight,
    c.strokeLight,
    c.strokeMedium,
    c.strokeDark,
    c.strokeExtraDark,
    c.strokeExtraLightHighlight,
    c.strokeHighlight,
    c.strokeExtraLightError,
    c.strokeError,
    c.fontWhite,
    c.fontDisabled,
    c.fontAnnotation,
    c.fontHint,
    c.fontSecondaryInfo,
    c.fontDefault,
    c.fontTitlesLabels,
    c.fontInfo,
    c.fontDanger,
    c.fontPureBlack,
    c.fontPureWhite,
    c.statusBackgroundInfo,
    c.statusBackgroundSuccess,
    c.statusBackgroundDanger,
    c.statusBackgroundWarning,
    c.statusBackgroundWarning2,
    c.statusBackgroundService1,
    c.statusBackgroundService2,
    c.statusBackgroundService3,
    c.statusFontOnInfo,
    c.statusFontOnSuccess,
    c.statusFontOnDanger,
    c.statusFontOnWarning,
    c.statusFontOnWarning2,
    c.statusFontOnService1,
    c.statusFontOnService2,
    c.statusFontOnService3,
    c.badgeLevel0,
    c.badgeLevel1,
    c.badgeLevel2,
    c.badgeLevel3,
    c.badgeLevel4,
    c.statusBulletOnline,
    c.statusBulletAway,
    c.statusBulletBusy,
    c.statusBulletDisabled,
    c.statusBulletOffline,
    c.statusBulletLoading,
    c.shadowHighlight,
    c.shadowDanger,
    c.shadowElevationBorder,
    c.shadowElevation1,
    c.shadowElevation2x,
    c.shadowElevation2y,
    for (final v in [
      c.primary,
      c.secondary,
      c.secondaryDanger,
      c.danger,
      c.success,
    ]) ...[
      v.background,
      v.backgroundHover,
      v.backgroundPress,
      v.backgroundFocus,
      v.backgroundKeyfocus,
      v.backgroundDisabled,
      v.font,
      v.fontDisabled,
    ],
    ...b.components.fields.values,
    ...b.nav.fields.values,
    ...b.code.fields.values,
  }..remove(Colors.transparent);
}

/// Kolory obszarów pełnych (piksel otoczony 8 identycznymi), których nie da
/// się wyjaśnić kolorami [allowed] ani ich złożeniem z przezroczystością.
///
/// Pomija krawędzie wygładzania; zwraca opisy `#rrggbb ×liczba (x,y)`.
Future<List<String>> foreignColors(
  WidgetTester tester,
  Set<Color> allowed,
) async {
  final shot = await _capture(tester);
  final counts = <int, (int, int, int)>{};
  for (var y = 1; y < shot.height - 1; y++) {
    for (var x = 1; x < shot.width - 1; x++) {
      if (!shot.solid(x, y)) continue;
      final p = shot.px(x, y);
      final c = counts[p];
      counts[p] = c == null ? (1, x, y) : (c.$1 + 1, c.$2, c.$3);
    }
  }

  (int, int, int) rgbOf(int rgba) =>
      ((rgba >> 24) & 0xFF, (rgba >> 16) & 0xFF, (rgba >> 8) & 0xFF);

  final palette = [
    for (final c in allowed)
      ((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round()),
  ];
  final exact = palette.toSet();
  // Tło złożenia musi być kolorem motywu, który naprawdę jest na obrazie;
  // dowolna para kolorów kanarka wyjaśniałaby za dużo.
  final painted = [
    for (final rgba in counts.keys)
      if ((rgba & 0xFF) == 0xFF && exact.contains(rgbOf(rgba))) rgbOf(rgba),
  ];
  bool explained((int, int, int) p) {
    if (exact.contains(p)) return true;
    // p ≈ a·fg + (1 − a)·bg dla jednego a na wszystkich kanałach.
    for (final fg in palette) {
      for (final bg in painted) {
        final d = (fg.$1 - bg.$1, fg.$2 - bg.$2, fg.$3 - bg.$3);
        final len = d.$1 * d.$1 + d.$2 * d.$2 + d.$3 * d.$3;
        if (len == 0) continue;
        final a =
            ((p.$1 - bg.$1) * d.$1 +
                (p.$2 - bg.$2) * d.$2 +
                (p.$3 - bg.$3) * d.$3) /
            len;
        if (a < 0 || a > 1) continue;
        bool near(int v, int b, int dd) => (b + a * dd - v).abs() <= 2;
        if (near(p.$1, bg.$1, d.$1) &&
            near(p.$2, bg.$2, d.$2) &&
            near(p.$3, bg.$3, d.$3)) {
          return true;
        }
      }
    }
    return false;
  }

  return [
    for (final MapEntry(key: rgba, value: at) in counts.entries)
      if ((rgba & 0xFF) != 0xFF || !explained(rgbOf(rgba))) _describe(rgba, at),
  ];
}

/// Kanarek z odwróconymi kanałami (255 − v): każde pole ma inny kolor niż
/// w [canary], a siatka kolorów zostaje ta sama.
RcThemeBundle invertedCanary(RcThemeBundle canary) {
  Color inv(Color c) => Color.fromARGB(
    255,
    255 - (c.r * 255).round(),
    255 - (c.g * 255).round(),
    255 - (c.b * 255).round(),
  );
  RcButtonColors button(RcButtonColors b) => RcButtonColors(
    background: inv(b.background),
    backgroundHover: inv(b.backgroundHover),
    backgroundPress: inv(b.backgroundPress),
    backgroundFocus: inv(b.backgroundFocus),
    backgroundKeyfocus: inv(b.backgroundKeyfocus),
    backgroundDisabled: inv(b.backgroundDisabled),
    font: inv(b.font),
    fontDisabled: inv(b.fontDisabled),
  );
  var colors = canary.colors;
  for (final f in rcColorFields) {
    colors = f.set(colors, inv(f.get(colors)));
  }
  for (final v in rcButtonVariants) {
    colors = v.set(colors, button(v.get(colors)));
  }
  final code = canary.code;
  return canary.copyWith(
    colors: colors,
    components: RcComponentColors.fromPalette(colors),
    nav: RcNavTheme.fromPalette(colors, brightness: canary.brightness),
    code: RcCodeColors(
      background: inv(code.background),
      text: inv(code.text),
      selection: inv(code.selection),
      keyword: inv(code.keyword),
      title: inv(code.title),
      string: inv(code.string),
      number: inv(code.number),
      comment: inv(code.comment),
      builtIn: inv(code.builtIn),
      attribute: inv(code.attribute),
      variable: inv(code.variable),
      addition: inv(code.addition),
      deletion: inv(code.deletion),
      border: colors.strokeExtraLight,
    ),
  );
}

/// Kolory obszarów pełnych, które są takie same w siatce z [canary]
/// i z [invertedCanary]. Taki kolor nie pochodzi z motywu.
///
/// Uzupełnia [foreignColors]: przy ponad stu kolorach kanarka prawie każdy
/// kolor da się wyjaśnić jako złożenie jakiejś pary z przezroczystością,
/// a kolor na sztywno nie zmienia się razem z motywem.
Future<List<String>> colorsIgnoringTheme(
  WidgetTester tester, {
  required RcThemeBundle canary,
  required List<GoldenRow> rows,
  List<GoldenState> states = GoldenState.values,
}) async {
  final shots = <_Shot>[];
  for (final theme in [canary, invertedCanary(canary)]) {
    final cleanup = await pumpGoldenMatrix(
      tester,
      theme: theme,
      rows: rows,
      states: states,
    );
    shots.add(await _capture(tester));
    await cleanup();
    // Nowe drzewo: stan komponentów nie przechodzi do drugiego motywu.
    await tester.pumpWidget(const SizedBox.shrink());
  }
  final [a, b] = shots;
  expect((b.width, b.height), (a.width, a.height), reason: 'inny układ');
  final counts = <int, (int, int, int)>{};
  for (var y = 1; y < a.height - 1; y++) {
    for (var x = 1; x < a.width - 1; x++) {
      if (!a.solid(x, y) || a.px(x, y) != b.px(x, y)) continue;
      final p = a.px(x, y);
      final c = counts[p];
      counts[p] = c == null ? (1, x, y) : (c.$1 + 1, c.$2, c.$3);
    }
  }
  return [
    for (final MapEntry(key: rgba, value: at) in counts.entries)
      _describe(rgba, at),
  ];
}

/// Obraz siatki jako bajty RGBA.
final class _Shot {
  _Shot(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final ByteData bytes;

  int px(int x, int y) => bytes.getUint32((y * width + x) * 4);

  /// Piksel otoczony 8 identycznymi (bez krawędzi wygładzania).
  bool solid(int x, int y) {
    final p = px(x, y);
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (px(x + dx, y + dy) != p) return false;
      }
    }
    return true;
  }
}

Future<_Shot> _capture(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_matrixKey),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData();
    final shot = _Shot(image.width, image.height, data!);
    image.dispose();
    return shot;
  }))!;
}

/// `#rrggbb alfa A ×liczba (x,y)` dla koloru RGBA i pierwszego wystąpienia.
String _describe(int rgba, (int, int, int) at) {
  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  final rgb = [24, 16, 8].map((shift) => hex((rgba >> shift) & 0xFF));
  return '#${rgb.join()} alfa ${rgba & 0xFF} ×${at.$1} (${at.$2},${at.$3})';
}

class _Matrix extends StatelessWidget {
  const _Matrix({
    required this.rows,
    required this.states,
    required this.focusNodes,
    required this.focusImages,
    required this.background,
  });

  final List<GoldenRow> rows;
  final List<GoldenState> states;
  final List<Map<GoldenState, FocusNode>> focusNodes;
  final Map<int, ui.Image> focusImages;
  final Color Function(RcColors colors)? background;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final bg = background?.call(c) ?? c.surfaceRoom;
    final label = t.c1.copyWith(color: c.fontSecondaryInfo);

    Widget cell(int r, GoldenState s) {
      final image = s == GoldenState.focus ? focusImages[r] : null;
      return RepaintBoundary(
        key: _cellKey(r, s),
        child: image != null
            ? RawImage(image: image, filterQuality: FilterQuality.none)
            : ColoredBox(
                color: bg,
                child: Padding(
                  padding: EdgeInsets.all(m.spacing(8)),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: KeyedSubtree(
                      key: _targetKey(r, s),
                      child: rows[r].builder(s, focusNodes[r][s]!),
                    ),
                  ),
                ),
              ),
      );
    }

    return RepaintBoundary(
      key: _matrixKey,
      child: ColoredBox(
        color: bg,
        child: Padding(
          padding: EdgeInsets.all(m.spacing(8)),
          child: DefaultTextStyle(
            style: label,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    const SizedBox.shrink(),
                    for (final s in states)
                      Padding(
                        padding: EdgeInsets.all(m.spacing(8)),
                        child: Text(s.name),
                      ),
                  ],
                ),
                for (var r = 0; r < rows.length; r++)
                  TableRow(
                    children: [
                      Padding(
                        padding: EdgeInsets.all(m.spacing(8)),
                        child: Text(rows[r].label),
                      ),
                      for (final s in states) cell(r, s),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
