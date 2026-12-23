import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Wiersz „X pisze…” pod kompozytorem (`ComposerUserActionIndicator`).
///
/// Wysokość 20 (c1 i po 2 odstępu) także bez [text], żeby kompozytor nie
/// skakał. Tekst w jednej linii, za długi kończy wielokropek; czytnik
/// ekranu ogłasza zmianę. Kolor `fontSecondaryInfo` zamiast
/// `fontAnnotation` z oryginału, który ma za mały kontrast (§4.3).
class RcTypingIndicator extends StatelessWidget {
  const RcTypingIndicator({this.text, super.key});

  /// Np. „anna pisze…”; `null`, gdy nikt nie pisze.
  final String? text;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final style = t.c1.copyWith(color: RcColors.of(context).fontSecondaryInfo);
    final paddingV = m.spacing(2);
    // Własny węzeł: bez niego flaga obszaru na żywo trafia na węzeł całej rozmowy.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: paddingV),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: style.fontSize! * style.height!,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            heightFactor: 1,
            child: Text(
              text ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
