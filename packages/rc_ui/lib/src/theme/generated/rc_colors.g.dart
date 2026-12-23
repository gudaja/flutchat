// GENEROWANE przez tool/gen_theme.dart z docs/design/tokens.json.
// Nie edytować ręcznie; po zmianie tokenów: dart run tool/gen_theme.dart
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_button_colors.dart';

/// Kolory semantyczne motywu: 65 nazw palety fuselage w zapisie
/// camelCase i 5 wariantów przycisków.
///
/// Widżety czytają je wyłącznie przez [RcColors.of].
@immutable
final class RcColors extends ThemeExtension<RcColors> {
  const RcColors({
    required this.surfaceLight,
    required this.surfaceTint,
    required this.surfaceRoom,
    required this.surfaceNeutral,
    required this.surfaceDisabled,
    required this.surfaceHover,
    required this.surfaceSelected,
    required this.surfaceDark,
    required this.surfaceFeatured,
    required this.surfaceFeaturedHover,
    required this.surfaceOverlay,
    required this.surfaceSidebar,
    required this.strokeExtraLight,
    required this.strokeLight,
    required this.strokeMedium,
    required this.strokeDark,
    required this.strokeExtraDark,
    required this.strokeExtraLightHighlight,
    required this.strokeHighlight,
    required this.strokeExtraLightError,
    required this.strokeError,
    required this.fontWhite,
    required this.fontDisabled,
    required this.fontAnnotation,
    required this.fontHint,
    required this.fontSecondaryInfo,
    required this.fontDefault,
    required this.fontTitlesLabels,
    required this.fontInfo,
    required this.fontDanger,
    required this.fontPureBlack,
    required this.fontPureWhite,
    required this.statusBackgroundInfo,
    required this.statusBackgroundSuccess,
    required this.statusBackgroundDanger,
    required this.statusBackgroundWarning,
    required this.statusBackgroundWarning2,
    required this.statusBackgroundService1,
    required this.statusBackgroundService2,
    required this.statusBackgroundService3,
    required this.statusFontOnInfo,
    required this.statusFontOnSuccess,
    required this.statusFontOnDanger,
    required this.statusFontOnWarning,
    required this.statusFontOnWarning2,
    required this.statusFontOnService1,
    required this.statusFontOnService2,
    required this.statusFontOnService3,
    required this.statusBulletOnline,
    required this.statusBulletAway,
    required this.statusBulletBusy,
    required this.statusBulletDisabled,
    required this.statusBulletOffline,
    required this.statusBulletLoading,
    required this.badgeLevel0,
    required this.badgeLevel1,
    required this.badgeLevel2,
    required this.badgeLevel3,
    required this.badgeLevel4,
    required this.shadowHighlight,
    required this.shadowDanger,
    required this.shadowElevationBorder,
    required this.shadowElevation1,
    required this.shadowElevation2x,
    required this.shadowElevation2y,
    required this.primary,
    required this.secondary,
    required this.secondaryDanger,
    required this.danger,
    required this.success,
  });

  /// Kolory z najbliższego [Theme].
  static RcColors of(BuildContext context) =>
      Theme.of(context).extension<RcColors>() ??
      (throw FlutterError('Brak RcColors w motywie: użyj buildThemeData.'));

  /// `surface-light`
  final Color surfaceLight;

  /// `surface-tint`
  final Color surfaceTint;

  /// `surface-room`
  final Color surfaceRoom;

  /// `surface-neutral`
  final Color surfaceNeutral;

  /// `surface-disabled`
  final Color surfaceDisabled;

  /// `surface-hover`
  final Color surfaceHover;

  /// `surface-selected`
  final Color surfaceSelected;

  /// `surface-dark`
  final Color surfaceDark;

  /// `surface-featured`
  final Color surfaceFeatured;

  /// `surface-featured-hover`
  final Color surfaceFeaturedHover;

  /// `surface-overlay`
  final Color surfaceOverlay;

  /// `surface-sidebar`
  final Color surfaceSidebar;

  /// `stroke-extra-light`
  final Color strokeExtraLight;

  /// `stroke-light`
  final Color strokeLight;

  /// `stroke-medium`
  final Color strokeMedium;

  /// `stroke-dark`
  final Color strokeDark;

  /// `stroke-extra-dark`
  final Color strokeExtraDark;

  /// `stroke-extra-light-highlight`
  final Color strokeExtraLightHighlight;

  /// `stroke-highlight`
  final Color strokeHighlight;

  /// `stroke-extra-light-error`
  final Color strokeExtraLightError;

  /// `stroke-error`
  final Color strokeError;

  /// `font-white`
  final Color fontWhite;

  /// `font-disabled`
  final Color fontDisabled;

  /// `font-annotation`
  final Color fontAnnotation;

  /// `font-hint`
  final Color fontHint;

  /// `font-secondary-info`
  final Color fontSecondaryInfo;

  /// `font-default`
  final Color fontDefault;

  /// `font-titles-labels`
  final Color fontTitlesLabels;

  /// `font-info`
  final Color fontInfo;

  /// `font-danger`
  final Color fontDanger;

  /// `font-pure-black`
  final Color fontPureBlack;

  /// `font-pure-white`
  final Color fontPureWhite;

  /// `status-background-info`
  final Color statusBackgroundInfo;

  /// `status-background-success`
  final Color statusBackgroundSuccess;

  /// `status-background-danger`
  final Color statusBackgroundDanger;

  /// `status-background-warning`
  final Color statusBackgroundWarning;

  /// `status-background-warning-2`
  final Color statusBackgroundWarning2;

  /// `status-background-service-1`
  final Color statusBackgroundService1;

  /// `status-background-service-2`
  final Color statusBackgroundService2;

  /// `status-background-service-3`
  final Color statusBackgroundService3;

  /// `status-font-on-info`
  final Color statusFontOnInfo;

  /// `status-font-on-success`
  final Color statusFontOnSuccess;

  /// `status-font-on-danger`
  final Color statusFontOnDanger;

  /// `status-font-on-warning`
  final Color statusFontOnWarning;

  /// `status-font-on-warning-2`
  final Color statusFontOnWarning2;

  /// `status-font-on-service-1`
  final Color statusFontOnService1;

  /// `status-font-on-service-2`
  final Color statusFontOnService2;

  /// `status-font-on-service-3`
  final Color statusFontOnService3;

  /// `status-bullet-online`
  final Color statusBulletOnline;

  /// `status-bullet-away`
  final Color statusBulletAway;

  /// `status-bullet-busy`
  final Color statusBulletBusy;

  /// `status-bullet-disabled`
  final Color statusBulletDisabled;

  /// `status-bullet-offline`
  final Color statusBulletOffline;

  /// `status-bullet-loading`
  final Color statusBulletLoading;

  /// `badge-background-level-0`
  final Color badgeLevel0;

  /// `badge-background-level-1`
  final Color badgeLevel1;

  /// `badge-background-level-2`
  final Color badgeLevel2;

  /// `badge-background-level-3`
  final Color badgeLevel3;

  /// `badge-background-level-4`
  final Color badgeLevel4;

  /// `shadow-highlight`
  final Color shadowHighlight;

  /// `shadow-danger`
  final Color shadowDanger;

  /// `shadow-elevation-border`
  final Color shadowElevationBorder;

  /// `shadow-elevation-1`
  final Color shadowElevation1;

  /// `shadow-elevation-2x`
  final Color shadowElevation2x;

  /// `shadow-elevation-2y`
  final Color shadowElevation2y;

  /// `button-*-primary`
  final RcButtonColors primary;

  /// `button-*-secondary`
  final RcButtonColors secondary;

  /// `button-*-secondary-danger`
  final RcButtonColors secondaryDanger;

  /// `button-*-danger`
  final RcButtonColors danger;

  /// `button-*-success`
  final RcButtonColors success;

  @override
  RcColors copyWith({
    Color? surfaceLight,
    Color? surfaceTint,
    Color? surfaceRoom,
    Color? surfaceNeutral,
    Color? surfaceDisabled,
    Color? surfaceHover,
    Color? surfaceSelected,
    Color? surfaceDark,
    Color? surfaceFeatured,
    Color? surfaceFeaturedHover,
    Color? surfaceOverlay,
    Color? surfaceSidebar,
    Color? strokeExtraLight,
    Color? strokeLight,
    Color? strokeMedium,
    Color? strokeDark,
    Color? strokeExtraDark,
    Color? strokeExtraLightHighlight,
    Color? strokeHighlight,
    Color? strokeExtraLightError,
    Color? strokeError,
    Color? fontWhite,
    Color? fontDisabled,
    Color? fontAnnotation,
    Color? fontHint,
    Color? fontSecondaryInfo,
    Color? fontDefault,
    Color? fontTitlesLabels,
    Color? fontInfo,
    Color? fontDanger,
    Color? fontPureBlack,
    Color? fontPureWhite,
    Color? statusBackgroundInfo,
    Color? statusBackgroundSuccess,
    Color? statusBackgroundDanger,
    Color? statusBackgroundWarning,
    Color? statusBackgroundWarning2,
    Color? statusBackgroundService1,
    Color? statusBackgroundService2,
    Color? statusBackgroundService3,
    Color? statusFontOnInfo,
    Color? statusFontOnSuccess,
    Color? statusFontOnDanger,
    Color? statusFontOnWarning,
    Color? statusFontOnWarning2,
    Color? statusFontOnService1,
    Color? statusFontOnService2,
    Color? statusFontOnService3,
    Color? statusBulletOnline,
    Color? statusBulletAway,
    Color? statusBulletBusy,
    Color? statusBulletDisabled,
    Color? statusBulletOffline,
    Color? statusBulletLoading,
    Color? badgeLevel0,
    Color? badgeLevel1,
    Color? badgeLevel2,
    Color? badgeLevel3,
    Color? badgeLevel4,
    Color? shadowHighlight,
    Color? shadowDanger,
    Color? shadowElevationBorder,
    Color? shadowElevation1,
    Color? shadowElevation2x,
    Color? shadowElevation2y,
    RcButtonColors? primary,
    RcButtonColors? secondary,
    RcButtonColors? secondaryDanger,
    RcButtonColors? danger,
    RcButtonColors? success,
  }) => RcColors(
    surfaceLight: surfaceLight ?? this.surfaceLight,
    surfaceTint: surfaceTint ?? this.surfaceTint,
    surfaceRoom: surfaceRoom ?? this.surfaceRoom,
    surfaceNeutral: surfaceNeutral ?? this.surfaceNeutral,
    surfaceDisabled: surfaceDisabled ?? this.surfaceDisabled,
    surfaceHover: surfaceHover ?? this.surfaceHover,
    surfaceSelected: surfaceSelected ?? this.surfaceSelected,
    surfaceDark: surfaceDark ?? this.surfaceDark,
    surfaceFeatured: surfaceFeatured ?? this.surfaceFeatured,
    surfaceFeaturedHover: surfaceFeaturedHover ?? this.surfaceFeaturedHover,
    surfaceOverlay: surfaceOverlay ?? this.surfaceOverlay,
    surfaceSidebar: surfaceSidebar ?? this.surfaceSidebar,
    strokeExtraLight: strokeExtraLight ?? this.strokeExtraLight,
    strokeLight: strokeLight ?? this.strokeLight,
    strokeMedium: strokeMedium ?? this.strokeMedium,
    strokeDark: strokeDark ?? this.strokeDark,
    strokeExtraDark: strokeExtraDark ?? this.strokeExtraDark,
    strokeExtraLightHighlight:
        strokeExtraLightHighlight ?? this.strokeExtraLightHighlight,
    strokeHighlight: strokeHighlight ?? this.strokeHighlight,
    strokeExtraLightError: strokeExtraLightError ?? this.strokeExtraLightError,
    strokeError: strokeError ?? this.strokeError,
    fontWhite: fontWhite ?? this.fontWhite,
    fontDisabled: fontDisabled ?? this.fontDisabled,
    fontAnnotation: fontAnnotation ?? this.fontAnnotation,
    fontHint: fontHint ?? this.fontHint,
    fontSecondaryInfo: fontSecondaryInfo ?? this.fontSecondaryInfo,
    fontDefault: fontDefault ?? this.fontDefault,
    fontTitlesLabels: fontTitlesLabels ?? this.fontTitlesLabels,
    fontInfo: fontInfo ?? this.fontInfo,
    fontDanger: fontDanger ?? this.fontDanger,
    fontPureBlack: fontPureBlack ?? this.fontPureBlack,
    fontPureWhite: fontPureWhite ?? this.fontPureWhite,
    statusBackgroundInfo: statusBackgroundInfo ?? this.statusBackgroundInfo,
    statusBackgroundSuccess:
        statusBackgroundSuccess ?? this.statusBackgroundSuccess,
    statusBackgroundDanger:
        statusBackgroundDanger ?? this.statusBackgroundDanger,
    statusBackgroundWarning:
        statusBackgroundWarning ?? this.statusBackgroundWarning,
    statusBackgroundWarning2:
        statusBackgroundWarning2 ?? this.statusBackgroundWarning2,
    statusBackgroundService1:
        statusBackgroundService1 ?? this.statusBackgroundService1,
    statusBackgroundService2:
        statusBackgroundService2 ?? this.statusBackgroundService2,
    statusBackgroundService3:
        statusBackgroundService3 ?? this.statusBackgroundService3,
    statusFontOnInfo: statusFontOnInfo ?? this.statusFontOnInfo,
    statusFontOnSuccess: statusFontOnSuccess ?? this.statusFontOnSuccess,
    statusFontOnDanger: statusFontOnDanger ?? this.statusFontOnDanger,
    statusFontOnWarning: statusFontOnWarning ?? this.statusFontOnWarning,
    statusFontOnWarning2: statusFontOnWarning2 ?? this.statusFontOnWarning2,
    statusFontOnService1: statusFontOnService1 ?? this.statusFontOnService1,
    statusFontOnService2: statusFontOnService2 ?? this.statusFontOnService2,
    statusFontOnService3: statusFontOnService3 ?? this.statusFontOnService3,
    statusBulletOnline: statusBulletOnline ?? this.statusBulletOnline,
    statusBulletAway: statusBulletAway ?? this.statusBulletAway,
    statusBulletBusy: statusBulletBusy ?? this.statusBulletBusy,
    statusBulletDisabled: statusBulletDisabled ?? this.statusBulletDisabled,
    statusBulletOffline: statusBulletOffline ?? this.statusBulletOffline,
    statusBulletLoading: statusBulletLoading ?? this.statusBulletLoading,
    badgeLevel0: badgeLevel0 ?? this.badgeLevel0,
    badgeLevel1: badgeLevel1 ?? this.badgeLevel1,
    badgeLevel2: badgeLevel2 ?? this.badgeLevel2,
    badgeLevel3: badgeLevel3 ?? this.badgeLevel3,
    badgeLevel4: badgeLevel4 ?? this.badgeLevel4,
    shadowHighlight: shadowHighlight ?? this.shadowHighlight,
    shadowDanger: shadowDanger ?? this.shadowDanger,
    shadowElevationBorder: shadowElevationBorder ?? this.shadowElevationBorder,
    shadowElevation1: shadowElevation1 ?? this.shadowElevation1,
    shadowElevation2x: shadowElevation2x ?? this.shadowElevation2x,
    shadowElevation2y: shadowElevation2y ?? this.shadowElevation2y,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    secondaryDanger: secondaryDanger ?? this.secondaryDanger,
    danger: danger ?? this.danger,
    success: success ?? this.success,
  );

  @override
  RcColors lerp(RcColors? other, double t) {
    if (other == null || identical(this, other)) return this;
    return RcColors(
      surfaceLight: Color.lerp(surfaceLight, other.surfaceLight, t)!,
      surfaceTint: Color.lerp(surfaceTint, other.surfaceTint, t)!,
      surfaceRoom: Color.lerp(surfaceRoom, other.surfaceRoom, t)!,
      surfaceNeutral: Color.lerp(surfaceNeutral, other.surfaceNeutral, t)!,
      surfaceDisabled: Color.lerp(surfaceDisabled, other.surfaceDisabled, t)!,
      surfaceHover: Color.lerp(surfaceHover, other.surfaceHover, t)!,
      surfaceSelected: Color.lerp(surfaceSelected, other.surfaceSelected, t)!,
      surfaceDark: Color.lerp(surfaceDark, other.surfaceDark, t)!,
      surfaceFeatured: Color.lerp(surfaceFeatured, other.surfaceFeatured, t)!,
      surfaceFeaturedHover: Color.lerp(
        surfaceFeaturedHover,
        other.surfaceFeaturedHover,
        t,
      )!,
      surfaceOverlay: Color.lerp(surfaceOverlay, other.surfaceOverlay, t)!,
      surfaceSidebar: Color.lerp(surfaceSidebar, other.surfaceSidebar, t)!,
      strokeExtraLight: Color.lerp(
        strokeExtraLight,
        other.strokeExtraLight,
        t,
      )!,
      strokeLight: Color.lerp(strokeLight, other.strokeLight, t)!,
      strokeMedium: Color.lerp(strokeMedium, other.strokeMedium, t)!,
      strokeDark: Color.lerp(strokeDark, other.strokeDark, t)!,
      strokeExtraDark: Color.lerp(strokeExtraDark, other.strokeExtraDark, t)!,
      strokeExtraLightHighlight: Color.lerp(
        strokeExtraLightHighlight,
        other.strokeExtraLightHighlight,
        t,
      )!,
      strokeHighlight: Color.lerp(strokeHighlight, other.strokeHighlight, t)!,
      strokeExtraLightError: Color.lerp(
        strokeExtraLightError,
        other.strokeExtraLightError,
        t,
      )!,
      strokeError: Color.lerp(strokeError, other.strokeError, t)!,
      fontWhite: Color.lerp(fontWhite, other.fontWhite, t)!,
      fontDisabled: Color.lerp(fontDisabled, other.fontDisabled, t)!,
      fontAnnotation: Color.lerp(fontAnnotation, other.fontAnnotation, t)!,
      fontHint: Color.lerp(fontHint, other.fontHint, t)!,
      fontSecondaryInfo: Color.lerp(
        fontSecondaryInfo,
        other.fontSecondaryInfo,
        t,
      )!,
      fontDefault: Color.lerp(fontDefault, other.fontDefault, t)!,
      fontTitlesLabels: Color.lerp(
        fontTitlesLabels,
        other.fontTitlesLabels,
        t,
      )!,
      fontInfo: Color.lerp(fontInfo, other.fontInfo, t)!,
      fontDanger: Color.lerp(fontDanger, other.fontDanger, t)!,
      fontPureBlack: Color.lerp(fontPureBlack, other.fontPureBlack, t)!,
      fontPureWhite: Color.lerp(fontPureWhite, other.fontPureWhite, t)!,
      statusBackgroundInfo: Color.lerp(
        statusBackgroundInfo,
        other.statusBackgroundInfo,
        t,
      )!,
      statusBackgroundSuccess: Color.lerp(
        statusBackgroundSuccess,
        other.statusBackgroundSuccess,
        t,
      )!,
      statusBackgroundDanger: Color.lerp(
        statusBackgroundDanger,
        other.statusBackgroundDanger,
        t,
      )!,
      statusBackgroundWarning: Color.lerp(
        statusBackgroundWarning,
        other.statusBackgroundWarning,
        t,
      )!,
      statusBackgroundWarning2: Color.lerp(
        statusBackgroundWarning2,
        other.statusBackgroundWarning2,
        t,
      )!,
      statusBackgroundService1: Color.lerp(
        statusBackgroundService1,
        other.statusBackgroundService1,
        t,
      )!,
      statusBackgroundService2: Color.lerp(
        statusBackgroundService2,
        other.statusBackgroundService2,
        t,
      )!,
      statusBackgroundService3: Color.lerp(
        statusBackgroundService3,
        other.statusBackgroundService3,
        t,
      )!,
      statusFontOnInfo: Color.lerp(
        statusFontOnInfo,
        other.statusFontOnInfo,
        t,
      )!,
      statusFontOnSuccess: Color.lerp(
        statusFontOnSuccess,
        other.statusFontOnSuccess,
        t,
      )!,
      statusFontOnDanger: Color.lerp(
        statusFontOnDanger,
        other.statusFontOnDanger,
        t,
      )!,
      statusFontOnWarning: Color.lerp(
        statusFontOnWarning,
        other.statusFontOnWarning,
        t,
      )!,
      statusFontOnWarning2: Color.lerp(
        statusFontOnWarning2,
        other.statusFontOnWarning2,
        t,
      )!,
      statusFontOnService1: Color.lerp(
        statusFontOnService1,
        other.statusFontOnService1,
        t,
      )!,
      statusFontOnService2: Color.lerp(
        statusFontOnService2,
        other.statusFontOnService2,
        t,
      )!,
      statusFontOnService3: Color.lerp(
        statusFontOnService3,
        other.statusFontOnService3,
        t,
      )!,
      statusBulletOnline: Color.lerp(
        statusBulletOnline,
        other.statusBulletOnline,
        t,
      )!,
      statusBulletAway: Color.lerp(
        statusBulletAway,
        other.statusBulletAway,
        t,
      )!,
      statusBulletBusy: Color.lerp(
        statusBulletBusy,
        other.statusBulletBusy,
        t,
      )!,
      statusBulletDisabled: Color.lerp(
        statusBulletDisabled,
        other.statusBulletDisabled,
        t,
      )!,
      statusBulletOffline: Color.lerp(
        statusBulletOffline,
        other.statusBulletOffline,
        t,
      )!,
      statusBulletLoading: Color.lerp(
        statusBulletLoading,
        other.statusBulletLoading,
        t,
      )!,
      badgeLevel0: Color.lerp(badgeLevel0, other.badgeLevel0, t)!,
      badgeLevel1: Color.lerp(badgeLevel1, other.badgeLevel1, t)!,
      badgeLevel2: Color.lerp(badgeLevel2, other.badgeLevel2, t)!,
      badgeLevel3: Color.lerp(badgeLevel3, other.badgeLevel3, t)!,
      badgeLevel4: Color.lerp(badgeLevel4, other.badgeLevel4, t)!,
      shadowHighlight: Color.lerp(shadowHighlight, other.shadowHighlight, t)!,
      shadowDanger: Color.lerp(shadowDanger, other.shadowDanger, t)!,
      shadowElevationBorder: Color.lerp(
        shadowElevationBorder,
        other.shadowElevationBorder,
        t,
      )!,
      shadowElevation1: Color.lerp(
        shadowElevation1,
        other.shadowElevation1,
        t,
      )!,
      shadowElevation2x: Color.lerp(
        shadowElevation2x,
        other.shadowElevation2x,
        t,
      )!,
      shadowElevation2y: Color.lerp(
        shadowElevation2y,
        other.shadowElevation2y,
        t,
      )!,
      primary: RcButtonColors.lerp(primary, other.primary, t),
      secondary: RcButtonColors.lerp(secondary, other.secondary, t),
      secondaryDanger: RcButtonColors.lerp(
        secondaryDanger,
        other.secondaryDanger,
        t,
      ),
      danger: RcButtonColors.lerp(danger, other.danger, t),
      success: RcButtonColors.lerp(success, other.success, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcColors &&
          other.surfaceLight == surfaceLight &&
          other.surfaceTint == surfaceTint &&
          other.surfaceRoom == surfaceRoom &&
          other.surfaceNeutral == surfaceNeutral &&
          other.surfaceDisabled == surfaceDisabled &&
          other.surfaceHover == surfaceHover &&
          other.surfaceSelected == surfaceSelected &&
          other.surfaceDark == surfaceDark &&
          other.surfaceFeatured == surfaceFeatured &&
          other.surfaceFeaturedHover == surfaceFeaturedHover &&
          other.surfaceOverlay == surfaceOverlay &&
          other.surfaceSidebar == surfaceSidebar &&
          other.strokeExtraLight == strokeExtraLight &&
          other.strokeLight == strokeLight &&
          other.strokeMedium == strokeMedium &&
          other.strokeDark == strokeDark &&
          other.strokeExtraDark == strokeExtraDark &&
          other.strokeExtraLightHighlight == strokeExtraLightHighlight &&
          other.strokeHighlight == strokeHighlight &&
          other.strokeExtraLightError == strokeExtraLightError &&
          other.strokeError == strokeError &&
          other.fontWhite == fontWhite &&
          other.fontDisabled == fontDisabled &&
          other.fontAnnotation == fontAnnotation &&
          other.fontHint == fontHint &&
          other.fontSecondaryInfo == fontSecondaryInfo &&
          other.fontDefault == fontDefault &&
          other.fontTitlesLabels == fontTitlesLabels &&
          other.fontInfo == fontInfo &&
          other.fontDanger == fontDanger &&
          other.fontPureBlack == fontPureBlack &&
          other.fontPureWhite == fontPureWhite &&
          other.statusBackgroundInfo == statusBackgroundInfo &&
          other.statusBackgroundSuccess == statusBackgroundSuccess &&
          other.statusBackgroundDanger == statusBackgroundDanger &&
          other.statusBackgroundWarning == statusBackgroundWarning &&
          other.statusBackgroundWarning2 == statusBackgroundWarning2 &&
          other.statusBackgroundService1 == statusBackgroundService1 &&
          other.statusBackgroundService2 == statusBackgroundService2 &&
          other.statusBackgroundService3 == statusBackgroundService3 &&
          other.statusFontOnInfo == statusFontOnInfo &&
          other.statusFontOnSuccess == statusFontOnSuccess &&
          other.statusFontOnDanger == statusFontOnDanger &&
          other.statusFontOnWarning == statusFontOnWarning &&
          other.statusFontOnWarning2 == statusFontOnWarning2 &&
          other.statusFontOnService1 == statusFontOnService1 &&
          other.statusFontOnService2 == statusFontOnService2 &&
          other.statusFontOnService3 == statusFontOnService3 &&
          other.statusBulletOnline == statusBulletOnline &&
          other.statusBulletAway == statusBulletAway &&
          other.statusBulletBusy == statusBulletBusy &&
          other.statusBulletDisabled == statusBulletDisabled &&
          other.statusBulletOffline == statusBulletOffline &&
          other.statusBulletLoading == statusBulletLoading &&
          other.badgeLevel0 == badgeLevel0 &&
          other.badgeLevel1 == badgeLevel1 &&
          other.badgeLevel2 == badgeLevel2 &&
          other.badgeLevel3 == badgeLevel3 &&
          other.badgeLevel4 == badgeLevel4 &&
          other.shadowHighlight == shadowHighlight &&
          other.shadowDanger == shadowDanger &&
          other.shadowElevationBorder == shadowElevationBorder &&
          other.shadowElevation1 == shadowElevation1 &&
          other.shadowElevation2x == shadowElevation2x &&
          other.shadowElevation2y == shadowElevation2y &&
          other.primary == primary &&
          other.secondary == secondary &&
          other.secondaryDanger == secondaryDanger &&
          other.danger == danger &&
          other.success == success;

  @override
  int get hashCode => Object.hashAll([
    surfaceLight,
    surfaceTint,
    surfaceRoom,
    surfaceNeutral,
    surfaceDisabled,
    surfaceHover,
    surfaceSelected,
    surfaceDark,
    surfaceFeatured,
    surfaceFeaturedHover,
    surfaceOverlay,
    surfaceSidebar,
    strokeExtraLight,
    strokeLight,
    strokeMedium,
    strokeDark,
    strokeExtraDark,
    strokeExtraLightHighlight,
    strokeHighlight,
    strokeExtraLightError,
    strokeError,
    fontWhite,
    fontDisabled,
    fontAnnotation,
    fontHint,
    fontSecondaryInfo,
    fontDefault,
    fontTitlesLabels,
    fontInfo,
    fontDanger,
    fontPureBlack,
    fontPureWhite,
    statusBackgroundInfo,
    statusBackgroundSuccess,
    statusBackgroundDanger,
    statusBackgroundWarning,
    statusBackgroundWarning2,
    statusBackgroundService1,
    statusBackgroundService2,
    statusBackgroundService3,
    statusFontOnInfo,
    statusFontOnSuccess,
    statusFontOnDanger,
    statusFontOnWarning,
    statusFontOnWarning2,
    statusFontOnService1,
    statusFontOnService2,
    statusFontOnService3,
    statusBulletOnline,
    statusBulletAway,
    statusBulletBusy,
    statusBulletDisabled,
    statusBulletOffline,
    statusBulletLoading,
    badgeLevel0,
    badgeLevel1,
    badgeLevel2,
    badgeLevel3,
    badgeLevel4,
    shadowHighlight,
    shadowDanger,
    shadowElevationBorder,
    shadowElevation1,
    shadowElevation2x,
    shadowElevation2y,
    primary,
    secondary,
    secondaryDanger,
    danger,
    success,
  ]);
}
