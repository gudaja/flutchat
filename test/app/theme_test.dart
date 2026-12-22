import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  RcColors colorsOf(ThemeData? theme) => theme!.extension<RcColors>()!;

  test('systemowy: jasny, ciemny i wysoki kontrast według systemu', () {
    final system = themesFor(AppThemeMode.system);
    expect(system.themeMode, ThemeMode.system);
    expect(colorsOf(system.theme), RcThemes.light().colors);
    expect(colorsOf(system.darkTheme), RcThemes.dark().colors);
    expect(colorsOf(system.highContrastTheme), RcThemes.highContrast().colors);
  });

  for (final (mode, bundle, themeMode) in [
    (AppThemeMode.light, RcThemes.light(), ThemeMode.light),
    (AppThemeMode.dark, RcThemes.dark(), ThemeMode.dark),
    (AppThemeMode.highContrast, RcThemes.highContrast(), ThemeMode.light),
    (AppThemeMode.black, RcThemes.black(), ThemeMode.dark),
  ]) {
    test('${mode.name} nie zależy od ustawień systemu', () {
      final themes = themesFor(mode);
      expect(themes.themeMode, themeMode);
      expect(colorsOf(themes.theme), bundle.colors);
      expect(colorsOf(themes.darkTheme), bundle.colors);
      expect(themes.highContrastTheme, isNull);
    });
  }

  test('telefon ma większe cele dotykowe niż komputer', () {
    double target(TargetPlatform platform) => themesFor(
      AppThemeMode.light,
      platform: platform,
    ).theme.extension<RcMetrics>()!.minTapTarget;
    expect(
      target(TargetPlatform.android),
      greaterThan(target(TargetPlatform.linux)),
    );
    expect(target(TargetPlatform.iOS), target(TargetPlatform.android));
    expect(target(TargetPlatform.windows), target(TargetPlatform.linux));
  });
}
