import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_button.dart';
import 'package:rc_ui/src/message/rc_pressable.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const following = RcIcons.bell;
  static const notFollowing = RcIcons.bellOff;
  static const thread = RcIcons.thread;
}

/// Rodzaj nieprzeczytanych odpowiedzi w wątku
/// (`ThreadMetricsUnreadBadge.tsx:6-23`).
enum RcThreadUnread {
  none,

  /// Wzmianka o mnie: kropka danger.
  mention,

  /// `@all` albo `@here`: kropka warning.
  group,

  /// Inne nieprzeczytane: kropka primary.
  other,
}

/// Metryki wątku pod wiadomością: „Zobacz wątek”, dzwonek obserwowania,
/// miejsce na awatary uczestników, liczba odpowiedzi z czasem i kropka
/// nieprzeczytanych (DOM `.rcx-message-metrics__*`, wycinek `metryki-watku`).
///
/// Wszystkie teksty przychodzą sformatowane. Na wąskim ekranie elementy
/// przechodzą do kolejnego wiersza.
class RcThreadSummaryRow extends StatelessWidget {
  const RcThreadSummaryRow({
    required this.openLabel,
    required this.onOpen,
    required this.repliesLabel,
    this.following = false,
    this.onToggleFollow,
    this.followLabel,
    this.unread = RcThreadUnread.none,
    this.unreadLabel,
    this.avatarsBuilder,
    this.focusNode,
    super.key,
  }) : assert(
         onToggleFollow == null || followLabel != null,
         'onToggleFollow wymaga followLabel',
       );

  /// Tekst przycisku, np. „Zobacz wątek”.
  final String openLabel;
  final VoidCallback? onOpen;

  /// Np. „3 odpowiedzi, 21:39”.
  final String repliesLabel;

  /// Czy użytkownik obserwuje wątek (dzwonek włączony).
  final bool following;
  final VoidCallback? onToggleFollow;

  /// Etykieta dzwonka dla czytnika i podpowiedź (np. „Przestań obserwować”).
  final String? followLabel;
  final RcThreadUnread unread;

  /// Etykieta kropki nieprzeczytanych dla czytnika.
  final String? unreadLabel;

  /// Awatary uczestników (16–20 px); rysuje je ekran.
  final WidgetBuilder? avatarsBuilder;

  /// Węzeł fokusu przycisku otwarcia wątku.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final dot = switch (unread) {
      RcThreadUnread.none => null,
      RcThreadUnread.mention => c.badgeLevel4,
      RcThreadUnread.group => c.badgeLevel3,
      RcThreadUnread.other => c.badgeLevel2,
    };
    return DefaultTextStyle(
      style: t.micro.copyWith(color: c.fontDefault),
      child: Wrap(
        spacing: m.threadSummaryGap,
        runSpacing: m.spacing(4),
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RcButton(
            onPressed: onOpen,
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            focusNode: focusNode,
            child: Text(openLabel),
          ),
          if (onToggleFollow != null)
            _FollowButton(
              following: following,
              label: followLabel!,
              onPressed: onToggleFollow,
            ),
          if (avatarsBuilder case final builder?) Builder(builder: builder),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_Icons.thread, size: m.iconSize, color: c.fontDefault),
              SizedBox(width: m.spacing(4)),
              Flexible(
                child: Text(
                  repliesLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.micro.copyWith(color: c.fontDefault),
                ),
              ),
              if (dot != null) ...[
                SizedBox(width: m.spacing(4)),
                Semantics(
                  label: unreadLabel,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(dimension: m.statusBulletSmall),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Dzwonek 28×28: przezroczysty, na hover `secondary.backgroundHover`.
class _FollowButton extends StatelessWidget {
  const _FollowButton({
    required this.following,
    required this.label,
    required this.onPressed,
  });

  final bool following;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final v = c.secondary;
    return RcPressable(
      onPressed: onPressed,
      semanticLabel: label,
      tooltip: label,
      toggled: following,
      builder: (context, s) => RcFocusRing(
        visible: s.focused,
        child: Container(
          width: m.iconButtonSize,
          height: m.iconButtonSize,
          decoration: BoxDecoration(
            color: s.pressed
                ? v.backgroundPress
                : s.hovered
                ? v.backgroundHover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: s.focused
                ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
                : null,
          ),
          child: Icon(
            following ? _Icons.following : _Icons.notFollowing,
            size: m.iconSize,
            color: s.enabled ? v.font : v.fontDisabled,
          ),
        ),
      ),
    );
  }
}

/// Nad odpowiedzią z wątku pokazaną też w kanale: ikona wątku i początek wiadomości,
/// która go zaczęła; kliknięcie otwiera wątek (wiersz `ThreadMessageOrigin` oryginału).
class RcThreadOriginRow extends StatelessWidget {
  const RcThreadOriginRow({
    required this.text,
    required this.onOpen,
    this.semanticLabel,
    super.key,
  });

  /// Tekst wiadomości, która zaczęła wątek (jeden wiersz, z wielokropkiem).
  final String text;
  final VoidCallback? onOpen;

  /// Opis dla czytnika ekranu, np. „Odpowiedź w wątku: …”.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: RcPressable(
        onPressed: onOpen,
        link: true,
        button: false,
        semanticLabel: semanticLabel ?? text,
        expandTapTarget: false,
        builder: (context, s) {
          final color = s.enabled ? c.fontInfo : c.fontHint;
          return RcFocusRing(
            visible: s.focused,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_Icons.thread, size: m.iconSize, color: c.fontHint),
                SizedBox(width: m.spacing(4)),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.micro.copyWith(
                      color: color,
                      decoration: s.hovered ? TextDecoration.underline : null,
                      decorationColor: color,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
