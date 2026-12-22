import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/theme/contrast.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Czyj to awatar: od tego zależy ikona zastępcza, gdy nazwa nie ma znaku,
/// z którego da się zrobić inicjał.
enum RcAvatarKind { user, room, group }

// Ikony w jednym miejscu: później zastąpi je font ikon (WYG-26).
const _kindIcons = {
  RcAvatarKind.user: Icons.person,
  RcAvatarKind.room: Icons.tag,
  RcAvatarKind.group: Icons.group,
};

/// Awatar użytkownika, pokoju albo grupy (`fuselage/components/Avatar`).
///
/// Obraz przychodzi jako [ImageProvider] (rc_ui nie zna sieci ani tokenów
/// sesji). Do czasu wczytania i po błędzie widać inicjał na kolorze
/// wyliczonym z [name]. Promień zależy od rozmiaru jak w fuselage:
/// poniżej 20 → 2, 20–48 → 4, większe → 8 (rozmiar liczony bez `uiScale`).
class RcAvatar extends StatelessWidget {
  const RcAvatar({
    required this.name,
    required this.size,
    this.kind = RcAvatarKind.user,
    this.image,
    this.presence,
    this.semanticLabel,
    super.key,
  });

  /// Nazwa (użytkownika albo pokoju): źródło inicjału i koloru.
  final String name;

  /// Bok w px logicznych, zwykle z `RcMetrics` (np. `messageAvatar`).
  final double size;
  final RcAvatarKind kind;
  final ImageProvider? image;

  /// Status w prawym dolnym rogu; `null` bez kropki.
  final RcPresence? presence;

  /// Opis dla czytnika ekranu (np. nazwa i status). Bez niego awatar jest
  /// pomijany, bo zwykle obok stoi nazwa.
  final String? semanticLabel;

  /// Pierwszy znak nazwy, który nadaje się na inicjał, wielką literą.
  ///
  /// Pomija spacje, znaki niewidoczne, interpunkcję i symbole ASCII (np. `@`,
  /// `#`, `_`); symbole spoza ASCII (emoji) zostają inicjałem. Dzieli
  /// tekst na grafemy, więc emoji, flagi, sekwencje ZWJ i litery ze znakami
  /// łączącymi zostają w całości. Pusty, gdy nie ma takiego znaku.
  static String initialOf(String name) {
    for (final grapheme in name.characters) {
      if (_skipped(grapheme)) continue;
      final upper = grapheme.toUpperCase();
      // „ß” daje „SS”: wtedy zostawiamy oryginał, żeby był jeden znak.
      return upper.characters.length == 1 ? upper : grapheme;
    }
    return '';
  }

  static bool _skipped(String grapheme) {
    final unit = grapheme.codeUnitAt(0);
    if (unit < 0x80) {
      final isAsciiLetterOrDigit =
          (unit >= 0x30 && unit <= 0x39) ||
          (unit >= 0x41 && unit <= 0x5A) ||
          (unit >= 0x61 && unit <= 0x7A);
      // Dłuższy grafem z ASCII na początku to np. emoji „#️⃣”.
      return grapheme.length == 1 && !isAsciiLetterOrDigit;
    }
    // Twarde spacje, znaki kierunku tekstu, BOM i samotne znaki łączące są
    // niewidoczne: inicjał z nich dałby pusty awatar.
    return !_initialStart.hasMatch(grapheme);
  }

  /// Litera, cyfra albo symbol (np. emoji) na początku grafemu.
  static final _initialStart = RegExp(r'^[\p{L}\p{N}\p{S}]', unicode: true);

  /// Tła inicjałów: kolory motywu, na których jasny albo ciemny tekst ma
  /// co najmniej 4,5:1 w każdym motywie wbudowanym i w palecie nawigacji.
  static List<Color> palette(RcColors c) => [
    c.primary.background,
    c.success.background,
    c.danger.background,
    c.surfaceFeatured,
    c.badgeLevel3,
    c.statusFontOnWarning,
    c.badgeLevel1,
  ];

  /// Indeks koloru dla [name] w palecie o [count] kolorach.
  ///
  /// Stały między platformami i uruchomieniami (nie `String.hashCode`).
  static int colorIndexOf(String name, int count) {
    var hash = 0;
    for (final rune in name.runes) {
      hash = (hash * 31 + rune) & 0x3FFFFFFF;
    }
    return hash % count;
  }

  /// Tło i kolor inicjału dla [name] w palecie [c].
  static (Color background, Color foreground) colorsFor(
    String name,
    RcColors c,
  ) {
    final colors = palette(c);
    final background = colors[colorIndexOf(name, colors.length)];
    final foreground =
        contrastRatio(c.fontPureWhite, background) >=
            contrastRatio(c.fontPureBlack, background)
        ? c.fontPureWhite
        : c.fontPureBlack;
    return (background, foreground);
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    // Klasa rozmiaru jak w fuselage, niezależnie od preferencji skali.
    final base = size / m.scale;
    final radius = base < 20
        ? m.radiusSmall
        : base <= 48
        ? m.radiusMedium
        : m.radiusLarge;

    final fallback = _Fallback(name: name, kind: kind, size: size, base: base);
    final provider = image;
    final content = provider == null
        ? fallback
        : Image(
            image: provider,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, sync) =>
                frame == null ? fallback : child,
            errorBuilder: (context, error, stack) => fallback,
          );

    final status = presence;
    final small = base < 32;
    final bullet = small ? m.statusBulletSmall : m.statusBullet;
    // Kropka w wycięciu: odstęp widać na każdym tle, bez koloru obwódki.
    final gap = small ? m.borderDefault : m.borderMedium;
    final clipped = ClipPath(
      clipper: _AvatarClipper(
        radius: radius,
        hole: status == null ? null : bullet / 2 + gap,
        holeCenter: bullet / 2,
      ),
      child: SizedBox.square(dimension: size, child: content),
    );

    final avatar = status == null
        ? clipped
        : Stack(
            children: [
              clipped,
              Positioned(
                right: 0,
                bottom: 0,
                child: RcStatusBullet(status: status, small: small),
              ),
            ],
          );
    return semanticLabel == null
        ? ExcludeSemantics(child: avatar)
        : Semantics(
            container: true,
            image: true,
            label: semanticLabel,
            child: ExcludeSemantics(child: avatar),
          );
  }
}

/// Inicjał na kolorze z nazwy albo ikona rodzaju na `surfaceNeutral`.
class _Fallback extends StatelessWidget {
  const _Fallback({
    required this.name,
    required this.kind,
    required this.size,
    required this.base,
  });

  final String name;
  final RcAvatarKind kind;
  final double size;

  /// Rozmiar bez `uiScale`: od niego zależy stopień typografii.
  final double base;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final initial = RcAvatar.initialOf(name);

    final Color background;
    final Widget mark;
    if (initial.isEmpty) {
      background = c.surfaceNeutral;
      mark = Icon(
        _kindIcons[kind],
        size: base < 28 ? m.iconSizeSmall : m.iconSize,
        color: c.fontSecondaryInfo,
      );
    } else {
      final (bg, fg) = RcAvatar.colorsFor(name, c);
      background = bg;
      // Inicjał ok. 0,57 boku, jak w SVG serwera (wycinek element-czlonka:
      // 28 px i wersaliki 12 px).
      final style = base < 20
          ? t.micro
          : base < 24
          ? t.c2
          : base < 28
          ? t.p2b
          : base < 36
          ? t.h4
          : base < 40
          ? t.h3
          : base < 48
          ? t.h2
          : base < 64
          ? t.h1
          : t.hero;
      mark = Text(
        initial,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: style.copyWith(color: fg),
      );
    }
    return ColoredBox(
      color: background,
      child: SizedBox.square(
        dimension: size,
        // Duża skala tekstu nie może wypchnąć inicjału poza awatar.
        child: Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: mark),
        ),
      ),
    );
  }
}

/// Zaokrąglony kwadrat, opcjonalnie z okrągłym wycięciem na kropkę statusu
/// w prawym dolnym rogu.
class _AvatarClipper extends CustomClipper<Path> {
  const _AvatarClipper({
    required this.radius,
    required this.hole,
    required this.holeCenter,
  });

  final double radius;

  /// Promień wycięcia; `null` bez wycięcia.
  final double? hole;

  /// Odległość środka wycięcia od prawej i dolnej krawędzi.
  final double holeCenter;

  @override
  Path getClip(Size size) {
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final r = hole;
    if (r == null) return shape;
    final center = Offset(size.width - holeCenter, size.height - holeCenter);
    return Path.combine(
      PathOperation.difference,
      shape,
      Path()..addOval(Rect.fromCircle(center: center, radius: r)),
    );
  }

  @override
  bool shouldReclip(_AvatarClipper old) =>
      old.radius != radius || old.hole != hole || old.holeCenter != holeCenter;
}
