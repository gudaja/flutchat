import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Karta strony głównej (wzorzec `karta-home`): tło `surfaceLight`,
/// padding 20, promień 4, części co 24.
///
/// [title] dostaje styl h4 (`fontTitlesLabels`), [body] p2 (`fontDefault`),
/// a [footer] to zwykle przyciski. Z [onPressed] cała karta jest przyciskiem
/// (hover `surfaceHover`, pierścień fokusu, Enter i spacja).
class RcCard extends StatefulWidget {
  const RcCard({
    this.title,
    this.body,
    this.footer,
    this.onPressed,
    this.semanticLabel,
    this.focusNode,
    super.key,
  });

  final Widget? title;
  final Widget? body;
  final Widget? footer;
  final VoidCallback? onPressed;

  /// Etykieta dostępności klikalnej karty; domyślnie tekst jej treści.
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  State<RcCard> createState() => _RcCardState();
}

class _RcCardState extends State<RcCard> {
  bool _hovered = false;
  bool _focused = false;

  // Enter na web daje ButtonActivateIntent zamiast ActivateIntent.
  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => widget.onPressed?.call(),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final clickable = widget.onPressed != null;

    final parts = [
      if (widget.title != null)
        DefaultTextStyle(
          style: t.h4.copyWith(color: c.fontTitlesLabels),
          // W klikalnej karcie tytuł scala się z przyciskiem i nagłówkiem
          // stałaby się cała karta.
          child: Semantics(header: !clickable, child: widget.title),
        ),
      if (widget.body != null)
        DefaultTextStyle(
          style: t.p2.copyWith(color: c.fontDefault),
          child: widget.body!,
        ),
      ?widget.footer,
    ];

    final card = Container(
      padding: EdgeInsets.all(m.cardPadding),
      decoration: BoxDecoration(
        color: clickable && _hovered ? c.surfaceHover : c.surfaceLight,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        boxShadow: clickable && _focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      // Ramka fokusu na wierzchu: nie zmienia układu treści.
      foregroundDecoration: clickable && _focused
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(m.radiusMedium),
              border: Border.all(
                color: c.strokeHighlight,
                width: m.borderDefault,
              ),
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) SizedBox(height: m.cardGap),
            part,
          ],
        ],
      ),
    );
    if (!clickable) return card;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        actions: _actions,
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: card,
        ),
      ),
    );
  }
}
