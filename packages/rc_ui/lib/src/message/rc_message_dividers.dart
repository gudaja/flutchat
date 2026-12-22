import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_bubble.dart';
import 'package:rc_ui/src/components/rc_divider.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Separator dnia na osi rozmowy: dymek z datą między liniami
/// (`MessageDivider.styles.scss`, wzorzec `separator-dnia`).
///
/// Wys. 36, linie `strokeExtraLight` równej długości, więc data stoi
/// pośrodku. Czytnik ekranu czyta [label] jako nagłówek.
class RcDayDivider extends StatelessWidget {
  const RcDayDivider({required this.label, super.key});

  /// Sformatowana data, np. „Dzisiaj” albo „22 grudnia 2026”.
  final String label;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Semantics(
      container: true,
      header: true,
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: m.dayDividerHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: m.spacing(20)),
          // Dymek nie rośnie ponad szerokość: długą datę skraca wielokropek.
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                const Expanded(child: RcDivider()),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: m.spacing(8),
                      vertical: m.spacing(8),
                    ),
                    child: RcBubble(label: label),
                  ),
                ),
                const Expanded(child: RcDivider()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Granica nieprzeczytanych: linia `strokeError` przez całą szerokość
/// i etykieta `fontDanger` przy końcu (wzorzec `separator-nieprzeczytanych`).
///
/// W oryginale etykieta wystaje poza linię 1 px na sąsiednie wiersze;
/// tu separator ma wysokość etykiety, żeby nic nie zachodziło na wiadomości.
class RcUnreadDivider extends StatelessWidget {
  const RcUnreadDivider({required this.label, super.key});

  /// Np. „Nieprzeczytane wiadomości”.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final line = Expanded(
      child: ColoredBox(
        color: c.strokeError,
        child: SizedBox(height: m.borderDefault),
      ),
    );
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: m.spacing(20)),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              line,
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: m.spacing(8)),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.c2.copyWith(color: c.fontDanger),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
