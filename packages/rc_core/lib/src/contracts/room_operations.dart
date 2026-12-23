import 'package:rc_core/src/contracts/repositories.dart';
import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/models/preferences.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/user.dart';

/// Operacje na pokojach poza listą wiadomości (zadanie f4-pokoje): otwarcie ukrytego,
/// opuszczenie, tworzenie, podgląd i dołączenie, informacje, członkowie, role, pliki,
/// ustawienia i powiadomienia pokoju. Metody rzucają wyłącznie `RcException`.
///
/// Operacje na pozycji listy (ulubiony, ukryj, przeczytany) są w [RoomRepository]; razem z
/// [reopen], [leave] i [saveNotifications] zmieniają listę od razu, a po błędzie serwera ją
/// przywracają. Późniejsze zdarzenie z serwera zawsze wygrywa.
abstract interface class RoomOperations {
  /// Pokazuje ukryty pokój z powrotem na liście (`rooms.open`).
  Future<void> reopen(String rid);

  /// Opuszcza pokój (`rooms.leave`). Pokój od razu znika z listy; ostatni właściciel dostaje
  /// `RcApiException` z kodem [RoomErrorCodes.lastOwner] i pokój wraca. Przy włączonym
  /// archiwum historia pokoju zostaje na urządzeniu (ARC-09), chyba że [forgetHistory].
  Future<void> leave(String rid, {bool forgetHistory = false});

  /// Dołącza do kanału (`rooms.join`), z hasłem, gdy pokój go wymaga
  /// ([Room.joinCodeRequired]); zwraca dopiero, gdy pokój jest na lokalnej liście albo gdy
  /// lista się nie odświeżyła (wtedy pojawi się zdarzeniem). Brak hasła albo złe hasło:
  /// `RcApiException` z [RoomErrorCodes.joinCodeRequired] albo [RoomErrorCodes.joinCodeInvalid].
  Future<void> join(String rid, {String? joinCode});

  /// Tworzy kanał albo grupę; zwraca `rid` (pokój jest już na lokalnej liście albo pojawi się
  /// zdarzeniem). Zajęta nazwa: [RoomErrorCodes.duplicateName], zła: [RoomErrorCodes.invalidName].
  Future<String> create(CreateRoomRequest request);

  /// Czy pokój o tej nazwie istnieje (`rooms.nameExists`); dotyczy też pokoi niewidocznych.
  Future<bool> nameExists(String name);

  /// Świeże informacje o pokoju (`rooms.info`): temat, opis, ogłoszenie, liczba członków,
  /// [Room.joinCodeRequired]. Pokój, do którego należę, trafia też do lokalnej bazy.
  /// Brak dostępu: `RcForbiddenException`.
  Future<Room> fetchRoom(String rid);

  /// Historia kanału bez członkostwa (tylko do odczytu, nic nie trafia do bazy), od
  /// najnowszej; [older] to kursor z poprzedniej strony. Wymaga uprawnienia `preview-c-room`.
  Future<HistoryPage> previewHistory(String rid, {String? older, int count});

  /// Zmienia ustawienia pokoju (`rooms.saveRoomSettings`), potem odświeża pokój w bazie.
  Future<void> saveSettings(String rid, RoomSettingsChange change);

  /// Strona członków z rolami, właściciele pierwsi. [filter] szuka w loginie i nazwisku.
  Future<MemberPage> members(
    String rid, {
    String filter,
    MemberStatusFilter status,
    int offset,
    int count,
  });

  /// Nadaje albo zabiera rolę w pokoju (`channels.addOwner`, `groups.removeModerator`…).
  /// Nadanie roli, którą użytkownik już ma (i zabranie, której nie ma), nie jest błędem.
  Future<void> setRole(
    String rid,
    String userId,
    RoomRole role, {
    required bool granted,
  });

  /// Dodaje użytkowników do pokoju (`channels.invite` / `groups.invite`), po kolei.
  Future<void> invite(String rid, List<String> userIds);

  /// Usuwa użytkownika z pokoju (`channels.kick` / `groups.kick`).
  Future<void> kick(String rid, String userId);

  /// Strona plików pokoju, od najnowszego.
  Future<FilePage> files(
    String rid, {
    RoomFileType type,
    String? name,
    int offset,
    int count,
  });

  /// Powiadomienia pokoju z lokalnej subskrypcji; domyślne, gdy jej nie ma.
  Future<RoomNotificationSettings> notificationSettings(String rid);

  /// Zapisuje powiadomienia pokoju (`rooms.saveNotification`). Lokalna subskrypcja zmienia
  /// się od razu, po błędzie wraca.
  Future<void> saveNotifications(String rid, RoomNotificationSettings settings);
}

/// Preferencje i własny status użytkownika (zadanie f4-pokoje). Metody rzucają wyłącznie
/// `RcException`.
///
/// Źródłem jest `/me` (z wartościami domyślnymi serwera), pobierane po każdym połączeniu.
/// Zmiany z innych urządzeń przychodzą na żywo (`userData`). Ostatnie preferencje są
/// zapamiętane w bazie konta, więc aplikacja startuje z nimi bez sieci.
abstract interface class PreferencesRepository {
  /// Bieżące preferencje ([UserPreferences.empty] przed pierwszym odczytem).
  UserPreferences get preferences;

  /// Najpierw bieżące, potem każda zmiana.
  Stream<UserPreferences> watchPreferences();

  /// Zapisuje zmienione preferencje (`users.setPreferences`). Zmiana widać od razu; po błędzie
  /// wraca poprzednia wartość (o ile nic jej w międzyczasie nie zmieniło).
  Future<void> updatePreferences(Map<String, Object?> changes);

  /// Bieżący własny status.
  OwnStatus get status;

  /// Najpierw bieżący, potem każda zmiana (także z innych urządzeń).
  Stream<OwnStatus> watchStatus();

  /// Ustawia własny status i opis (`users.setStatus`). [text] null zostawia opis.
  Future<void> setStatus(UserPresence presence, {String? text});

  /// Pobiera preferencje i status z serwera od nowa (`/me`).
  Future<void> refresh();
}
