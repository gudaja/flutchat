import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_palettes.g.dart';
import 'package:rc_ui/src/theme/rc_button_colors.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';
import 'package:rc_ui/src/theme/rc_theme_data.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Motywy wbudowane (§2.4) i motyw kontrolny `canary` (§2.10).
///
/// `metrics` wybiera profil (desktop/touch) i skalę; kolory od niego nie zależą.
abstract final class RcThemes {
  /// Identyfikatory motywów dla użytkownika, w kolejności wyboru.
  static const ids = ['light', 'dark', 'high-contrast', 'black'];

  static RcThemeBundle light({RcMetrics? metrics}) => RcThemeBundle(
    id: 'light',
    brightness: Brightness.light,
    colors: rcPaletteLight,
    nav: RcNavTheme.fromPalette(rcPaletteNav, brightness: Brightness.dark),
    code: RcCodeColors.github(border: rcPaletteLight.strokeExtraLight),
    type: RcTypography.standard(),
    metrics: metrics ?? RcMetrics.desktop(),
  );

  static RcThemeBundle dark({RcMetrics? metrics}) => RcThemeBundle(
    id: 'dark',
    brightness: Brightness.dark,
    colors: rcPaletteDark,
    nav: RcNavTheme.fromPalette(rcPaletteNav, brightness: Brightness.dark),
    code: RcCodeColors.tomorrowNight(border: rcPaletteDark.strokeExtraLight),
    type: RcTypography.standard(),
    metrics: metrics ?? RcMetrics.desktop(),
  );

  /// Jasny wysoki kontrast; system nie przełącza go na ciemny.
  static RcThemeBundle highContrast({RcMetrics? metrics}) => RcThemeBundle(
    id: 'high-contrast',
    brightness: Brightness.light,
    colors: rcPaletteHighContrast,
    nav: RcNavTheme.fromPalette(rcPaletteNav, brightness: Brightness.dark),
    code: RcCodeColors.github(border: rcPaletteHighContrast.strokeExtraLight),
    type: RcTypography.standard(),
    metrics: metrics ?? RcMetrics.desktop(),
  );

  /// Czarny (AMOLED): wariant ciemnego z czarnymi tłami i czarną nawigacją.
  static RcThemeBundle black({RcMetrics? metrics}) => RcThemeBundle(
    id: 'black',
    brightness: Brightness.dark,
    colors: rcPaletteBlack,
    nav: RcNavTheme.fromPalette(rcPaletteBlack, brightness: Brightness.dark),
    code: RcCodeColors.tomorrowNight(
      border: rcPaletteBlack.strokeExtraLight,
      background: rcPaletteBlack.surfaceRoom,
    ),
    type: RcTypography.standard(),
    metrics: metrics ?? RcMetrics.desktop(),
  );

  /// Motyw kontrolny do testów: każdy kolor jest inny i nie występuje
  /// w żadnym prawdziwym motywie, a tekst ma nietypowy rozmiar 13,37.
  ///
  /// Widżet z kolorem albo rozmiarem na sztywno widać na nim od razu.
  static RcThemeBundle canary({RcMetrics? metrics}) {
    final next = _canarySequence().iterator;
    Color c() => (next..moveNext()).current;
    RcButtonColors button() => RcButtonColors(
      background: c(),
      backgroundHover: c(),
      backgroundPress: c(),
      backgroundFocus: c(),
      backgroundKeyfocus: c(),
      backgroundDisabled: c(),
      font: c(),
      fontDisabled: c(),
    );
    final colors = RcColors(
      surfaceLight: c(),
      surfaceTint: c(),
      surfaceRoom: c(),
      surfaceNeutral: c(),
      surfaceDisabled: c(),
      surfaceHover: c(),
      surfaceSelected: c(),
      surfaceDark: c(),
      surfaceFeatured: c(),
      surfaceFeaturedHover: c(),
      surfaceOverlay: c(),
      surfaceSidebar: c(),
      strokeExtraLight: c(),
      strokeLight: c(),
      strokeMedium: c(),
      strokeDark: c(),
      strokeExtraDark: c(),
      strokeExtraLightHighlight: c(),
      strokeHighlight: c(),
      strokeExtraLightError: c(),
      strokeError: c(),
      fontWhite: c(),
      fontDisabled: c(),
      fontAnnotation: c(),
      fontHint: c(),
      fontSecondaryInfo: c(),
      fontDefault: c(),
      fontTitlesLabels: c(),
      fontInfo: c(),
      fontDanger: c(),
      fontPureBlack: c(),
      fontPureWhite: c(),
      statusBackgroundInfo: c(),
      statusBackgroundSuccess: c(),
      statusBackgroundDanger: c(),
      statusBackgroundWarning: c(),
      statusBackgroundWarning2: c(),
      statusBackgroundService1: c(),
      statusBackgroundService2: c(),
      statusBackgroundService3: c(),
      statusFontOnInfo: c(),
      statusFontOnSuccess: c(),
      statusFontOnDanger: c(),
      statusFontOnWarning: c(),
      statusFontOnWarning2: c(),
      statusFontOnService1: c(),
      statusFontOnService2: c(),
      statusFontOnService3: c(),
      badgeLevel0: c(),
      badgeLevel1: c(),
      badgeLevel2: c(),
      badgeLevel3: c(),
      badgeLevel4: c(),
      statusBulletOnline: c(),
      statusBulletAway: c(),
      statusBulletBusy: c(),
      statusBulletDisabled: c(),
      statusBulletOffline: c(),
      statusBulletLoading: c(),
      shadowHighlight: c(),
      shadowDanger: c(),
      shadowElevationBorder: c(),
      shadowElevation1: c(),
      shadowElevation2x: c(),
      shadowElevation2y: c(),
      primary: button(),
      secondary: button(),
      secondaryDanger: button(),
      danger: button(),
      success: button(),
    );
    final code = RcCodeColors(
      background: c(),
      text: c(),
      selection: c(),
      keyword: c(),
      title: c(),
      string: c(),
      number: c(),
      comment: c(),
      builtIn: c(),
      attribute: c(),
      variable: c(),
      addition: c(),
      deletion: c(),
      border: colors.strokeExtraLight,
    );
    return RcThemeBundle(
      id: 'canary',
      brightness: Brightness.light,
      colors: colors,
      // Nawigacja ma tę samą paletę: liczy się tylko, że kolor pochodzi z motywu.
      nav: RcNavTheme.fromPalette(colors, brightness: Brightness.light),
      code: code,
      type: RcTypography.standard().map(
        (s) => s.copyWith(fontSize: canaryFontSize),
      ),
      metrics: metrics ?? RcMetrics.desktop(),
    );
  }

  /// Rozmiar tekstu w motywie [canary].
  static const canaryFontSize = 13.37;

  /// Motyw wbudowany po identyfikatorze; `null`, gdy nie ma takiego.
  static RcThemeBundle? byId(String id, {RcMetrics? metrics}) => switch (id) {
    'light' => light(metrics: metrics),
    'dark' => dark(metrics: metrics),
    'high-contrast' => highContrast(metrics: metrics),
    'black' => black(metrics: metrics),
    'canary' => canary(metrics: metrics),
    _ => null,
  };

  /// Kolory nieprzezroczyste z siatki 6 poziomów na kanał (krok 51), od
  /// najbardziej nasyconych. Odstęp między dowolnymi dwoma to co najmniej 51
  /// na jednym kanale, więc piksel da się jednoznacznie przypisać do pola.
  static Iterable<Color> _canarySequence() {
    const levels = [0, 51, 102, 153, 204, 255];
    final all = [
      for (final r in levels)
        for (final g in levels)
          for (final b in levels)
            if (!(r == g && g == b)) (r, g, b),
    ];
    int spread((int, int, int) c) {
      final (r, g, b) = c;
      final values = [r, g, b]..sort();
      return values.last - values.first;
    }

    // Sortowanie stabilne: przy równym nasyceniu decyduje kolejność siatki.
    final indexed = all.indexed.toList()
      ..sort((a, b) {
        final bySpread = spread(b.$2).compareTo(spread(a.$2));
        return bySpread != 0 ? bySpread : a.$1.compareTo(b.$1);
      });
    return indexed.map((e) => Color.fromARGB(255, e.$2.$1, e.$2.$2, e.$2.$3));
  }
}
