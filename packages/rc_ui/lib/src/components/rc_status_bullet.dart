import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Statusy z `fuselage/components/StatusBullet`.
enum RcPresence { online, away, busy, offline, disabled, loading }

/// Kropka statusu użytkownika, 12 (mała 8).
///
/// Każdy status ma inny kształt, więc da się go odczytać także bez koloru:
/// online pełne koło, away koło z wyciętymi wskazówkami zegara, busy koło
/// z wyciętą poziomą kreską, offline pierścień, disabled koło z wyciętym
/// ukośnikiem, loading koło z trzema wyciętymi kropkami.
class RcStatusBullet extends StatelessWidget {
  const RcStatusBullet({
    required this.status,
    this.small = false,
    this.semanticLabel,
    super.key,
  });

  final RcPresence status;

  /// Rozmiar 8 zamiast 12.
  final bool small;

  /// Nazwa statusu dla czytnika ekranu; bez niej kropka jest pomijana
  /// (np. gdy status jest już podany tekstem obok).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final color = switch (status) {
      RcPresence.online => c.statusBulletOnline,
      RcPresence.away => c.statusBulletAway,
      RcPresence.busy => c.statusBulletBusy,
      RcPresence.offline => c.statusBulletOffline,
      RcPresence.disabled => c.statusBulletDisabled,
      RcPresence.loading => c.statusBulletLoading,
    };
    final size = small ? m.statusBulletSmall : m.statusBullet;
    final bullet = CustomPaint(
      size: Size.square(size),
      painter: _BulletPainter(
        status: status,
        color: color,
        border: RcComponentColors.of(context).statusBulletBorder,
        borderWidth: m.borderDefault,
      ),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: bullet)
        : Semantics(container: true, label: semanticLabel, child: bullet);
  }
}

/// Rysuje kształt statusu w kwadracie dowolnego rozmiaru.
class _BulletPainter extends CustomPainter {
  const _BulletPainter({
    required this.status,
    required this.color,
    required this.border,
    required this.borderWidth,
  });

  final RcPresence status;
  final Color color;

  /// Obwódka konturu (przezroczysta poza wysokim kontrastem).
  final Color border;
  final double borderWidth;

  /// Kształt w układzie 12×12, jak `viewBox` ikon fuselage. Liczby niżej
  /// to współrzędne w tym układzie, nie wymiary: rysunek skaluje się do
  /// rozmiaru z `RcMetrics`.
  static Path shape(RcPresence status) {
    const unit = 12.0;
    // Grubość wyciętych kresek (wskazówki, minus, ukośnik).
    const line = unit / 12;
    const center = Offset(unit / 2, unit / 2);
    final circle = Path()
      ..addOval(Rect.fromCircle(center: center, radius: unit / 2));
    Path bar(Offset from, Offset to) {
      final d = to - from;
      final bar = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, -line / 2, d.distance, line),
            const Radius.circular(line / 2),
          ),
        );
      final matrix = Matrix4.translationValues(from.dx, from.dy, 0)
        ..rotateZ(math.atan2(d.dy, d.dx));
      return bar.transform(matrix.storage);
    }

    Path cut(Path hole) => Path.combine(PathOperation.difference, circle, hole);

    return switch (status) {
      RcPresence.online => circle,
      RcPresence.away => cut(
        Path()
          ..addPath(
            bar(const Offset(6, 2.5), const Offset(6, 6.5)),
            Offset.zero,
          )
          ..addPath(
            bar(const Offset(5.7, 5.7), const Offset(8.5, 8.5)),
            Offset.zero,
          ),
      ),
      RcPresence.busy => cut(bar(const Offset(3, 6), const Offset(9, 6))),
      RcPresence.offline => cut(
        Path()..addOval(Rect.fromCircle(center: center, radius: 4.5)),
      ),
      RcPresence.disabled => cut(
        bar(const Offset(3.5, 8.5), const Offset(8.5, 3.5)),
      ),
      RcPresence.loading => cut(
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(3.5, 6), radius: 0.9))
          ..addOval(Rect.fromCircle(center: center, radius: 0.9))
          ..addOval(Rect.fromCircle(center: const Offset(8.5, 6), radius: 0.9)),
      ),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 12;
    canvas
      ..save()
      ..scale(scale);
    canvas.drawPath(shape(status), Paint()..color = color);
    canvas.restore();
    if (border.a > 0) {
      canvas.drawCircle(
        size.center(Offset.zero),
        (size.shortestSide - borderWidth) / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..color = border,
      );
    }
  }

  @override
  bool shouldRepaint(_BulletPainter old) =>
      old.status != status ||
      old.color != color ||
      old.border != border ||
      old.borderWidth != borderWidth;
}
