import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_theme_data.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Kolory powierzchni nawigacji: navbar, sidebar, rail, panel boczny.
///
/// W oryginale te powierzchnie dostają paletę `dark` w każdym motywie treści
/// (`MainLayoutStyleTags.tsx`). Pola nazwane jak zmienne `--rcx-sidebar-*`
/// (`tokens.json` -> `sidebar.componentVariables`).
@immutable
final class RcNavTheme extends ThemeExtension<RcNavTheme> {
  const RcNavTheme({
    required this.colors,
    required this.brightness,
    required this.components,
    required this.surfaceDefault,
    required this.surfaceHover,
    required this.surfaceSelected,
    required this.fontDefault,
    required this.fontActive,
    required this.itemHighlighted,
    required this.strokeExtraLight,
    required this.accordionBorder,
    required this.link,
    required this.bannerBackgroundDefault,
    required this.bannerColorDefault,
    required this.bannerBackgroundInfo,
    required this.bannerColorInfo,
    required this.bannerBackgroundSuccess,
    required this.bannerColorSuccess,
    required this.bannerBackgroundWarning,
    required this.bannerColorWarning,
    required this.bannerBackgroundDanger,
    required this.bannerColorDanger,
  });

  /// Zmienne sidebara z ich tokenów zastępczych w palecie [nav]. Banery biorą
  /// kolory statusu z [banners], domyślnie z tej samej palety.
  factory RcNavTheme.fromPalette(
    RcColors nav, {
    required Brightness brightness,
    RcColors? banners,
    bool highContrast = false,
  }) {
    final b = banners ?? nav;
    return RcNavTheme(
      colors: nav,
      brightness: brightness,
      components: RcComponentColors.fromPalette(
        nav,
        highContrast: highContrast,
      ),
      surfaceDefault: nav.surfaceSidebar,
      surfaceHover: nav.surfaceHover,
      surfaceSelected: nav.surfaceSelected,
      fontDefault: nav.fontDefault,
      fontActive: nav.fontTitlesLabels,
      itemHighlighted: nav.fontTitlesLabels,
      strokeExtraLight: nav.strokeLight,
      accordionBorder: nav.strokeLight,
      link: nav.fontTitlesLabels,
      bannerBackgroundDefault: nav.surfaceSidebar,
      bannerColorDefault: nav.fontTitlesLabels,
      bannerBackgroundInfo: b.statusBackgroundInfo,
      bannerColorInfo: b.statusFontOnInfo,
      bannerBackgroundSuccess: b.statusBackgroundSuccess,
      bannerColorSuccess: b.statusFontOnSuccess,
      bannerBackgroundWarning: b.statusBackgroundWarning,
      bannerColorWarning: b.statusFontOnWarning,
      bannerBackgroundDanger: b.statusBackgroundDanger,
      bannerColorDanger: b.statusFontOnDanger,
    );
  }

  /// Motyw nawigacji z najbliższego [Theme].
  static RcNavTheme of(BuildContext context) =>
      Theme.of(context).extension<RcNavTheme>() ??
      (throw FlutterError('Brak RcNavTheme w motywie: użyj buildThemeData.'));

  /// Pełna paleta dla komponentów wewnątrz [RcNavScope].
  final RcColors colors;

  /// Jasność palety nawigacji (dla `ColorScheme` w [RcNavScope]).
  final Brightness brightness;

  /// Role kolorów dla komponentów wewnątrz [RcNavScope].
  final RcComponentColors components;

  final Color surfaceDefault;
  final Color surfaceHover;
  final Color surfaceSelected;
  final Color fontDefault;
  final Color fontActive;
  final Color itemHighlighted;
  final Color strokeExtraLight;
  final Color accordionBorder;
  final Color link;
  final Color bannerBackgroundDefault;
  final Color bannerColorDefault;
  final Color bannerBackgroundInfo;
  final Color bannerColorInfo;
  final Color bannerBackgroundSuccess;
  final Color bannerColorSuccess;
  final Color bannerBackgroundWarning;
  final Color bannerColorWarning;
  final Color bannerBackgroundDanger;
  final Color bannerColorDanger;

  /// Pola kolorów z nazwami zmiennych CSS (testy, kanarek).
  Map<String, Color> get fields => {
    'sidebar-color-surface-default': surfaceDefault,
    'sidebar-color-surface-hover': surfaceHover,
    'sidebar-color-surface-selected': surfaceSelected,
    'sidebar-color-font-default': fontDefault,
    'sidebar-color-font-active': fontActive,
    'sidebar-item-color-highlighted': itemHighlighted,
    'sidebar-color-stroke-extra-light': strokeExtraLight,
    'sidebar-accordion-border-color': accordionBorder,
    'sidebar-link-color': link,
    'sidebar-banner-background-default': bannerBackgroundDefault,
    'sidebar-banner-color-default': bannerColorDefault,
    'sidebar-banner-background-info': bannerBackgroundInfo,
    'sidebar-banner-color-info': bannerColorInfo,
    'sidebar-banner-background-success': bannerBackgroundSuccess,
    'sidebar-banner-color-success': bannerColorSuccess,
    'sidebar-banner-background-warning': bannerBackgroundWarning,
    'sidebar-banner-color-warning': bannerColorWarning,
    'sidebar-banner-background-danger': bannerBackgroundDanger,
    'sidebar-banner-color-danger': bannerColorDanger,
  };

  @override
  RcNavTheme copyWith({
    RcColors? colors,
    Brightness? brightness,
    RcComponentColors? components,
    Color? surfaceDefault,
    Color? surfaceHover,
    Color? surfaceSelected,
    Color? fontDefault,
    Color? fontActive,
    Color? itemHighlighted,
    Color? strokeExtraLight,
    Color? accordionBorder,
    Color? link,
    Color? bannerBackgroundDefault,
    Color? bannerColorDefault,
    Color? bannerBackgroundInfo,
    Color? bannerColorInfo,
    Color? bannerBackgroundSuccess,
    Color? bannerColorSuccess,
    Color? bannerBackgroundWarning,
    Color? bannerColorWarning,
    Color? bannerBackgroundDanger,
    Color? bannerColorDanger,
  }) => RcNavTheme(
    colors: colors ?? this.colors,
    brightness: brightness ?? this.brightness,
    components: components ?? this.components,
    surfaceDefault: surfaceDefault ?? this.surfaceDefault,
    surfaceHover: surfaceHover ?? this.surfaceHover,
    surfaceSelected: surfaceSelected ?? this.surfaceSelected,
    fontDefault: fontDefault ?? this.fontDefault,
    fontActive: fontActive ?? this.fontActive,
    itemHighlighted: itemHighlighted ?? this.itemHighlighted,
    strokeExtraLight: strokeExtraLight ?? this.strokeExtraLight,
    accordionBorder: accordionBorder ?? this.accordionBorder,
    link: link ?? this.link,
    bannerBackgroundDefault:
        bannerBackgroundDefault ?? this.bannerBackgroundDefault,
    bannerColorDefault: bannerColorDefault ?? this.bannerColorDefault,
    bannerBackgroundInfo: bannerBackgroundInfo ?? this.bannerBackgroundInfo,
    bannerColorInfo: bannerColorInfo ?? this.bannerColorInfo,
    bannerBackgroundSuccess:
        bannerBackgroundSuccess ?? this.bannerBackgroundSuccess,
    bannerColorSuccess: bannerColorSuccess ?? this.bannerColorSuccess,
    bannerBackgroundWarning:
        bannerBackgroundWarning ?? this.bannerBackgroundWarning,
    bannerColorWarning: bannerColorWarning ?? this.bannerColorWarning,
    bannerBackgroundDanger:
        bannerBackgroundDanger ?? this.bannerBackgroundDanger,
    bannerColorDanger: bannerColorDanger ?? this.bannerColorDanger,
  );

  @override
  RcNavTheme lerp(RcNavTheme? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return RcNavTheme(
      colors: colors.lerp(other.colors, t),
      brightness: t < .5 ? brightness : other.brightness,
      components: components.lerp(other.components, t),
      surfaceDefault: l(surfaceDefault, other.surfaceDefault),
      surfaceHover: l(surfaceHover, other.surfaceHover),
      surfaceSelected: l(surfaceSelected, other.surfaceSelected),
      fontDefault: l(fontDefault, other.fontDefault),
      fontActive: l(fontActive, other.fontActive),
      itemHighlighted: l(itemHighlighted, other.itemHighlighted),
      strokeExtraLight: l(strokeExtraLight, other.strokeExtraLight),
      accordionBorder: l(accordionBorder, other.accordionBorder),
      link: l(link, other.link),
      bannerBackgroundDefault: l(
        bannerBackgroundDefault,
        other.bannerBackgroundDefault,
      ),
      bannerColorDefault: l(bannerColorDefault, other.bannerColorDefault),
      bannerBackgroundInfo: l(bannerBackgroundInfo, other.bannerBackgroundInfo),
      bannerColorInfo: l(bannerColorInfo, other.bannerColorInfo),
      bannerBackgroundSuccess: l(
        bannerBackgroundSuccess,
        other.bannerBackgroundSuccess,
      ),
      bannerColorSuccess: l(bannerColorSuccess, other.bannerColorSuccess),
      bannerBackgroundWarning: l(
        bannerBackgroundWarning,
        other.bannerBackgroundWarning,
      ),
      bannerColorWarning: l(bannerColorWarning, other.bannerColorWarning),
      bannerBackgroundDanger: l(
        bannerBackgroundDanger,
        other.bannerBackgroundDanger,
      ),
      bannerColorDanger: l(bannerColorDanger, other.bannerColorDanger),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcNavTheme &&
          other.colors == colors &&
          other.brightness == brightness &&
          other.components == components &&
          mapEquals(other.fields, fields);

  @override
  int get hashCode => Object.hash(
    colors,
    brightness,
    components,
    Object.hashAll(fields.values),
  );
}

/// Poddrzewo nawigacji: podmienia [RcColors] (i resztę motywu Material) na
/// paletę [RcNavTheme.colors].
///
/// Te same komponenty w sidebarze i navbarze same biorą wtedy paletę
/// nawigacji, jak `PaletteStyleTag theme='dark'` w oryginale.
class RcNavScope extends StatelessWidget {
  const RcNavScope({required this.child, super.key});

  final Widget child;

  static final _cache = Expando<ThemeData>('RcNavScope');

  /// Motyw nawigacji dla motywu [theme] (zapamiętany dla tego obiektu).
  static ThemeData navThemeOf(ThemeData theme) =>
      _cache[theme] ??= buildThemeData(
        RcThemeBundle(
          id: 'nav',
          brightness: _ext<RcNavTheme>(theme).brightness,
          colors: _ext<RcNavTheme>(theme).colors,
          nav: _ext<RcNavTheme>(theme),
          components: _ext<RcNavTheme>(theme).components,
          code: _ext<RcCodeColors>(theme),
          type: _ext<RcTypography>(theme),
          metrics: _ext<RcMetrics>(theme),
        ),
      );

  static T _ext<T>(ThemeData theme) =>
      theme.extension<T>() ??
      (throw FlutterError('Brak $T w motywie: użyj buildThemeData.'));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Zagnieżdżony zakres niczego już nie zmienia, ale [Theme] zostaje: inna
    // budowa drzewa po zmianie motywu zgubiłaby stan poddrzewa.
    final nested =
        theme.extension<RcColors>() == _ext<RcNavTheme>(theme).colors;
    return Theme(data: nested ? theme : navThemeOf(theme), child: child);
  }
}
