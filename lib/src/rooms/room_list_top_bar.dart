import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/rooms/room_list_avatars.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Górny pasek nad listą pokoi i treścią (`navbar` oryginału).
class RoomListTopBar extends StatelessWidget {
  const RoomListTopBar({
    required this.me,
    required this.avatars,
    required this.search,
    required this.onToggleList,
    required this.onNewChat,
    super.key,
  });

  final Me me;
  final RoomListAvatars avatars;

  /// Pole wyszukiwania; null, gdy stoi w szufladzie.
  final Widget? search;

  /// Przełącza szufladę z listą; null na szerokim oknie (bez przycisku).
  final VoidCallback? onToggleList;

  /// Null chowa przycisk „Nowa rozmowa”.
  final VoidCallback? onNewChat;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final toggle = onToggleList;
    final newChat = onNewChat;
    return RcAppTopBar(
      leading: [if (toggle != null) _ListButton(onPressed: toggle)],
      search: search,
      trailing: [
        if (newChat != null)
          RcIconButton(
            icon: RcIcons.pencilBox,
            semanticLabel: l10n.roomsNewChat,
            onPressed: newChat,
          ),
        // Okna ustawień i wylogowania z kontekstu paska: RcNavScope przy zmianie motywu
        // potrafi przebudować poddrzewo, a okno ustawień czyta z kontekstu przy każdej
        // budowie.
        _AccountButton(me: me, avatars: avatars, dialogContext: context),
      ],
    );
  }
}

/// Przycisk szuflady z sumą nieprzeczytanych (jak przycisk menu oryginału).
class _ListButton extends StatelessWidget {
  const _ListButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (count, alert) = context.select<RoomListCubit, (int, bool)>((cubit) {
      var count = 0;
      var alert = false;
      for (final entry in cubit.state.rooms) {
        final unread = unreadCount(entry);
        count += unread ?? 0;
        alert |= entry.hasUnread;
      }
      return (count, alert);
    });
    return RcIconButton(
      icon: RcIcons.burgerMenu,
      semanticLabel: context.l10n.roomsShowList,
      onPressed: onPressed,
      badge: count > 0
          ? RcBadge(label: '$count', variant: RcBadgeVariant.danger)
          : alert
          ? const RcBadge.small(variant: RcBadgeVariant.danger)
          : null,
    );
  }
}

/// Liczba na plakietce pokoju albo null bez plakietki (`getSubscriptionUnreadData`):
/// wiadomości z wątkami, ukryte ustawieniem pokoju, chyba że jest wzmianka.
int? unreadCount(RoomEntry entry) {
  final s = entry.subscription;
  final total = s.unread + s.unreadThreads.length;
  final mentioned =
      !s.hideMentionStatus && (s.userMentions > 0 || s.groupMentions > 0);
  return total > 0 && (!s.hideUnreadStatus || mentioned) ? total : null;
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.me,
    required this.avatars,
    required this.dialogContext,
  });

  final Me me;
  final RoomListAvatars avatars;
  final BuildContext dialogContext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final presence = context.select<RoomListPeersCubit, UserPresence>(
      (cubit) => cubit.state.presence[me.id] ?? me.status,
    );
    final etag = context.select<RoomListPeersCubit, String?>(
      (cubit) => cubit.state.avatarEtags[me.username] ?? me.avatarETag,
    );
    final size = (m.iconButtonSize * MediaQuery.devicePixelRatioOf(context))
        .round();
    final name = me.name ?? me.username;
    return RcAccountButton(
      name: name,
      semanticLabel: l10n.roomsAccount(name),
      image: avatars.user(me.username, size: size, etag: etag),
      presence: rcPresence(presence),
      onPressed: _openMenu,
    );
  }

  Future<void> _openMenu(BuildContext context) async {
    final l10n = context.l10n;
    final choice = await showRcMenu<_AccountAction>(
      context: context,
      semanticLabel: l10n.roomsAccount(me.name ?? me.username),
      sections: [
        RcMenuSection(
          title: me.name ?? me.username,
          items: [
            RcMenuItem(
              value: _AccountAction.settings,
              label: l10n.settingsTitle,
              icon: RcIcons.cog,
            ),
            RcMenuItem(
              value: _AccountAction.logout,
              label: l10n.logout,
              icon: RcIcons.signOut,
              danger: true,
            ),
          ],
        ),
      ],
    );
    if (!dialogContext.mounted) return;
    switch (choice) {
      case _AccountAction.settings:
        await showSettingsDialog(dialogContext);
      case _AccountAction.logout:
        await _confirmLogout(dialogContext);
      case null:
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final l10n = context.l10n;
    final session = context.read<SessionCubit>();
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.logoutConfirmTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.logout),
          ),
        ],
        child: Text(l10n.logoutConfirmBody),
      ),
    );
    if (confirmed ?? false) await session.logOut();
  }
}

enum _AccountAction { settings, logout }

/// Obecność w postaci kropki statusu.
RcPresence rcPresence(UserPresence presence) => switch (presence) {
  UserPresence.online => RcPresence.online,
  UserPresence.away => RcPresence.away,
  UserPresence.busy => RcPresence.busy,
  UserPresence.offline => RcPresence.offline,
};
