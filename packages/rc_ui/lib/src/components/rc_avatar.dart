import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Czyj to awatar: od tego zależy ikona zastępcza, gdy nazwa nie ma znaku,
/// z którego da się zrobić inicjał.
enum RcAvatarKind { user, room, group }

const _kindIcons = {
  RcAvatarKind.user: RcIcons.user,
  RcAvatarKind.room: RcIcons.hash,
  RcAvatarKind.group: RcIcons.team,
};

/// Awatar użytkownika, pokoju albo grupy (`fuselage/components/Avatar`).
///
/// Obraz przychodzi jako [ImageProvider] (rc_ui nie zna sieci ani tokenów
/// sesji). Do czasu wczytania i po błędzie (np. awatar bez zdjęcia) widać
/// inicjał na kolorze z [name], tak jak w obrazie zastępczym serwera. Promień zależy od rozmiaru jak w fuselage:
/// poniżej 20 → 2, 20–48 → 4, większe → 8 (rozmiar liczony bez `uiScale`).
class RcAvatar extends StatelessWidget {
  const RcAvatar({
    required this.name,
    required this.size,
    this.kind = RcAvatarKind.user,
    this.image,
    this.presence,
    this.semanticLabel,
    this.letters,
    super.key,
  });

  /// Nazwa, z której serwer rysuje obraz zastępczy (login użytkownika, nazwa
  /// pokoju): źródło inicjału i koloru.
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

  /// Znaki zamiast inicjału z [name] (np. cały port serwera pod adresem IP); dłuższe
  /// mieszczą się w awatarze pomniejszone. Kolor nadal z [name].
  final String? letters;

  /// Inicjał jak w SVG serwera (`renderSVGLetters`): pierwszy znak nazwy
  /// wielką literą, także cyfra, `_` czy `@`. Serwer bierze jedną jednostkę
  /// UTF-16; tu cały znak, żeby emoji spoza BMP dało się narysować. Pusty
  /// dla pustej nazwy.
  static String initialOf(String name) =>
      name.isEmpty ? '' : String.fromCharCode(name.runes.first).toUpperCase();

  /// Indeks koloru tła dla [name] w palecie o [count] kolorach: długość nazwy
  /// w jednostkach UTF-16 modulo [count], jak `getAvatarColor` serwera.
  static int colorIndexOf(String name, int count) => name.length % count;

  /// Tło i kolor inicjału dla [name] z ról motywu [c].
  static (Color background, Color foreground) colorsFor(
    String name,
    RcComponentColors c,
  ) {
    final colors = c.avatarBackgrounds;
    return (colors[colorIndexOf(name, colors.length)], c.avatarInitial);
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

    final fallback = _Fallback(
      name: name,
      kind: kind,
      size: size,
      base: base,
      letters: letters,
    );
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
        rtl: Directionality.of(context) == TextDirection.rtl,
      ),
      child: SizedBox.square(dimension: size, child: content),
    );

    final avatar = status == null
        ? clipped
        : Stack(
            children: [
              clipped,
              PositionedDirectional(
                end: 0,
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
    this.letters,
  });

  final String? letters;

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
    final initial = letters ?? RcAvatar.initialOf(name);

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
      final (bg, fg) = RcAvatar.colorsFor(name, RcComponentColors.of(context));
      background = bg;
      // Jak w SVG serwera: zwykła grubość, bok / 1,6, bez skali tekstu.
      mark = Text(
        initial,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        textScaler: TextScaler.noScaling,
        style: t.p2.copyWith(
          color: fg,
          fontSize: size * m.avatarInitialRatio,
          fontWeight: FontWeight.normal,
          height: 1,
        ),
      );
    }
    return ColoredBox(
      color: background,
      child: SizedBox.square(
        dimension: size,
        // Dwa znaki („SS” z „ß”) nie mogą wyjść poza awatar.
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
    required this.rtl,
  });

  final double radius;

  /// Promień wycięcia; `null` bez wycięcia.
  final double? hole;

  /// Odległość środka wycięcia od dolnej krawędzi i od końca wiersza.
  final double holeCenter;

  /// Od prawej do lewej: wycięcie w lewym dolnym rogu, jak kropka statusu.
  final bool rtl;

  @override
  Path getClip(Size size) {
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final r = hole;
    if (r == null) return shape;
    final center = Offset(
      rtl ? holeCenter : size.width - holeCenter,
      size.height - holeCenter,
    );
    return Path.combine(
      PathOperation.difference,
      shape,
      Path()..addOval(Rect.fromCircle(center: center, radius: r)),
    );
  }

  @override
  bool shouldReclip(_AvatarClipper old) =>
      old.radius != radius ||
      old.hole != hole ||
      old.holeCenter != holeCenter ||
      old.rtl != rtl;
}
