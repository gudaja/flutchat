import 'package:rc_core/src/cancellation.dart';
import 'package:rc_core/src/contracts/threads.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/media.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/server.dart';
import 'package:rc_core/src/models/session.dart';
import 'package:rc_core/src/models/user.dart';

/// Operacje dostępne bez logowania.
///
/// Wszystkie metody REST rzucają wyłącznie [RcException].
abstract interface class RcServerApi {
  /// Sprawdza, czy pod adresem działa Rocket.Chat. Przyjmuje adres wpisany przez użytkownika
  /// (np. `chat.firma.pl`) i zwraca znormalizowany.
  Future<ServerInfo> discover(String address);

  Future<ServerSettings> publicSettings(Uri baseUrl);

  /// Logowanie. Przy [RcTwoFactorRequiredException] powtórz z `twoFactorCode`.
  Future<Session> login(
    Uri baseUrl, {
    required String user,
    required String password,
    String? twoFactorCode,
  });

  /// Ponownie wysyła kod 2FA e-mailem.
  Future<void> sendTwoFactorEmail(Uri baseUrl, {required String user});
}

/// Różnica od ostatniej synchronizacji.
typedef Delta<T> = ({List<T> updated, List<String> removedIds});

/// Strona historii, od najnowszej wiadomości. `older` i `newer` to kursory sąsiednich stron.
typedef HistoryPage = ({List<Message> messages, String? older, String? newer});

/// Strona zmian w pokoju od podanego kursora.
///
/// `next` to kursor kolejnej strony, null po ostatniej. Kolejna strona może powtórzyć zmiany
/// z granicy, ale żadnej nie gubi. `next` równe kursorowi żądania oznacza, że zmian o jednym
/// czasie jest więcej, niż mieści strona (np. po masowym usunięciu): dalej stronicować się
/// nie da i trzeba pobrać pokój od nowa.
typedef MessageChangesPage = ({
  List<Message> updated,
  List<({String id, DateTime deletedAt})> deleted,
  String? next,
});

/// Operacje zalogowanego użytkownika.
abstract interface class RcRestApi {
  Session get session;

  Future<Me> me();

  /// Kończy tylko tę sesję, nie wszystkie sesje użytkownika.
  Future<void> logout();

  /// `removedIds` zawiera id subskrypcji, nie pokoi.
  Future<Delta<Subscription>> subscriptions({DateTime? updatedSince});

  Future<Delta<Room>> rooms({DateTime? updatedSince});

  Future<Room> room(String rid);

  /// Historia pokoju. Najwyżej jeden z parametrów `older`, `newer`, `aroundId`.
  ///
  /// Kursory nie gubią wiadomości o identycznym czasie, za to mogą powtórzyć już pobrane.
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  });

  /// Zmienione wiadomości, rosnąco po `_updatedAt`. [cursor] to milisekundy jako napis.
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  });

  /// Usunięte wiadomości, rosnąco po czasie usunięcia.
  Future<MessageChangesPage> deletedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  });

  /// Null, gdy wiadomość nie istnieje.
  Future<Message?> message(String id);

  /// Wysyła wiadomość z id nadanym przez klienta. Powtórzenie z tym samym id jest bezpieczne:
  /// zwraca wiadomość już zapisaną na serwerze.
  Future<Message> sendMessage({
    required String id,
    required String rid,
    required String text,
    String? threadId,
    bool showInChannel = false,
  });

  Future<Message> updateMessage({
    required String rid,
    required String id,
    required String text,
  });

  Future<void> deleteMessage({required String rid, required String id});

  Future<void> react({
    required String id,
    required String emoji,
    required bool add,
  });

  Future<void> markRead(String rid, {bool includeThreads = false});

  Future<void> markUnread(String rid);

  Future<void> setFavorite(String rid, {required bool favorite});

  Future<void> hideRoom(String rid);

  /// Tworzy rozmowę bezpośrednią albo otwiera istniejącą.
  Future<Room> createDirectMessage(List<String> usernames);

  /// Szybkie wyszukiwanie użytkowników i pokoi.
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(String query);

  /// Role uprawnione do każdej operacji: `id uprawnienia -> role`.
  Future<Map<String, Set<String>>> permissions();

  /// Licencja serwera i aktywne moduły płatne. Nie rzuca: błąd albo brak endpointu
  /// (starszy serwer) daje [ServerLicense.unknown].
  Future<ServerLicense> license();

  Future<Map<String, UserPresence>> presence(Set<String> userIds);

  Future<void> setStatus(UserPresence status, {String? text});

  /// Zapisuje preferencje użytkownika na serwerze.
  Future<void> setPreferences(Json preferences);

  // --- Pliki i emoji (f3-pliki) ---

  /// Wgrywa plik do pokoju (`rooms.media`), bez tworzenia wiadomości. Parą jest [confirmMedia].
  ///
  /// [read] daje treść od początku przy każdym wywołaniu (ponowienie po limicie żądań czyta ją
  /// jeszcze raz), a [length] to jej dokładny rozmiar w bajtach. [onProgress] dostaje bajty
  /// wysłane i łączny rozmiar żądania. [cancel] przerywa wysyłanie
  /// ([RcCancelledException]); serwer usuwa niepotwierdzony plik po 24 h.
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  });

  /// Tworzy wiadomość z wgranym plikiem (`rooms.mediaConfirm`).
  ///
  /// **Nie jest bezpieczne do powtórzenia:** każde udane wywołanie tworzy osobną wiadomość. Po
  /// [RcNetworkException] najpierw sprawdź zmiany pokoju ([updatedMessages] od
  /// [UploadedFile.serverTime]), czy wiadomość z tym plikiem już jest.
  /// [text] to treść wiadomości, [description] opis pliku (przy obrazach tekst alternatywny),
  /// [fileName] zmienia nazwę pliku widoczną w wiadomości.
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  });

  /// Własne emoji serwera (`emoji-custom.list`): wszystkie albo zmienione po [updatedSince].
  Future<CustomEmojiChanges> customEmojis({DateTime? updatedSince});

  // --- Wątki, dyskusje i operacje na wiadomościach (zadanie f3-watki) ---------------------
  //
  // Strony list z przesunięciem ([MessagePage]): `count` przycinany do 1…100 jak na serwerze.

  /// Odpowiedzi w wątku bez wiadomości początkowej (`chat.getThreadMessages`).
  /// [newestFirst]: od najnowszej (przesunięcie liczone od najnowszej), inaczej od najstarszej.
  Future<MessagePage> threadMessages(
    String threadId, {
    int count = 50,
    int offset = 0,
    bool newestFirst = true,
  });

  /// Odpowiedzi zmienione i usunięte od [since] (`chat.syncThreadMessages`), bez stron.
  Future<ThreadChanges> threadChanges(
    String threadId, {
    required DateTime since,
  });

  /// Wiadomości początkowe wątków pokoju, od ostatniej odpowiedzi (`chat.getThreadsList`).
  /// [text] filtruje po treści wiadomości początkowej.
  Future<MessagePage> threads(
    String rid, {
    ThreadFilter filter = ThreadFilter.all,
    String? text,
    int count = 25,
    int offset = 0,
  });

  /// Oznacza wątek jako przeczytany (`chat.readThread`): serwer usuwa go z `tunread*`.
  Future<void> readThread(String threadId);

  /// `chat.followMessage` albo `chat.unfollowMessage`.
  Future<void> followThread(String threadId, {required bool follow});

  /// `chat.pinMessage` albo `chat.unPinMessage`. Bez uprawnienia `pin-message`:
  /// [RcForbiddenException].
  Future<void> pinMessage(String messageId, {required bool pinned});

  /// `chat.starMessage` albo `chat.unStarMessage`.
  Future<void> starMessage(String messageId, {required bool starred});

  /// Pokój nieprzeczytany od tej wiadomości (`subscriptions.unread` z
  /// `firstUnreadMessage`). Własna wiadomość: [RcForbiddenException]
  /// `error-action-not-allowed`.
  Future<void> markUnreadFrom(String messageId);

  /// `chat.reportMessage`.
  Future<void> reportMessage(String messageId, String description);

  /// Przypięte w pokoju (`chat.getPinnedMessages`) od najstarszej wiadomości: serwer nie
  /// sortuje (kolejność zapisu wiadomości, nie przypięcia) i nie przyjmuje `sort`.
  Future<MessagePage> pinnedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  });

  /// Oznaczone przeze mnie gwiazdką w pokoju (`chat.getStarredMessages`), od najnowszej.
  Future<MessagePage> starredMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  });

  /// Wzmianki o mnie w pokoju (`chat.getMentionedMessages`).
  Future<MessagePage> mentionedMessages(
    String rid, {
    int count = 25,
    int offset = 0,
  });

  /// Wyszukiwanie w pokoju (`chat.search`), od najnowszej, także odpowiedzi w wątkach.
  /// Serwer nie podaje liczby wyników: `total` jest null.
  Future<MessagePage> searchMessages(
    String rid,
    String text, {
    int count = 25,
    int offset = 0,
  });

  /// `rooms.createDiscussion`. Zwraca pokój dyskusji (`prid` to [parentRid]).
  Future<Room> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  });

  // --- Pokoje, członkowie i preferencje (zadanie f4-pokoje) -------------------------------
  //
  // Operacje zależne od typu pokoju (`channels.*` / `groups.*` / `im.*`) dostają [RoomType];
  // rozmowa bezpośrednia nie ma ról ani zaproszeń: [ArgumentError].

  /// `rooms.open`: pokazuje ukryty pokój na liście.
  Future<void> openRoom(String rid);

  /// `rooms.leave`. Ostatni właściciel: `RcApiException` z [RoomErrorCodes.lastOwner].
  Future<void> leaveRoom(String rid);

  /// `rooms.join` z hasłem pokoju ([joinCode]), gdy jest wymagane.
  Future<void> joinRoom(String rid, {String? joinCode});

  /// `channels.create` albo `groups.create`; zwraca nowy pokój.
  Future<Room> createRoom(CreateRoomRequest request);

  /// `rooms.nameExists`.
  Future<bool> roomNameExists(String name);

  /// `subscriptions.getOne`; null, gdy nie należę do pokoju.
  Future<Subscription?> subscription(String rid);

  /// `rooms.saveRoomSettings`. Serwer zapisuje wszystko albo nic.
  Future<void> saveRoomSettings(String rid, RoomSettingsChange change);

  /// Członkowie z rolami, właściciele pierwsi: `rooms.membersOrderedByRole` (kanały i grupy)
  /// albo `im.members` (rozmowy bezpośrednie, bez ról). [statuses] to wartości `status[]`.
  Future<MemberPage> roomMembers(
    String rid,
    RoomType type, {
    String filter = '',
    List<String> statuses = const [],
    int offset = 0,
    int count = 50,
  });

  /// `channels|groups.addOwner|removeOwner|addModerator|removeModerator|addLeader|removeLeader`.
  Future<void> setRoomRole(
    String rid,
    RoomType type,
    String userId,
    RoomRole role, {
    required bool granted,
  });

  /// `channels.invite` albo `groups.invite`.
  Future<void> inviteToRoom(String rid, RoomType type, String userId);

  /// `channels.kick` albo `groups.kick`.
  Future<void> kickFromRoom(String rid, RoomType type, String userId);

  /// `channels|groups|im.files`, od najnowszego.
  Future<FilePage> roomFiles(
    String rid,
    RoomType type, {
    String? typeGroup,
    String? name,
    int offset = 0,
    int count = 50,
  });

  /// `rooms.saveNotification`.
  Future<void> saveRoomNotifications(
    String rid,
    RoomNotificationSettings settings,
  );
}
