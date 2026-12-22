import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';

/// Przełącznik fuselage (`ToggleSwitch`, wzorzec `toggle`): tor 36×18
/// i białe kółko 14.
///
/// Spacja i Enter przełączają; na dotyku obszar trafienia ma co najmniej
/// `RcMetrics.minTapTarget`. Bez widocznej etykiety obok trzeba podać
/// [semanticLabel].
class RcToggle extends StatefulWidget {
  const RcToggle({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  final bool value;

  /// `null` wyłącza przełącznik.
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  bool get enabled => onChanged != null;

  @override
  State<RcToggle> createState() => _RcToggleState();
}

class _RcToggleState extends State<RcToggle> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _toggle()),
  };

  void _toggle() => widget.onChanged?.call(!widget.value);

  @override
  void didUpdateWidget(RcToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _setPressed(bool value) {
    if (_pressed != value && (widget.enabled || !value)) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final enabled = widget.enabled;
    final on = widget.value;
    // Wyłączony tor strokeDark (§3.1); hover i wciśnięcie biorą mocniejszą
    // linię, włączony tor stany przycisku primary.
    final track = !enabled
        ? (on ? c.primary.backgroundDisabled : c.strokeLight)
        : on
        ? (_pressed
              ? c.primary.backgroundPress
              : _hovered
              ? c.primary.backgroundHover
              : c.primary.background)
        : (_pressed || _hovered ? c.strokeExtraDark : c.strokeDark);
    final inset = (m.toggleHeight - m.toggleThumb) / 2;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final visual = Container(
      width: m.toggleWidth,
      height: m.toggleHeight,
      padding: EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(m.radiusFull),
        boxShadow: enabled && _focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      child: AnimatedAlign(
        alignment: on
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        duration: reduceMotion ? Duration.zero : _kSlide,
        curve: Curves.easeOut,
        child: Container(
          width: m.toggleThumb,
          height: m.toggleThumb,
          decoration: BoxDecoration(
            color: c.fontPureWhite,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );

    return Semantics(
      toggled: on,
      enabled: enabled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        actions: _actions,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = enabled),
          onExit: (_) => setState(() => _hovered = false),
          child: Listener(
            onPointerDown: (_) => _setPressed(true),
            onPointerUp: (_) => _setPressed(false),
            onPointerCancel: (_) => _setPressed(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? _toggle : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: m.minTapTarget,
                  minWidth: m.minTapTarget,
                ),
                child: Align(widthFactor: 1, heightFactor: 1, child: visual),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _kSlide = Duration(milliseconds: 150);
