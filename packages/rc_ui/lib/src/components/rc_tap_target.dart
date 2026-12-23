import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Stan interakcji, z którego komponent liczy swój wygląd.
@immutable
final class RcInteraction {
  const RcInteraction({
    this.enabled = true,
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
  });

  final bool enabled;

  /// Mysz nad elementem (nigdy przy dotyku).
  final bool hovered;

  /// Wciśnięty wskaźnik (mysz albo palec), jeszcze nie puszczony.
  final bool pressed;

  /// Fokus z klawiatury: tylko wtedy rysujemy pierścień fokusu.
  final bool focused;

  @override
  bool operator ==(Object other) =>
      other is RcInteraction &&
      other.enabled == enabled &&
      other.hovered == hovered &&
      other.pressed == pressed &&
      other.focused == focused;

  @override
  int get hashCode => Object.hash(enabled, hovered, pressed, focused);

  @override
  String toString() =>
      'RcInteraction(enabled: $enabled, hovered: $hovered, '
      'pressed: $pressed, focused: $focused)';
}

/// Klikalny obszar z pełną obsługą myszy, dotyku i klawiatury.
///
/// Wygląd buduje [builder] na podstawie [RcInteraction]. Obszar trafienia ma
/// co najmniej `RcMetrics.minTapTarget` (na dotyku 48, na desktopie 0), a
/// wygląd zostaje w środku w swoim rozmiarze (§1.3 specyfikacji, WCAG 2.5.8).
/// Enter, Spacja i aktywacja z czytnika ekranu wywołują [onTap].
class RcTapTarget extends StatefulWidget {
  const RcTapTarget({
    required this.onTap,
    required this.builder,
    this.onLongPress,
    this.semanticLabel,
    this.selected,
    this.button = true,
    this.focusNode,
    this.autofocus = false,
    this.expandHitArea = true,
    this.excludeVisualSemantics = false,
    super.key,
  });

  /// `null` wyłącza element (o ile [onLongPress] też jest `null`).
  final VoidCallback? onTap;

  /// Długie przytrzymanie (na dotyku zamiast menu kontekstowego).
  final VoidCallback? onLongPress;

  final Widget Function(BuildContext context, RcInteraction state) builder;

  /// Etykieta dla czytnika ekranu; potrzebna, gdy wygląd nie ma tekstu.
  final String? semanticLabel;

  /// Stan zaznaczenia dla czytnika ekranu (np. aktywny przycisk panelu).
  final bool? selected;

  /// Czy czytnik ekranu ma ogłosić element jako przycisk.
  final bool button;

  final FocusNode? focusNode;
  final bool autofocus;

  /// Czy obszar trafienia ma rosnąć do `RcMetrics.minTapTarget`.
  final bool expandHitArea;

  /// Pomija semantykę wyglądu (np. tekst), gdy [semanticLabel] ją zastępuje.
  final bool excludeVisualSemantics;

  bool get enabled => onTap != null || onLongPress != null;

  @override
  State<RcTapTarget> createState() => _RcTapTargetState();
}

class _RcTapTargetState extends State<RcTapTarget> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  // Enter na web daje ButtonActivateIntent, a na pozostałych platformach
  // ActivateIntent: obsługujemy oba.
  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => _activate(),
    ),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => _activate(),
    ),
  };

  void _activate() => widget.onTap?.call();

  @override
  void didUpdateWidget(RcTapTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _hovered = false;
      _pressed = false;
    }
  }

  // Wskaźnik puszczony po usunięciu celu (np. wiersz przewiniętej listy) też tu trafia.
  void _setHovered(bool value) {
    if (mounted && _hovered != value && (widget.enabled || !value)) {
      setState(() => _hovered = value);
    }
  }

  void _setPressed(bool value) {
    if (mounted && _pressed != value && (widget.enabled || !value)) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final enabled = widget.enabled;
    final state = RcInteraction(
      enabled: enabled,
      hovered: enabled && _hovered,
      pressed: enabled && _pressed,
      focused: enabled && _focused,
    );
    final built = widget.builder(context, state);
    final visual = widget.excludeVisualSemantics
        ? ExcludeSemantics(child: built)
        : built;
    final target = widget.expandHitArea
        ? ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: m.minTapTarget,
              minWidth: m.minTapTarget,
            ),
            child: Align(widthFactor: 1, heightFactor: 1, child: visual),
          )
        : visual;

    return Semantics(
      container: true,
      button: widget.button,
      enabled: enabled,
      selected: widget.selected,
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
        // Hover bez względu na tryb podświetlenia fokusu: na Androidzie
        // z myszą FocusableActionDetector by go nie pokazał.
        child: MouseRegion(
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          child: Listener(
            onPointerDown: (_) => _setPressed(true),
            onPointerUp: (_) => _setPressed(false),
            onPointerCancel: (_) => _setPressed(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
              child: target,
            ),
          ),
        ),
      ),
    );
  }
}
