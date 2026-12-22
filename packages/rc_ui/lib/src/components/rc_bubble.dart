import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Dymek w pigułce (`fuselage/components/Bubble`, wariant secondary): data
/// w separatorze dnia albo przycisk „nowe wiadomości”.
///
/// Wys. 20, c2, kolory `secondary`. Z [onPressed] reaguje na hover, fokus
/// i klawiaturę. Długi tekst skraca wielokropkiem.
class RcBubble extends StatelessWidget {
  const RcBubble({
    required this.label,
    this.onPressed,
    this.semanticLabel,
    this.focusNode,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Opis dla czytnika ekranu zamiast [label].
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tap = onPressed;
    if (tap == null) {
      return Semantics(
        container: true,
        label: semanticLabel,
        excludeSemantics: semanticLabel != null,
        child: _visual(context, const RcInteraction()),
      );
    }
    return RcTapTarget(
      onTap: tap,
      semanticLabel: semanticLabel,
      excludeVisualSemantics: semanticLabel != null,
      focusNode: focusNode,
      builder: _visual,
    );
  }

  Widget _visual(BuildContext context, RcInteraction state) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final v = c.secondary;
    final fill = state.pressed
        ? v.backgroundPress
        : state.hovered
        ? v.backgroundHover
        : v.background;
    final radius = BorderRadius.circular(m.radiusFull);
    return Container(
      constraints: BoxConstraints(minHeight: m.bubbleHeight),
      padding: m.bubblePadding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        boxShadow: state.focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      // Ramka fokusu na wierzchu, żeby nie zmieniała wymiarów dymka.
      foregroundDecoration: state.focused
          ? BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: c.strokeHighlight,
                width: m.borderDefault,
              ),
            )
          : null,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: RcTypography.of(context).c2.copyWith(color: v.font),
        ),
      ),
    );
  }
}
