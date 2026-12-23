// --- Szyfrowanie end-to-end (zadanie f6-e2ee) ----------------------------------------------
//
// Osobny kontrakt (a nie część [RcRestApi]), żeby atrapy REST w innych pakietach nie musiały go
// znać. `DioRestApi` implementuje oba. Endpointy: research/05 §1.5, §1.7, §1.8.

import 'package:rc_core/src/cancellation.dart';
import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/e2e.dart';
import 'package:rc_core/src/models/media.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/two_factor.dart';

/// Operacje E2EE zalogowanego użytkownika. Rzuca wyłącznie [RcException].
///
/// Serwer niczego nie odszyfrowuje: przechowuje klucze zaszyfrowane po stronie klienta,
/// kolejkę oczekujących na klucz i szyfrogramy wiadomości.
abstract interface class RcE2eApi {
  /// Id zalogowanego użytkownika.
  String get userId;

  /// `e2e.fetchMyKeys`.
  Future<E2eUserKeys> fetchMyKeys();

  /// `e2e.setUserPublicAndPrivateKeys`. Bez [force], gdy klucze już są: [RcApiException]
  /// [E2eErrorCodes.keysAlreadySet].
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  });

  /// `e2e.requestSubscriptionKeys`: prosi członków pokoi z kluczem o klucze dla mnie.
  Future<void> requestSubscriptionKeys();

  /// `e2e.setRoomKeyID`: atomowe „kto pierwszy, ten tworzy klucz”. Fałsz, gdy pokój ma już
  /// klucz (ktoś wygrał wyścig).
  Future<bool> setRoomKeyId(String rid, String keyId);

  /// `e2e.updateGroupKey`: dla siebie zapis `E2EKey`, dla innego `E2ESuggestedKey`.
  Future<void> updateGroupKey({
    required String rid,
    required String userId,
    required String key,
  });

  /// `e2e.getUsersOfRoomWithoutKey`: członkowie z kluczem publicznym, bez klucza pokoju.
  Future<List<E2eUserPublicKey>> usersOfRoomWithoutKey(String rid);

  /// `e2e.fetchUsersWaitingForGroupKey`: oczekujący w podanych pokojach (najwyżej 10).
  Future<Map<String, List<E2eUserPublicKey>>> usersWaitingForGroupKey(
    List<String> roomIds,
  );

  /// `e2e.provideUsersSuggestedGroupKeys`.
  Future<void> provideSuggestedGroupKeys(
    Map<String, List<E2eSuggestedGroupKey>> keys,
  );

  /// `e2e.acceptSuggestedGroupKey`.
  Future<void> acceptSuggestedGroupKey(String rid);

  /// `e2e.rejectSuggestedGroupKey`: serwer wraca mnie do kolejki oczekujących.
  Future<void> rejectSuggestedGroupKey(String rid);

  /// `e2e.resetRoomKey`: nowy klucz pokoju ([e2eKey] zaszyfrowany moim kluczem). Bez
  /// uprawnienia `toggle-room-e2e-encryption`: [RcForbiddenException].
  Future<void> resetRoomKey({
    required String rid,
    required String e2eKey,
    required String e2eKeyId,
  });

  /// `users.resetE2EKey` dla siebie. Serwer kasuje klucze i **wylogowuje wszystkie sesje**.
  /// Zwykle żąda potwierdzenia hasłem ([RcTwoFactorRequiredException]).
  Future<void> resetOwnKeys({TwoFactorCode? twoFactor});

  /// Pola E2EE pokoju (`rooms.info`).
  Future<E2eRoomInfo> roomInfo(String rid);

  /// Pola E2EE mojej subskrypcji (`subscriptions.getOne`); null, gdy nie należę do pokoju.
  Future<E2eSubscriptionKeys?> subscriptionKeys(String rid);

  /// `rooms.saveRoomSettings` z samym `encrypted`.
  Future<void> setRoomEncrypted(String rid, {required bool encrypted});

  /// Surowa wiadomość (`chat.getMessage`), np. cytowana; null, gdy nie istnieje.
  Future<Json?> rawMessage(String id);

  /// Wysyła wiadomość szyfrowaną (`chat.sendMessage` z `msg: ""`, `t: "e2e"`,
  /// `e2e: "pending"`). Powtórzenie z tym samym [id] jest bezpieczne jak w
  /// [RcRestApi.sendMessage]. Zwraca surową wiadomość z serwera.
  Future<Json> sendEncryptedMessage({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  });

  /// Edycja wiadomości szyfrowanej (`chat.update` z `content`).
  Future<void> updateEncryptedMessage({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  });

  /// `rooms.media/<rid>` z zaszyfrowanym plikiem i zaszyfrowanymi metadanymi w polu `content`.
  /// [read] i [length] jak w [RcRestApi.uploadMedia].
  Future<UploadedFile> uploadEncryptedMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    required E2eEncryptedContent content,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  });

  /// `rooms.mediaConfirm/<rid>/<fileId>` z `t: "e2e"`, `msg: ""`, [content] (wiadomość z
  /// załącznikiem) i [fileContent] (metadane pliku). Nie jest bezpieczne do powtórzenia, jak
  /// [RcRestApi.confirmMedia]. Zwraca surową wiadomość.
  Future<Json> confirmEncryptedMedia(
    String rid,
    String fileId, {
    required E2eEncryptedContent content,
    required E2eEncryptedContent fileContent,
    String? threadId,
  });
}

// --- Podłączenie do synchronizacji (f8-e2ee-synchronizacja) ---

/// Część połączenia na żywo potrzebna E2EE. Osobny kontrakt (a nie część `RcRealtime`), żeby
/// atrapy połączenia w innych pakietach nie musiały go znać.
abstract interface class RcE2eRealtime {
  /// Prosi pozostałych członków pokoju o klucz [keyId] (metoda `stream-notify-room-users`,
  /// zdarzenie `<rid>/e2ekeyRequest`). Bez połączenia nic nie robi.
  Future<void> requestE2eKey(String rid, String keyId);
}

/// Przetwarza wiadomości przed oddaniem ich wywołującemu (np. odszyfrowuje E2EE). Musi zwrócić
/// listę tej samej długości i w tej samej kolejności i nie może rzucać.
typedef MessagesTransform = Future<List<Message>> Function(
  List<Message> messages,
);

/// Przetwarza pliki pokoju [rid] przed oddaniem ich wywołującemu (np. odszyfrowuje metadane
/// plików E2EE). Ta sama długość i kolejność; nie może rzucać.
typedef RoomFilesTransform = Future<List<RoomFile>> Function(
  String rid,
  List<RoomFile> files,
);
