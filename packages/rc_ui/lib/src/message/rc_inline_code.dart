import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Kod w linii: mono 13, tło `surfaceNeutral`, ramka 1 `strokeExtraLight`
/// (DOM `kod_inline`, wycinek `formatowanie-kod-inline`).
class RcInlineCode extends StatelessWidget {
  const RcInlineCode(this.text, {this.style, super.key});

  final String text;

  /// Domyślnie `RcTypography.mono` w kolorze `fontDefault`.
  final TextStyle? style;

  // Jak element inline w CSS: wysokość linii nie powiększa ramki, ramka
  // obejmuje tylko wysokość czcionki (19 px w DOM przy linii 20).
  static const _tight = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final effective =
        style ?? RcTypography.of(context).mono.copyWith(color: c.fontDefault);
    return DefaultTextStyle(
      style: effective,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceNeutral,
          border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
        ),
        child: Padding(
          padding: m.inlineCodePadding + EdgeInsets.all(m.borderDefault),
          child: Text(
            text,
            textHeightBehavior: _tight,
            // rc-kierunek-ok: kod zawsze od lewej, także w akapicie od prawej
            textDirection: TextDirection.ltr,
          ),
        ),
      ),
    );
  }
}
