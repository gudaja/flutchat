import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_directional_icons.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Panel boczny pokoju (`.rcx-vertical-bar`, `Contextualbar`; wzorzec
/// `panel-kontekstowy`): nagłówek, treść i opcjonalna stopka.
///
/// Nagłówek ma wysokość 44 razem z linią 1 u dołu i odstęp 16 po bokach:
/// przycisk wstecz albo ikona, tytuł p2b, [actions] i zamknięcie. Panel ma
/// tło `surfaceRoom` i linię `strokeExtraLight` od strony treści pokoju.
/// Gdzie stoi (obok osi albo nad nią), decyduje [RcContextualBarLayout].
class RcContextualBar extends StatelessWidget {
  const RcContextualBar({
    required this.title,
    required this.child,
    this.icon,
    this.onBack,
    this.backLabel,
    this.onClose,
    this.closeLabel,
    this.actions = const [],
    this.footer,
    super.key,
  }) : assert(onBack == null || backLabel != null),
       assert(onClose == null || closeLabel != null);

  final String title;

  /// Treść pod nagłówkiem; sama dba o przewijanie i odstępy.
  final Widget child;

  /// Ikona przed tytułem; przy [onBack] zamiast niej jest strzałka.
  final IconData? icon;

  /// Powrót do poprzedniego widoku panelu (np. z wątku do listy wątków).
  final VoidCallback? onBack;
  final String? backLabel;

  /// Zamknięcie panelu; null chowa przycisk.
  final VoidCallback? onClose;
  final String? closeLabel;

  /// Zwykle `RcIconButton` między tytułem a zamknięciem.
  final List<Widget> actions;

  /// Przyciski u dołu panelu (np. „Dodaj”).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = SizedBox(width: m.spacing(8));
    final back = onBack;
    final close = onClose;
    final kind = icon;
    final line = BorderSide(color: c.strokeExtraLight, width: m.borderDefault);
    final header = DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: line)),
      child: Padding(
        padding: EdgeInsets.only(bottom: m.borderDefault),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: m.contextPanelHeaderHeight - m.borderDefault,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: m.spacing(16)),
            child: Row(
              children: [
                if (back != null) ...[
                  RcIconButton(
                    icon: RcDirectionalIcons.arrowBack,
                    semanticLabel: backLabel!,
                    onPressed: back,
                  ),
                  gap,
                ] else if (kind != null) ...[
                  Icon(kind, size: m.iconSize, color: c.fontTitlesLabels),
                  gap,
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2b.copyWith(color: c.fontTitlesLabels),
                    ),
                  ),
                ),
                for (final action in actions) ...[gap, action],
                if (close != null) ...[
                  gap,
                  RcIconButton(
                    icon: RcIcons.cross,
                    semanticLabel: closeLabel!,
                    onPressed: close,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceRoom,
          border: BorderDirectional(start: line),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: m.borderDefault),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              // Kolejność Tab według położenia weszłaby do stopki z pola uciętego
              // przez dół treści; osobne grupy: najpierw cała treść, potem stopka.
              Expanded(child: FocusTraversalGroup(child: child)),
              if (footer case final footer?)
                Padding(
                  padding: EdgeInsets.all(m.spacing(16)),
                  child: FocusTraversalGroup(child: footer),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Treść pokoju z panelem bocznym [bar] jak w oryginale (`LayoutProvider`):
/// od [RcBreakpoints.lg] panel stoi obok treści, od [RcBreakpoints.sm] do
/// `lg` leży nad jej prawą częścią, a na węższym oknie przykrywa całą treść.
/// Szerokość to `RcMetrics.contextPanelWidth`, od [RcBreakpoints.xl] 38%
/// treści (`contextualBar: '38%'`).
///
/// [content] zostaje w drzewie w tym samym miejscu bez względu na panel, więc
/// otwarcie i zamknięcie nie gubi jego stanu (przewinięcia, wpisanego tekstu).
/// Całkiem przykryta treść nie bierze fokusu i znika z drzewa czytnika ekranu.
class RcContextualBarLayout extends StatelessWidget {
  const RcContextualBarLayout({required this.content, this.bar, super.key});

  final Widget content;

  /// Zwykle [RcContextualBar]; null: sama treść.
  final Widget? bar;

  /// Część treści, którą panel zajmuje od [RcBreakpoints.xl].
  static const _wideShare = 0.38;

  /// Czy na tym oknie panel stoi obok treści (`contextualBarPosition`
  /// `relative`); zarazem próg, od którego akcje nagłówka pokoju są na wierzchu.
  static bool besideContent(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= RcBreakpoints.lg;

  @override
  Widget build(BuildContext context) {
    final panel = bar;
    final window = MediaQuery.sizeOf(context).width;
    final beside = besideContent(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final width = window < RcBreakpoints.sm
            ? available
            : math.min(
                window >= RcBreakpoints.xl
                    ? available * _wideShare
                    : RcMetrics.of(context).contextPanelWidth,
                available,
              );
        final covered = panel != null && !beside && width >= available;
        return Stack(
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              end: panel != null && beside ? width : 0,
              child: ExcludeFocus(
                excluding: covered,
                child: ExcludeSemantics(excluding: covered, child: content),
              ),
            ),
            if (panel != null)
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: panel,
              ),
          ],
        );
      },
    );
  }
}
