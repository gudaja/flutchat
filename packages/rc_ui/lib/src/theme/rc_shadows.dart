import 'package:flutter/foundation.dart' show listEquals;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';

/// Cienie fuselage (`styles/mixins/elevation.scss`, `shadows.scss`).
///
/// Kolory pochodzą z [RcColors], więc cienie zmieniają się razem z motywem.
@immutable
final class RcShadows extends ThemeExtension<RcShadows> {
  const RcShadows({
    required this.elevation1,
    required this.elevation2,
    required this.elevationBorder,
  });

  /// `elevation-1`: 0 0 12 `shadowElevation1`; `elevation-2`: 0 0 2
  /// `shadowElevation2x` i 0 0 12 `shadowElevation2y`. Obie z ramką 1 px
  /// `shadowElevationBorder`.
  factory RcShadows.fromColors(RcColors c) => RcShadows(
    elevation1: [BoxShadow(color: c.shadowElevation1, blurRadius: 12)],
    elevation2: [
      BoxShadow(color: c.shadowElevation2x, blurRadius: 2),
      BoxShadow(color: c.shadowElevation2y, blurRadius: 12),
    ],
    elevationBorder: c.shadowElevationBorder,
  );

  /// Cienie z najbliższego [Theme].
  static RcShadows of(BuildContext context) =>
      Theme.of(context).extension<RcShadows>() ??
      (throw FlutterError('Brak RcShadows w motywie: użyj buildThemeData.'));

  final List<BoxShadow> elevation1;
  final List<BoxShadow> elevation2;

  /// Kolor ramki 1 px towarzyszącej obu poziomom uniesienia.
  final Color elevationBorder;

  /// Pierścień fokusu: 0 0 0 [width] w kolorze [color] (np. `shadowHighlight`).
  List<BoxShadow> focusRing(Color color, {double width = 2}) => [
    BoxShadow(color: color, spreadRadius: width),
  ];

  @override
  RcShadows copyWith({
    List<BoxShadow>? elevation1,
    List<BoxShadow>? elevation2,
    Color? elevationBorder,
  }) => RcShadows(
    elevation1: elevation1 ?? this.elevation1,
    elevation2: elevation2 ?? this.elevation2,
    elevationBorder: elevationBorder ?? this.elevationBorder,
  );

  @override
  RcShadows lerp(RcShadows? other, double t) {
    if (other == null || identical(this, other)) return this;
    return RcShadows(
      elevation1: BoxShadow.lerpList(elevation1, other.elevation1, t)!,
      elevation2: BoxShadow.lerpList(elevation2, other.elevation2, t)!,
      elevationBorder: Color.lerp(elevationBorder, other.elevationBorder, t)!,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcShadows &&
          listEquals(other.elevation1, elevation1) &&
          listEquals(other.elevation2, elevation2) &&
          other.elevationBorder == elevationBorder;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(elevation1),
    Object.hashAll(elevation2),
    elevationBorder,
  );
}
