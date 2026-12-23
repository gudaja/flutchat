import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Rozmiary: 28 z ikoną 20 (navbar, nagłówek, pasek) i 20 z ikoną 16
/// (`mini` w fuselage, np. menu wiersza listy).
enum RcIconButtonSize { normal, small }

/// Kwadratowy przycisk z ikoną (`fuselage/styles/variables/buttons.scss`).
///
/// Tło przezroczyste, ikona `secondary.font`; hover, wciśnięcie i stan
/// aktywny (np. otwarty panel) z wariantu secondary. Na dotyku obszar
/// trafienia ma 48, a wygląd zostaje 28. Ikona nie ma tekstu, więc
/// [semanticLabel] jest wymagany.
class RcIconButton extends StatelessWidget {
  const RcIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = RcIconButtonSize.normal,
    this.active = false,
    this.iconColor,
    this.badge,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  final IconData icon;

  /// Opis akcji dla czytnika ekranu (np. „Szukaj”).
  final String semanticLabel;

  /// `null` wyłącza przycisk.
  final VoidCallback? onPressed;
  final RcIconButtonSize size;

  /// Przycisk przełącza coś, co jest teraz włączone (np. otwarty panel).
  final bool active;

  /// Kolor ikony zamiast koloru przycisku, np. żółta gwiazdka ulubionego pokoju.
  final Color? iconColor;

  /// Zwykle `RcBadge`; środek wypada w prawym górnym rogu ikony (w RTL
  /// w lewym).
  final Widget? badge;

  final FocusNode? focusNode;
  final bool autofocus;

  @override
  // MergeSemantics: czytnik przeczyta etykietę badge razem z przyciskiem.
  Widget build(BuildContext context) => MergeSemantics(
    child: RcTapTarget(
      onTap: onPressed,
      semanticLabel: semanticLabel,
      selected: active,
      focusNode: focusNode,
      autofocus: autofocus,
      builder: _visual,
    ),
  );

  Widget _visual(BuildContext context, RcInteraction state) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final v = c.secondary;
    final (box, iconSize) = switch (size) {
      RcIconButtonSize.normal => (m.iconButtonSize, m.iconSize),
      RcIconButtonSize.small => (m.iconButtonSizeSmall, m.iconSizeSmall),
    };
    final background = !state.enabled
        ? Colors.transparent
        : state.pressed || active
        ? v.backgroundPress
        : state.hovered
        ? v.backgroundHover
        : Colors.transparent;

    final button = Container(
      width: box,
      height: box,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(
          color: state.focused ? c.strokeHighlight : background,
          width: m.borderDefault,
        ),
      ),
      // Pierścień jako ramka na zewnątrz, nie cień: cień pod przezroczystym
      // tłem wypełniłby cały przycisk i zasłonił ikonę.
      foregroundDecoration: state.focused
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(m.radiusMedium),
              border: Border.all(
                color: c.shadowHighlight,
                width: m.focusRingWidth,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            )
          : null,
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: state.enabled ? iconColor ?? v.font : v.fontDisabled,
        ),
      ),
    );
    final b = badge;
    if (b == null) return button;
    // Środek badge na górnym rogu ikony od strony końca tekstu (w RTL lewym,
    // jak Badge w Material); badge może wystawać poza przycisk, tak jak
    // w oryginale.
    final inset = (box - iconSize) / 2;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        // rc-kierunek-ok: środek badge na rogu; strona wybrana wprost z kierunku
        Positioned(
          left: rtl ? inset : box - inset,
          top: inset,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: b,
          ),
        ),
      ],
    );
  }
}
