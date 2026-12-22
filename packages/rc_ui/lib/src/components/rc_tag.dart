import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Warianty `fuselage/components/Tag`. [secondary] to „secondary-info”:
/// tło jak [standard], tekst informacyjny.
enum RcTagVariant {
  standard,
  primary,
  secondary,
  danger,
  warning,
  featured,
  disabled,
}

/// Etykieta (np. rola „Owner” przy autorze wiadomości): wys. 18, micro.
///
/// Z [onPressed] staje się klikalna (hover, fokus, klawiatura). Długi tekst
/// jest skracany wielokropkiem, a przy większym tekście etykieta rośnie.
class RcTag extends StatelessWidget {
  const RcTag({
    required this.label,
    this.variant = RcTagVariant.standard,
    this.onPressed,
    this.semanticLabel,
    this.focusNode,
    super.key,
  });

  final String label;
  final RcTagVariant variant;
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
    final (background, foreground) = switch (variant) {
      RcTagVariant.standard => (c.secondary.background, c.secondary.font),
      RcTagVariant.primary => (c.statusBackgroundInfo, c.statusFontOnInfo),
      RcTagVariant.secondary => (c.secondary.background, c.statusFontOnInfo),
      RcTagVariant.danger => (c.statusBackgroundDanger, c.statusFontOnDanger),
      RcTagVariant.warning => (
        c.statusBackgroundWarning,
        c.statusFontOnWarning,
      ),
      RcTagVariant.featured => (c.surfaceFeatured, c.primary.font),
      RcTagVariant.disabled => (c.surfaceNeutral, c.fontSecondaryInfo),
    };
    // Hover i wciśnięcie mają tylko warianty na tle secondary.
    final secondaryBackground =
        variant == RcTagVariant.standard || variant == RcTagVariant.secondary;
    final fill = !secondaryBackground
        ? background
        : state.pressed
        ? c.secondary.backgroundPress
        : state.hovered
        ? c.secondary.backgroundHover
        : background;
    return Container(
      constraints: BoxConstraints(minHeight: m.tagHeight),
      padding: m.tagPadding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        boxShadow: state.focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      // Ramka fokusu na wierzchu, żeby nie zmieniała wymiarów etykiety.
      foregroundDecoration: state.focused
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(m.radiusMedium),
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
          style: RcTypography.of(context).micro.copyWith(color: foreground),
        ),
      ),
    );
  }
}
