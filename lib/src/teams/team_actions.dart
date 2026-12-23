import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/teams/move_to_team_dialog.dart';
import 'package:flutchat/src/teams/team_rooms_wizard.dart';
import 'package:flutchat/src/teams/team_texts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Ile kanałów zespołu wczytują kreatory; oryginał bierze jedną stronę bez
/// stronicowania (domyślnie 50).
const teamWizardRooms = 100;

/// Wykonuje [run] i mówi, czy się udało; błąd pokazuje komunikatem zespołu, a sukces
/// tekstem [done].
Future<bool> _attempt(
  BuildContext context,
  Future<void> Function() run, {
  required String done,
  bool aboutMe = true,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  void notice(String text) =>
      messenger?.showSnackBar(SnackBar(content: Text(text)));
  try {
    await run();
    notice(done);
    return true;
  } on RcException catch (error) {
    notice(teamFailureMessage(l10n, Failure.fromRc(error), aboutMe: aboutMe));
    return false;
  }
}

/// Opuszczenie zespołu (`LeaveTeam` oryginału): wybór kanałów zespołu do opuszczenia
/// razem z nim; kanały, w których jestem ostatnim właścicielem, są wyłączone.
Future<bool> leaveTeam(
  BuildContext context, {
  required RcTeamsApi api,
  required String teamId,
  required String myId,
}) async {
  final l10n = context.l10n;
  final rooms = await showTeamRoomsWizard(
    context,
    title: l10n.teamLeaveTitle,
    confirmTitle: l10n.teamConfirmTitle,
    chooseBody: l10n.teamLeaveChooseBody,
    load: () async =>
        (await api.teamRoomsOfUser(teamId, myId, count: teamWizardRooms)).rooms,
    lastOwnerWarning: l10n.teamChannelLastOwner,
    confirmBody: (_, _, _) => Text(l10n.teamLeaveConfirmBody),
    confirmLabel: l10n.teamLeave,
  );
  if (rooms == null || !context.mounted) return false;
  return _attempt(
    context,
    () => api.leaveTeam(teamId, rooms: rooms),
    done: l10n.teamLeft,
  );
}

/// Usunięcie zespołu (`DeleteTeam` oryginału): wybór kanałów do usunięcia razem
/// z zespołem; pozostałe wracają do przestrzeni roboczej.
Future<bool> deleteTeam(
  BuildContext context, {
  required RcTeamsApi api,
  required String teamId,
  required String name,
}) async {
  final l10n = context.l10n;
  final rooms = await showTeamRoomsWizard(
    context,
    title: l10n.teamDeleteChooseTitle,
    confirmTitle: l10n.teamConfirmTitle,
    warning: l10n.teamDeleteChooseWarning,
    chooseBody: l10n.teamDeleteChooseBody,
    load: () async =>
        (await api.teamRooms(teamId, count: teamWizardRooms)).rooms,
    lastOwnerWarning: l10n.teamChannelLastOwner,
    confirmBody: (context, selected, rest) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.teamDeleteConfirmBody(name)),
        if (selected.isNotEmpty)
          TeamRoomNames(heading: l10n.teamDeletedChannels, rooms: selected),
        if (rest.isNotEmpty)
          TeamRoomNames(heading: l10n.teamKeptChannels, rooms: rest),
      ],
    ),
    confirmLabel: l10n.teamDeleteConfirm,
  );
  if (rooms == null || !context.mounted) return false;
  return _attempt(
    context,
    () => api.deleteTeam(teamId, roomsToRemove: rooms),
    done: l10n.teamDeleted,
  );
}

/// Zamiana zespołu w kanał (`ConvertToChannelModal` oryginału): wybór kanałów zespołu
/// do usunięcia (te, które mogę usunąć).
Future<bool> convertTeamToChannel(
  BuildContext context, {
  required RcTeamsApi api,
  required String teamId,
  required String myId,
}) async {
  final l10n = context.l10n;
  final rooms = await showTeamRoomsWizard(
    context,
    title: l10n.teamConvertTitle,
    confirmTitle: l10n.teamConfirmTitle,
    chooseBody: l10n.teamConvertChooseBody,
    load: () async => (await api.teamRoomsOfUser(
      teamId,
      myId,
      canUserDelete: true,
      count: teamWizardRooms,
    )).rooms,
    // Kanały się tu usuwa, a nie opuszcza: ostatni właściciel nie przeszkadza
    // (`eraseRoom` sprawdza tylko uprawnienia).
    lastOwnerWarning: null,
    confirmBody: (_, _, _) => Text(l10n.teamConvertConfirmBody),
    confirmLabel: l10n.teamConvert,
    danger: false,
  );
  if (rooms == null || !context.mounted) return false;
  return _attempt(
    context,
    () => api.convertTeamToChannel(teamId, roomsToRemove: rooms),
    done: l10n.teamConverted,
  );
}

/// Usunięcie członka z zespołu (`RemoveUsersModal` oryginału): wybór kanałów zespołu,
/// z których też ma zniknąć; tych, w których jest ostatnim właścicielem, nie można.
Future<bool> removeTeamMember(
  BuildContext context, {
  required RcTeamsApi api,
  required String teamId,
  required UserRef user,
  required String name,
}) async {
  final l10n = context.l10n;
  final rooms = await showTeamRoomsWizard(
    context,
    title: l10n.teamRemoveMemberTitle,
    confirmTitle: l10n.teamConfirmTitle,
    chooseBody: l10n.teamRemoveMemberChooseBody,
    // Kanały innej osoby serwer pokazuje tylko z `view-all-team-channels`, a usunąć
    // z zespołu może też moderator (`edit-team-member`). Przy odmowie, jak web,
    // od razu potwierdzenie bez wyboru kanałów.
    load: () async {
      try {
        return (await api.teamRoomsOfUser(
          teamId,
          user.id,
          count: teamWizardRooms,
        )).rooms;
      } on RcForbiddenException {
        return const [];
      }
    },
    lastOwnerWarning: l10n.teamMemberLastOwner,
    confirmBody: (_, _, _) => Text(l10n.teamRemoveMemberConfirmBody(name)),
    confirmLabel: l10n.teamRemove,
  );
  if (rooms == null || !context.mounted) return false;
  return _attempt(
    context,
    () => api.removeTeamMember(teamId, user.id, rooms: rooms),
    done: l10n.teamMemberRemoved,
    aboutMe: false,
  );
}

/// Zamiana kanału albo grupy w zespół (`ConvertToTeamModal` oryginału).
Future<bool> convertToTeam(
  BuildContext context, {
  required RcTeamsApi api,
  required String rid,
  required RoomType type,
}) async {
  final l10n = context.l10n;
  if (!await confirmAction(
    context,
    title: l10n.roomInfoConvertToTeam,
    body: l10n.roomInfoConvertToTeamBody,
    confirm: l10n.teamConvert,
    danger: false,
  )) {
    return false;
  }
  if (!context.mounted) return false;
  return _attempt(
    context,
    () => api.convertToTeam(rid, type),
    done: l10n.roomInfoConvertedToTeam,
  );
}

/// Przeniesienie kanału albo grupy do zespołu (`ChannelToTeamModal` oryginału): wybór
/// zespołu, potem potwierdzenie.
Future<bool> moveToTeam(
  BuildContext context, {
  required RcTeamsApi api,
  required AccountMedia media,
  required String rid,
}) async {
  final l10n = context.l10n;
  final team = await showMoveToTeam(context, api: api, media: media);
  final teamId = team?.teamId;
  if (team == null || teamId == null || !context.mounted) return false;
  if (!await confirmAction(
    context,
    title: l10n.teamConfirmTitle,
    body: l10n.teamMoveConfirmBody(team.title),
    confirm: l10n.teamYes,
    danger: false,
  )) {
    return false;
  }
  if (!context.mounted) return false;
  return _attempt(
    context,
    () => api.addTeamRooms(teamId, [rid]),
    done: l10n.teamMoved,
  );
}
