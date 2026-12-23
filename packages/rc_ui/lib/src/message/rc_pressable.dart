import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Stan interakcji przekazywany do budowania wyglądu.
@immutable
final class RcPressState {
  const RcPressState({
    required this.hovered,
    required this.focused,
    required this.pressed,
    required this.enabled,
  });

  final bool hovered;

  /// Fokus z klawiatury (podświetlenie jak w `FocusableActionDetector`).
  final bool focused;
  final bool pressed;
  final bool enabled;
}

/// Wspólna obsługa myszy, dotyku, klawiatury i Semantics elementów
/// klikalnych w wiadomości (dymek reakcji, przycisk kopiowania, karta linku).
///
/// Obszar trafienia rośnie do `RcMetrics.minTapTarget`, wygląd zostaje.
class RcPressable extends StatefulWidget {
  const RcPressable({
    required this.onPressed,
    required this.builder,
    this.semanticLabel,
    this.tooltip,
    this.button = true,
    this.link = false,
    this.toggled,
    this.focusNode,
    this.expandTapTarget = true,
    super.key,
  });

  final VoidCallback? onPressed;
  final Widget Function(BuildContext context, RcPressState state) builder;
  final String? semanticLabel;

  /// Podpowiedź po najechaniu myszą i po przytrzymaniu.
  final String? tooltip;
  final bool button;
  final bool link;

  /// Stan przełącznika dla czytnika (np. moja reakcja).
  final bool? toggled;
  final FocusNode? focusNode;
  final bool expandTapTarget;

  @override
  State<RcPressable> createState() => _RcPressableState();
}

class _RcPressableState extends State<RcPressable> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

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
  void didUpdateWidget(RcPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _setPressed(bool value) {
    if (_pressed != value && (_enabled || !value)) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final state = RcPressState(
      hovered: _hovered,
      focused: _focused && _enabled,
      pressed: _pressed,
      enabled: _enabled,
    );
    Widget visual = widget.builder(context, state);
    if (widget.expandTapTarget) {
      visual = ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: m.minTapTarget,
          minWidth: m.minTapTarget,
        ),
        child: Align(widthFactor: 1, heightFactor: 1, child: visual),
      );
    }
    // Semantyka pod detektorem fokusu: jedna pozycja dla czytnika z etykietą
    // i flagą fokusu.
    Widget result = FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      actions: _actions,
      mouseCursor: _enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      child: Semantics(
        button: widget.button && !widget.link,
        link: widget.link,
        enabled: _enabled,
        toggled: widget.toggled,
        label: widget.semanticLabel,
        onTap: widget.onPressed,
        excludeSemantics: widget.semanticLabel != null,
        child: MouseRegion(
          onEnter: (_) {
            if (_enabled) setState(() => _hovered = true);
          },
          onExit: (_) {
            if (_hovered) setState(() => _hovered = false);
          },
          child: Listener(
            onPointerDown: (_) => _setPressed(true),
            onPointerUp: (_) => _setPressed(false),
            onPointerCancel: (_) => _setPressed(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              excludeFromSemantics: true,
              child: visual,
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip case final tip? when tip.isNotEmpty) {
      result = Tooltip(message: tip, excludeFromSemantics: true, child: result);
    }
    return result;
  }
}

/// Pierścień fokusu (cień 2 `shadowHighlight`, §3) jako obrys na zewnątrz
/// [child].
///
/// Cień `BoxShadow` z rozproszeniem wypełnia też wnętrze elementu, więc
/// przezroczyste miejsca (przezroczysty przycisk, pasy wokół obrazu)
/// pokazywały kolor pierścienia.
class RcFocusRing extends StatelessWidget {
  const RcFocusRing({required this.visible, required this.child, super.key});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    // CustomPaint zostaje też bez fokusu: zmiana drzewa przebudowałaby
    // dziecko od zera (np. obraz podglądu).
    return CustomPaint(
      painter: visible
          ? _FocusRingPainter(
              color: RcColors.of(context).shadowHighlight,
              width: m.focusRingWidth,
              radius: m.radiusMedium,
            )
          : null,
      child: child,
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({
    required this.color,
    required this.width,
    required this.radius,
  });

  final Color color;
  final double width;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).inflate(width / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius + width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.color != color || old.width != width || old.radius != radius;
}
