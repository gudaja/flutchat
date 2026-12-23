import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/room_moderation.dart';

/// Moderacja pokoju i karta użytkownika (ADM-05…07, ADM-10, ADM-11, MSG-17): role w pokoju,
/// profil użytkownika, wyciszenie, ban, ignorowanie, blokada, zgłoszenie, archiwizacja
/// i usunięcie pokoju. Osobno od `RcRestApi`, żeby atrapy tamtego interfejsu się nie
/// zmieniały. Metody rzucają wyłącznie `RcException`.
abstract interface class RcRoomModerationApi {
  /// Użytkownicy z rolą w pokoju (`rooms.roles`), dowolnego typu pokoju.
  Future<List<RoomRoleHolder>> roomRoles(String rid);

  /// Profil użytkownika (`users.info`) po id albo loginie.
  Future<UserInfo> userInfo({String? userId, String? username});

  /// Wycisza albo odcisza użytkownika w pokoju (`rooms.muteUser` / `rooms.unmuteUser`).
  Future<void> setMuted(String rid, String userId, {required bool muted});

  /// Banuje (usuwa i nie pozwala wrócić) albo zdejmuje ban (`rooms.banUser` / `unbanUser`).
  Future<void> setBanned(String rid, String userId, {required bool banned});

  /// Ukrywa albo pokazuje wiadomości użytkownika w pokoju (`chat.ignoreUser`, GET).
  Future<void> setIgnored(String rid, String userId, {required bool ignored});

  /// Blokuje albo odblokowuje rozmówcę rozmowy bezpośredniej [rid] (`im.blockUser`).
  Future<void> setBlocked(String rid, {required bool blocked});

  /// Zgłasza użytkownika moderatorom (`moderation.reportUser`).
  Future<void> reportUser(String userId, String description);

  /// Archiwizuje albo przywraca pokój (`rooms.changeArchivationState`).
  Future<void> setArchived(String rid, {required bool archived});

  /// Usuwa pokój (`rooms.delete`); główny pokój zespołu usuwa `teams.delete`.
  Future<void> deleteRoom(String rid, {String? teamId});

  /// Pokoje zespołu (`teams.listRooms`), od [offset].
  Future<({List<TeamRoom> rooms, int total})> teamRooms(
    String teamId, {
    String filter,
    int offset,
    int count,
  });
}

/// Pokój zespołu z `teams.listRooms`.
typedef TeamRoom = ({
  String id,
  String name,
  bool private,
  bool autoJoin,
  int usersCount,
  String? topic,
});

/// Ułatwia porównanie ról w pokoju z [RoomRole].
extension RoomRoleHolderRoles on RoomRoleHolder {
  bool has(RoomRole role) => roles.contains(role.id);
}
