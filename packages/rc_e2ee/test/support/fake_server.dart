// Atrapa serwera Rocket.Chat z E2EE włączonym (`E2E_Enable=true`), zgodna z research/05 §1.5:
// klucze użytkowników, klucze pokoi, kolejka oczekujących, sugestie, reset i wiadomości.
// Każde żądanie trafia do [FakeE2eServer.traffic] w postaci, jaką wysłałby klient REST.

import 'dart:async';
import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Zarejestrowane żądanie: nazwa endpointu i ciało (JSON albo bajty pliku jako Latin-1).
final class FakeRequest {
  FakeRequest(this.user, this.endpoint, this.body);

  final String user;
  final String endpoint;
  final String body;

  @override
  String toString() => '$user $endpoint $body';
}

final class FakeRoom {
  FakeRoom(this.rid, this.type, {required this.encrypted});

  final String rid;
  final RoomType type;
  bool encrypted;
  String? e2eKeyId;
  final members = <String>{};
  final waiting = <String, DateTime>{};
  final messages = <String, Json>{};
  DateTime? resetLock;

  Json toJson() => {
    '_id': rid,
    't': switch (type) {
      RoomType.direct => 'd',
      RoomType.channel => 'c',
      _ => 'p',
    },
    'encrypted': encrypted,
    'e2eKeyId': ?e2eKeyId,
    'usersWaitingForE2EKeys': [
      for (final MapEntry(:key, :value) in waiting.entries)
        {'userId': key, 'ts': value.toIso8601String()},
    ],
  };
}

final class FakeSub {
  String? e2eKey;
  String? suggestedKey;
  List<Json> oldRoomKeys = [];
  List<Json>? suggestedOldRoomKeys;

  Json toJson(String rid) => {
    'rid': rid,
    'E2EKey': ?e2eKey,
    'E2ESuggestedKey': ?suggestedKey,
    if (oldRoomKeys.isNotEmpty) 'oldRoomKeys': oldRoomKeys,
    'suggestedOldRoomKeys': ?suggestedOldRoomKeys,
  };
}

class FakeE2eServer {
  final keys = <String, E2eUserKeys>{};
  final rooms = <String, FakeRoom>{};
  final subs = <String, Map<String, FakeSub>>{}; // rid -> uid -> sub
  final uploads = <String, List<int>>{};
  final uploadContents = <String, Json>{};
  final traffic = <FakeRequest>[];
  final notAllowedToReset = <String>{};
  var _seq = 0;

  /// Wywoływane po każdej zmianie (jak zdarzenia DDP).
  void Function()? onChange;

  FakeE2eApi api(String userId) => FakeE2eApi(this, userId);

  FakeRoom createRoom(
    String rid,
    List<String> members, {
    bool encrypted = true,
    RoomType type = RoomType.privateGroup,
  }) {
    final room = FakeRoom(rid, type, encrypted: encrypted);
    rooms[rid] = room;
    subs[rid] = {};
    for (final m in members) {
      addMember(rid, m);
    }
    return room;
  }

  void addMember(String rid, String uid) {
    final room = rooms[rid]!;
    room.members.add(uid);
    subs[rid]!.putIfAbsent(uid, FakeSub.new);
    // Serwer dopisuje nowego członka z kluczami do kolejki pokoju z kluczem.
    if (room.e2eKeyId != null && keys[uid]?.publicKey != null) {
      room.waiting[uid] = DateTime.now().toUtc();
    }
    _changed();
  }

  void removeMember(String rid, String uid) {
    rooms[rid]!.members.remove(uid);
    rooms[rid]!.waiting.remove(uid);
    subs[rid]!.remove(uid);
    _changed();
  }

  FakeSub? sub(String rid, String uid) => subs[rid]?[uid];

  void _changed() => onChange?.call();

  void record(String user, String endpoint, Object? body) {
    traffic.add(
      FakeRequest(
        user,
        endpoint,
        body is List<int> ? String.fromCharCodes(body) : jsonEncode(body),
      ),
    );
  }

  String nextId() => 'id${++_seq}';
}

Never _error(String code, {int status = 400}) =>
    throw RcApiException(code, code: code, statusCode: status);

/// Widok atrapy dla jednego użytkownika.
class FakeE2eApi implements RcE2eApi {
  FakeE2eApi(this.server, this.userId);

  final FakeE2eServer server;

  @override
  final String userId;

  /// Kolejne wywołania rzucą błąd sieci.
  bool offline = false;

  /// Sieć, która nie odpowiada: `fetchMyKeys` czeka na ten sygnał (a potem odpowiada albo
  /// rzuca, zależnie od [offline] w chwili sygnału).
  Completer<void>? stall;

  final calls = <String, int>{};

  int count(String endpoint) => calls[endpoint] ?? 0;

  void _rec(String endpoint, [Object? body]) {
    if (offline) throw const RcNetworkException('offline');
    calls[endpoint] = count(endpoint) + 1;
    server.record(userId, endpoint, body ?? const {});
  }

  FakeRoom _room(String rid) =>
      server.rooms[rid] ?? _error('error-invalid-room');

  @override
  Future<E2eUserKeys> fetchMyKeys() async {
    if (stall case final stall?) await stall.future;
    _rec('e2e.fetchMyKeys');
    return server.keys[userId] ?? const E2eUserKeys();
  }

  @override
  Future<void> setUserKeys({
    required String publicKey,
    required String privateKey,
    bool force = false,
  }) async {
    _rec('e2e.setUserPublicAndPrivateKeys', {
      'public_key': publicKey,
      'private_key': privateKey,
      'force': force,
    });
    final existing = server.keys[userId];
    if (existing != null && !existing.isEmpty && !force) {
      _error(E2eErrorCodes.keysAlreadySet);
    }
    server.keys[userId] = E2eUserKeys(
      publicKey: publicKey,
      privateKey: privateKey,
    );
    for (final room in server.rooms.values) {
      if (room.encrypted &&
          room.e2eKeyId != null &&
          room.members.contains(userId) &&
          server.sub(room.rid, userId)?.e2eKey == null) {
        room.waiting[userId] = DateTime.now().toUtc();
      }
    }
    server._changed();
  }

  @override
  Future<void> requestSubscriptionKeys() async =>
      _rec('e2e.requestSubscriptionKeys');

  @override
  Future<bool> setRoomKeyId(String rid, String keyId) async {
    _rec('e2e.setRoomKeyID', {'rid': rid, 'keyID': keyId});
    final room = _room(rid);
    if (room.e2eKeyId != null) return false;
    room.e2eKeyId = keyId;
    server._changed();
    return true;
  }

  @override
  Future<void> updateGroupKey({
    required String rid,
    required String userId,
    required String key,
  }) async {
    _rec('e2e.updateGroupKey', {'rid': rid, 'uid': userId, 'key': key});
    final room = _room(rid);
    final sub =
        server.sub(rid, userId) ?? _error('error-subscription-not-found');
    if (userId == this.userId) {
      sub.e2eKey = key;
      room.waiting.remove(userId);
    } else {
      sub.suggestedKey = key;
    }
    server._changed();
  }

  @override
  Future<List<E2eUserPublicKey>> usersOfRoomWithoutKey(String rid) async {
    _rec('e2e.getUsersOfRoomWithoutKey', {'rid': rid});
    final room = _room(rid);
    return [
      for (final uid in room.members)
        if (uid != userId &&
            server.keys[uid]?.publicKey != null &&
            server.sub(rid, uid)?.e2eKey == null)
          E2eUserPublicKey(
            userId: uid,
            publicKey: server.keys[uid]!.publicKey!,
          ),
    ];
  }

  @override
  Future<Map<String, List<E2eUserPublicKey>>> usersWaitingForGroupKey(
    List<String> roomIds,
  ) async {
    _rec('e2e.fetchUsersWaitingForGroupKey', {'roomIds': roomIds});
    return {
      for (final rid in roomIds)
        if (server.rooms[rid] case final room?)
          if (room.members.contains(userId) && room.waiting.isNotEmpty)
            rid: [
              for (final uid in room.waiting.keys)
                if (server.keys[uid]?.publicKey != null)
                  E2eUserPublicKey(
                    userId: uid,
                    publicKey: server.keys[uid]!.publicKey!,
                  ),
            ],
    };
  }

  @override
  Future<void> provideSuggestedGroupKeys(
    Map<String, List<E2eSuggestedGroupKey>> keys,
  ) async {
    _rec('e2e.provideUsersSuggestedGroupKeys', {
      for (final MapEntry(:key, :value) in keys.entries)
        key: [for (final k in value) k.toJson()],
    });
    for (final MapEntry(key: rid, value: list) in keys.entries) {
      final room = _room(rid);
      for (final k in list) {
        final sub = server.sub(rid, k.userId);
        if (sub == null) continue;
        sub.suggestedKey = k.key;
        if (k.oldKeys.isNotEmpty) {
          sub.suggestedOldRoomKeys = [for (final o in k.oldKeys) o.toJson()];
        }
        room.waiting.remove(k.userId);
      }
    }
    server._changed();
  }

  @override
  Future<void> acceptSuggestedGroupKey(String rid) async {
    _rec('e2e.acceptSuggestedGroupKey', {'rid': rid});
    final sub =
        server.sub(rid, userId) ?? _error('error-subscription-not-found');
    final suggested = sub.suggestedKey ?? _error(E2eErrorCodes.noSuggestedKey);
    sub
      ..e2eKey = suggested
      ..suggestedKey = null;
    if (sub.oldRoomKeys.isEmpty && sub.suggestedOldRoomKeys != null) {
      sub.oldRoomKeys = sub.suggestedOldRoomKeys!;
    }
    sub.suggestedOldRoomKeys = null;
    server.rooms[rid]?.waiting.remove(userId);
    server._changed();
  }

  @override
  Future<void> rejectSuggestedGroupKey(String rid) async {
    _rec('e2e.rejectSuggestedGroupKey', {'rid': rid});
    final sub =
        server.sub(rid, userId) ?? _error('error-subscription-not-found');
    if (sub.suggestedKey == null) _error(E2eErrorCodes.noSuggestedKey);
    sub
      ..suggestedKey = null
      ..suggestedOldRoomKeys = null;
    _room(rid).waiting[userId] = DateTime.now().toUtc();
    server._changed();
  }

  @override
  Future<void> resetRoomKey({
    required String rid,
    required String e2eKey,
    required String e2eKeyId,
  }) async {
    _rec('e2e.resetRoomKey', {
      'rid': rid,
      'e2eKey': e2eKey,
      'e2eKeyId': e2eKeyId,
    });
    if (server.notAllowedToReset.contains(userId)) {
      throw const RcForbiddenException('forbidden', code: 'error-forbidden');
    }
    final room = _room(rid);
    final oldId = room.e2eKeyId ?? _error('error-room-not-encrypted');
    // Jak `resetRoomKey` serwera 9.1.2: tylko subskrypcje z E2EKey albo E2ESuggestedKey;
    // obecny klucz idzie do oldRoomKeys (najwyżej 10), sugestie znikają, pozostali trafiają do
    // kolejki (bez sprawdzania klucza publicznego, najwyżej 50).
    final queue = <String>[];
    for (final MapEntry(key: uid, value: sub) in server.subs[rid]!.entries) {
      if (sub.e2eKey == null && sub.suggestedKey == null) continue;
      if (sub.e2eKey != null) {
        sub.oldRoomKeys = [
          {
            'e2eKeyId': oldId,
            'ts': DateTime.now().toUtc().toIso8601String(),
            'E2EKey': sub.e2eKey,
          },
          ...sub.oldRoomKeys,
        ].take(10).toList();
      }
      sub
        ..e2eKey = null
        ..suggestedKey = null
        ..suggestedOldRoomKeys = null;
      if (uid != userId && queue.length < 50) queue.add(uid);
    }
    room.waiting
      ..clear()
      ..addAll({for (final uid in queue) uid: DateTime.now().toUtc()});
    room.e2eKeyId = e2eKeyId;
    server.sub(rid, userId)?.e2eKey = e2eKey;
    server._changed();
  }

  @override
  Future<void> resetOwnKeys({TwoFactorCode? twoFactor}) async {
    _rec('users.resetE2EKey');
    if (twoFactor == null) {
      throw const RcTwoFactorRequiredException(
        'totp-required',
        method: TwoFactorMethod.password,
      );
    }
    server.keys.remove(userId);
    for (final MapEntry(key: rid, value: users) in server.subs.entries) {
      final sub = users[userId];
      if (sub == null) continue;
      sub
        ..e2eKey = null
        ..suggestedKey = null;
      server.rooms[rid]!.waiting.remove(userId);
    }
    server._changed();
  }

  @override
  Future<E2eRoomInfo> roomInfo(String rid) async {
    _rec('rooms.info', {'roomId': rid});
    return E2eRoomInfo.fromRoomJson(_room(rid).toJson())!;
  }

  @override
  Future<E2eSubscriptionKeys?> subscriptionKeys(String rid) async {
    _rec('subscriptions.getOne', {'roomId': rid});
    final sub = server.sub(rid, userId);
    return sub == null
        ? null
        : E2eSubscriptionKeys.fromSubscriptionJson(sub.toJson(rid));
  }

  @override
  Future<void> setRoomEncrypted(String rid, {required bool encrypted}) async {
    _rec('rooms.saveRoomSettings', {'rid': rid, 'encrypted': encrypted});
    _room(rid).encrypted = encrypted;
    server._changed();
  }

  @override
  Future<Json?> rawMessage(String id) async {
    _rec('chat.getMessage', {'msgId': id});
    for (final room in server.rooms.values) {
      final m = room.messages[id];
      if (m != null && room.members.contains(userId)) return m;
    }
    return null;
  }

  @override
  Future<Json> sendEncryptedMessage({
    required String id,
    required String rid,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
    String? threadId,
    bool showInChannel = false,
  }) async {
    final message = {
      '_id': id,
      'rid': rid,
      'msg': '',
      't': 'e2e',
      'e2e': 'pending',
      'content': content.toJson(),
      if (mentions != null) 'e2eMentions': mentions.toJson(),
      'tmid': ?threadId,
      if (showInChannel) 'tshow': true,
    };
    _rec('chat.sendMessage', {'message': message});
    final room = _room(rid);
    final saved = {
      ...message,
      'ts': DateTime.now().toUtc().toIso8601String(),
      'u': {'_id': userId, 'username': userId},
      '_updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
    room.messages[id] = saved;
    return saved;
  }

  @override
  Future<void> updateEncryptedMessage({
    required String rid,
    required String id,
    required E2eEncryptedContent content,
    E2eMentions? mentions,
  }) async {
    _rec('chat.update', {
      'roomId': rid,
      'msgId': id,
      'content': content.toJson(),
      if (mentions != null) 'e2eMentions': mentions.toJson(),
    });
    final m = _room(rid).messages[id] ?? _error('error-message-not-found');
    m['content'] = content.toJson();
    m['editedAt'] = DateTime.now().toUtc().toIso8601String();
  }

  @override
  Future<UploadedFile> uploadEncryptedMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    required E2eEncryptedContent content,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final bytes = await read().expand((c) => c).toList();
    if (bytes.length != length) _error('error-file-length');
    _rec('rooms.media', {'fileName': fileName, 'content': content.toJson()});
    server.record(userId, 'rooms.media[file]', bytes);
    final id = server.nextId();
    server.uploads[id] = bytes;
    server.uploadContents[id] = content.toJson();
    return UploadedFile(id: id, url: '/file-upload/$id/$fileName');
  }

  @override
  Future<Json> confirmEncryptedMedia(
    String rid,
    String fileId, {
    required E2eEncryptedContent content,
    required E2eEncryptedContent fileContent,
    String? threadId,
  }) async {
    final body = {
      'msg': '',
      't': 'e2e',
      'content': content.toJson(),
      'fileContent': fileContent.toJson(),
      'tmid': ?threadId,
    };
    _rec('rooms.mediaConfirm', body);
    final id = server.nextId();
    final saved = {
      '_id': id,
      'rid': rid,
      ...body,
      'e2e': 'pending',
      'ts': DateTime.now().toUtc().toIso8601String(),
      'u': {'_id': userId, 'username': userId},
      // Serwer dokłada jawne pole pliku z nazwą-skrótem dla klientów bez E2EE.
      'file': {
        '_id': fileId,
        'name': 'hash',
        'type': 'application/octet-stream',
      },
      'attachments': [
        {'title': 'hash', 'title_link': '/file-upload/$fileId/hash'},
      ],
    }..remove('fileContent');
    _room(rid).messages[id] = saved;
    return saved;
  }
}

/// Przekazuje klientowi stan pokoi i subskrypcji użytkownika z atrapy (jak synchronizacja i
/// zdarzenia DDP), czeka na zadania w tle i powtarza, aż stan się ustali.
Future<void> syncClient(
  E2eClient client,
  FakeE2eServer server,
  String uid,
) async {
  for (var round = 0; round < 6; round++) {
    for (final room in server.rooms.values) {
      if (!room.members.contains(uid)) continue;
      client
        ..updateRoom(E2eRoomInfo.fromRoomJson(room.toJson())!)
        ..updateSubscription(
          E2eSubscriptionKeys.fromSubscriptionJson(
            server.sub(room.rid, uid)!.toJson(room.rid),
          )!,
        );
    }
    await client.idle();
  }
}

/// Synchronizuje kilku klientów naraz, kilka rund (rozdawanie kluczy, sugestie, przyjęcia).
Future<void> syncAll(
  FakeE2eServer server,
  Map<String, E2eClient> clients,
) async {
  for (var round = 0; round < 4; round++) {
    for (final MapEntry(key: uid, value: client) in clients.entries) {
      await syncClient(client, server, uid);
      await client.distributeKeys();
    }
  }
}
