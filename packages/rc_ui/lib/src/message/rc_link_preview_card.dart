import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/message/rc_pressable.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Podgląd linku pod wiadomością: szer. do 368, promień 4, ramka 1
/// `strokeExtraLight`, obraz do 191 wysokości, tytuł p2 jako link, opis c1
/// na tle `surfaceTint` (DOM `.rcx-message-generic-preview`, wycinek
/// `podglad-linku`).
///
/// Dane przychodzą z parametrów; adres otwiera [onTap], nie rc_ui.
class RcLinkPreviewCard extends StatelessWidget {
  const RcLinkPreviewCard({
    required this.url,
    this.title,
    this.description,
    this.image,
    this.onTap,
    this.focusNode,
    super.key,
  });

  /// Adres; pokazywany jako tytuł, gdy [title] jest pusty.
  final String url;
  final String? title;
  final String? description;

  /// Obraz podglądu; nieudane ładowanie chowa jego miejsce.
  final ImageProvider? image;
  final VoidCallback? onTap;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final shownTitle = (title?.trim().isNotEmpty ?? false) ? title! : url;
    final desc = description?.trim() ?? '';
    final radius = BorderRadius.circular(m.radiusMedium);

    return DefaultTextStyle(
      style: t.p2.copyWith(color: c.fontDefault),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: m.linkPreviewWidth),
        child: RcPressable(
          onPressed: onTap,
          link: true,
          focusNode: focusNode,
          semanticLabel: desc.isEmpty ? shownTitle : '$shownTitle\n$desc',
          expandTapTarget: false,
          builder: (context, s) => DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: s.focused
                    ? c.strokeHighlight
                    : s.hovered
                    ? c.strokeLight
                    : c.strokeExtraLight,
                width: m.borderDefault,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: s.focused
                    ? RcShadows.of(context)
                          .focusRing(c.shadowHighlight, width: m.focusRingWidth)
                    : null,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (image case final img?)
                      Image(
                        image: img,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        frameBuilder: (context, child, frame, sync) => SizedBox(
                          height: m.linkPreviewImageHeight,
                          child: child,
                        ),
                        errorBuilder: (context, error, stack) =>
                            const SizedBox.shrink(),
                      ),
                    ColoredBox(
                      color: c.surfaceTint,
                      child: Padding(
                        padding:
                            m.linkPreviewPadding +
                            EdgeInsets.symmetric(horizontal: m.borderDefault),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              shownTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.p2.copyWith(
                                color: c.fontInfo,
                                decoration: TextDecoration.underline,
                                decorationColor: c.fontInfo,
                              ),
                            ),
                            if (desc.isNotEmpty) ...[
                              SizedBox(height: m.spacing(4)),
                              Text(
                                desc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.c1.copyWith(color: c.fontDefault),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
