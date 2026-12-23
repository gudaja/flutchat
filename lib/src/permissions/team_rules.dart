import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Co wolno w panelu „Kanały zespołu” (`TeamsChannels` oryginału). Uprawnienia zespołu
/// serwer sprawdza w zakresie głównego pokoju zespołu, więc liczą się moje role w tym
/// pokoju ([mainRoles]) i role globalne.
@immutable
final class TeamChannelRules {
  const TeamChannelRules({
    required this.me,
    this.mainRoles = const [],
    this.permissions = Permissions.unknown,
  });

  final Me me;

  /// Moje role w głównym pokoju zespołu (`subscription.roles`).
  final List<String> mainRoles;
  final Permissions permissions;

  bool has(String permission) =>
      permissions.has(permission, userRoles: me.roles, roomRoles: mainRoles);

  /// „Dodaj istniejące” (`teams.addRooms`).
  bool get canAddExisting => has(RoomPermissionIds.moveRoomToTeam);

  /// „Utwórz nowy”: kanał albo grupa w zespole.
  bool get canCreate =>
      has(RoomPermissionIds.createTeamChannel) ||
      has(RoomPermissionIds.createTeamGroup);

  /// Przełącznik automatycznego dołączania (`teams.updateRoom`).
  bool get canSetAutoJoin => has(RoomPermissionIds.editTeamChannel);

  /// Wyjęcie kanału z zespołu (`teams.removeRoom`).
  bool get canRemove => has(RoomPermissionIds.removeTeamChannel);

  /// Usunięcie kanału zespołu (`rooms.delete`): `delete-team-channel` / `-group` w zakresie
  /// zespołu oraz `delete-c` / `delete-p` w samym kanale ([roomRoles]: moje role w nim, gdy
  /// do niego należę).
  bool canDelete(TeamRoom room, {List<String> roomRoles = const []}) {
    final private = room.private;
    return has(
          private
              ? RoomPermissionIds.deleteTeamGroup
              : RoomPermissionIds.deleteTeamChannel,
        ) &&
        permissions.has(
          private
              ? RoomPermissionIds.deleteGroup
              : RoomPermissionIds.deleteChannel,
          userRoles: me.roles,
          roomRoles: roomRoles,
        );
  }

  /// Menu przy kanale ma co najmniej jedną akcję.
  bool hasMenu(TeamRoom room, {List<String> roomRoles = const []}) =>
      canSetAutoJoin || canRemove || canDelete(room, roomRoles: roomRoles);

  @override
  bool operator ==(Object other) =>
      other is TeamChannelRules &&
      other.me == me &&
      listEquals(other.mainRoles, mainRoles) &&
      other.permissions == permissions;

  @override
  int get hashCode => Object.hash(me, Object.hashAll(mainRoles), permissions);
}
