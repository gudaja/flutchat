import 'package:flutchat/src/storage/settings_store.dart';
import 'package:material_ui/material_ui.dart';

/// Motywy przekazywane do `MaterialApp` dla wybranego trybu.
typedef AppThemes = ({
  ThemeData theme,
  ThemeData? darkTheme,
  ThemeData? highContrastTheme,
  ThemeData? highContrastDarkTheme,
  ThemeMode themeMode,
});

// Tymczasowe motywy; docelowe (podobne do oryginału) dostarczy rc_ui w zadaniu f1-motywy.
// Kolor bazowy jak przyciski główne w oryginale.
const _seed = Color(0xFF156FF5);

ThemeData _build(ColorScheme scheme) =>
    ThemeData(colorScheme: scheme, useMaterial3: true);

final _light = _build(ColorScheme.fromSeed(seedColor: _seed));
final _dark = _build(
  ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark),
);
final _highContrastLight = _build(
  ColorScheme.fromSeed(seedColor: _seed, contrastLevel: 1),
);
final _highContrastDark = _build(
  ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: Brightness.dark,
    contrastLevel: 1,
  ),
);
final _black = _build(
  ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark).copyWith(
    surface: const Color(0xFF000000),
    surfaceContainerLowest: const Color(0xFF000000),
    surfaceContainerLow: const Color(0xFF0A0A0A),
  ),
);

/// Wysoki kontrast i tryb systemowy idą za jasnością systemu; jasny, ciemny i czarny są stałe.
AppThemes themesFor(AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => (
    theme: _light,
    darkTheme: _dark,
    highContrastTheme: _highContrastLight,
    highContrastDarkTheme: _highContrastDark,
    themeMode: ThemeMode.system,
  ),
  AppThemeMode.light => (
    theme: _light,
    darkTheme: null,
    highContrastTheme: null,
    highContrastDarkTheme: null,
    themeMode: ThemeMode.light,
  ),
  AppThemeMode.dark => (
    theme: _dark,
    darkTheme: _dark,
    highContrastTheme: null,
    highContrastDarkTheme: null,
    themeMode: ThemeMode.dark,
  ),
  AppThemeMode.highContrast => (
    theme: _highContrastLight,
    darkTheme: _highContrastDark,
    highContrastTheme: _highContrastLight,
    highContrastDarkTheme: _highContrastDark,
    themeMode: ThemeMode.system,
  ),
  AppThemeMode.black => (
    theme: _black,
    darkTheme: _black,
    highContrastTheme: null,
    highContrastDarkTheme: null,
    themeMode: ThemeMode.dark,
  ),
};
