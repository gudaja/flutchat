import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_status_bullet.dart';
import 'package:rc_ui/src/message/rc_bidi.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Nagłówek pokoju (`.rcx-room-header`, wzorce `naglowek-pokoju`,
/// `naglowek-pokoju-dm`): przyciski początkowe (wstecz, ulubione), awatar,
/// ikona typu albo status rozmówcy, nazwa (h4), temat i akcje z prawej.
///
/// Wysokość co najmniej 44 razem z linią 1 u dołu; większy tekst powiększa
/// nagłówek. Długa nazwa i temat kończą się wielokropkiem, akcje zostają.
/// Czytnik ekranu czyta nazwę ze statusem jako nagłówek, temat osobno.
class RcRoomHeader extends StatelessWidget {
  const RcRoomHeader({
    required this.title,
    this.leading = const [],
    this.avatar,
    this.icon,
    this.presence,
    this.presenceLabel,
    this.topic,
    this.parent,
    this.actions = const [],
    super.key,
  });

  final String title;

  /// Zwykle `RcIconButton` (wstecz, gwiazdka ulubionych).
  final List<Widget> leading;

  /// Zwykle `RcAvatar` o boku `RcMetrics.roomHeaderAvatar`.
  final Widget? avatar;

  /// Ikona typu pokoju (`RcIcons.hash`…); przy [presence] pomijana.
  final IconData? icon;

  /// Status rozmówcy w rozmowie bezpośredniej, zamiast ikony typu.
  final RcPresence? presence;

  /// Nazwa statusu dla czytnika ekranu.
  final String? presenceLabel;

  /// Temat pokoju obok nazwy.
  final String? topic;

  /// Link do pokoju nadrzędnego dyskusji (`ParentRoom`), zwykle `RcTag`, między nazwą
  /// a tematem.
  final Widget? parent;

  /// Zwykle `RcIconButton`.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = SizedBox(width: m.spacing(4));
    final status = presence;
    final kind = icon;
    final topicText = topic?.trim() ?? '';
    final decoration = BoxDecoration(
      color: c.surfaceRoom,
      border: Border(
        bottom: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
      ),
    );
    return DecoratedBox(
      decoration: decoration,
      child: Padding(
        padding: decoration.padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: m.roomHeaderHeight - m.borderDefault,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: m.roomHeaderPaddingH),
            child: Row(
              children: [
                for (final widget in leading) ...[widget, gap],
                if (avatar case final avatar?) ...[
                  ExcludeSemantics(child: avatar),
                  SizedBox(width: m.spacing(8)),
                ],
                if (status != null)
                  RcStatusBullet(status: status)
                else if (kind != null)
                  Icon(kind, size: m.iconSize, color: c.fontSecondaryInfo),
                if (status != null || kind != null) gap,
                // Nazwa i temat dzielą miejsce po równo, gdy oba się nie
                // mieszczą; akcje zostają w całości.
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        // Własny węzeł: inaczej nazwa trafia na węzeł całej strony
                        // i czytnik czyta ją po polu wiadomości.
                        child: Semantics(
                          container: true,
                          header: true,
                          label: [title, ?presenceLabel].join(', '),
                          excludeSemantics: true,
                          child: Text(
                            // Wstawka (jak `<bdi>`) przy nazwie w innym kierunku.
                            rcBidiIsolate(title, Directionality.of(context)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.h4.copyWith(color: c.fontTitlesLabels),
                          ),
                        ),
                      ),
                      if (parent case final parent?) ...[
                        SizedBox(width: m.spacing(8)),
                        Flexible(child: parent),
                      ],
                      if (topicText.isNotEmpty) ...[
                        SizedBox(width: m.spacing(8)),
                        Flexible(
                          child: Text(
                            topicText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.p2.copyWith(color: c.fontSecondaryInfo),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (actions.isNotEmpty) gap,
                for (final (i, widget) in actions.indexed) ...[
                  if (i > 0) gap,
                  widget,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
