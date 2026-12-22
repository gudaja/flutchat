import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/contrast.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';

/// Kolory ról, w których świadomie odchodzimy od oryginału, żeby spełnić
/// kontrast WCAG (§4.3). Komponent pyta o rolę, a motyw decyduje o tokenie.
@immutable
final class RcComponentColors extends ThemeExtension<RcComponentColors> {
  const RcComponentColors({
    required this.badgeFont,
    required this.badgeWarningFont,
    required this.inputBorder,
    required this.reactionCount,
    required this.messageTimeHover,
    required this.statusBulletBorder,
  });

  /// Role wyliczone z palety [c].
  factory RcComponentColors.fromPalette(
    RcColors c, {
    bool highContrast = false,
  }) => RcComponentColors(
    badgeFont: c.fontPureWhite,
    // Biały na pomarańczowym badge warning ma w palecie light 2,44, a ciemny
    // tekst na ciemniejszym pomarańczu high-contrast 1,68: bierzemy lepszy.
    badgeWarningFont:
        contrastRatio(c.fontTitlesLabels, c.badgeLevel3) >
            contrastRatio(c.fontPureWhite, c.badgeLevel3)
        ? c.fontTitlesLabels
        : c.fontPureWhite,
    // Ramka pola strokeLight ma 1,58; w wysokim kontraście bierzemy strokeDark.
    inputBorder: highContrast ? c.strokeDark : c.strokeLight,
    // fontHint na surfaceHover ma 4,33; fontDefault ponad 11.
    reactionCount: c.fontDefault,
    // Jak w oryginale: na podświetlonym wierszu godzina ma fontDefault.
    messageTimeHover: c.fontDefault,
    // Kropka busy ma w nawigacji 2,97; w wysokim kontraście dostaje obwódkę.
    statusBulletBorder: highContrast ? c.fontTitlesLabels : Colors.transparent,
  );

  /// Role z najbliższego [Theme].
  static RcComponentColors of(BuildContext context) =>
      Theme.of(context).extension<RcComponentColors>() ??
      (throw FlutterError(
        'Brak RcComponentColors w motywie: użyj buildThemeData.',
      ));

  /// Tekst badge secondary, primary i danger.
  final Color badgeFont;

  /// Tekst badge warning (wzmianka grupowa).
  final Color badgeWarningFont;

  /// Ramka pola tekstowego w spoczynku.
  final Color inputBorder;

  /// Licznik w dymku reakcji.
  final Color reactionCount;

  /// Godzina wiadomości na podświetlonym wierszu.
  final Color messageTimeHover;

  /// Obwódka kropki statusu (przezroczysta poza wysokim kontrastem).
  final Color statusBulletBorder;

  Map<String, Color> get fields => {
    'badgeFont': badgeFont,
    'badgeWarningFont': badgeWarningFont,
    'inputBorder': inputBorder,
    'reactionCount': reactionCount,
    'messageTimeHover': messageTimeHover,
    'statusBulletBorder': statusBulletBorder,
  };

  @override
  RcComponentColors copyWith({
    Color? badgeFont,
    Color? badgeWarningFont,
    Color? inputBorder,
    Color? reactionCount,
    Color? messageTimeHover,
    Color? statusBulletBorder,
  }) => RcComponentColors(
    badgeFont: badgeFont ?? this.badgeFont,
    badgeWarningFont: badgeWarningFont ?? this.badgeWarningFont,
    inputBorder: inputBorder ?? this.inputBorder,
    reactionCount: reactionCount ?? this.reactionCount,
    messageTimeHover: messageTimeHover ?? this.messageTimeHover,
    statusBulletBorder: statusBulletBorder ?? this.statusBulletBorder,
  );

  @override
  RcComponentColors lerp(RcComponentColors? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return RcComponentColors(
      badgeFont: l(badgeFont, other.badgeFont),
      badgeWarningFont: l(badgeWarningFont, other.badgeWarningFont),
      inputBorder: l(inputBorder, other.inputBorder),
      reactionCount: l(reactionCount, other.reactionCount),
      messageTimeHover: l(messageTimeHover, other.messageTimeHover),
      statusBulletBorder: l(statusBulletBorder, other.statusBulletBorder),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcComponentColors &&
          other.badgeFont == badgeFont &&
          other.badgeWarningFont == badgeWarningFont &&
          other.inputBorder == inputBorder &&
          other.reactionCount == reactionCount &&
          other.messageTimeHover == messageTimeHover &&
          other.statusBulletBorder == statusBulletBorder;

  @override
  int get hashCode => Object.hashAll(fields.values);
}
