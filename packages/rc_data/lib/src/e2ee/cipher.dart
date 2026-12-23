import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/rc_e2ee.dart' as e2ee show attachQuotes;

/// Szyfrowanie end-to-end konta, tak jak widzi je synchronizacja.
///
/// Implementacja produkcyjna to [E2eClientCipher] (na `E2eClient` z `rc_e2ee`); bez E2EE
/// konto używa [NoMessageCipher]. Testy mogą podać własną.
abstract interface class MessageCipher {
  /// Pola E2EE pokoju (po każdej zapisanej zmianie pokoju).
  void updateRoom(E2eRoomInfo room);

  /// Pola E2EE mojej subskrypcji (po każdej zapisanej zmianie subskrypcji).
  void updateSubscription(E2eSubscriptionKeys keys);

  /// Pokój zniknął z konta.
  void removeRoom(String rid);

  /// Inny członek prosi o klucz pokoju (`E2eKeyRequested`).
  void keyRequested(String rid, String keyId);

  /// Odszyfrowuje surową wiadomość; nigdy nie rzuca.
  Future<E2eDecryption> decryptMessage(Json raw);

  /// Dokleja cytaty do odszyfrowanej wiadomości (serwer nie widzi linków w szyfrogramie).
  /// Nigdy nie rzuca: błędy pomija.
  Future<Json> attachQuotes(Json decrypted);

  /// Decyzja i treść dla tekstu wysyłanego do pokoju [rid].
  Future<E2eOutgoing> prepareText(
    String rid,
    String text, {
    List<Json>? attachments,
  });

  /// `chat.sendMessage` z szyfrogramem; zwraca surową wiadomość z serwera.
  Future<Json> sendEncrypted({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  });

  /// `chat.update` z szyfrogramem.
  Future<void> updateEncrypted({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  });

  /// Użytkownik zgodził się pisać jawnie w pokoju, który przestał być szyfrowany.
  void allowPlaintext(String rid);

  /// Klucze się zmieniły: id pokoju albo null (wszystkie pokoje, np. klucze użytkownika
  /// stały się gotowe). Wtedy warto ponowić odszyfrowanie i zablokowane wysyłki.
  Stream<String?> get changes;

  /// Wylogowanie: usuwa klucze z urządzenia.
  Future<void> forgetKeys();

  Future<void> close();
}

/// Konto bez E2EE (np. testy albo aplikacja bez klienta E2EE). Wiadomości szyfrowane są
/// nieodszyfrowane ([E2eFailureReason.notReady]), a w pokoju zapisanym jako szyfrowany nic nie
/// idzie jawnie.
class NoMessageCipher implements MessageCipher {
  NoMessageCipher();

  final _encrypted = <String>{};

  @override
  void updateRoom(E2eRoomInfo room) {
    if (room.encrypted) {
      _encrypted.add(room.rid);
    } else {
      _encrypted.remove(room.rid);
    }
  }

  @override
  void updateSubscription(E2eSubscriptionKeys keys) {}

  @override
  void removeRoom(String rid) => _encrypted.remove(rid);

  @override
  void keyRequested(String rid, String keyId) {}

  @override
  Future<E2eDecryption> decryptMessage(Json raw) async {
    final type = raw['t'];
    if (type != 'e2e' && type != 'message_pinned_e2e') {
      return E2eNotEncrypted(raw);
    }
    if (type == 'message_pinned_e2e') {
      final attachments = raw['attachments'];
      return E2eUndecryptable({
        ...raw,
        'attachments': [
          if (attachments case [final Json first, ...])
            {...first, 'text': ''}..remove('content'),
        ],
      }, E2eFailureReason.notReady);
    }
    // Jak `undecryptableMessage` w rc_e2ee: bez treści z jawnej części serwera.
    const serverContent = ['md', 'urls', 'file', 'files', 'blocks'];
    return E2eUndecryptable(
      {...raw, 'msg': '', 'attachments': const <Object?>[]}
        ..removeWhere((key, _) => serverContent.contains(key)),
      E2eFailureReason.notReady,
    );
  }

  @override
  Future<Json> attachQuotes(Json decrypted) async => decrypted;

  @override
  Future<E2eOutgoing> prepareText(
    String rid,
    String text, {
    List<Json>? attachments,
  }) async => _encrypted.contains(rid)
      ? const E2eSendBlocked(E2eBlockReason.notReady)
      : const E2eSendPlain();

  @override
  Future<Json> sendEncrypted({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  }) => throw const RcE2eBlockedException(E2eSendBlockReason.notReady);

  @override
  Future<void> updateEncrypted({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  }) => throw const RcE2eBlockedException(E2eSendBlockReason.notReady);

  @override
  void allowPlaintext(String rid) {}

  @override
  Stream<String?> get changes => const Stream.empty();

  @override
  Future<void> forgetKeys() async {}

  @override
  Future<void> close() async {}
}

/// [MessageCipher] na kliencie E2EE z `rc_e2ee`.
///
/// `api` wysyła szyfrogramy (`DioRestApi` w aplikacji). `siteUrl` to adres serwera do
/// rozpoznawania cytatów (linki `?msg=`), `useRealName` i `quoteChainLimit` jak ustawienia
/// serwera `UI_Use_Real_Name` i `Message_QuoteChainLimit`.
class E2eClientCipher implements MessageCipher {
  E2eClientCipher(
    this.client, {
    required this._api,
    required this._siteUrl,
    bool Function()? useRealName,
    int Function()? quoteChainLimit,
    this._avatarUrl,
  }) : _useRealName = useRealName ?? (() => false),
       _quoteChainLimit = quoteChainLimit ?? (() => 2) {
    _subscriptions = [
      client.retries.listen((event) => _emit(event.rid)),
      client.roomStates.listen((change) {
        if (change.state == E2eRoomState.ready) _emit(change.rid);
      }),
      client.states.listen((state) {
        if (state == E2eState.ready ||
            state == E2eState.savePassword ||
            state == E2eState.disabled) {
          _emit(null);
        }
      }),
    ];
  }

  final E2eClient client;
  final RcE2eApi _api;
  final Uri _siteUrl;
  final bool Function() _useRealName;
  final int Function() _quoteChainLimit;
  final String Function(String username)? _avatarUrl;
  final _changes = StreamController<String?>.broadcast();
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// Pokoje zapisane jako szyfrowane: zanim klient E2EE wystartuje (stan `notStarted`, np.
  /// po restarcie bez sieci) i po jego zatrzymaniu, w takim pokoju nic nie idzie jawnie.
  final _encrypted = <String>{};

  void _emit(String? rid) {
    if (!_changes.isClosed) _changes.add(rid);
  }

  @override
  void updateRoom(E2eRoomInfo room) {
    if (room.encrypted) {
      _encrypted.add(room.rid);
    } else {
      _encrypted.remove(room.rid);
    }
    client.updateRoom(room);
  }

  @override
  void updateSubscription(E2eSubscriptionKeys keys) =>
      client.updateSubscription(keys);

  @override
  void removeRoom(String rid) {
    _encrypted.remove(rid);
    client.removeRoom(rid);
  }

  @override
  void keyRequested(String rid, String keyId) =>
      unawaited(client.onKeyRequest(rid, keyId).catchError((Object _) {}));

  @override
  Future<E2eDecryption> decryptMessage(Json raw) => client.decryptMessage(raw);

  @override
  Future<Json> attachQuotes(Json decrypted) async {
    try {
      return await e2ee.attachQuotes(
        client,
        decrypted,
        siteUrl: _siteUrl,
        useRealName: _useRealName(),
        chainLimit: _quoteChainLimit(),
        avatarUrl: _avatarUrl,
      );
    } on Object {
      return decrypted;
    }
  }

  @override
  Future<E2eOutgoing> prepareText(
    String rid,
    String text, {
    List<Json>? attachments,
  }) async {
    // Klient nie działa z powodu po stronie aplikacji: jeszcze nie wystartował albo został
    // zatrzymany (odrzucony token) przy serwerze z E2EE. Serwer bez E2EE (`disabled` bez
    // `E2E_Enable`) dostaje decyzję klienta.
    final stopped =
        client.state == E2eState.notStarted ||
        (client.state == E2eState.disabled && client.settings.enabled);
    if (stopped && _encrypted.contains(rid)) {
      return const E2eSendBlocked(E2eBlockReason.notReady);
    }
    return client.prepareText(rid, text, attachments: attachments);
  }

  @override
  Future<Json> sendEncrypted({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  }) => _api.sendEncryptedMessage(
    id: id,
    rid: rid,
    content: content,
    mentions: mentions,
    threadId: threadId,
    showInChannel: showInChannel,
  );

  @override
  Future<void> updateEncrypted({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  }) => _api.updateEncryptedMessage(
    rid: rid,
    id: id,
    content: content,
    mentions: mentions,
  );

  @override
  void allowPlaintext(String rid) => client.allowPlaintext(rid);

  @override
  Stream<String?> get changes => _changes.stream;

  @override
  Future<void> forgetKeys() => client.stop();

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _changes.close();
  }
}

/// Powód blokady wysyłki z klienta E2EE w postaci modelu (`Message.sendBlock`,
/// `RcE2eBlockedException`).
E2eSendBlockReason sendBlockReason(E2eBlockReason reason) => switch (reason) {
  E2eBlockReason.unknownRoom => E2eSendBlockReason.unknownRoom,
  E2eBlockReason.notReady => E2eSendBlockReason.notReady,
  E2eBlockReason.waitingForKey => E2eSendBlockReason.waitingForKey,
  E2eBlockReason.filesDisabled => E2eSendBlockReason.filesDisabled,
  E2eBlockReason.encryptionDisabled => E2eSendBlockReason.encryptionDisabled,
};
