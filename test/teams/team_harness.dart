import 'package:rc_core/rc_core.dart';

import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';

/// Domyślne role uprawnień zespołów w Rocket.Chat 9.1.2
/// (`server/lib/authorization/constant/permissions.ts`), z uprawnieniami paneli pokoju.
final teamPanelPermissions = <String, Set<String>>{
  ...roomInfoPermissions,
  'create-team': {'admin', 'user'},
  'delete-team': {'admin', 'owner'},
  'convert-team': {'admin', 'owner'},
  'edit-team-member': {'admin', 'owner', 'moderator'},
  'move-room-to-team': {'admin', 'owner', 'moderator'},
  'create-team-channel': {'admin', 'owner', 'moderator'},
  'create-team-group': {'admin', 'owner', 'moderator'},
  'delete-team-channel': {'admin', 'owner', 'moderator'},
  'delete-team-group': {'admin', 'owner', 'moderator'},
  'edit-team-channel': {'admin', 'owner', 'moderator'},
  'remove-team-channel': {'admin', 'owner', 'moderator'},
  'view-all-team-channels': {'admin', 'owner'},
};

/// Kanały zespołu `t1` na atrapie serwera.
const teamChannels = [
  TeamRoom(
    id: 'c1',
    name: 'ogloszenia',
    teamId: 't1',
    autoJoin: true,
    usersCount: 12,
  ),
  TeamRoom(
    id: 'c2',
    name: 'projekt-alfa',
    friendlyName: 'Projekt Alfa',
    teamId: 't1',
    type: RoomType.privateGroup,
    usersCount: 4,
  ),
  TeamRoom(id: 'c3', name: 'luzne-rozmowy', teamId: 't1', usersCount: 7),
];

/// Główny pokój zespołu `r1` (zespół `t1`) z rolami [roles] w nim i kanałami
/// [teamChannels].
RoomPageDeps teamDeps({
  List<String> roles = const ['owner'],
  List<TeamRoom> channels = teamChannels,
}) {
  final deps = roomInfoDeps(roles: roles, team: true)
    ..permissions = teamPanelPermissions;
  deps.teams
    ..rooms['t1'] = [...channels]
    ..teams['t1'] = const Team(id: 't1', name: 'general', roomId: 'r1');
  return deps;
}
