import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Cytat w treści: padding 0/8, promień 2, ramka 1, krawędź początku
/// `strokeMedium`; tło `surfaceTint`, na hover `surfaceHover` i ramka
/// `strokeLight` (`Messages.styles.scss:173-181`, wycinek
/// `cytat-lista-link-wzmianki`).
class RcQuote extends StatefulWidget {
  const RcQuote({required this.child, super.key});

  final Widget child;

  @override
  State<RcQuote> createState() => _RcQuoteState();
}

class _RcQuoteState extends State<RcQuote> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final radius = BorderRadius.circular(m.radiusSmall);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hovered ? c.surfaceHover : c.surfaceTint,
          borderRadius: radius,
          border: Border.all(
            color: _hovered ? c.strokeLight : c.strokeExtraLight,
            width: m.borderDefault,
          ),
        ),
        // Ramka o różnych kolorach nie może mieć promienia, więc krawędź
        // początku rysujemy osobno na ramce całości.
        child: ClipRRect(
          borderRadius: radius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Po stronie początku tekstu, także w RTL.
              border: BorderDirectional(
                start: BorderSide(
                  color: c.strokeMedium,
                  width: m.borderDefault,
                ),
              ),
            ),
            child: Padding(
              padding:
                  EdgeInsets.symmetric(horizontal: m.quotePaddingH) +
                  EdgeInsets.all(m.borderDefault),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
