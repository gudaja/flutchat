import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/e2ee/cipher.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Wiadomości szyfrowane end-to-end przed zapisem i pokazaniem.
///
/// [process] odszyfrowuje wiadomości prosto z serwera ([Message.needsDecryption]) i ustawia im
/// [Message.e2e]. Zwykłe wiadomości wracają bez żadnej pracy (ta sama lista). Szyfrogram
/// zostaje w [Message.e2eContent]: nieodszyfrowaną da się ponowić, a ta sama treść z serwera
/// (np. po reakcji) nie jest odszyfrowywana drugi raz (pamięć ostatnich [cacheSize]).
///
/// Służy też jako [MessagesTransform] klienta REST, więc listy (przypięte, gwiazdki,
/// wzmianki, wyszukiwanie, wątki) i pojedyncze wiadomości są odszyfrowane tak samo.
class E2eMessages {
  E2eMessages(this.cipher, {this.cacheSize = 2000, this.onError});

  final MessageCipher cipher;
  final int cacheSize;
  final void Function(Object error, StackTrace stackTrace)? onError;
  final _cache = <String, Message>{};
  final _encrypted = <String, bool>{};
  final _roomChanges = StreamController<String>.broadcast();

  /// Ta sama długość i kolejność; nigdy nie rzuca.
  Future<List<Message>> process(List<Message> messages) async {
    if (!messages.any((m) => m.needsDecryption)) return messages;
    return Future.wait([
      for (final m in messages)
        if (m.needsDecryption) _one(m) else Future<Message>.value(m),
    ]);
  }

  /// Jeszcze raz odszyfrowuje zapisaną wiadomość (np. po otrzymaniu klucza).
  Future<Message> reprocess(Message stored) => _one(stored.copyWith(e2e: null));

  /// Ostatnia wiadomość pokoju (podgląd na liście pokoi), bez cytatów.
  Future<Room> processRoom(Room room) async {
    final last = room.lastMessage;
    if (last == null || !last.needsDecryption) return room;
    return room.copyWith(lastMessage: await _one(last, quotes: false));
  }

  /// Ostatnia wiadomość zapisanego pokoju jeszcze raz.
  Future<Room> reprocessRoom(Room room) async {
    final last = room.lastMessage;
    if (last == null) return room;
    return processRoom(room.copyWith(lastMessage: last.copyWith(e2e: null)));
  }

  /// Pola E2EE zapisanego pokoju dla klienta E2EE.
  void roomStored(Room room) {
    final before = _encrypted[room.id];
    _encrypted[room.id] = room.encrypted;
    cipher.updateRoom(roomInfo(room));
    if (before != null && before != room.encrypted && !_roomChanges.isClosed) {
      _roomChanges.add(room.id);
    }
  }

  /// Pokoje, które włączyły albo wyłączyły szyfrowanie (po zapisie): wiadomości czekające
  /// w kolejce trzeba wtedy ocenić jeszcze raz.
  Stream<String> get encryptionChanges => _roomChanges.stream;

  /// Pola E2EE zapisanej subskrypcji dla klienta E2EE.
  void subscriptionStored(Subscription sub) =>
      cipher.updateSubscription(subscriptionKeys(sub));

  void roomRemoved(String rid) {
    _encrypted.remove(rid);
    cipher.removeRoom(rid);
  }

  Future<void> close() => _roomChanges.close();

  static E2eRoomInfo roomInfo(Room room) => E2eRoomInfo(
    rid: room.id,
    type: room.type,
    encrypted: room.encrypted,
    e2eKeyId: room.e2eKeyId == null || room.e2eKeyId!.isEmpty
        ? null
        : room.e2eKeyId,
    usersWaitingForKeys: [
      for (final item in room.usersWaitingForE2eKeys)
        if (item['userId'] case final String id when id.isNotEmpty)
          E2eWaitingUser(userId: id, ts: parseRcDate(item['ts'])),
    ],
  );

  static E2eSubscriptionKeys subscriptionKeys(Subscription sub) =>
      E2eSubscriptionKeys(
        rid: sub.rid,
        e2eKey: _nonEmpty(sub.e2eKey),
        suggestedKey: _nonEmpty(sub.e2eSuggestedKey),
        oldRoomKeys: [
          for (final item in sub.oldRoomKeys) ?E2eOldRoomKey.fromJson(item),
        ],
        suggestedOldRoomKeys: [
          for (final item in sub.suggestedOldRoomKeys)
            ?E2eOldRoomKey.fromJson(item),
        ],
      );

  static String? _nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;

  Future<Message> _one(Message m, {bool quotes = true}) async {
    final key = _cacheKey(m);
    final cached = key == null ? null : _cache.remove(key);
    if (key != null && cached != null) {
      _cache[key] = cached;
      return m.copyWith(
        text: cached.text,
        attachments: cached.attachments,
        files: cached.files,
        md: null,
        urls: const [],
        blocks: null,
        e2e: E2eMessageState.encrypted,
      );
    }
    try {
      final result = await cipher.decryptMessage(m.toJson());
      switch (result) {
        case E2eNotEncrypted():
          return m;
        case E2eDecrypted(:final message):
          var json = message;
          final mayQuote = _mayQuote(json);
          if (quotes && mayQuote) {
            json = await cipher.attachQuotes(json);
          }
          final out = _restore(
            Message.fromJson(json),
            m,
          ).copyWith(e2e: E2eMessageState.encrypted);
          // Podgląd bez cytatów nie może zastąpić w pamięci pełnej wiadomości.
          if (key != null && (quotes || !mayQuote)) _remember(key, out);
          return out;
        case E2eUndecryptable(:final message, :final reason):
          return _restore(
            Message.fromJson(message),
            m,
          ).copyWith(e2e: stateOf(reason));
      }
    } on Object catch (error, stackTrace) {
      onError?.call(error, stackTrace);
      return m.copyWith(
        text: '',
        attachments: const [],
        files: const [],
        md: null,
        urls: const [],
        blocks: null,
        e2e: E2eMessageState.corrupted,
      );
    }
  }

  /// Stan wysyłki i szyfrogramy z wiadomości przed odszyfrowaniem.
  static Message _restore(Message out, Message original) {
    var attachments = out.attachments;
    if (original.systemType == 'message_pinned_e2e' &&
        attachments.isNotEmpty &&
        original.attachments.isNotEmpty) {
      attachments = [
        attachments.first.copyWith(
          e2eContent: original.attachments.first.e2eContent,
        ),
        ...attachments.skip(1),
      ];
    }
    return out.copyWith(
      delivery: original.delivery,
      e2eContent: original.e2eContent,
      attachments: attachments,
    );
  }

  static E2eMessageState stateOf(E2eFailureReason reason) => switch (reason) {
    E2eFailureReason.notReady => E2eMessageState.notReady,
    E2eFailureReason.waitingForKey => E2eMessageState.waitingForKey,
    E2eFailureReason.unknownKey => E2eMessageState.unknownKey,
    E2eFailureReason.corrupted => E2eMessageState.corrupted,
    E2eFailureReason.unsupported => E2eMessageState.unsupported,
  };

  /// Link do wiadomości na tym serwerze może być cytatem (`?msg=`).
  static bool _mayQuote(Json json) => switch (json['msg']) {
    final String text => text.contains('msg='),
    _ => false,
  };

  /// Id i szyfrogram: ta sama para to ta sama treść. Null, gdy nie ma szyfrogramu.
  static String? _cacheKey(Message m) {
    final content = m.systemType == 'message_pinned_e2e'
        ? (m.attachments.isEmpty ? null : m.attachments.first.e2eContent)
        : m.e2eContent;
    final ciphertext = switch (content?['ciphertext']) {
      final String text when text.isNotEmpty => text,
      _ => content == null && m.text.isNotEmpty ? m.text : null,
    };
    return ciphertext == null
        ? null
        : '${m.id}|${m.systemType}|${content?['iv']}|$ciphertext';
  }

  void _remember(String key, Message message) {
    _cache[key] = message;
    while (_cache.length > cacheSize) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Zapomina odszyfrowane treści (wylogowanie).
  void forget() {
    _cache.clear();
    _encrypted.clear();
  }
}
