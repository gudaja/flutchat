import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/server.dart';

/// Lista pokoi z lokalnej bazy, aktualizowana na żywo.
abstract interface class RoomRepository {
  /// Pokoje otwarte na liście, od ostatnio aktywnego. Najpierw przychodzi stan z bazy.
  /// Z [includeHidden] także ukryte (szukanie pokoi je znajduje, jak w oryginale).
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false});

  /// Null, gdy użytkownik nie należy do pokoju.
  Stream<RoomEntry?> watchRoom(String rid);

  /// Z [includeThreads] także wątki (jak „Oznacz jako przeczytany” w menu listy pokoi).
  Future<void> markRead(String rid, {bool includeThreads = false});
  Future<void> markUnread(String rid);
  Future<void> setFavorite(String rid, {required bool favorite});
  Future<void> hide(String rid);

  /// Zwraca `rid` nowej albo istniejącej rozmowy.
  Future<String> openDirectMessage(List<String> usernames);
}

/// Wiadomości z lokalnej bazy, aktualizowane na żywo.
abstract interface class MessageRepository {
  /// Główna oś pokoju od najnowszej: bez odpowiedzi w wątkach, które nie są pokazane na kanale.
  /// Zawiera też wiadomości wysyłane i nieudane ([DeliveryStatus]).
  ///
  /// Oś jest ciągła: od najnowszej wiadomości do granicy pobranej historii, bez luk.
  /// Wiadomości zapisane w bazie dalej niż ta granica (np. wiadomość początkowa starego wątku
  /// albo okno skoku `MessageOperations.openWindow`) pojawiają się na osi dopiero, gdy
  /// [loadOlder] albo połączenie okna z osią do nich dojdzie.
  Stream<List<Message>> watchTimeline(String rid);

  /// Wszystko, co baza ma o wątku, od najstarszej, razem z wiadomością początkową. Może mieć
  /// luki; do widoku wątku służy `ThreadRepository.watchThread`.
  Stream<List<Message>> watchThread(String rid, String threadId);

  /// Włącza zdarzenia pokoju i uzupełnia brakujące wiadomości. Parą jest [closeRoom].
  Future<void> openRoom(String rid);
  Future<void> closeRoom(String rid);

  /// Pobiera starszą stronę. Fałsz oznacza początek historii.
  Future<bool> loadOlder(String rid);

  /// Od razu dodaje wiadomość ze stanem [DeliveryStatus.pending] i wysyła ją w tle.
  /// Zwraca jej id. Metoda nie rzuca błędu wysyłki.
  ///
  /// Bez sieci wiadomość czeka w kolejce ([DeliveryStatus.waiting], także po restarcie) i idzie
  /// po połączeniu, po kolei i pod tym samym id. Odmowa serwera albo kolejka starsza niż limit
  /// daje [DeliveryStatus.failed].
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  });

  Future<void> retry(String messageId);

  /// Usuwa z urządzenia wiadomość, której nie udało się wysłać albo czekającą w kolejce.
  Future<void> discard(String messageId);

  Future<void> edit(String messageId, String text);
  Future<void> delete(String messageId);
  Future<void> toggleReaction(String messageId, String emoji);
}

/// Role uprawnień zapamiętane w bazie konta: aplikacja startuje z nich, zanim przyjdą świeże.
///
/// Osobny kontrakt (a nie część [AccountRepository]), bo uprawnienia pobiera aplikacja, a konto
/// tylko je przechowuje.
abstract interface class PermissionsCache {
  /// Ostatnie znane role (`id uprawnienia -> role`); null, gdy jeszcze ich nie pobrano.
  Map<String, Set<String>>? get cachedPermissions;

  /// Zapamiętuje świeże role w miejsce poprzednich. Błąd zapisu nie trafia do wywołującego.
  void cachePermissions(Map<String, Set<String>> roles);
}

/// Zalogowane konto: repozytoria i synchronizacja. Metody rzucają wyłącznie [RcException].
abstract interface class AccountRepository {
  RoomRepository get rooms;
  MessageRepository get messages;

  /// Ustawienia publiczne serwera: najpierw bieżące (także zapamiętane z poprzedniej pracy),
  /// potem każda zmiana.
  Stream<ServerSettings> watchSettings();

  /// Łączy się i utrzymuje dane na bieżąco.
  Future<void> start();

  /// Zatrzymuje synchronizację. Dane zostają w bazie.
  Future<void> stop();

  /// Usuwa z urządzenia wszystkie dane konta (po wylogowaniu).
  Future<void> wipe();
}
