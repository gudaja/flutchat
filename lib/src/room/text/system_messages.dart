import 'dart:ui' show TextDirection;

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart' show rcBidiIsolate;

/// Typy wiadomości systemowych (`t`), które mają własny tekst.
///
/// Lista z rejestracji typów serwera 9.1.2 (`@rocket.chat/message-types`), uzupełniona o
/// `discussion-created`, `e2e` i dawne typy zmian ról (`new-moderator` itd.), które
/// mogą zostać w starej historii. Pozostałe typy dostają [AppLocalizations.sysUnknown].
const systemMessageTypes = {
  'uj', 'ul', 'ut', 'ujt', 'ult', 'au', 'ui', 'uir', 'ru', 'r', 'wm', 'rm', //
  'added-user-to-team', 'removed-user-from-team', 'user-converted-to-team',
  'user-converted-to-channel', 'user-removed-room-from-team',
  'user-deleted-room-from-team', 'user-added-room-to-team', 'user-muted',
  'user-unmuted', 'user-banned', 'user-unbanned', 'subscription-role-added',
  'subscription-role-removed', 'new-owner', 'owner-removed', 'new-moderator',
  'moderator-removed', 'new-leader', 'leader-removed', 'room-archived',
  'room-unarchived', 'room-set-read-only', 'room-removed-read-only',
  'room-allowed-reacting', 'room-disallowed-reacting', 'room_changed_privacy',
  'room_changed_topic', 'room_changed_description', 'room_changed_announcement',
  'room_changed_avatar', 'room_e2e_enabled', 'room_e2e_disabled',
  'message_pinned', 'message_pinned_e2e', 'discussion-created', 'videoconf',
  'e2e', 'abac-removed-user-from-room', 'abac-removed-users-from-room',
  'livechat-started', 'livechat-close', 'livechat_video_call',
  'livechat_navigation_history', 'livechat_transfer_history',
  'livechat_transfer_history_fallback', 'livechat_transcript_history',
  'omnichannel_placed_chat_on_hold', 'omnichannel_on_hold_chat_resumed',
  'omnichannel_priority_change_history', 'omnichannel_sla_change_history',
};

/// Nazwa roli w pokoju w języku interfejsu; nieznana rola zostaje bez zmian.
String roleName(AppLocalizations l10n, String role) => switch (role) {
  'owner' => l10n.roleOwner,
  'moderator' => l10n.roleModerator,
  'leader' => l10n.roleLeader,
  _ => role,
};

/// Tekst wiadomości systemowej (z `t`) albo usuniętej (`t: rm`).
///
/// Autor zdarzenia jest w tekście: login, a przy [useRealName] (`UI_Use_Real_Name`)
/// nazwisko. Osoba, której zdarzenie dotyczy (np. dodana), jest w `msg` tylko jako login
/// i tak zostaje. Nieznany typ daje neutralny [AppLocalizations.sysUnknown], nigdy wyjątek ani kod typu.
///
/// Z [direction] (kierunek interfejsu) nazwy pisane w przeciwnym kierunku są wstawkami
/// ([rcBidiIsolate], jak `<bdi>`), żeby ich znaki nie mieszały się ze zdaniem.
String systemMessageText(
  AppLocalizations l10n,
  Message message, {
  bool useRealName = false,
  TextDirection? direction,
}) {
  String isolate(String name) =>
      direction == null ? name : rcBidiIsolate(name, direction);
  final user = isolate(authorName(message, useRealName: useRealName));
  final msg = isolate(message.text.trim());
  String orNone(String value) => value.isEmpty ? l10n.sysNone : value;

  String roleChange({required bool added, String? role}) {
    final name = role?.trim() ?? '';
    if (name.isEmpty) {
      return added
          ? l10n.sysRoleAddedUnknown(user, msg)
          : l10n.sysRoleRemovedUnknown(user, msg);
    }
    final label = roleName(l10n, name);
    return added
        ? l10n.sysRoleAdded(user, msg, label)
        : l10n.sysRoleRemoved(user, msg, label);
  }

  return switch (message.systemType) {
    'uj' => l10n.sysUserJoined(user),
    'ul' => l10n.sysUserLeft(user),
    'ut' => l10n.sysUserJoinedConversation(user),
    'ujt' => l10n.sysUserJoinedTeam(user),
    'ult' => l10n.sysUserLeftTeam(user),
    'au' => l10n.sysUserAdded(user, msg),
    'ui' => l10n.sysUserInvited(user, msg),
    'uir' => l10n.sysUserRejectedInvitation(user),
    'ru' => l10n.sysUserRemoved(user, msg),
    'r' => l10n.sysRoomRenamed(user, msg),
    'wm' => l10n.sysWelcome(user),
    'rm' => l10n.sysMessageRemoved,
    'added-user-to-team' => l10n.sysUserAddedToTeam(user, msg),
    'removed-user-from-team' => l10n.sysUserRemovedFromTeam(user, msg),
    'user-converted-to-team' => l10n.sysRoomConvertedToTeam(user, msg),
    'user-converted-to-channel' => l10n.sysRoomConvertedToChannel(user, msg),
    'user-removed-room-from-team' => l10n.sysRoomRemovedFromTeam(user, msg),
    'user-deleted-room-from-team' => l10n.sysRoomDeletedFromTeam(user, msg),
    'user-added-room-to-team' => l10n.sysRoomAddedToTeam(user, msg),
    'user-muted' => l10n.sysUserMuted(user, msg),
    'user-unmuted' => l10n.sysUserUnmuted(user, msg),
    'user-banned' => l10n.sysUserBanned(user, msg),
    'user-unbanned' => l10n.sysUserUnbanned(user, msg),
    'subscription-role-added' => roleChange(added: true, role: message.role),
    'subscription-role-removed' => roleChange(added: false, role: message.role),
    'new-owner' => roleChange(added: true, role: 'owner'),
    'owner-removed' => roleChange(added: false, role: 'owner'),
    'new-moderator' => roleChange(added: true, role: 'moderator'),
    'moderator-removed' => roleChange(added: false, role: 'moderator'),
    'new-leader' => roleChange(added: true, role: 'leader'),
    'leader-removed' => roleChange(added: false, role: 'leader'),
    'room-archived' => l10n.sysRoomArchived(user),
    'room-unarchived' => l10n.sysRoomUnarchived(user),
    'room-set-read-only' => l10n.sysRoomSetReadOnly(user),
    'room-removed-read-only' => l10n.sysRoomRemovedReadOnly(user),
    'room-allowed-reacting' => l10n.sysRoomAllowedReacting(user),
    'room-disallowed-reacting' => l10n.sysRoomDisallowedReacting(user),
    'room_changed_privacy' => switch (msg) {
      'public' => l10n.sysRoomTypeChanged(user, l10n.sysRoomTypePublic),
      'private' => l10n.sysRoomTypeChanged(user, l10n.sysRoomTypePrivate),
      _ => l10n.sysRoomTypeChangedUnknown(user),
    },
    'room_changed_topic' => l10n.sysRoomTopicChanged(user, orNone(msg)),
    'room_changed_description' => l10n.sysRoomDescriptionChanged(
      user,
      orNone(msg),
    ),
    'room_changed_announcement' => l10n.sysRoomAnnouncementChanged(
      user,
      orNone(msg),
    ),
    'room_changed_avatar' => l10n.sysRoomAvatarChanged(user),
    'room_e2e_enabled' => l10n.sysE2eEnabled(user),
    'room_e2e_disabled' => l10n.sysE2eDisabled(user),
    'message_pinned' || 'message_pinned_e2e' => l10n.sysMessagePinned(user),
    'discussion-created' =>
      msg.isEmpty
          ? l10n.sysDiscussionCreatedUnnamed(user)
          : l10n.sysDiscussionCreated(user, msg),
    'videoconf' => l10n.sysVideoConference(user),
    'e2e' => l10n.sysEncrypted,
    'abac-removed-user-from-room' => l10n.sysAbacRemovedUser(user),
    'abac-removed-users-from-room' => l10n.sysAbacRemovedUsers(
      user,
      int.tryParse(msg) ?? 0,
    ),
    'livechat-started' => l10n.sysLivechatStarted,
    'livechat-close' =>
      msg.isEmpty ? l10n.sysLivechatClosed : l10n.sysLivechatClosedComment(msg),
    'livechat_video_call' => l10n.sysLivechatVideoCall,
    'livechat_navigation_history' => l10n.sysLivechatNavigation,
    'livechat_transfer_history' ||
    'livechat_transfer_history_fallback' => l10n.sysLivechatTransfer,
    'livechat_transcript_history' => l10n.sysLivechatTranscript,
    'omnichannel_placed_chat_on_hold' => l10n.sysOmnichannelOnHold,
    'omnichannel_on_hold_chat_resumed' => l10n.sysOmnichannelResumed,
    'omnichannel_priority_change_history' => l10n.sysOmnichannelPriority,
    'omnichannel_sla_change_history' => l10n.sysOmnichannelSla,
    _ => l10n.sysUnknown,
  };
}

/// Podpis autora wiadomości: `alias` (boty, integracje), a dalej nazwisko albo login
/// zależnie od `UI_Use_Real_Name`.
String authorName(Message message, {bool useRealName = false}) {
  final alias = message.alias?.trim() ?? '';
  if (alias.isNotEmpty) return alias;
  return message.author.displayName(useRealName: useRealName);
}
