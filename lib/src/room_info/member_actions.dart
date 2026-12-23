import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Działanie na członku pokoju z menu listy członków albo karty użytkownika
/// (`useUserInfoActions` oryginału), w kolejności oryginału.
enum MemberAction {
  setOwner,
  removeOwner,
  setLeader,
  removeLeader,
  setModerator,
  removeModerator,
  ignore,
  unignore,
  mute,
  unmute,
  remove,

  /// Usunięcie z zespołu w jego głównym pokoju, zamiast z samego pokoju; z wyborem
  /// kanałów zespołu (`removeTeamMember` w `teams/team_actions.dart`).
  removeFromTeam,
  ban,
}

/// Reguły zarządzania pokojem z reguł ekranu pokoju.
RoomAdminRules adminRulesOf(RoomRules rules) => RoomAdminRules(
  me: rules.me,
  entry: rules.entry,
  permissions: rules.permissions,
);

/// Działania dozwolone wobec [member] w pokoju [rules]; [teams]: konto obsługuje API
/// zespołów.
List<MemberAction> memberActions(
  RoomAdminRules rules,
  RoomMember member, {
  bool teams = false,
}) {
  final room = rules.entry?.room;
  final muted = room?.muted.contains(member.user.username) ?? false;
  final ignored =
      rules.entry?.subscription.ignored.contains(member.id) ?? false;
  return [
    if (rules.canSetRole(member, RoomRole.owner))
      if (member.hasRole(RoomRole.owner))
        MemberAction.removeOwner
      else
        MemberAction.setOwner,
    if (rules.canSetRole(member, RoomRole.leader))
      if (member.hasRole(RoomRole.leader))
        MemberAction.removeLeader
      else
        MemberAction.setLeader,
    if (rules.canSetRole(member, RoomRole.moderator))
      if (member.hasRole(RoomRole.moderator))
        MemberAction.removeModerator
      else
        MemberAction.setModerator,
    if (rules.canIgnore(member))
      if (ignored) MemberAction.unignore else MemberAction.ignore,
    if (rules.canMute(member))
      if (muted) MemberAction.unmute else MemberAction.mute,
    if (rules.isTeamMain) ...[
      if (teams && rules.canRemoveFromTeam(member)) MemberAction.removeFromTeam,
    ] else if (rules.canRemove(member))
      MemberAction.remove,
    if (rules.canBan(member)) MemberAction.ban,
  ];
}

extension MemberActionView on MemberAction {
  String label(AppLocalizations l10n) => switch (this) {
    MemberAction.setOwner => l10n.membersSetOwner,
    MemberAction.removeOwner => l10n.membersRemoveOwner,
    MemberAction.setLeader => l10n.membersSetLeader,
    MemberAction.removeLeader => l10n.membersRemoveLeader,
    MemberAction.setModerator => l10n.membersSetModerator,
    MemberAction.removeModerator => l10n.membersRemoveModerator,
    MemberAction.ignore => l10n.membersIgnore,
    MemberAction.unignore => l10n.membersUnignore,
    MemberAction.mute => l10n.membersMute,
    MemberAction.unmute => l10n.membersUnmute,
    MemberAction.remove => l10n.membersRemove,
    MemberAction.removeFromTeam => l10n.memberRemoveFromTeam,
    MemberAction.ban => l10n.membersBan,
  };

  IconData get icon => switch (this) {
    MemberAction.setOwner || MemberAction.removeOwner => RcIcons.shieldCheck,
    MemberAction.setLeader || MemberAction.removeLeader => RcIcons.shieldAlt,
    MemberAction.setModerator ||
    MemberAction.removeModerator => RcIcons.shieldBlank,
    MemberAction.ignore => RcIcons.eyeOff,
    MemberAction.unignore => RcIcons.eye,
    MemberAction.mute => RcIcons.micOff,
    MemberAction.unmute => RcIcons.mic,
    MemberAction.remove || MemberAction.removeFromTeam => RcIcons.signOut,
    MemberAction.ban => RcIcons.ban,
  };

  bool get danger => switch (this) {
    MemberAction.mute ||
    MemberAction.remove ||
    MemberAction.removeFromTeam ||
    MemberAction.ban => true,
    _ => false,
  };

  /// Rola i jej nadanie (true) albo odebranie; null dla działań bez roli.
  (RoomRole, bool)? get role => switch (this) {
    MemberAction.setOwner => (RoomRole.owner, true),
    MemberAction.removeOwner => (RoomRole.owner, false),
    MemberAction.setLeader => (RoomRole.leader, true),
    MemberAction.removeLeader => (RoomRole.leader, false),
    MemberAction.setModerator => (RoomRole.moderator, true),
    MemberAction.removeModerator => (RoomRole.moderator, false),
    _ => null,
  };
}

/// Pyta o potwierdzenie działań, których skutków członek nie cofnie sam (wyciszenie,
/// usunięcie, ban). Zwraca, czy wykonać.
Future<bool> confirmMemberAction(
  BuildContext context,
  MemberAction action,
  String name,
) {
  final l10n = context.l10n;
  return switch (action) {
    MemberAction.mute => confirmAction(
      context,
      title: l10n.membersMuteTitle,
      body: l10n.membersMuteBody(name),
      confirm: l10n.membersMute,
    ),
    MemberAction.remove => confirmAction(
      context,
      title: l10n.membersRemoveTitle,
      body: l10n.membersRemoveBody(name),
      confirm: l10n.membersRemove,
    ),
    MemberAction.ban => confirmAction(
      context,
      title: l10n.membersBanTitle,
      body: l10n.membersBanBody(name),
      confirm: l10n.membersBan,
    ),
    _ => Future.value(true),
  };
}

/// Wykonuje działanie przez API (role przez [operations], reszta przez [moderation]).
/// Rzuca `RcException`.
Future<void> performMemberAction({
  required MemberAction action,
  required String rid,
  required RoomMember member,
  required RoomOperations operations,
  required RcRoomModerationApi moderation,
}) async {
  if (action.role case (final role, final granted)) {
    return operations.setRole(rid, member.id, role, granted: granted);
  }
  return switch (action) {
    MemberAction.ignore || MemberAction.unignore => moderation.setIgnored(
      rid,
      member.id,
      ignored: action == MemberAction.ignore,
    ),
    MemberAction.mute || MemberAction.unmute => moderation.setMuted(
      rid,
      member.id,
      muted: action == MemberAction.mute,
    ),
    MemberAction.remove => operations.kick(rid, member.id),
    MemberAction.ban => moderation.setBanned(rid, member.id, banned: true),
    _ => Future<void>.value(),
  };
}

/// Etykiety ról w pokoju do tagów (np. „Właściciel”); nieznane role pomija.
List<String> roomRoleTags(AppLocalizations l10n, Iterable<String> roles) => [
  for (final role in roles)
    ?switch (RoomRole.fromId(role)) {
      RoomRole.owner => l10n.membersRoleOwner,
      RoomRole.moderator => l10n.membersRoleModerator,
      RoomRole.leader => l10n.membersRoleLeader,
      null => null,
    },
];
