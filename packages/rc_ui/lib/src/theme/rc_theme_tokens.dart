import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_button_colors.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_theme_data.dart';

// Tablica tokenów motywu własnego (THM-03). Nazwy palety jak w fuselage
// (`docs/design/tokens.json`), przyciski `button-<wariant>-<stan>`, nawigacja z
// przedrostkiem `nav-`, blok kodu z `code-`. Test `rc_theme_tokens_test.dart` pilnuje,
// że każdy token zmienia dokładnie jedno pole motywu.

/// Grupy tokenów w edytorze motywu.
enum RcTokenGroup {
  surface,
  stroke,
  font,
  status,
  badge,
  presence,
  shadow,
  button,
  nav,
  code,
}

/// Kolor motywu do zmiany w edytorze i w pliku motywu.
final class RcThemeToken {
  const RcThemeToken(this.name, this.group, this._read);

  /// Nazwa w pliku motywu, np. `surface-room`.
  final String name;
  final RcTokenGroup group;
  final Color Function(RcThemeBundle bundle) _read;

  /// Wartość tokenu w motywie [bundle].
  Color read(RcThemeBundle bundle) => _read(bundle);

  @override
  String toString() => 'RcThemeToken($name)';
}

/// Wszystkie tokeny w kolejności edytora (grupami).
final List<RcThemeToken> rcThemeTokens = List.unmodifiable(<RcThemeToken>[
  RcThemeToken(
    'surface-light',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceLight,
  ),
  RcThemeToken(
    'surface-tint',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceTint,
  ),
  RcThemeToken(
    'surface-room',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceRoom,
  ),
  RcThemeToken(
    'surface-neutral',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceNeutral,
  ),
  RcThemeToken(
    'surface-disabled',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceDisabled,
  ),
  RcThemeToken(
    'surface-hover',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceHover,
  ),
  RcThemeToken(
    'surface-selected',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceSelected,
  ),
  RcThemeToken(
    'surface-dark',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceDark,
  ),
  RcThemeToken(
    'surface-featured',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceFeatured,
  ),
  RcThemeToken(
    'surface-featured-hover',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceFeaturedHover,
  ),
  RcThemeToken(
    'surface-overlay',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceOverlay,
  ),
  RcThemeToken(
    'surface-sidebar',
    RcTokenGroup.surface,
    (b) => b.colors.surfaceSidebar,
  ),
  RcThemeToken(
    'stroke-extra-light',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeExtraLight,
  ),
  RcThemeToken(
    'stroke-light',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeLight,
  ),
  RcThemeToken(
    'stroke-medium',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeMedium,
  ),
  RcThemeToken('stroke-dark', RcTokenGroup.stroke, (b) => b.colors.strokeDark),
  RcThemeToken(
    'stroke-extra-dark',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeExtraDark,
  ),
  RcThemeToken(
    'stroke-extra-light-highlight',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeExtraLightHighlight,
  ),
  RcThemeToken(
    'stroke-highlight',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeHighlight,
  ),
  RcThemeToken(
    'stroke-extra-light-error',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeExtraLightError,
  ),
  RcThemeToken(
    'stroke-error',
    RcTokenGroup.stroke,
    (b) => b.colors.strokeError,
  ),
  RcThemeToken('font-white', RcTokenGroup.font, (b) => b.colors.fontWhite),
  RcThemeToken(
    'font-disabled',
    RcTokenGroup.font,
    (b) => b.colors.fontDisabled,
  ),
  RcThemeToken(
    'font-annotation',
    RcTokenGroup.font,
    (b) => b.colors.fontAnnotation,
  ),
  RcThemeToken('font-hint', RcTokenGroup.font, (b) => b.colors.fontHint),
  RcThemeToken(
    'font-secondary-info',
    RcTokenGroup.font,
    (b) => b.colors.fontSecondaryInfo,
  ),
  RcThemeToken('font-default', RcTokenGroup.font, (b) => b.colors.fontDefault),
  RcThemeToken(
    'font-titles-labels',
    RcTokenGroup.font,
    (b) => b.colors.fontTitlesLabels,
  ),
  RcThemeToken('font-info', RcTokenGroup.font, (b) => b.colors.fontInfo),
  RcThemeToken('font-danger', RcTokenGroup.font, (b) => b.colors.fontDanger),
  RcThemeToken(
    'font-pure-black',
    RcTokenGroup.font,
    (b) => b.colors.fontPureBlack,
  ),
  RcThemeToken(
    'font-pure-white',
    RcTokenGroup.font,
    (b) => b.colors.fontPureWhite,
  ),
  RcThemeToken(
    'status-background-info',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundInfo,
  ),
  RcThemeToken(
    'status-background-success',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundSuccess,
  ),
  RcThemeToken(
    'status-background-danger',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundDanger,
  ),
  RcThemeToken(
    'status-background-warning',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundWarning,
  ),
  RcThemeToken(
    'status-background-warning-2',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundWarning2,
  ),
  RcThemeToken(
    'status-background-service-1',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundService1,
  ),
  RcThemeToken(
    'status-background-service-2',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundService2,
  ),
  RcThemeToken(
    'status-background-service-3',
    RcTokenGroup.status,
    (b) => b.colors.statusBackgroundService3,
  ),
  RcThemeToken(
    'status-font-on-info',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnInfo,
  ),
  RcThemeToken(
    'status-font-on-success',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnSuccess,
  ),
  RcThemeToken(
    'status-font-on-danger',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnDanger,
  ),
  RcThemeToken(
    'status-font-on-warning',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnWarning,
  ),
  RcThemeToken(
    'status-font-on-warning-2',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnWarning2,
  ),
  RcThemeToken(
    'status-font-on-service-1',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnService1,
  ),
  RcThemeToken(
    'status-font-on-service-2',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnService2,
  ),
  RcThemeToken(
    'status-font-on-service-3',
    RcTokenGroup.status,
    (b) => b.colors.statusFontOnService3,
  ),
  RcThemeToken(
    'status-bullet-online',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletOnline,
  ),
  RcThemeToken(
    'status-bullet-away',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletAway,
  ),
  RcThemeToken(
    'status-bullet-busy',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletBusy,
  ),
  RcThemeToken(
    'status-bullet-disabled',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletDisabled,
  ),
  RcThemeToken(
    'status-bullet-offline',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletOffline,
  ),
  RcThemeToken(
    'status-bullet-loading',
    RcTokenGroup.presence,
    (b) => b.colors.statusBulletLoading,
  ),
  RcThemeToken(
    'badge-background-level-0',
    RcTokenGroup.badge,
    (b) => b.colors.badgeLevel0,
  ),
  RcThemeToken(
    'badge-background-level-1',
    RcTokenGroup.badge,
    (b) => b.colors.badgeLevel1,
  ),
  RcThemeToken(
    'badge-background-level-2',
    RcTokenGroup.badge,
    (b) => b.colors.badgeLevel2,
  ),
  RcThemeToken(
    'badge-background-level-3',
    RcTokenGroup.badge,
    (b) => b.colors.badgeLevel3,
  ),
  RcThemeToken(
    'badge-background-level-4',
    RcTokenGroup.badge,
    (b) => b.colors.badgeLevel4,
  ),
  RcThemeToken(
    'shadow-highlight',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowHighlight,
  ),
  RcThemeToken(
    'shadow-danger',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowDanger,
  ),
  RcThemeToken(
    'shadow-elevation-border',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowElevationBorder,
  ),
  RcThemeToken(
    'shadow-elevation-1',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowElevation1,
  ),
  RcThemeToken(
    'shadow-elevation-2x',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowElevation2x,
  ),
  RcThemeToken(
    'shadow-elevation-2y',
    RcTokenGroup.shadow,
    (b) => b.colors.shadowElevation2y,
  ),
  RcThemeToken(
    'button-primary-background',
    RcTokenGroup.button,
    (b) => b.colors.primary.background,
  ),
  RcThemeToken(
    'button-primary-background-hover',
    RcTokenGroup.button,
    (b) => b.colors.primary.backgroundHover,
  ),
  RcThemeToken(
    'button-primary-background-press',
    RcTokenGroup.button,
    (b) => b.colors.primary.backgroundPress,
  ),
  RcThemeToken(
    'button-primary-background-focus',
    RcTokenGroup.button,
    (b) => b.colors.primary.backgroundFocus,
  ),
  RcThemeToken(
    'button-primary-background-keyfocus',
    RcTokenGroup.button,
    (b) => b.colors.primary.backgroundKeyfocus,
  ),
  RcThemeToken(
    'button-primary-background-disabled',
    RcTokenGroup.button,
    (b) => b.colors.primary.backgroundDisabled,
  ),
  RcThemeToken(
    'button-primary-font',
    RcTokenGroup.button,
    (b) => b.colors.primary.font,
  ),
  RcThemeToken(
    'button-primary-font-disabled',
    RcTokenGroup.button,
    (b) => b.colors.primary.fontDisabled,
  ),
  RcThemeToken(
    'button-secondary-background',
    RcTokenGroup.button,
    (b) => b.colors.secondary.background,
  ),
  RcThemeToken(
    'button-secondary-background-hover',
    RcTokenGroup.button,
    (b) => b.colors.secondary.backgroundHover,
  ),
  RcThemeToken(
    'button-secondary-background-press',
    RcTokenGroup.button,
    (b) => b.colors.secondary.backgroundPress,
  ),
  RcThemeToken(
    'button-secondary-background-focus',
    RcTokenGroup.button,
    (b) => b.colors.secondary.backgroundFocus,
  ),
  RcThemeToken(
    'button-secondary-background-keyfocus',
    RcTokenGroup.button,
    (b) => b.colors.secondary.backgroundKeyfocus,
  ),
  RcThemeToken(
    'button-secondary-background-disabled',
    RcTokenGroup.button,
    (b) => b.colors.secondary.backgroundDisabled,
  ),
  RcThemeToken(
    'button-secondary-font',
    RcTokenGroup.button,
    (b) => b.colors.secondary.font,
  ),
  RcThemeToken(
    'button-secondary-font-disabled',
    RcTokenGroup.button,
    (b) => b.colors.secondary.fontDisabled,
  ),
  RcThemeToken(
    'button-secondary-danger-background',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.background,
  ),
  RcThemeToken(
    'button-secondary-danger-background-hover',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.backgroundHover,
  ),
  RcThemeToken(
    'button-secondary-danger-background-press',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.backgroundPress,
  ),
  RcThemeToken(
    'button-secondary-danger-background-focus',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.backgroundFocus,
  ),
  RcThemeToken(
    'button-secondary-danger-background-keyfocus',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.backgroundKeyfocus,
  ),
  RcThemeToken(
    'button-secondary-danger-background-disabled',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.backgroundDisabled,
  ),
  RcThemeToken(
    'button-secondary-danger-font',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.font,
  ),
  RcThemeToken(
    'button-secondary-danger-font-disabled',
    RcTokenGroup.button,
    (b) => b.colors.secondaryDanger.fontDisabled,
  ),
  RcThemeToken(
    'button-danger-background',
    RcTokenGroup.button,
    (b) => b.colors.danger.background,
  ),
  RcThemeToken(
    'button-danger-background-hover',
    RcTokenGroup.button,
    (b) => b.colors.danger.backgroundHover,
  ),
  RcThemeToken(
    'button-danger-background-press',
    RcTokenGroup.button,
    (b) => b.colors.danger.backgroundPress,
  ),
  RcThemeToken(
    'button-danger-background-focus',
    RcTokenGroup.button,
    (b) => b.colors.danger.backgroundFocus,
  ),
  RcThemeToken(
    'button-danger-background-keyfocus',
    RcTokenGroup.button,
    (b) => b.colors.danger.backgroundKeyfocus,
  ),
  RcThemeToken(
    'button-danger-background-disabled',
    RcTokenGroup.button,
    (b) => b.colors.danger.backgroundDisabled,
  ),
  RcThemeToken(
    'button-danger-font',
    RcTokenGroup.button,
    (b) => b.colors.danger.font,
  ),
  RcThemeToken(
    'button-danger-font-disabled',
    RcTokenGroup.button,
    (b) => b.colors.danger.fontDisabled,
  ),
  RcThemeToken(
    'button-success-background',
    RcTokenGroup.button,
    (b) => b.colors.success.background,
  ),
  RcThemeToken(
    'button-success-background-hover',
    RcTokenGroup.button,
    (b) => b.colors.success.backgroundHover,
  ),
  RcThemeToken(
    'button-success-background-press',
    RcTokenGroup.button,
    (b) => b.colors.success.backgroundPress,
  ),
  RcThemeToken(
    'button-success-background-focus',
    RcTokenGroup.button,
    (b) => b.colors.success.backgroundFocus,
  ),
  RcThemeToken(
    'button-success-background-keyfocus',
    RcTokenGroup.button,
    (b) => b.colors.success.backgroundKeyfocus,
  ),
  RcThemeToken(
    'button-success-background-disabled',
    RcTokenGroup.button,
    (b) => b.colors.success.backgroundDisabled,
  ),
  RcThemeToken(
    'button-success-font',
    RcTokenGroup.button,
    (b) => b.colors.success.font,
  ),
  RcThemeToken(
    'button-success-font-disabled',
    RcTokenGroup.button,
    (b) => b.colors.success.fontDisabled,
  ),
  RcThemeToken(
    'nav-surface-light',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceLight,
  ),
  RcThemeToken(
    'nav-surface-tint',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceTint,
  ),
  RcThemeToken(
    'nav-surface-room',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceRoom,
  ),
  RcThemeToken(
    'nav-surface-neutral',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceNeutral,
  ),
  RcThemeToken(
    'nav-surface-disabled',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceDisabled,
  ),
  RcThemeToken(
    'nav-surface-hover',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceHover,
  ),
  RcThemeToken(
    'nav-surface-selected',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceSelected,
  ),
  RcThemeToken(
    'nav-surface-dark',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceDark,
  ),
  RcThemeToken(
    'nav-surface-featured',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceFeatured,
  ),
  RcThemeToken(
    'nav-surface-featured-hover',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceFeaturedHover,
  ),
  RcThemeToken(
    'nav-surface-overlay',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceOverlay,
  ),
  RcThemeToken(
    'nav-surface-sidebar',
    RcTokenGroup.nav,
    (b) => b.nav.colors.surfaceSidebar,
  ),
  RcThemeToken(
    'nav-stroke-extra-light',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeExtraLight,
  ),
  RcThemeToken(
    'nav-stroke-light',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeLight,
  ),
  RcThemeToken(
    'nav-stroke-medium',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeMedium,
  ),
  RcThemeToken(
    'nav-stroke-dark',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeDark,
  ),
  RcThemeToken(
    'nav-stroke-extra-dark',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeExtraDark,
  ),
  RcThemeToken(
    'nav-stroke-extra-light-highlight',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeExtraLightHighlight,
  ),
  RcThemeToken(
    'nav-stroke-highlight',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeHighlight,
  ),
  RcThemeToken(
    'nav-stroke-extra-light-error',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeExtraLightError,
  ),
  RcThemeToken(
    'nav-stroke-error',
    RcTokenGroup.nav,
    (b) => b.nav.colors.strokeError,
  ),
  RcThemeToken(
    'nav-font-white',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontWhite,
  ),
  RcThemeToken(
    'nav-font-disabled',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontDisabled,
  ),
  RcThemeToken(
    'nav-font-annotation',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontAnnotation,
  ),
  RcThemeToken('nav-font-hint', RcTokenGroup.nav, (b) => b.nav.colors.fontHint),
  RcThemeToken(
    'nav-font-secondary-info',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontSecondaryInfo,
  ),
  RcThemeToken(
    'nav-font-default',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontDefault,
  ),
  RcThemeToken(
    'nav-font-titles-labels',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontTitlesLabels,
  ),
  RcThemeToken('nav-font-info', RcTokenGroup.nav, (b) => b.nav.colors.fontInfo),
  RcThemeToken(
    'nav-font-danger',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontDanger,
  ),
  RcThemeToken(
    'nav-font-pure-black',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontPureBlack,
  ),
  RcThemeToken(
    'nav-font-pure-white',
    RcTokenGroup.nav,
    (b) => b.nav.colors.fontPureWhite,
  ),
  RcThemeToken(
    'nav-shadow-highlight',
    RcTokenGroup.nav,
    (b) => b.nav.colors.shadowHighlight,
  ),
  RcThemeToken('code-background', RcTokenGroup.code, (b) => b.code.background),
  RcThemeToken('code-text', RcTokenGroup.code, (b) => b.code.text),
  RcThemeToken('code-selection', RcTokenGroup.code, (b) => b.code.selection),
  RcThemeToken('code-keyword', RcTokenGroup.code, (b) => b.code.keyword),
  RcThemeToken('code-title', RcTokenGroup.code, (b) => b.code.title),
  RcThemeToken('code-string', RcTokenGroup.code, (b) => b.code.string),
  RcThemeToken('code-number', RcTokenGroup.code, (b) => b.code.number),
  RcThemeToken('code-comment', RcTokenGroup.code, (b) => b.code.comment),
  RcThemeToken('code-built-in', RcTokenGroup.code, (b) => b.code.builtIn),
  RcThemeToken('code-attribute', RcTokenGroup.code, (b) => b.code.attribute),
  RcThemeToken('code-variable', RcTokenGroup.code, (b) => b.code.variable),
  RcThemeToken('code-addition', RcTokenGroup.code, (b) => b.code.addition),
  RcThemeToken('code-deletion', RcTokenGroup.code, (b) => b.code.deletion),
]);

/// Tokeny po nazwie.
final Map<String, RcThemeToken> rcThemeTokensByName = Map.unmodifiable({
  for (final token in rcThemeTokens) token.name: token,
});

/// Paleta [base] z kolorami z [tokens] (nazwy z przedrostkiem [prefix], np. `nav-`).
RcColors rcPaletteWithTokens(
  RcColors base,
  Map<String, Color> tokens, {
  String prefix = '',
}) => RcColors(
  surfaceLight: tokens['${prefix}surface-light'] ?? base.surfaceLight,
  surfaceTint: tokens['${prefix}surface-tint'] ?? base.surfaceTint,
  surfaceRoom: tokens['${prefix}surface-room'] ?? base.surfaceRoom,
  surfaceNeutral: tokens['${prefix}surface-neutral'] ?? base.surfaceNeutral,
  surfaceDisabled: tokens['${prefix}surface-disabled'] ?? base.surfaceDisabled,
  surfaceHover: tokens['${prefix}surface-hover'] ?? base.surfaceHover,
  surfaceSelected: tokens['${prefix}surface-selected'] ?? base.surfaceSelected,
  surfaceDark: tokens['${prefix}surface-dark'] ?? base.surfaceDark,
  surfaceFeatured: tokens['${prefix}surface-featured'] ?? base.surfaceFeatured,
  surfaceFeaturedHover:
      tokens['${prefix}surface-featured-hover'] ?? base.surfaceFeaturedHover,
  surfaceOverlay: tokens['${prefix}surface-overlay'] ?? base.surfaceOverlay,
  surfaceSidebar: tokens['${prefix}surface-sidebar'] ?? base.surfaceSidebar,
  strokeExtraLight:
      tokens['${prefix}stroke-extra-light'] ?? base.strokeExtraLight,
  strokeLight: tokens['${prefix}stroke-light'] ?? base.strokeLight,
  strokeMedium: tokens['${prefix}stroke-medium'] ?? base.strokeMedium,
  strokeDark: tokens['${prefix}stroke-dark'] ?? base.strokeDark,
  strokeExtraDark: tokens['${prefix}stroke-extra-dark'] ?? base.strokeExtraDark,
  strokeExtraLightHighlight:
      tokens['${prefix}stroke-extra-light-highlight'] ??
      base.strokeExtraLightHighlight,
  strokeHighlight: tokens['${prefix}stroke-highlight'] ?? base.strokeHighlight,
  strokeExtraLightError:
      tokens['${prefix}stroke-extra-light-error'] ?? base.strokeExtraLightError,
  strokeError: tokens['${prefix}stroke-error'] ?? base.strokeError,
  fontWhite: tokens['${prefix}font-white'] ?? base.fontWhite,
  fontDisabled: tokens['${prefix}font-disabled'] ?? base.fontDisabled,
  fontAnnotation: tokens['${prefix}font-annotation'] ?? base.fontAnnotation,
  fontHint: tokens['${prefix}font-hint'] ?? base.fontHint,
  fontSecondaryInfo:
      tokens['${prefix}font-secondary-info'] ?? base.fontSecondaryInfo,
  fontDefault: tokens['${prefix}font-default'] ?? base.fontDefault,
  fontTitlesLabels:
      tokens['${prefix}font-titles-labels'] ?? base.fontTitlesLabels,
  fontInfo: tokens['${prefix}font-info'] ?? base.fontInfo,
  fontDanger: tokens['${prefix}font-danger'] ?? base.fontDanger,
  fontPureBlack: tokens['${prefix}font-pure-black'] ?? base.fontPureBlack,
  fontPureWhite: tokens['${prefix}font-pure-white'] ?? base.fontPureWhite,
  statusBackgroundInfo:
      tokens['${prefix}status-background-info'] ?? base.statusBackgroundInfo,
  statusBackgroundSuccess:
      tokens['${prefix}status-background-success'] ??
      base.statusBackgroundSuccess,
  statusBackgroundDanger:
      tokens['${prefix}status-background-danger'] ??
      base.statusBackgroundDanger,
  statusBackgroundWarning:
      tokens['${prefix}status-background-warning'] ??
      base.statusBackgroundWarning,
  statusBackgroundWarning2:
      tokens['${prefix}status-background-warning-2'] ??
      base.statusBackgroundWarning2,
  statusBackgroundService1:
      tokens['${prefix}status-background-service-1'] ??
      base.statusBackgroundService1,
  statusBackgroundService2:
      tokens['${prefix}status-background-service-2'] ??
      base.statusBackgroundService2,
  statusBackgroundService3:
      tokens['${prefix}status-background-service-3'] ??
      base.statusBackgroundService3,
  statusFontOnInfo:
      tokens['${prefix}status-font-on-info'] ?? base.statusFontOnInfo,
  statusFontOnSuccess:
      tokens['${prefix}status-font-on-success'] ?? base.statusFontOnSuccess,
  statusFontOnDanger:
      tokens['${prefix}status-font-on-danger'] ?? base.statusFontOnDanger,
  statusFontOnWarning:
      tokens['${prefix}status-font-on-warning'] ?? base.statusFontOnWarning,
  statusFontOnWarning2:
      tokens['${prefix}status-font-on-warning-2'] ?? base.statusFontOnWarning2,
  statusFontOnService1:
      tokens['${prefix}status-font-on-service-1'] ?? base.statusFontOnService1,
  statusFontOnService2:
      tokens['${prefix}status-font-on-service-2'] ?? base.statusFontOnService2,
  statusFontOnService3:
      tokens['${prefix}status-font-on-service-3'] ?? base.statusFontOnService3,
  statusBulletOnline:
      tokens['${prefix}status-bullet-online'] ?? base.statusBulletOnline,
  statusBulletAway:
      tokens['${prefix}status-bullet-away'] ?? base.statusBulletAway,
  statusBulletBusy:
      tokens['${prefix}status-bullet-busy'] ?? base.statusBulletBusy,
  statusBulletDisabled:
      tokens['${prefix}status-bullet-disabled'] ?? base.statusBulletDisabled,
  statusBulletOffline:
      tokens['${prefix}status-bullet-offline'] ?? base.statusBulletOffline,
  statusBulletLoading:
      tokens['${prefix}status-bullet-loading'] ?? base.statusBulletLoading,
  badgeLevel0: tokens['${prefix}badge-background-level-0'] ?? base.badgeLevel0,
  badgeLevel1: tokens['${prefix}badge-background-level-1'] ?? base.badgeLevel1,
  badgeLevel2: tokens['${prefix}badge-background-level-2'] ?? base.badgeLevel2,
  badgeLevel3: tokens['${prefix}badge-background-level-3'] ?? base.badgeLevel3,
  badgeLevel4: tokens['${prefix}badge-background-level-4'] ?? base.badgeLevel4,
  shadowHighlight: tokens['${prefix}shadow-highlight'] ?? base.shadowHighlight,
  shadowDanger: tokens['${prefix}shadow-danger'] ?? base.shadowDanger,
  shadowElevationBorder:
      tokens['${prefix}shadow-elevation-border'] ?? base.shadowElevationBorder,
  shadowElevation1:
      tokens['${prefix}shadow-elevation-1'] ?? base.shadowElevation1,
  shadowElevation2x:
      tokens['${prefix}shadow-elevation-2x'] ?? base.shadowElevation2x,
  shadowElevation2y:
      tokens['${prefix}shadow-elevation-2y'] ?? base.shadowElevation2y,
  primary: _button(base.primary, tokens, '${prefix}button-primary-'),
  secondary: _button(base.secondary, tokens, '${prefix}button-secondary-'),
  secondaryDanger: _button(
    base.secondaryDanger,
    tokens,
    '${prefix}button-secondary-danger-',
  ),
  danger: _button(base.danger, tokens, '${prefix}button-danger-'),
  success: _button(base.success, tokens, '${prefix}button-success-'),
);

RcButtonColors _button(
  RcButtonColors base,
  Map<String, Color> tokens,
  String prefix,
) => RcButtonColors(
  background: tokens['${prefix}background'] ?? base.background,
  backgroundHover: tokens['${prefix}background-hover'] ?? base.backgroundHover,
  backgroundPress: tokens['${prefix}background-press'] ?? base.backgroundPress,
  backgroundFocus: tokens['${prefix}background-focus'] ?? base.backgroundFocus,
  backgroundKeyfocus:
      tokens['${prefix}background-keyfocus'] ?? base.backgroundKeyfocus,
  backgroundDisabled:
      tokens['${prefix}background-disabled'] ?? base.backgroundDisabled,
  font: tokens['${prefix}font'] ?? base.font,
  fontDisabled: tokens['${prefix}font-disabled'] ?? base.fontDisabled,
);

/// Kolory bloku kodu [base] z kolorami `code-…` z [tokens].
RcCodeColors rcCodeWithTokens(RcCodeColors base, Map<String, Color> tokens) =>
    base.copyWith(
      background: tokens['code-background'],
      text: tokens['code-text'],
      selection: tokens['code-selection'],
      keyword: tokens['code-keyword'],
      title: tokens['code-title'],
      string: tokens['code-string'],
      number: tokens['code-number'],
      comment: tokens['code-comment'],
      builtIn: tokens['code-built-in'],
      attribute: tokens['code-attribute'],
      variable: tokens['code-variable'],
      addition: tokens['code-addition'],
      deletion: tokens['code-deletion'],
    );
