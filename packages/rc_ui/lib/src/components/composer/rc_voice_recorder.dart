import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_loading_indicator.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Nagrywanie wiadomości głosowej w miejscu pola kompozytora
/// (`AudioMessageRecorder` oryginału): odrzuć, czerwona kropka z czasem,
/// zakończ i wyślij. Z [busy] zamiast przycisków jest wskaźnik (np. pytanie
/// o zgodę albo kończenie nagrania).
class RcVoiceRecorder extends StatelessWidget {
  const RcVoiceRecorder({
    required this.time,
    required this.label,
    required this.cancelLabel,
    required this.finishLabel,
    required this.onCancel,
    required this.onFinish,
    this.busy = false,
    this.finishFocusNode,
    super.key,
  });

  /// Czas nagrania, np. „00:07”.
  final String time;

  /// Nazwa grupy dla czytnika ekranu, np. „Nagrywanie wiadomości głosowej”.
  final String label;
  final String cancelLabel;
  final String finishLabel;
  final VoidCallback? onCancel;

  /// `null` wyłącza przycisk (np. nagranie jeszcze nie ruszyło).
  final VoidCallback? onFinish;
  final bool busy;

  /// Fokus przycisku „zakończ”: pole przenosi go tu z mikrofonu, który znika.
  final FocusNode? finishFocusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      container: true,
      label: label,
      explicitChildNodes: true,
      child: ColoredBox(
        color: c.surfaceLight,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: m.composerMinHeight),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: m.spacing(4)),
            child: Row(
              children: [
                if (busy)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
                    child: SizedBox.square(
                      dimension: m.iconSizeSmall,
                      child: RcLoadingIndicator(
                        label: label,
                        strokeWidth: m.borderMedium,
                        color: c.fontSecondaryInfo,
                      ),
                    ),
                  )
                else
                  RcIconButton(
                    icon: RcIcons.circleCross,
                    semanticLabel: cancelLabel,
                    onPressed: onCancel,
                  ),
                // Przy dużym piśmie w wąskim oknie czas się skraca, a przyciski
                // zostają.
                Flexible(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: m.spacing(4)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: m.spacing(4),
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            RcIcons.rec,
                            size: m.iconSize,
                            color: c.fontDanger,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            time,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: t.p2.copyWith(color: c.fontDefault),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!busy)
                  RcIconButton(
                    icon: RcIcons.circleCheck,
                    semanticLabel: finishLabel,
                    onPressed: onFinish,
                    focusNode: finishFocusNode,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
