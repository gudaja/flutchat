import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Motywy przekazywane do `MaterialApp` dla wybranego trybu.
typedef AppThemes = ({
  ThemeData theme,
  ThemeData? darkTheme,
  ThemeData? highContrastTheme,
  ThemeMode themeMode,
});

/// Profil wymiarów: duże cele dotykowe na Androidzie i iOS (także w przeglądarce telefonu),
/// gęstszy układ przy myszy i klawiaturze.
RcInputProfile inputProfileFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => RcInputProfile.touch,
  TargetPlatform.linux ||
  TargetPlatform.macOS ||
  TargetPlatform.windows => RcInputProfile.desktop,
};

/// Tryb systemowy idzie za jasnością systemu i systemowym wysokim kontrastem.
///
/// Wysoki kontrast istnieje tylko w wersji jasnej, tak jak w oryginale, dlatego wybrany ręcznie
/// nie zależy od systemu, a przy ciemnym systemie z wysokim kontrastem zostaje motyw ciemny.
///
/// [fontScale] (preferencja rozmiaru czcionki) powiększa wszystkie wymiary; tekst rośnie
/// przez [scaledTextScaler]. Motyw własny [custom] (THM-03) zastępuje [mode] i nie zależy
/// od systemu.
AppThemes themesFor(
  AppThemeMode mode, {
  TargetPlatform? platform,
  double fontScale = 1,
  RcCustomTheme? custom,
}) {
  final metrics = RcMetrics.forProfile(
    inputProfileFor(platform ?? defaultTargetPlatform),
  ).scaled(fontScale);
  if (custom != null) {
    final bundle = RcThemes.custom(custom, metrics: metrics);
    final theme = buildThemeData(bundle);
    return (
      theme: theme,
      darkTheme: theme,
      highContrastTheme: null,
      themeMode: bundle.brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
    );
  }
  ThemeData light() => buildThemeData(RcThemes.light(metrics: metrics));
  ThemeData dark() => buildThemeData(RcThemes.dark(metrics: metrics));
  ThemeData highContrast() =>
      buildThemeData(RcThemes.highContrast(metrics: metrics));

  AppThemes fixed(ThemeData theme, ThemeMode themeMode) => (
    theme: theme,
    darkTheme: theme,
    highContrastTheme: null,
    themeMode: themeMode,
  );

  return switch (mode) {
    AppThemeMode.system => (
      theme: light(),
      darkTheme: dark(),
      highContrastTheme: highContrast(),
      themeMode: ThemeMode.system,
    ),
    AppThemeMode.light => fixed(light(), ThemeMode.light),
    AppThemeMode.dark => fixed(dark(), ThemeMode.dark),
    AppThemeMode.highContrast => fixed(highContrast(), ThemeMode.light),
    AppThemeMode.black => fixed(
      buildThemeData(RcThemes.black(metrics: metrics)),
      ThemeMode.dark,
    ),
  };
}

/// Skala tekstu systemu powiększona o preferencję rozmiaru czcionki.
TextScaler scaledTextScaler(TextScaler system, double fontScale) =>
    fontScale == 1 ? system : _ScaledTextScaler(system, fontScale);

final class _ScaledTextScaler extends TextScaler {
  const _ScaledTextScaler(this._system, this._factor);

  final TextScaler _system;
  final double _factor;

  @override
  double scale(double fontSize) => _system.scale(fontSize * _factor);

  @override
  // Przestarzałe, ale wymagane przez interfejs.
  // ignore: deprecated_member_use
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      other is _ScaledTextScaler &&
      other._system == _system &&
      other._factor == _factor;

  @override
  int get hashCode => Object.hash(_system, _factor);
}
