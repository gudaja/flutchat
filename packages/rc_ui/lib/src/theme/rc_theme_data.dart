import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_button_colors.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_nav_theme.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Komplet motywu: wszystko, z czego widżety biorą kolory i wymiary.
@immutable
final class RcThemeBundle {
  const RcThemeBundle({
    required this.id,
    required this.brightness,
    required this.colors,
    required this.components,
    required this.nav,
    required this.code,
    required this.type,
    required this.metrics,
  });

  /// `light`, `dark`, `high-contrast`, `black`, `canary` albo id motywu własnego.
  final String id;
  final Brightness brightness;
  final RcColors colors;
  final RcComponentColors components;
  final RcNavTheme nav;
  final RcCodeColors code;
  final RcTypography type;
  final RcMetrics metrics;

  /// Cienie liczone z [colors], więc zawsze zgodne z paletą.
  RcShadows get shadows => RcShadows.fromColors(colors);

  RcThemeBundle copyWith({
    String? id,
    Brightness? brightness,
    RcColors? colors,
    RcComponentColors? components,
    RcNavTheme? nav,
    RcCodeColors? code,
    RcTypography? type,
    RcMetrics? metrics,
  }) => RcThemeBundle(
    id: id ?? this.id,
    brightness: brightness ?? this.brightness,
    colors: colors ?? this.colors,
    components: components ?? this.components,
    nav: nav ?? this.nav,
    code: code ?? this.code,
    type: type ?? this.type,
    metrics: metrics ?? this.metrics,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcThemeBundle &&
          other.id == id &&
          other.brightness == brightness &&
          other.colors == colors &&
          other.components == components &&
          other.nav == nav &&
          other.code == code &&
          other.type == type &&
          other.metrics == metrics;

  @override
  int get hashCode =>
      Object.hash(id, brightness, colors, components, nav, code, type, metrics);
}

/// [ColorScheme] Material 3 z tokenów (tabela §2.3 specyfikacji).
///
/// Nasze komponenty go nie używają; służy widżetom Material użytym awaryjnie.
ColorScheme buildColorScheme(RcColors c, Brightness brightness) => ColorScheme(
  brightness: brightness,
  primary: c.primary.background,
  onPrimary: c.primary.font,
  primaryContainer: c.statusBackgroundInfo,
  onPrimaryContainer: c.statusFontOnInfo,
  primaryFixed: c.primary.background,
  primaryFixedDim: c.primary.backgroundHover,
  onPrimaryFixed: c.primary.font,
  onPrimaryFixedVariant: c.primary.font,
  secondary: c.secondary.background,
  onSecondary: c.secondary.font,
  secondaryContainer: c.surfaceSelected,
  onSecondaryContainer: c.fontTitlesLabels,
  secondaryFixed: c.secondary.background,
  secondaryFixedDim: c.secondary.backgroundHover,
  onSecondaryFixed: c.secondary.font,
  onSecondaryFixedVariant: c.secondary.font,
  tertiary: c.surfaceFeatured,
  onTertiary: c.fontPureWhite,
  tertiaryContainer: c.statusBackgroundService2,
  onTertiaryContainer: c.statusFontOnService2,
  tertiaryFixed: c.surfaceFeatured,
  tertiaryFixedDim: c.surfaceFeaturedHover,
  onTertiaryFixed: c.fontPureWhite,
  onTertiaryFixedVariant: c.fontPureWhite,
  error: c.danger.background,
  onError: c.danger.font,
  errorContainer: c.statusBackgroundDanger,
  onErrorContainer: c.statusFontOnDanger,
  surface: c.surfaceRoom,
  onSurface: c.fontDefault,
  surfaceDim: c.surfaceTint,
  surfaceBright: c.surfaceLight,
  surfaceContainerLowest: c.surfaceRoom,
  surfaceContainerLow: c.surfaceTint,
  surfaceContainer: c.surfaceLight,
  surfaceContainerHigh: c.surfaceNeutral,
  surfaceContainerHighest: c.surfaceSelected,
  onSurfaceVariant: c.fontSecondaryInfo,
  outline: c.strokeLight,
  outlineVariant: c.strokeExtraLight,
  // Cienie rysuje RcShadows; Material dostaje zwykłą czerń.
  shadow: const Color(0xFF000000),
  scrim: c.surfaceOverlay,
  inverseSurface: c.surfaceDark,
  onInverseSurface: c.fontWhite,
  inversePrimary: c.fontInfo,
  // Wyłącza zabarwienie uniesienia w M3, którego oryginał nie ma.
  surfaceTint: Colors.transparent,
);

/// [ThemeData] z kompletu motywu (§2.3). Jedyne miejsce, w którym tokeny
/// trafiają do Material.
ThemeData buildThemeData(RcThemeBundle b) {
  final c = b.colors;
  final m = b.metrics;
  final t = b.type;
  final scheme = buildColorScheme(c, b.brightness);
  final radius = BorderRadius.circular(m.radiusMedium);
  TextStyle text(TextStyle s, [Color? color]) =>
      s.copyWith(color: color ?? c.fontDefault);

  final textTheme = TextTheme(
    displayLarge: text(t.hero),
    displayMedium: text(t.h1),
    displaySmall: text(t.h2),
    headlineLarge: text(t.h1),
    headlineMedium: text(t.h2),
    headlineSmall: text(t.h3),
    titleLarge: text(t.h3),
    titleMedium: text(t.h4),
    titleSmall: text(t.h5),
    bodyLarge: text(t.p1),
    bodyMedium: text(t.p2),
    bodySmall: text(t.c1),
    labelLarge: text(t.p2m),
    labelMedium: text(t.c2),
    labelSmall: text(t.micro),
  );

  ButtonStyle button(RcButtonColors v, {bool outlined = false}) => ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => switch (s) {
        _ when s.contains(WidgetState.disabled) => v.backgroundDisabled,
        _ when s.contains(WidgetState.pressed) => v.backgroundPress,
        _ when s.contains(WidgetState.hovered) => v.backgroundHover,
        _ when s.contains(WidgetState.focused) => v.backgroundFocus,
        _ => v.background,
      },
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? v.fontDisabled : v.font,
    ),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    side: WidgetStatePropertyAll(
      BorderSide(
        color: outlined ? c.strokeLight : Colors.transparent,
        width: m.borderDefault,
      ),
    ),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
    textStyle: WidgetStatePropertyAll(t.p2b),
    minimumSize: WidgetStatePropertyAll(Size(0, m.buttonHeightLarge)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: m.buttonPaddingLarge),
    ),
    elevation: const WidgetStatePropertyAll(0),
  );

  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: color, width: m.borderDefault),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: b.brightness,
    colorScheme: scheme,
    fontFamily: rcInterFamily,
    fontFamilyFallback: rcSansFallbackOfPlatform,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    // Bez tych pól ThemeData bierze odcienie Colors.blue i Colors.black54.
    primaryColorLight: c.statusBackgroundInfo,
    primaryColorDark: c.primary.backgroundPress,
    secondaryHeaderColor: c.surfaceTint,
    unselectedWidgetColor: c.strokeDark,
    scaffoldBackgroundColor: c.surfaceRoom,
    canvasColor: c.surfaceRoom,
    cardColor: c.surfaceLight,
    dividerColor: c.strokeExtraLight,
    disabledColor: c.fontDisabled,
    hintColor: c.fontHint,
    hoverColor: c.surfaceHover,
    // Fokus rysujemy pierścieniem, nie wypełnieniem.
    focusColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashColor: m.isTouch ? c.surfaceSelected : Colors.transparent,
    // Oryginał nie ma ripple; na dotyku zostawiamy delikatny InkRipple.
    splashFactory: m.isTouch ? InkRipple.splashFactory : NoSplash.splashFactory,
    materialTapTargetSize: m.isTouch
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap,
    iconTheme: IconThemeData(color: c.secondary.font, size: m.iconSize),
    primaryIconTheme: IconThemeData(color: c.primary.font, size: m.iconSize),
    dividerTheme: DividerThemeData(
      color: c.strokeExtraLight,
      thickness: m.borderDefault,
      space: m.borderDefault,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.strokeHighlight,
      selectionColor: c.strokeExtraLightHighlight,
      selectionHandleColor: c.strokeHighlight,
    ),
    filledButtonTheme: FilledButtonThemeData(style: button(c.primary)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: button(c.primary)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(c.secondary, outlined: true),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.fontDisabled : c.fontInfo,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered)
              ? c.surfaceHover
              : Colors.transparent,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        textStyle: WidgetStatePropertyAll(t.p2b),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? c.secondary.fontDisabled
              : c.secondary.font,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => switch (s) {
            _
                when s.contains(WidgetState.pressed) ||
                    s.contains(WidgetState.selected) =>
              c.secondary.backgroundPress,
            _ when s.contains(WidgetState.hovered) =>
              c.secondary.backgroundHover,
            _ => Colors.transparent,
          },
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        iconSize: WidgetStatePropertyAll(m.iconSize),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surfaceLight,
      hoverColor: Colors.transparent,
      hintStyle: text(t.p2, c.fontHint),
      labelStyle: text(t.p2, c.fontHint),
      helperStyle: text(t.c1, c.fontSecondaryInfo),
      errorStyle: text(t.c1, c.fontDanger),
      contentPadding: EdgeInsets.symmetric(horizontal: m.inputPaddingH),
      border: border(b.components.inputBorder),
      enabledBorder: border(b.components.inputBorder),
      focusedBorder: border(c.strokeHighlight),
      errorBorder: border(c.strokeError),
      focusedErrorBorder: border(c.strokeError),
      disabledBorder: border(c.strokeExtraLight),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => switch (s) {
          _ when s.contains(WidgetState.disabled) =>
            c.primary.backgroundDisabled,
          _ when s.contains(WidgetState.selected) => c.primary.background,
          _ => Colors.transparent,
        },
      ),
      checkColor: WidgetStatePropertyAll(c.primary.font),
      side: BorderSide(color: c.strokeDark, width: m.borderDefault),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(m.radiusSmall),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(c.fontPureWhite),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? c.primary.background
            : c.strokeDark,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.surfaceDark, borderRadius: radius),
      textStyle: text(t.c1, c.fontWhite),
      padding: m.tooltipPadding,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceLight,
      surfaceTintColor: Colors.transparent,
      shadowColor: c.shadowElevation2y,
      textStyle: text(t.p2),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surfaceLight),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(c.shadowElevation2y),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceLight,
      modalBackgroundColor: c.surfaceLight,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: c.surfaceOverlay,
      dragHandleColor: c.strokeMedium,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceLight,
      surfaceTintColor: Colors.transparent,
      barrierColor: c.surfaceOverlay,
      titleTextStyle: text(t.h2, c.fontTitlesLabels),
      contentTextStyle: text(t.p2),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.strokeMedium),
      radius: Radius.circular(m.radiusMedium),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.surfaceDark,
      contentTextStyle: text(t.p2, c.fontWhite),
      actionTextColor: c.fontInfo,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary.background,
      linearTrackColor: c.surfaceNeutral,
      circularTrackColor: Colors.transparent,
    ),
    extensions: [c, b.components, b.nav, b.code, t, m, b.shadows],
  );
}
