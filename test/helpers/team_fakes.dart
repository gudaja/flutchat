import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// [RcTeamsApi] i [RcRoomInviteApi] w pamięci: kanały zespołów ustawia test ([rooms],
/// klucz: id zespołu), wywołania są zapisywane, [errors] (klucz: nazwa metody) rzucają
/// raz, [gates] wstrzymują odpowiedź. Operacje zmieniają [rooms] jak serwer.
class FakeTeamsApi implements RcTeamsApi, RcRoomInviteApi {
  final calls = <String>[];
  final errors = <String, RcException>{};
  final gates = <String, Completer<void>>{};
  final rooms = <String, List<TeamRoom>>{};
  final teams = <String, Team>{};

  /// Kanały użytkownika (klucz: `zespół/użytkownik`) dla `teamRoomsOfUser`.
  final roomsOfUser = <String, List<TeamRoom>>{};

  /// Moje zespoły (`teams.list`).
  List<TeamSummary> mine = const [];

  /// Wyniki podpowiedzi pokoi do dodania i zespołów do przeniesienia.
  List<RoomSuggestion> available = const [];
  List<RoomSuggestion> teamSuggestions = const [];

  Future<void> _call(String method, String args) async {
    calls.add('$method $args'.trim());
    await gates[method]?.future;
    if (errors.remove(method) case final RcException error) throw error;
  }

  @override
  Future<Team> teamInfo(String teamId) async {
    await _call('teamInfo', teamId);
    return teams[teamId] ??
        (throw const RcApiException(
          'Nie ma zespołu',
          code: TeamErrorCodes.teamNotFound,
        ));
  }

  @override
  Future<TeamSummaryPage> myTeams({int offset = 0, int count = 50}) async {
    await _call('myTeams', '$offset');
    return (teams: mine.skip(offset).take(count).toList(), total: mine.length);
  }

  @override
  Future<TeamRoomPage> teamRooms(
    String teamId, {
    String filter = '',
    TeamRoomFilter type = TeamRoomFilter.all,
    int offset = 0,
    int count = 25,
  }) async {
    await _call('teamRooms', '$teamId "$filter" ${type.name} $offset');
    final all = [
      for (final room in rooms[teamId] ?? const <TeamRoom>[])
        if (room.name.contains(filter) &&
            (type == TeamRoomFilter.all || room.autoJoin))
          room,
    ];
    return (rooms: all.skip(offset).take(count).toList(), total: all.length);
  }

  @override
  Future<TeamRoomPage> teamRoomsOfUser(
    String teamId,
    String userId, {
    bool canUserDelete = false,
    int offset = 0,
    int count = 50,
  }) async {
    await _call('teamRoomsOfUser', '$teamId $userId $canUserDelete');
    final all = roomsOfUser['$teamId/$userId'] ?? const <TeamRoom>[];
    return (rooms: all.skip(offset).take(count).toList(), total: all.length);
  }

  @override
  Future<List<TeamRoom>> addTeamRooms(
    String teamId,
    List<String> roomIds,
  ) async {
    await _call('addTeamRooms', '$teamId ${roomIds.join(',')}');
    final added = [
      for (final id in roomIds)
        TeamRoom(
          id: id,
          name: available.where((r) => r.id == id).firstOrNull?.name ?? id,
          teamId: teamId,
        ),
    ];
    rooms[teamId] = [...?rooms[teamId], ...added];
    return added;
  }

  @override
  Future<void> removeTeamRoom(String teamId, String roomId) async {
    await _call('removeTeamRoom', '$teamId $roomId');
    rooms[teamId] = [
      for (final room in rooms[teamId] ?? const <TeamRoom>[])
        if (room.id != roomId) room,
    ];
  }

  @override
  Future<TeamRoom> setTeamRoomAutoJoin(
    String roomId, {
    required bool autoJoin,
  }) async {
    await _call('setTeamRoomAutoJoin', '$roomId $autoJoin');
    for (final MapEntry(:key, :value) in rooms.entries) {
      final index = value.indexWhere((room) => room.id == roomId);
      if (index >= 0) {
        final updated = value[index].copyWith(autoJoin: autoJoin);
        rooms[key] = [...value]..[index] = updated;
        return updated;
      }
    }
    throw const RcApiException(
      'Nie ma kanału',
      code: TeamErrorCodes.roomNotOnTeam,
    );
  }

  @override
  Future<List<RoomSuggestion>> roomsAvailableForTeams(String name) async {
    await _call('roomsAvailableForTeams', name);
    return [
      for (final room in available)
        if (room.name.startsWith(name)) room,
    ];
  }

  @override
  Future<List<RoomSuggestion>> teamsAutocomplete(String name) async {
    await _call('teamsAutocomplete', name);
    return [
      for (final team in teamSuggestions)
        if (team.name.startsWith(name)) team,
    ];
  }

  @override
  Future<void> convertToTeam(String roomId, RoomType type) =>
      _call('convertToTeam', '$roomId ${type.name}');

  @override
  Future<void> convertTeamToChannel(
    String teamId, {
    List<String> roomsToRemove = const [],
  }) => _call('convertTeamToChannel', '$teamId ${roomsToRemove.join(',')}');

  @override
  Future<void> leaveTeam(String teamId, {List<String> rooms = const []}) =>
      _call('leaveTeam', '$teamId ${rooms.join(',')}');

  @override
  Future<void> deleteTeam(
    String teamId, {
    List<String> roomsToRemove = const [],
  }) => _call('deleteTeam', '$teamId ${roomsToRemove.join(',')}');

  @override
  Future<void> removeTeamMember(
    String teamId,
    String userId, {
    List<String> rooms = const [],
  }) => _call('removeTeamMember', '$teamId $userId ${rooms.join(',')}');

  @override
  Future<void> replyToInvite(String roomId, {required bool accept}) =>
      _call('replyToInvite', '$roomId $accept');
}
