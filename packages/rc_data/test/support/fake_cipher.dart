import 'dart:async';
import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

import 'fake_server.dart';

/// Szyfrowanie w atrapie: bajty JSON-a XOR 0x5A w base64. Szyfrogram nie zawiera jawnego
/// tekstu, więc testy mogą szukać treści w ruchu do serwera.
Json fakeEncrypt(String keyId, Json payload, {int n = 0}) {
  final bytes = utf8.encode(jsonEncode(payload));
  return E2eEncryptedContent(
    algorithm: E2eEncryptedContent.v2,
    kid: keyId,
    iv: 'iv$n',
    ciphertext: base64.encode([for (final b in bytes) b ^ 0x5a]),
  ).toJson();
}

Json? _fakeDecrypt(String ciphertext) {
  try {
    final bytes = base64.decode(ciphertext);
    return jsonDecode(utf8.decode([for (final b in bytes) b ^ 0x5a])) as Json;
  } on Object {
    return null;
  }
}

/// [MessageCipher] bez kryptografii, z kluczami pokoi ustawianymi przez test. Zachowuje się
/// jak `E2eClient` tam, gdzie to ważne dla synchronizacji: powody nieodszyfrowania, decyzje
/// wysyłki (z blokadą po wyłączeniu szyfrowania w trakcie sesji) i zdarzenia zmiany kluczy.
class FakeCipher implements MessageCipher {
  FakeCipher(this.server, {this.ready = true});

  final FakeServer server;

  /// Klucze użytkownika gotowe.
  bool ready;

  /// Bieżący klucz pokoju (id) i stare klucze.
  final keys = <String, String>{};
  final oldKeys = <String, Set<String>>{};
  final rooms = <String, E2eRoomInfo>{};
  final subscriptions = <String, E2eSubscriptionKeys>{};
  final keyRequests = <(String, String)>[];
  final quoted = <String>[];
  final _dropped = <String>{};
  final _changes = StreamController<String?>.broadcast();
  int _iv = 0;
  int forgotten = 0;
  int decryptions = 0;

  /// Pokój dostaje klucz (np. od innego członka).
  void giveKey(String rid, [String keyId = 'k1']) {
    keys[rid] = keyId;
    _changes.add(rid);
  }

  /// Klucze użytkownika stały się gotowe (np. po haśle E2E).
  void becomeReady() {
    ready = true;
    _changes.add(null);
  }

  Json encryptFor(String rid, String text) =>
      fakeEncrypt(keys[rid]!, {'msg': text}, n: ++_iv);

  @override
  void updateRoom(E2eRoomInfo room) {
    final before = rooms[room.rid];
    if (room.encrypted) {
      _dropped.remove(room.rid);
    } else if (before != null && before.encrypted) {
      _dropped.add(room.rid);
    }
    rooms[room.rid] = room;
  }

  @override
  void updateSubscription(E2eSubscriptionKeys keys) =>
      subscriptions[keys.rid] = keys;

  @override
  void removeRoom(String rid) {
    rooms.remove(rid);
    subscriptions.remove(rid);
  }

  @override
  void keyRequested(String rid, String keyId) => keyRequests.add((rid, keyId));

  static const _contentFields = [
    'msg',
    'attachments',
    'md',
    'urls',
    'file',
    'files',
    'blocks',
  ];

  Json _envelope(Json raw) =>
      {...raw}..removeWhere((k, _) => _contentFields.contains(k));

  @override
  Future<E2eDecryption> decryptMessage(Json raw) async {
    final type = raw['t'];
    if (type == 'message_pinned_e2e') return _pinned(raw);
    if (type != 'e2e') return E2eNotEncrypted(raw);
    E2eUndecryptable fail(E2eFailureReason reason) => E2eUndecryptable({
      ..._envelope(raw),
      'msg': '',
      'attachments': const <Object?>[],
    }, reason);
    final result = _payload(raw['rid']! as String, raw['content']);
    return switch (result) {
      final Json payload => E2eDecrypted(
        {
          ..._envelope(raw),
          'attachments': const <Object?>[],
          'msg': payload['msg'] ?? '',
          if (payload['attachments'] case final List<Object?> list)
            'attachments': list,
        }..remove('content'),
      ),
      final E2eFailureReason reason => fail(reason),
      _ => fail(E2eFailureReason.corrupted),
    };
  }

  /// Treść albo powód nieodszyfrowania.
  Object _payload(String rid, Object? content) {
    decryptions++;
    if (!ready) return E2eFailureReason.notReady;
    final parsed = E2eEncryptedContent.fromJson(content);
    if (parsed == null) return E2eFailureReason.corrupted;
    final key = keys[rid];
    if (key == null) return E2eFailureReason.waitingForKey;
    if (parsed.kid != key && !(oldKeys[rid]?.contains(parsed.kid) ?? false)) {
      return E2eFailureReason.unknownKey;
    }
    return _fakeDecrypt(parsed.ciphertext) ?? E2eFailureReason.corrupted;
  }

  E2eDecryption _pinned(Json raw) {
    final attachments = raw['attachments'];
    if (attachments is! List<Object?> ||
        attachments.isEmpty ||
        attachments.first is! Json) {
      return E2eNotEncrypted(raw);
    }
    final first = attachments.first! as Json;
    final result = _payload(raw['rid']! as String, first['content']);
    final text = result is Json ? result['msg'] ?? '' : '';
    final message = {
      ...raw,
      'attachments': [
        {...first, 'text': text}..remove('content'),
        ...attachments.skip(1),
      ],
    };
    return result is E2eFailureReason
        ? E2eUndecryptable(message, result)
        : E2eDecrypted(message);
  }

  @override
  Future<Json> attachQuotes(Json decrypted) async {
    quoted.add(decrypted['_id']! as String);
    return {
      ...decrypted,
      'attachments': [
        ...?decrypted['attachments'] as List<Object?>?,
        {'message_link': 'https://chat.example/group/x?msg=q', 'text': 'cytat'},
      ],
    };
  }

  @override
  Future<E2eOutgoing> prepareText(
    String rid,
    String text, {
    List<Json>? attachments,
  }) async {
    final room = rooms[rid];
    if (room == null) return const E2eSendBlocked(E2eBlockReason.unknownRoom);
    if (!room.encrypted) {
      return _dropped.contains(rid)
          ? const E2eSendBlocked(E2eBlockReason.encryptionDisabled)
          : const E2eSendPlain();
    }
    if (!ready) return const E2eSendBlocked(E2eBlockReason.notReady);
    final key = keys[rid];
    if (key == null) return const E2eSendBlocked(E2eBlockReason.waitingForKey);
    final content = fakeEncrypt(key, {
      'msg': text,
      'attachments': ?attachments,
    }, n: ++_iv);
    return E2eSendEncrypted(
      E2eEncryptedContent.fromJson(content)!,
      const E2eMentions(),
    );
  }

  @override
  Future<Json> sendEncrypted({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  }) async {
    server.calls.add('sendEncrypted $rid ${jsonEncode(content.toJson())}');
    await Future<void>.delayed(Duration.zero);
    final failures = server.failures['sendEncrypted'];
    if (failures != null && failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (!failure.afterApply) throw failure.error;
      server.postEncrypted(
        rid,
        content.toJson(),
        author: meRef,
        id: id,
        threadId: threadId,
        showInChannel: showInChannel,
      );
      throw failure.error;
    }
    if (server.messages.containsKey(id)) {
      throw const RcApiException('duplikat', statusCode: 400);
    }
    return server
        .postEncrypted(
          rid,
          content.toJson(),
          author: meRef,
          id: id,
          threadId: threadId,
          showInChannel: showInChannel,
        )
        .toJson();
  }

  @override
  Future<void> updateEncrypted({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  }) async {
    server.calls.add('updateEncrypted $id ${jsonEncode(content.toJson())}');
    server.editEncrypted(id, content.toJson());
  }

  final allowed = <String>[];

  @override
  void allowPlaintext(String rid) {
    allowed.add(rid);
    _dropped.remove(rid);
  }

  @override
  Stream<String?> get changes => _changes.stream;

  @override
  Future<void> forgetKeys() async {
    forgotten++;
    ready = false;
    keys.clear();
  }

  @override
  Future<void> close() => _changes.close();
}
