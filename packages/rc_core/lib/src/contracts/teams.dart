import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/team.dart';

/// Zespoły (TEAM-01…06, zadanie f11-zespoly): kanały zespołu, zamiana kanału w zespół
/// i z powrotem, opuszczenie i usunięcie zespołu, usunięcie członka. Osobno od `RcRestApi`,
/// żeby atrapy tamtego interfejsu się nie zmieniały. Metody rzucają wyłącznie `RcException`.
abstract interface class RcTeamsApi {
  /// Zespół po id (`teams.info`).
  Future<Team> teamInfo(String teamId);

  /// Zespoły, do których należę (`teams.list`, TEAM-06), z liczbą kanałów i członków.
  Future<TeamSummaryPage> myTeams({int offset, int count});

  /// Kanały zespołu (`teams.listRooms`) bez głównego pokoju; [filter] szuka po nazwie.
  /// Kanały prywatne, do których nie należę, serwer pokazuje tylko z
  /// `view-all-team-channels`.
  Future<TeamRoomPage> teamRooms(
    String teamId, {
    String filter,
    TeamRoomFilter type,
    int offset,
    int count,
  });

  /// Kanały zespołu, do których należy [userId] (`teams.listRoomsOfUser`), z
  /// [TeamRoom.isLastOwner], gdy [canUserDelete].
  Future<TeamRoomPage> teamRoomsOfUser(
    String teamId,
    String userId, {
    bool canUserDelete,
    int offset,
    int count,
  });

  /// Dodaje istniejące pokoje do zespołu (`teams.addRooms`, `move-room-to-team`).
  Future<List<TeamRoom>> addTeamRooms(String teamId, List<String> roomIds);

  /// Wyjmuje kanał z zespołu (`teams.removeRoom`, `remove-team-channel`); kanał zostaje.
  Future<void> removeTeamRoom(String teamId, String roomId);

  /// Włącza albo wyłącza automatyczne dołączanie nowych członków (`teams.updateRoom`,
  /// `edit-team-channel`).
  Future<TeamRoom> setTeamRoomAutoJoin(String roomId, {required bool autoJoin});

  /// Pokoje, które mogę dodać do zespołu (`rooms.autocomplete.availableForTeams`).
  Future<List<RoomSuggestion>> roomsAvailableForTeams(String name);

  /// Zespoły, do których mogę przenieść kanał (`teams.autocomplete`).
  Future<List<RoomSuggestion>> teamsAutocomplete(String name);

  /// Zamienia kanał albo grupę w zespół (`channels.convertToTeam` /
  /// `groups.convertToTeam`).
  Future<void> convertToTeam(String roomId, RoomType type);

  /// Zamienia zespół w zwykły kanał (`teams.convertToChannel`); [roomsToRemove] są usuwane,
  /// pozostałe kanały wychodzą z zespołu.
  Future<void> convertTeamToChannel(
    String teamId, {
    List<String> roomsToRemove,
  });

  /// Opuszcza zespół (`teams.leave`) i wybrane kanały zespołu [rooms].
  Future<void> leaveTeam(String teamId, {List<String> rooms});

  /// Usuwa zespół z głównym pokojem (`teams.delete`, `delete-team`); [roomsToRemove] są
  /// usuwane, pozostałe kanały wychodzą z zespołu.
  Future<void> deleteTeam(String teamId, {List<String> roomsToRemove});

  /// Usuwa członka z zespołu (`teams.removeMember`, `edit-team-member`) i z wybranych
  /// kanałów zespołu [rooms].
  Future<void> removeTeamMember(
    String teamId,
    String userId, {
    List<String> rooms,
  });
}

/// Zaproszenia do pokoju (RL-15): subskrypcja ze statusem `INVITED` powstaje w 9.1 tylko
/// przy federacji (Matrix). Odpowiedź przez `rooms.invite`.
abstract interface class RcRoomInviteApi {
  /// Przyjmuje albo odrzuca zaproszenie do pokoju [roomId] (`rooms.invite`).
  Future<void> replyToInvite(String roomId, {required bool accept});
}
