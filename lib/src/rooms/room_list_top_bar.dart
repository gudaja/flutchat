import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Górny pasek nad listą pokoi i treścią (`navbar` oryginału, zrzuty 02 i 03): przycisk
/// listy z kreską (wąskie okno), strona główna, „+”, pole szukania i konto.
class RoomListTopBar extends StatelessWidget {
  const RoomListTopBar({
    required this.me,
    required this.media,
    required this.search,
    required this.onToggleList,
    required this.onNewChat,
    this.onHome,
    this.home = false,
    this.onCreate,
    this.onDirectory,
    this.directory = false,
    super.key,
  });

  final Me me;
  final AccountMedia media;
  final Widget search;

  /// Przełącza szufladę z listą; null na szerokim oknie (bez przycisku).
  final VoidCallback? onToggleList;

  /// Null chowa przycisk „Nowa rozmowa”.
  final VoidCallback? onNewChat;

  /// Strona główna (`/pokoje`); null chowa przycisk.
  final VoidCallback? onHome;

  /// Strona główna jest otwarta: przycisk jest wciśnięty.
  final bool home;

  /// Menu „Utwórz nowe” pod przyciskiem „+” (`CreateNewMenu`); gdy jest, zastępuje
  /// [onNewChat].
  final void Function(BuildContext button)? onCreate;

  /// Katalog; null chowa przycisk.
  final VoidCallback? onDirectory;

  /// Katalog jest otwarty: przycisk jest wciśnięty.
  final bool directory;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final toggle = onToggleList;
    final newChat = onNewChat;
    final goHome = onHome;
    final create = onCreate;
    final openDirectory = onDirectory;
    return RcAppTopBar(
      leading: [
        if (toggle != null) ...[
          _ListButton(onPressed: toggle),
          const _Separator(),
        ],
        if (goHome != null)
          RcIconButton(
            icon: RcIcons.home,
            semanticLabel: l10n.roomsHome,
            active: home,
            onPressed: goHome,
          ),
        if (openDirectory != null)
          RcIconButton(
            icon: RcIcons.notebookHashtag,
            semanticLabel: l10n.catalogTitle,
            active: directory,
            onPressed: openDirectory,
          ),
        if (create != null)
          Builder(
            builder: (button) => RcIconButton(
              icon: RcIcons.plus,
              semanticLabel: l10n.createNew,
              onPressed: () => create(button),
            ),
          )
        else if (newChat != null)
          RcIconButton(
            icon: RcIcons.plus,
            semanticLabel: l10n.roomsNewChat,
            onPressed: newChat,
          ),
      ],
      search: search,
      trailing: [
        // Okna ustawień i wylogowania z kontekstu paska, spoza RcNavScope: inaczej
        // przejęłyby paletę nawigacji.
        _AccountButton(me: me, media: media, dialogContext: context),
      ],
    );
  }
}

/// Pionowa kreska za przyciskiem listy (`NavBarDivider`).
class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: m.borderDefault,
        height: m.iconSize,
        child: ColoredBox(color: RcNavTheme.of(context).colors.strokeMedium),
      ),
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
    required this.media,
    required this.dialogContext,
  });

  final Me me;
  final AccountMedia media;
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
    final name = me.name ?? me.username;
    return RcAccountButton(
      // Inicjał i kolor jak w awatarze serwera, który rysuje go z loginu.
      name: me.username,
      semanticLabel: l10n.roomsAccount(name),
      image: media.userAvatar(
        me.username,
        size: m.iconButtonSize,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        etag: etag,
      ),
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
