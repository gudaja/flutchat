import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Pierścień fokusu wiersza nawigacji rysowany do środka: ramka 1
/// `strokeHighlight` przy krawędzi i 2 `shadowHighlight` pod nią.
///
/// Wiersze zajmują całą szerokość listy, więc pierścień na zewnątrz
/// przycinałaby lista, a przykrywał sąsiedni wiersz.
class RcInsetFocusRing extends StatelessWidget {
  const RcInsetFocusRing({
    required this.visible,
    required this.radius,
    required this.child,
    super.key,
  });

  final bool visible;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return CustomPaint(
      foregroundPainter: visible
          ? _RingPainter(
              edge: c.strokeHighlight,
              ring: c.shadowHighlight,
              edgeWidth: m.borderDefault,
              ringWidth: m.focusRingWidth,
              radius: radius,
            )
          : null,
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.edge,
    required this.ring,
    required this.edgeWidth,
    required this.ringWidth,
    required this.radius,
  });

  final Color edge;
  final Color ring;
  final double edgeWidth;
  final double ringWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    void stroke(double inset, double width, Color color) {
      final rect = (Offset.zero & size).deflate(inset + width / 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }

    stroke(edgeWidth, ringWidth, ring);
    stroke(0, edgeWidth, edge);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.edge != edge ||
      old.ring != ring ||
      old.edgeWidth != edgeWidth ||
      old.ringWidth != ringWidth ||
      old.radius != radius;
}
