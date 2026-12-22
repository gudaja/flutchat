import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('jasny i ciemny są stałe', () {
    final light = themesFor(AppThemeMode.light);
    expect(light.themeMode, ThemeMode.light);
    expect(light.theme.brightness, Brightness.light);
    expect(light.highContrastTheme, isNull);

    final dark = themesFor(AppThemeMode.dark);
    expect(dark.themeMode, ThemeMode.dark);
    expect(dark.darkTheme!.brightness, Brightness.dark);
  });

  test('systemowy idzie za systemem, łącznie z wysokim kontrastem', () {
    final system = themesFor(AppThemeMode.system);
    expect(system.themeMode, ThemeMode.system);
    expect(system.highContrastTheme, isNotNull);
    expect(system.highContrastDarkTheme, isNotNull);
  });

  test('wysoki kontrast mocniej odróżnia tekst od tła', () {
    double contrast(ThemeData theme) {
      final scheme = theme.colorScheme;
      final a = scheme.onSurfaceVariant.computeLuminance();
      final b = scheme.surface.computeLuminance();
      return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
    }

    final normal = themesFor(AppThemeMode.light).theme;
    final high = themesFor(AppThemeMode.highContrast);
    expect(contrast(high.theme), greaterThan(contrast(normal)));
    expect(high.darkTheme!.brightness, Brightness.dark);
  });

  test('czarny ma czarne tło', () {
    final black = themesFor(AppThemeMode.black);
    expect(black.themeMode, ThemeMode.dark);
    expect(black.darkTheme!.colorScheme.surface, const Color(0xFF000000));
  });
}
