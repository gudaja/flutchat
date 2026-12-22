import 'package:material_ui/material_ui.dart';

/// Kolory jednego wariantu przycisku (primary, secondary, secondaryDanger,
/// danger, success).
///
/// Nazwy stanów jak w `fuselage-tokens/src/colors/button.json`.
@immutable
final class RcButtonColors {
  const RcButtonColors({
    required this.background,
    required this.backgroundHover,
    required this.backgroundPress,
    required this.backgroundFocus,
    required this.backgroundKeyfocus,
    required this.backgroundDisabled,
    required this.font,
    required this.fontDisabled,
  });

  final Color background;
  final Color backgroundHover;
  final Color backgroundPress;
  final Color backgroundFocus;
  final Color backgroundKeyfocus;
  final Color backgroundDisabled;
  final Color font;
  final Color fontDisabled;

  /// Interpolacja pole po polu przez [Color.lerp]; `t` nie jest przycinane.
  static RcButtonColors lerp(RcButtonColors a, RcButtonColors b, double t) {
    if (identical(a, b)) return a;
    return RcButtonColors(
      background: Color.lerp(a.background, b.background, t)!,
      backgroundHover: Color.lerp(a.backgroundHover, b.backgroundHover, t)!,
      backgroundPress: Color.lerp(a.backgroundPress, b.backgroundPress, t)!,
      backgroundFocus: Color.lerp(a.backgroundFocus, b.backgroundFocus, t)!,
      backgroundKeyfocus: Color.lerp(
        a.backgroundKeyfocus,
        b.backgroundKeyfocus,
        t,
      )!,
      backgroundDisabled: Color.lerp(
        a.backgroundDisabled,
        b.backgroundDisabled,
        t,
      )!,
      font: Color.lerp(a.font, b.font, t)!,
      fontDisabled: Color.lerp(a.fontDisabled, b.fontDisabled, t)!,
    );
  }

  RcButtonColors copyWith({
    Color? background,
    Color? backgroundHover,
    Color? backgroundPress,
    Color? backgroundFocus,
    Color? backgroundKeyfocus,
    Color? backgroundDisabled,
    Color? font,
    Color? fontDisabled,
  }) => RcButtonColors(
    background: background ?? this.background,
    backgroundHover: backgroundHover ?? this.backgroundHover,
    backgroundPress: backgroundPress ?? this.backgroundPress,
    backgroundFocus: backgroundFocus ?? this.backgroundFocus,
    backgroundKeyfocus: backgroundKeyfocus ?? this.backgroundKeyfocus,
    backgroundDisabled: backgroundDisabled ?? this.backgroundDisabled,
    font: font ?? this.font,
    fontDisabled: fontDisabled ?? this.fontDisabled,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcButtonColors &&
          other.background == background &&
          other.backgroundHover == backgroundHover &&
          other.backgroundPress == backgroundPress &&
          other.backgroundFocus == backgroundFocus &&
          other.backgroundKeyfocus == backgroundKeyfocus &&
          other.backgroundDisabled == backgroundDisabled &&
          other.font == font &&
          other.fontDisabled == fontDisabled;

  @override
  int get hashCode => Object.hash(
    background,
    backgroundHover,
    backgroundPress,
    backgroundFocus,
    backgroundKeyfocus,
    backgroundDisabled,
    font,
    fontDisabled,
  );
}
