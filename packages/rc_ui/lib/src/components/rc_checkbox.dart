import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Pole wyboru fuselage (`CheckBox`, zrzut 06 „Also send to channel”):
/// 20×20, promień 2, ramka 1 `strokeDark`, zaznaczone w kolorze primary.
///
/// [value] `null` to stan pośredni (tylko przy [tristate]). Z [label] cały
/// wiersz jest klikalny, a tekst etykiety staje się etykietą dostępności.
///
/// [radio]: przycisk opcji fuselage (`RadioButton`): okrągły, z kropką, w grupie
/// wykluczającej; kliknięcie wybranego nic nie zmienia.
class RcCheckbox extends StatefulWidget {
  const RcCheckbox({
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.radio = false,
    this.label,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    super.key,
  }) : assert(tristate || value != null);

  final bool? value;

  /// `null` wyłącza pole.
  final ValueChanged<bool?>? onChanged;

  /// Czy po zaznaczonym następuje stan pośredni (`true` → `null` → `false`).
  final bool tristate;

  /// Przycisk opcji zamiast pola wyboru.
  final bool radio;

  /// Etykieta obok pola (p2, `fontDefault`).
  final Widget? label;

  /// Etykieta dostępności, gdy nie ma [label].
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  bool get enabled => onChanged != null;

  @override
  State<RcCheckbox> createState() => _RcCheckboxState();
}

class _RcCheckboxState extends State<RcCheckbox> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _toggle()),
  };

  void _toggle() {
    if (widget.radio) {
      if (widget.value != true) widget.onChanged?.call(true);
      return;
    }
    final next = switch (widget.value) {
      false => true,
      true => widget.tristate ? null : false,
      null => false,
    };
    widget.onChanged?.call(next);
  }

  @override
  void didUpdateWidget(RcCheckbox oldWidget) {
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
    final t = RcTypography.of(context);
    final enabled = widget.enabled;
    final checked = widget.value != false;
    final p = c.primary;

    final fill = !enabled
        ? (checked ? p.backgroundDisabled : c.surfaceDisabled)
        : !checked
        ? c.surfaceLight
        : _pressed
        ? p.backgroundPress
        : _hovered
        ? p.backgroundHover
        : p.background;
    final border = !enabled
        ? (checked ? p.backgroundDisabled : c.strokeLight)
        : checked
        ? fill
        : _focused
        ? c.strokeHighlight
        : _pressed || _hovered
        ? c.strokeExtraDark
        : c.strokeDark;

    final box = Container(
      width: m.checkboxSize,
      height: m.checkboxSize,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(
          widget.radio ? m.checkboxSize / 2 : m.radiusSmall,
        ),
        border: Border.all(color: border, width: m.borderDefault),
        boxShadow: enabled && _focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      child: checked && widget.radio
          ? Center(
              child: Container(
                width: m.checkboxSize / 2.5,
                height: m.checkboxSize / 2.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled ? p.font : p.fontDisabled,
                ),
              ),
            )
          : checked
          ? CustomPaint(
              painter: RcCheckMarkPainter(
                indeterminate: widget.value == null,
                color: enabled ? p.font : p.fontDisabled,
                stroke: m.borderMedium,
              ),
            )
          : null,
    );

    final target = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: m.minTapTarget,
        minWidth: m.minTapTarget,
      ),
      child: Align(widthFactor: 1, heightFactor: 1, child: box),
    );

    final content = widget.label == null
        ? target
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              target,
              SizedBox(width: m.spacing(8)),
              Flexible(
                child: DefaultTextStyle(
                  style: t.p2.copyWith(
                    color: enabled ? c.fontDefault : c.fontDisabled,
                  ),
                  child: widget.label!,
                ),
              ),
            ],
          );

    return MergeSemantics(
      child: Semantics(
        checked: widget.value ?? false,
        mixed: widget.value == null,
        inMutuallyExclusiveGroup: widget.radio,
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
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ptaszek albo kreska stanu pośredniego, liczone z rozmiaru pola. Rysuje nim
/// też pole zadania w treści wiadomości.
class RcCheckMarkPainter extends CustomPainter {
  const RcCheckMarkPainter({
    required this.indeterminate,
    required this.color,
    required this.stroke,
  });

  final bool indeterminate;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width;
    final h = size.height;
    if (indeterminate) {
      canvas.drawLine(Offset(w * .3, h / 2), Offset(w * .7, h / 2), paint);
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(w * .27, h * .52)
        ..lineTo(w * .43, h * .67)
        ..lineTo(w * .73, h * .35),
      paint,
    );
  }

  @override
  bool shouldRepaint(RcCheckMarkPainter old) =>
      old.indeterminate != indeterminate ||
      old.color != color ||
      old.stroke != stroke;
}
