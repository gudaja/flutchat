import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Warianty badge (`getSubscriptionUnreadData.ts`): wzmianka → [danger],
/// wątek → [primary], wzmianka grupowa → [warning], pozostałe → [secondary].
enum RcBadgeVariant { secondary, primary, warning, danger }

/// Licznik w pigułce albo sama kropka (`fuselage/components/Badge`).
///
/// Wysokość co najmniej 16 (kropka 8); przy większym tekście rośnie razem
/// z nim, więc skala tekstu nie ucina cyfr.
class RcBadge extends StatelessWidget {
  /// Pigułka z tekstem [label] (np. „3” albo „99+”).
  const RcBadge({
    required String this.label,
    this.variant = RcBadgeVariant.secondary,
    this.semanticLabel,
    super.key,
  });

  /// Kropka bez tekstu (np. nieprzeczytany wątek).
  const RcBadge.small({
    this.variant = RcBadgeVariant.secondary,
    this.semanticLabel,
    super.key,
  }) : label = null;

  /// Tekst w pigułce; `null` dla kropki.
  final String? label;
  final RcBadgeVariant variant;

  /// Opis dla czytnika ekranu (np. „3 nieprzeczytane”). Bez niego czytnik
  /// przeczyta [label], a kropkę pominie.
  final String? semanticLabel;

  bool get isSmall => label == null;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final roles = RcComponentColors.of(context);
    final m = RcMetrics.of(context);
    final background = switch (variant) {
      RcBadgeVariant.secondary => c.badgeLevel1,
      RcBadgeVariant.primary => c.badgeLevel2,
      RcBadgeVariant.warning => c.badgeLevel3,
      RcBadgeVariant.danger => c.badgeLevel4,
    };
    final decoration = BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(m.radiusFull),
    );

    final text = label;
    if (text == null) {
      final dot = DecoratedBox(
        decoration: decoration,
        child: SizedBox.square(dimension: m.badgeSmallSize),
      );
      return semanticLabel == null
          ? ExcludeSemantics(child: dot)
          : Semantics(container: true, label: semanticLabel, child: dot);
    }

    final foreground = variant == RcBadgeVariant.warning
        ? roles.badgeWarningFont
        : roles.badgeFont;
    final pill = Container(
      constraints: BoxConstraints(
        minWidth: m.badgeSize,
        minHeight: m.badgeSize,
      ),
      padding: m.badgePadding,
      decoration: decoration,
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: RcTypography.of(context).micro.copyWith(color: foreground),
      ),
    );
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: pill,
    );
  }
}
