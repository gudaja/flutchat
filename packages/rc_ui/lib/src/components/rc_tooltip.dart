import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Dymek podpowiedzi fuselage: `surfaceDark`, tekst c1 `fontWhite`.
///
/// Pokazuje się po najechaniu myszą, po przytrzymaniu na dotyku i po
/// fokusie klawiatury w obrębie [child]; Esc go chowa. [message] trafia też
/// do semantyki jako podpowiedź.
class RcTooltip extends StatefulWidget {
  const RcTooltip({
    required this.message,
    required this.child,
    this.preferBelow = true,
    this.hoverDelay = const Duration(milliseconds: 500),
    super.key,
  });

  final String message;
  final Widget child;

  /// Pod elementem, a gdy brak miejsca nad nim (i odwrotnie).
  final bool preferBelow;
  final Duration hoverDelay;

  @override
  State<RcTooltip> createState() => _RcTooltipState();
}

class _RcTooltipState extends State<RcTooltip> {
  final _key = GlobalKey<RawTooltipState>();

  void _onFocusChange(bool focused) {
    // Tylko fokus z klawiatury: po dotknięciu dymek pokazuje przytrzymanie.
    final keyboard =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (focused && keyboard) {
      _key.currentState?.ensureTooltipVisible();
    } else if (!focused) {
      RawTooltip.dismissAllToolTips();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _onFocusChange,
      child: RawTooltip(
        key: _key,
        semanticsTooltip: widget.message,
        hoverDelay: widget.hoverDelay,
        animationStyle: reduceMotion
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                curve: Curves.easeOut,
                duration: Duration(milliseconds: 150),
                reverseDuration: Duration(milliseconds: 75),
              ),
        positionDelegate: (p) => positionDependentBox(
          size: p.overlaySize,
          childSize: p.tooltipSize,
          target: p.target,
          verticalOffset: p.targetSize.height / 2 + m.tooltipAnchorGap,
          preferBelow: widget.preferBelow,
          margin: m.menuScreenMargin,
        ),
        tooltipBuilder: (context, animation) => FadeTransition(
          opacity: animation,
          child: RcTooltipBubble(message: widget.message),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Sam dymek, bez zachowania (do goldenów i własnych nakładek).
class RcTooltipBubble extends StatelessWidget {
  const RcTooltipBubble({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ConstrainedBox(
      // Długi tekst zawija się zamiast wychodzić poza ekran.
      constraints: BoxConstraints(maxWidth: m.tooltipMaxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceDark,
          borderRadius: BorderRadius.circular(m.radiusMedium),
        ),
        child: Padding(
          padding: m.tooltipPadding,
          // Nakładka nie leży w Material: styl ustawiamy w całości.
          child: DefaultTextStyle(
            style: t.c1.copyWith(color: c.fontWhite),
            textAlign: TextAlign.center,
            child: Text(message),
          ),
        ),
      ),
    );
  }
}
