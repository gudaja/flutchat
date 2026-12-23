import 'package:rc_core/src/cancellation.dart';
import 'package:rc_core/src/contracts/threads.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/account_access.dart';
import 'package:rc_core/src/models/directory.dart';
import 'package:rc_core/src/models/media.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/profile.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/server.dart';
import 'package:rc_core/src/models/session.dart';
import 'package:rc_core/src/models/user.dart';
import 'package:rc_core/src/two_factor.dart';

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

  // --- Dostęp do konta (zadanie f5-profil) ------------------------------------------------

  /// Zasady haseł (`pw.getPolicy`).
  Future<PasswordPolicy> passwordPolicy(Uri baseUrl);

  /// Zakłada konto (`users.register`). Nie loguje: serwer nie zwraca tokenu. Odmowy bez kodu
  /// (zajęta nazwa albo adres) mają tekst z [RegistrationMessages] w komunikacie wyjątku.
  Future<RegisteredUser> register(Uri baseUrl, RegistrationRequest request);

  /// Prośba o link do resetu hasła (`users.forgotPassword`). Serwer odpowiada tak samo dla
  /// adresu istniejącego i nieistniejącego. Wyłączony reset: [RcApiException] z tekstem
  /// [RegistrationMessages.resetDisabled].
  Future<void> forgotPassword(Uri baseUrl, String email);

  /// Czy token zaproszenia jest ważny (`validateInviteToken`). Nieznany, wygasły albo
  /// wykorzystany token to fałsz, nie wyjątek.
  Future<bool> validateInviteToken(Uri baseUrl, String token);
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
  ///
  /// [count] to zwykły rozmiar strony. Gdy kursor serwera nie umie przejść dalej bez gubienia
  /// zmian (grupa o jednym czasie większa niż strona), strona zawiera wszystkie pozostałe zmiany,
  /// a `next` jest null. `next` null zawsze znaczy koniec.
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  });

  /// Usunięte wiadomości, rosnąco po czasie usunięcia. Strona może być większa niż [count]
  /// (jak w [updatedMessages]); `next` null znaczy koniec.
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
  /// [cancel] przerywa zapytanie (np. nieaktualne po kolejnej literze).
  Future<({List<UserRef> users, List<Room> rooms})> spotlight(
    String query, {
    RcCancelToken? cancel,
  });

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

  /// Dyskusje pokoju [rid] (`rooms.getDiscussions`), także te, do których nie należę.
  /// Bez szukania: serwer 9.1 pomija parametr `text`.
  Future<DiscussionPage> discussions(
    String rid, {
    int count = 25,
    int offset = 0,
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

  // --- Profil, 2FA, katalog i zaproszenia (zadanie f5-profil) ------------------------------
  //
  // [TwoFactorCode] idzie nagłówkami `x-2fa-code`/`x-2fa-method`. Bez niego operacja wrażliwa
  // kończy się [RcTwoFactorRequiredException] z metodą, o którą prosi serwer; wtedy powtórz
  // ją z kodem. Przeglądarka z innej domeny nagłówków nie wyśle (CORS serwera).

  /// Profil zalogowanego użytkownika (`me`).
  Future<UserProfile> profile();

  /// `users.updateOwnBasicInfo`; zwraca profil po zmianie.
  ///
  /// Kod każdej metody (SHA-256 hasła, TOTP, e-mail) idzie w polu `currentPassword` ciała:
  /// serwer sprawdza go pierwszą włączoną metodą użytkownika (TOTP, potem e-mail), a bez nich
  /// hasłem, czyli metodą, o którą prosił. Dzięki temu działa także w przeglądarce.
  Future<UserProfile> updateProfile(
    ProfileChange change, {
    TwoFactorCode? twoFactor,
  });

  /// `users.checkUsernameAvailability`: czy nazwa jest wolna (własna obecna też). Serwer nie
  /// sprawdza tu wzorca `UTF8_User_Names_Validation` (patrz [ProfileRules.usernameMatches]);
  /// nazwa zablokowana: [RcApiException] [ProfileErrorCodes.blockedUsername].
  Future<bool> usernameAvailable(String username);

  /// Własny awatar z pliku (`users.setAvatar`, pole `image`). [read] i [length] jak w
  /// [uploadMedia].
  Future<void> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  });

  /// Własny awatar z adresu: pobiera go serwer, który odrzuca adresy wewnętrzne i nie-obrazy
  /// ([ProfileErrorCodes.invalidAvatarUrl]).
  Future<void> setAvatarFromUrl(Uri url);

  /// Przywraca domyślny awatar (`users.resetAvatar`).
  Future<void> resetAvatar();

  /// Pierwszy krok włączenia TOTP (`users.enableTotp`): nowy sekret przy każdym wywołaniu.
  Future<TotpSetup> enableTotp({TwoFactorCode? twoFactor});

  /// Potwierdza TOTP kodem z aplikacji (`users.validateTotp`) i zwraca kody zapasowe. Serwer
  /// wylogowuje wtedy wszystkie inne sesje użytkownika. Zły kod: [RcApiException]
  /// [ProfileErrorCodes.invalidTotp].
  Future<List<String>> verifyTotp(String code, {TwoFactorCode? twoFactor});

  /// Wyłącza TOTP kodem z aplikacji albo kodem zapasowym (`users.disableTotp`). Fałsz: zły kod.
  Future<bool> disableTotp(String code);

  /// Nowe kody zapasowe w miejsce starych (`users.regenerateTotpCodes`). Zły kod:
  /// [RcApiException] [ProfileErrorCodes.invalidTotp].
  Future<List<String>> regenerateBackupCodes(String code);

  /// Ile kodów zapasowych zostało (`users.totpCodesRemaining`).
  Future<int> backupCodesRemaining();

  /// Włącza kody 2FA e-mailem (`users.2fa.enableEmail`). Wymaga potwierdzonego adresu
  /// ([ProfileErrorCodes.invalidUser]); serwer wylogowuje inne sesje.
  Future<void> enableEmailTwoFactor();

  /// Wyłącza kody e-mailem (`users.2fa.disableEmail`); zawsze żąda drugiego składnika.
  Future<void> disableEmailTwoFactor({TwoFactorCode? twoFactor});

  /// Strona katalogu (`directory`). `count` przycinany do 1…100. Bez uprawnień do rodzaju
  /// (np. `view-outside-room` dla użytkowników) serwer odpowiada 400 bez kodu.
  Future<DirectoryPage> directory(
    DirectoryType type, {
    String text = '',
    DirectorySort sort = DirectorySort.byName,
    int offset = 0,
    int count = 25,
  });

  /// Zaproszenie do pokoju (`findOrCreateInvite`): istniejące o tych samych ustawieniach albo
  /// nowe. [days] z [inviteDays], [maxUses] z [inviteMaxUses]. Bez uprawnienia
  /// `create-invite-links`: [RcForbiddenException].
  Future<Invite> createInvite(String rid, {int days = 1, int maxUses = 0});

  /// Dołącza do pokoju z zaproszenia (`useInviteToken`); powtórzenie jest bezpieczne.
  Future<InviteRoom> useInvite(String token);
}
