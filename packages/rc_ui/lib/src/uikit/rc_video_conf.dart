import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Okienko rozmowy wideo (`VideoConfPopup` z ui-video-conf): rozpoczęcie, dzwonienie do
/// kogoś i połączenie przychodzące. Stoi w prawym górnym rogu okna aplikacji.
class RcVideoConfPopup extends StatelessWidget {
  const RcVideoConfPopup({
    required this.title,
    required this.semanticLabel,
    required this.avatar,
    required this.name,
    this.controls = const [],
    this.actions = const [],
    this.busy = false,
    super.key,
  });

  /// Np. „Rozpocznij rozmowę”, „Dzwonię…”, „Połączenie przychodzące od”.
  final String title;

  /// Nazwa okienka dla czytnika (np. „Połączenie przychodzące od Anna”).
  final String semanticLabel;

  /// Awatar pokoju albo rozmówcy (bok `videoConfPopupAvatar`).
  final Widget avatar;
  final String name;

  /// Przełączniki mikrofonu i kamery w nagłówku.
  final List<Widget> controls;

  /// Przyciski u dołu (dołącz, odrzuć, anuluj).
  final List<Widget> actions;

  /// Trwa dzwonienie: kropka obok tytułu.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: m.videoConfPopupWidth),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceLight,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(
              color: c.strokeExtraLight,
              width: m.borderDefault,
            ),
            boxShadow: RcShadows.of(context).elevation2,
          ),
          child: Padding(
            padding: EdgeInsets.all(m.spacing(24)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: m.videoConfIcon),
                  child: Row(
                    spacing: m.spacing(4),
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: t.p2b.copyWith(color: c.fontTitlesLabels),
                          ),
                        ),
                      ),
                      if (busy)
                        Icon(
                          RcIcons.loading,
                          size: m.iconSizeSmall,
                          color: c.fontHint,
                        ),
                      ...controls,
                    ],
                  ),
                ),
                SizedBox(height: m.spacing(16)),
                Row(
                  spacing: m.spacing(8),
                  children: [
                    SizedBox.square(
                      dimension: m.videoConfPopupAvatar,
                      child: avatar,
                    ),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.p2m.copyWith(color: c.fontDefault),
                      ),
                    ),
                  ],
                ),
                if (actions.isNotEmpty) ...[
                  SizedBox(height: m.spacing(24)),
                  Wrap(
                    spacing: m.spacing(8),
                    runSpacing: m.spacing(8),
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stan rozmowy w wiadomości: zakończona, dzwoni (czeka na odebranie) albo trwa.
enum RcVideoConfStatus { ended, calling, ongoing }

/// Wiadomość o rozmowie wideo (`VideoConfMessage`): ikona stanu z opisem, a pod nią pas
/// z przyciskiem, uczestnikami albo informacją.
class RcVideoConfMessage extends StatelessWidget {
  const RcVideoConfMessage({
    required this.status,
    required this.text,
    this.footer = const [],
    super.key,
  });

  final RcVideoConfStatus status;
  final String text;

  /// Treść pasa u dołu (przycisk, awatary, tekst); pusta lista chowa pas.
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (icon, color, background) = switch (status) {
      RcVideoConfStatus.ended => (
        RcIcons.phoneOff,
        c.fontHint,
        c.surfaceNeutral,
      ),
      RcVideoConfStatus.calling => (
        RcIcons.phoneIn,
        c.statusFontOnInfo,
        c.statusBackgroundInfo,
      ),
      RcVideoConfStatus.ongoing => (
        RcIcons.phone,
        c.statusFontOnSuccess,
        c.statusBackgroundSuccess,
      ),
    };
    final pad = EdgeInsets.all(m.spacing(16));
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: m.videoConfMessageWidth),
        // Ramka na wierzchu: tło pasa u dołu inaczej zakryłoby jej boki i dół.
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(
              color: c.strokeExtraLight,
              width: m.borderDefault,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(m.radiusMedium),
            child: ColoredBox(
              color: c.surfaceLight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: pad,
                    child: Row(
                      spacing: m.spacing(8),
                      children: [
                        Container(
                          width: m.videoConfIcon,
                          height: m.videoConfIcon,
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(m.radiusMedium),
                          ),
                          child: Icon(icon, size: m.iconSize, color: color),
                        ),
                        Expanded(
                          child: Text(
                            text,
                            style: t.c2.copyWith(color: c.fontDefault),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (footer.isNotEmpty)
                    ColoredBox(
                      color: c.surfaceTint,
                      child: Padding(
                        padding: pad,
                        child: Wrap(
                          spacing: m.spacing(8),
                          runSpacing: m.spacing(8),
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: footer,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
