import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';

/// Linia 1 px `strokeExtraLight` (`fuselage/components/Divider`).
///
/// Bez [length] pozioma wypełnia szerokość, a pionowa wysokość rodzica
/// (rodzic musi ją ograniczać). Czytnik ekranu ją pomija.
class RcDivider extends StatelessWidget {
  const RcDivider({this.length, super.key}) : axis = Axis.horizontal;

  const RcDivider.vertical({this.length, super.key}) : axis = Axis.vertical;

  final Axis axis;

  /// Długość linii (np. `RcMetrics.iconSize` między ikonami nagłówka).
  final double? length;

  @override
  Widget build(BuildContext context) {
    final thickness = RcMetrics.of(context).borderDefault;
    return ExcludeSemantics(
      child: ColoredBox(
        color: RcColors.of(context).strokeExtraLight,
        child: axis == Axis.horizontal
            ? SizedBox(width: length ?? double.infinity, height: thickness)
            : SizedBox(width: thickness, height: length ?? double.infinity),
      ),
    );
  }
}
