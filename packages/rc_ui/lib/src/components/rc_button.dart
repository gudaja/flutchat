import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_button_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Warianty przycisku fuselage.
enum RcButtonVariant { primary, secondary, secondaryDanger, danger, success }

/// Rozmiary: 40 (modal), 32 (karta), 28 (mały).
enum RcButtonSize { large, medium, small }

/// Przycisk tekstowy (`fuselage/styles/mixins/button.scss`).
///
/// Wszystkie kolory, wymiary i style tekstu pochodzą z motywu, więc zmiana
/// motywu nie wymaga zmian w miejscach użycia. Na profilu dotykowym obszar
/// trafienia ma co najmniej `RcMetrics.minTapTarget`, a wygląd się nie zmienia.
class RcButton extends StatefulWidget {
  const RcButton({
    required this.onPressed,
    required this.child,
    this.variant = RcButtonVariant.primary,
    this.size = RcButtonSize.large,
    this.focusNode,
    this.autofocus = false,
    this.expand = false,
    this.compact = false,
    super.key,
  });

  /// `null` wyłącza przycisk.
  final VoidCallback? onPressed;
  final Widget child;
  final RcButtonVariant variant;
  final RcButtonSize size;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Przycisk zajmuje całą dostępną szerokość (`ButtonGroup stretch`, np. stopka panelu).
  final bool expand;

  /// Bez najmniejszej szerokości rozmiaru (fuselage `compact`), np. przyciski z liczbą
  /// w skali; najwęższy jest kwadratem.
  final bool compact;

  bool get enabled => onPressed != null;

  @override
  State<RcButton> createState() => _RcButtonState();
}

class _RcButtonState extends State<RcButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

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
  void didUpdateWidget(RcButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _setHovered(bool value) {
    if (_hovered != value && (widget.enabled || !value)) {
      setState(() => _hovered = value);
    }
  }

  void _setPressed(bool value) {
    if (_pressed != value && (widget.enabled || !value)) {
      setState(() => _pressed = value);
    }
  }

  RcButtonColors _colors(RcColors c) => switch (widget.variant) {
    RcButtonVariant.primary => c.primary,
    RcButtonVariant.secondary => c.secondary,
    RcButtonVariant.secondaryDanger => c.secondaryDanger,
    RcButtonVariant.danger => c.danger,
    RcButtonVariant.success => c.success,
  };

  @override
  Widget build(BuildContext context) {
    final colors = RcColors.of(context);
    final m = RcMetrics.of(context);
    final type = RcTypography.of(context);
    final v = _colors(colors);
    final enabled = widget.enabled;

    // Tekst jak w fuselage: 40 ma p2m (500), mniejsze c2 (700).
    final (height, minWidth, padding, textStyle) = switch (widget.size) {
      RcButtonSize.large => (
        m.buttonHeightLarge,
        m.buttonMinWidthLarge,
        m.buttonPaddingLarge,
        type.p2m,
      ),
      RcButtonSize.medium => (
        m.buttonHeightMedium,
        m.buttonMinWidthMedium,
        m.buttonPaddingMedium,
        type.c2,
      ),
      RcButtonSize.small => (
        m.buttonHeightSmall,
        m.buttonMinWidthSmall,
        m.buttonPaddingSmall,
        type.c2,
      ),
    };
    final background = !enabled
        ? v.backgroundDisabled
        : _pressed
        ? v.backgroundPress
        : _hovered
        ? v.backgroundHover
        : _focused
        ? v.backgroundFocus
        : v.background;
    final showFocus = enabled && _focused;

    final visual = Container(
      width: widget.expand ? double.infinity : null,
      // Wysokość rozmiaru jako najmniejsza: duży tekst (200%) powiększa przycisk zamiast
      // ucinać napis, a przy 100% linia z ramką mieści się w niej i wygląd się nie zmienia.
      constraints: BoxConstraints(
        minWidth: widget.compact ? height : minWidth,
        minHeight: height,
      ),
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        // Ramka ma kolor tła, a przy fokusie kolor wyróżnienia (button.scss).
        border: Border.all(
          color: showFocus ? colors.strokeHighlight : background,
          width: m.borderDefault,
        ),
        boxShadow: showFocus
            ? RcShadows.of(context)
                  .focusRing(colors.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: DefaultTextStyle(
          style: textStyle.copyWith(color: enabled ? v.font : v.fontDisabled),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          child: widget.child,
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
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
              onTap: widget.onPressed,
              // Obszar trafienia rośnie do minTapTarget, wygląd zostaje.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: m.minTapTarget,
                  minWidth: m.minTapTarget,
                ),
                child: Align(
                  widthFactor: widget.expand ? null : 1,
                  heightFactor: 1,
                  child: visual,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
