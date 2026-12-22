import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/media.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/user.dart';

/// Stan połączenia na żywo.
enum RealtimeStatus {
  /// Zatrzymane przez aplikację.
  stopped,

  /// Łączenie, logowanie i zakładanie subskrypcji.
  connecting,

  /// Subskrypcje działają. Każde wejście w ten stan oznacza, że trzeba uzupełnić lukę przez REST.
  ///
  /// Subskrypcja użytkownika (np. lista pokoi), którą serwer odrzucił przez limit, a ponowiona po
  /// czasie zaczęła działać, też daje ponowne wejście: na chwilę [connecting], zaraz potem
  /// [connected]. Zmiany z czasu bez niej uzupełnia wtedy zwykła synchronizacja po połączeniu.
  /// Subskrypcje pokoi mają osobny sygnał: [RoomWatchStarted].
  connected,

  /// Brak połączenia, trwa czekanie na kolejną próbę.
  waiting,

  /// Serwer odrzucił token. Potrzebne ponowne logowanie; połączenie nie będzie ponawiane.
  unauthorized,
}

/// Połączenie na żywo jednego konta. Samo wznawia połączenie i odtwarza subskrypcje.
abstract interface class RcRealtime {
  RealtimeStatus get status;

  /// Zmiany stanu. Nowy słuchacz dostaje najpierw stan bieżący.
  Stream<RealtimeStatus> get statusChanges;

  /// Zdarzenia ze wszystkich subskrypcji, w kolejności nadejścia. Mogą się powtarzać
  /// i przychodzić w innej kolejności niż czas wiadomości.
  Stream<RealtimeEvent> get events;

  void start();

  Future<void> stop();

  /// Natychmiastowa próba połączenia, np. po powrocie sieci albo aplikacji z tła.
  void reconnectNow();

  /// Zaczyna odbierać zdarzenia pokoju. Każdemu wywołaniu odpowiada jedno [unwatchRoom].
  ///
  /// Gdy subskrypcje pokoju zaczną działać w stanie [RealtimeStatus.connected], przychodzi
  /// [RoomWatchStarted].
  void watchRoom(String rid);

  void unwatchRoom(String rid);

  /// Zastępuje zbiór użytkowników, których obecność śledzimy.
  void watchPresence(Set<String> userIds);

  void setTyping(String rid, {required bool typing, String? threadId});

  /// Aplikacja jest używana albo w tle.
  void setActive({required bool active});
}

/// Zdarzenie z serwera.
sealed class RealtimeEvent {
  const RealtimeEvent();
}

/// Wszystkie subskrypcje obserwowanego pokoju zaczęły działać w trakcie połączenia: po
/// [RcRealtime.watchRoom] w stanie [RealtimeStatus.connected] albo po udanym ponowieniu
/// subskrypcji, którą serwer odrzucił przez limit. Zmiany sprzed tej chwili mogły nie dotrzeć,
/// więc pokój trzeba uzupełnić przez REST.
///
/// Nie przychodzi dla subskrypcji, które działały już przy wejściu w
/// [RealtimeStatus.connected] (to wejście samo jest sygnałem), dla pokoju porzuconego przez
/// [RcRealtime.unwatchRoom] ani z połączenia, które już się zakończyło.
final class RoomWatchStarted extends RealtimeEvent {
  const RoomWatchStarted(this.rid);
  final String rid;
}

/// Nowa albo zmieniona wiadomość (zawsze cała).
final class MessageChanged extends RealtimeEvent {
  const MessageChanged(this.message);
  final Message message;
}

final class MessageDeleted extends RealtimeEvent {
  const MessageDeleted(this.rid, this.id);
  final String rid;
  final String id;
}

/// Usunięcie wielu wiadomości naraz.
///
/// Gdy [ids] jest puste, serwer podał tylko kryteria, więc historię pokoju trzeba pobrać od nowa.
final class MessagesDeleted extends RealtimeEvent {
  const MessagesDeleted(this.rid, {this.ids = const []});
  final String rid;
  final List<String> ids;
}

final class SubscriptionChanged extends RealtimeEvent {
  const SubscriptionChanged(this.subscription);
  final Subscription subscription;
}

/// Użytkownik nie należy już do pokoju.
final class SubscriptionRemoved extends RealtimeEvent {
  const SubscriptionRemoved({required this.id, this.rid});
  final String id;
  final String? rid;
}

final class RoomChanged extends RealtimeEvent {
  const RoomChanged(this.room);
  final Room room;
}

final class RoomRemoved extends RealtimeEvent {
  const RoomRemoved(this.rid);
  final String rid;
}

/// Powiadomienie, które należy pokazać użytkownikowi.
final class NotificationReceived extends RealtimeEvent {
  const NotificationReceived({
    required this.rid,
    required this.title,
    required this.text,
    this.messageId,
    this.sender,
  });
  final String rid;
  final String title;
  final String text;
  final String? messageId;
  final UserRef? sender;
}

final class TypingChanged extends RealtimeEvent {
  const TypingChanged(
    this.rid,
    this.username, {
    required this.typing,
    this.threadId,
  });
  final String rid;

  /// Nazwa podana przez serwer: login albo nazwisko, zależnie od `UI_Use_Real_Name`.
  final String username;
  final bool typing;
  final String? threadId;
}

final class PresenceChanged extends RealtimeEvent {
  const PresenceChanged(this.userId, this.presence, {this.statusText});
  final String userId;
  final UserPresence presence;
  final String? statusText;
}

/// Zmiana publicznego ustawienia serwera.
final class ServerSettingChanged extends RealtimeEvent {
  const ServerSettingChanged(this.id, this.value);
  final String id;
  final Object? value;
}

/// Zmiana danych zalogowanego użytkownika. Klucz `diff` jak na serwerze, np. `name`.
final class OwnUserChanged extends RealtimeEvent {
  const OwnUserChanged(this.diff);
  final Json diff;
}

/// Zmienił się avatar użytkownika albo pokoju.
final class AvatarChanged extends RealtimeEvent {
  const AvatarChanged({this.username, this.rid, this.etag});
  final String? username;
  final String? rid;
  final String? etag;
}

// --- Pliki i emoji (f3-pliki) ---

/// Dodano albo zmieniono własne emoji serwera (`updateEmojiCustom`). Przy dodaniu serwer wysyła
/// dwa zdarzenia; pierwsze może nie mieć `_id` ani `etag` i wtedy [emoji] jest null, a zmianę
/// odczytuje się z `emoji-custom.list`.
final class CustomEmojiChanged extends RealtimeEvent {
  const CustomEmojiChanged(this.emoji);
  final CustomEmoji? emoji;
}

/// Usunięto własne emoji serwera (`deleteEmojiCustom`).
final class CustomEmojiDeleted extends RealtimeEvent {
  const CustomEmojiDeleted({required this.id, this.name});
  final String id;
  final String? name;
}
