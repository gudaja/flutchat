// Klucz jednego pokoju i jego stany (`client/lib/e2ee/rocketchat.e2e.room.ts`).

import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/errors.dart';
import 'package:rc_e2ee/src/messages.dart';

/// Stan klucza pokoju, jak w kliencie web (`E2ERoomState`).
enum E2eRoomState {
  notStarted,

  /// Pokój nie jest szyfrowany albo jego typ nie pozwala na szyfrowanie.
  disabled,
  establishing,
  creatingKeys,

  /// Pokój ma klucz, ale ja jeszcze go nie dostałem.
  waitingKeys,
  keysReceived,
  ready,
  error,
}

/// Dozwolone przejścia (`permitedMutations` klienta web). Stan spoza mapy może przejść w każdy.
const _permitted = <E2eRoomState, Set<E2eRoomState>>{
  E2eRoomState.notStarted: {
    E2eRoomState.establishing,
    E2eRoomState.disabled,
    E2eRoomState.keysReceived,
  },
  E2eRoomState.ready: {
    E2eRoomState.disabled,
    E2eRoomState.creatingKeys,
    E2eRoomState.waitingKeys,
  },
  E2eRoomState.error: {E2eRoomState.keysReceived, E2eRoomState.notStarted},
  E2eRoomState.waitingKeys: {
    E2eRoomState.keysReceived,
    E2eRoomState.error,
    E2eRoomState.disabled,
  },
  E2eRoomState.establishing: {
    E2eRoomState.ready,
    E2eRoomState.keysReceived,
    E2eRoomState.error,
    E2eRoomState.disabled,
    E2eRoomState.waitingKeys,
    E2eRoomState.creatingKeys,
  },
};

/// Czego sesja pokoju potrzebuje od klienta.
abstract interface class RoomHost {
  RcE2eApi get api;
  String get userId;

  /// Klucze użytkownika; null, gdy nie są gotowe.
  UserKeyPair? get userKeys;

  /// Czy klucze użytkownika są gotowe (stan `ready` albo `savePassword`).
  bool get keysReady;

  E2eRoomInfo? roomInfo(String rid);
  E2eSubscriptionKeys? subscriptionKeys(String rid);

  /// Lokalna zmiana pól po udanej operacji (serwer prześle to samo zdarzeniem).
  void patchRoom(E2eRoomInfo room);
  void patchSubscription(E2eSubscriptionKeys sub);

  /// Prośba o klucz do innych członków (DDP `notify-room-users`, `<rid>/e2ekeyRequest`).
  Future<void> requestRoomKey(String rid, String keyId);

  void roomStateChanged(String rid, E2eRoomState state);

  /// Pokój ma nowy klucz albo stare klucze: pora ponowić odszyfrowanie.
  void roomKeysChanged(String rid);

  /// Śledzi zadanie w tle (do `E2eClient.idle`).
  void track(Future<void> task);
  void log(String message);
}

/// Klucz pokoju w pamięci: bieżący, stare (`oldRoomKeys`) i stan uzgadniania.
final class E2eRoomSession {
  E2eRoomSession(this._host, this.rid) {
    _setState(E2eRoomState.notStarted);
  }

  final RoomHost _host;
  final String rid;

  E2eRoomState? _state;
  E2eRoomState get state => _state ?? E2eRoomState.notStarted;

  /// Pokój ma wyłączone szyfrowanie (stara historia nadal się odszyfrowuje).
  bool? paused;

  /// Id bieżącego klucza (`kid` nowych wiadomości).
  String? keyId;
  RoomKey? _key;

  /// Stare klucze po id, także te zachowane lokalnie po resecie.
  final _oldKeys = <String, RoomKey>{};
  final _oldTs = <String, DateTime?>{};

  bool get hasKey => _key != null;
  bool get isReady => state == E2eRoomState.ready;

  void _setState(E2eRoomState requested) {
    final current = _state;
    E2eRoomState? next;
    if (current == null) {
      next = requested;
    } else if (current == requested) {
      next = requested == E2eRoomState.error ? requested : null;
    } else if (!_permitted.containsKey(current) ||
        _permitted[current]!.contains(requested)) {
      next = requested;
    }
    if (next == null) return;
    _state = next;
    _host.roomStateChanged(rid, next);
    if (next == E2eRoomState.ready) _host.track(_onReady());
    _host.track(handshake());
  }

  void keyReceived() => _setState(E2eRoomState.keysReceived);
  void disable() => _setState(E2eRoomState.disabled);

  /// Wraca do początku (np. po zmianie kluczy użytkownika).
  void restart() {
    if (state == E2eRoomState.disabled || state == E2eRoomState.error) {
      _state = null;
      _setState(E2eRoomState.notStarted);
    } else if (state == E2eRoomState.notStarted) {
      _host.track(handshake());
    }
  }

  Future<void> _onReady() async {
    await _decryptOldRoomKeys();
    _host.roomKeysChanged(rid);
  }

  /// Uzgadnianie klucza (`handshake`): mój `E2EKey`, nowy klucz albo czekanie na klucz.
  Future<void> handshake() async {
    if (!_host.keysReady) return;
    if (state != E2eRoomState.keysReceived &&
        state != E2eRoomState.notStarted) {
      return;
    }
    _setState(E2eRoomState.establishing);
    final room = _host.roomInfo(rid);
    try {
      if (_key != null && (room?.e2eKeyId == null || room?.e2eKeyId == keyId)) {
        _setState(E2eRoomState.ready);
        return;
      }
      final own = _host.subscriptionKeys(rid)?.e2eKey;
      if (own != null && await importGroupKey(own)) {
        _setState(E2eRoomState.ready);
        return;
      }
      if (room == null) {
        _host.log('handshake: nieznany pokój');
        _setState(E2eRoomState.error);
        return;
      }
      final roomKeyId = room.e2eKeyId;
      if (roomKeyId == null) {
        if (!room.encrypted || !room.supportsEncryption) {
          _setState(E2eRoomState.disabled);
          return;
        }
        _setState(E2eRoomState.creatingKeys);
        final created = await _createGroupKey();
        _setState(created ? E2eRoomState.ready : E2eRoomState.waitingKeys);
        return;
      }
      _setState(E2eRoomState.waitingKeys);
      await _host.requestRoomKey(rid, roomKeyId);
    } on Object catch (error) {
      _host.log('handshake: ${_kind(error)}');
      _setState(E2eRoomState.error);
    }
  }

  /// Importuje klucz pokoju z `PrefixedBase64` (`importGroupKey`). Klucz o id (prefiksie)
  /// innym niż oczekiwane jest odrzucany: [expectedKeyId], a bez niego bieżące id sesji albo
  /// `e2eKeyId` pokoju. Inaczej nieaktualny `E2EKey` (np. subskrypcja sprzed rotacji, która
  /// doszła po zdarzeniu pokoju) zostałby przyjęty pod nowym id i nowe wiadomości szły
  /// starym kluczem, który zna wyrzucony członek.
  Future<bool> importGroupKey(String groupKey, {String? expectedKeyId}) async {
    final keys = _host.userKeys;
    if (keys == null) return false;
    final String kid;
    try {
      kid = decodePrefixed(groupKey).prefix;
    } on E2eFormatException {
      return false;
    }
    final current = _key;
    if (current != null && keyId == kid) {
      // Ten sam id: przyjmuję tylko ten sam klucz. Inny pod znanym id (np. podsunięty jako
      // sugestia) po `acceptSuggestedGroupKey` zastąpiłby mój E2EKey na serwerze.
      return _isSameKey(keys, groupKey, current);
    }
    final expected = expectedKeyId ?? keyId ?? _host.roomInfo(rid)?.e2eKeyId;
    if (expected != null && kid.isNotEmpty && kid != expected) {
      _host.log('importGroupKey: klucz o innym id niż pokoju');
      return false;
    }
    try {
      final unwrapped = await keys.unwrap(groupKey);
      final id =
          keyId ??
          _host.roomInfo(rid)?.e2eKeyId ??
          (kid.isNotEmpty ? kid : randomUuid());
      _key = await RoomKey.fromJwkString(id, unwrapped.jwkString);
      keyId = id;
      return true;
    } on Object catch (error) {
      _host.log('importGroupKey: ${_kind(error)}');
      return false;
    }
  }

  Future<bool> _isSameKey(
    UserKeyPair keys,
    String groupKey,
    RoomKey current,
  ) async {
    try {
      final unwrapped = await keys.unwrap(groupKey);
      final other = decodeJsonObject(unwrapped.jwkString);
      final mine = decodeJsonObject(current.jwkString);
      if (other['k'] is String && other['k'] == mine['k']) return true;
      _host.log('importGroupKey: inny klucz pod znanym id');
    } on Object catch (error) {
      _host.log('importGroupKey: ${_kind(error)}');
    }
    return false;
  }

  Future<bool> _createGroupKey() async {
    final keys = _host.userKeys!;
    final key = await RoomKey.generate();
    if (!await _host.api.setRoomKeyId(rid, key.keyId)) {
      _host.log('createGroupKey: wyścig przegrany');
      return false;
    }
    _key = key;
    keyId = key.keyId;
    final mine = await wrapForUser(key.keyId, key.jwkString, keys.publicKey);
    await _host.api.updateGroupKey(rid: rid, userId: _host.userId, key: mine);
    final room = _host.roomInfo(rid);
    if (room != null) _host.patchRoom(room.copyWith(e2eKeyId: key.keyId));
    final sub = _host.subscriptionKeys(rid);
    _host.patchSubscription(
      E2eSubscriptionKeys(
        rid: rid,
        e2eKey: mine,
        oldRoomKeys: sub?.oldRoomKeys ?? const [],
      ),
    );
    await encryptKeyForOtherParticipants();
    return true;
  }

  /// Nowy klucz pokoju (`resetRoomKey`). Stary zostaje lokalnie do starej historii.
  ///
  /// Działa też bez klucza pokoju ([E2eRoomState.waitingKeys], [E2eRoomState.error]): klient
  /// web proponuje reset właśnie wtedy, gdy nikt nie ma ważnego klucza (NAP-25).
  Future<void> resetRoomKey() async {
    final keys = _host.userKeys;
    final wasReady = isReady;
    if (keys == null ||
        !(wasReady ||
            state == E2eRoomState.waitingKeys ||
            state == E2eRoomState.error)) {
      throw const E2eNotReadyException('pokój nie ma klucza');
    }
    final key = await RoomKey.generate();
    final mine = await wrapForUser(key.keyId, key.jwkString, keys.publicKey);
    await _host.api.resetRoomKey(rid: rid, e2eKey: mine, e2eKeyId: key.keyId);
    final old = _key;
    final oldId = keyId;
    if (old != null && oldId != null) {
      _oldKeys[oldId] = old;
      _oldTs[oldId] = DateTime.now().toUtc();
    }
    _key = key;
    keyId = key.keyId;
    final room = _host.roomInfo(rid);
    if (room != null) _host.patchRoom(room.copyWith(e2eKeyId: key.keyId));
    final sub = _host.subscriptionKeys(rid);
    _host.patchSubscription(
      E2eSubscriptionKeys(
        rid: rid,
        e2eKey: mine,
        oldRoomKeys: sub?.oldRoomKeys ?? const [],
      ),
    );
    // Z czekania na klucz do gotowości prowadzi tylko „klucz otrzymany”, jak w web.
    _setState(wasReady ? E2eRoomState.creatingKeys : E2eRoomState.keysReceived);
    _setState(E2eRoomState.ready);
  }

  /// Ktoś zresetował klucz (`onRoomKeyReset`): czekam na nowy, stary zostaje do historii.
  void onRoomKeyReset(String newKeyId) {
    if (keyId == newKeyId) return;
    final old = _key;
    final oldId = keyId;
    if (old != null && oldId != null) _oldKeys[oldId] = old;
    _setState(E2eRoomState.waitingKeys);
    keyId = newKeyId;
    _key = null;
    _host.track(_requestKey(newKeyId));
  }

  Future<void> _requestKey(String id) async {
    try {
      await _host.requestRoomKey(rid, id);
    } on Object catch (error) {
      _host.log('requestRoomKey: ${_kind(error)}');
    }
  }

  Future<void> _decryptOldRoomKeys() async {
    final keys = _host.userKeys;
    final sub = _host.subscriptionKeys(rid);
    if (keys == null || sub == null) return;
    for (final old in sub.oldRoomKeys) {
      // Stary klucz pod id bieżącego (np. podsunięty w suggestedOldRoomKeys) nie może go
      // przesłonić.
      if (_oldKeys.containsKey(old.e2eKeyId) || old.e2eKeyId == keyId) continue;
      try {
        final unwrapped = await keys.unwrap(old.e2eKey);
        _oldKeys[old.e2eKeyId] = await RoomKey.fromJwkString(
          old.e2eKeyId,
          unwrapped.jwkString,
        );
        _oldTs[old.e2eKeyId] = old.ts;
      } on Object catch (error) {
        // Klucz zaszyfrowany innym (np. zresetowanym) kluczem użytkownika.
        _host.log('oldRoomKey ${old.e2eKeyId}: ${_kind(error)}');
      }
    }
  }

  /// Wczytuje stare klucze po zmianie subskrypcji (np. po przyjęciu `suggestedOldRoomKeys`).
  Future<void> refreshOldKeys() async {
    final before = _oldKeys.length;
    await _decryptOldRoomKeys();
    if (_oldKeys.length != before) _host.roomKeysChanged(rid);
  }

  /// Klucz pokoju (i stare klucze) zaszyfrowany dla każdego z [users]
  /// (`encryptGroupKeyForParticipantsWaitingForTheKeys`). Pomija złe klucze publiczne.
  Future<List<E2eSuggestedGroupKey>> encryptForUsers(
    List<E2eUserPublicKey> users,
  ) async {
    if (!isReady) return const [];
    return _encryptForUsers(users);
  }

  Future<List<E2eSuggestedGroupKey>> _encryptForUsers(
    List<E2eUserPublicKey> users,
  ) async {
    final key = _key;
    final id = keyId;
    if (key == null || id == null) return const [];
    final out = <E2eSuggestedGroupKey>[];
    for (final user in users) {
      if (user.userId == _host.userId) continue;
      try {
        final wrapped = await wrapForUser(id, key.jwkString, user.publicKey);
        out.add(
          E2eSuggestedGroupKey(
            userId: user.userId,
            key: wrapped,
            oldKeys: [
              for (final MapEntry(key: oldId, value: old) in _oldKeys.entries)
                if (oldId != id)
                  E2eOldRoomKey(
                    e2eKeyId: oldId,
                    e2eKey: await wrapForUser(
                      oldId,
                      old.jwkString,
                      user.publicKey,
                    ),
                    ts: _oldTs[oldId],
                  ),
            ],
          ),
        );
      } on Object catch (error) {
        _host.log('encryptForUser ${user.userId}: ${_kind(error)}');
      }
    }
    return out;
  }

  /// Klucz dla członków bez klucza (`encryptKeyForOtherParticipants`).
  Future<void> encryptKeyForOtherParticipants() async {
    try {
      final users = await _host.api.usersOfRoomWithoutKey(rid);
      if (users.isEmpty) return;
      // Także w trakcie tworzenia klucza (stan `creatingKeys`), jak w kliencie web.
      final keys = await _encryptForUsers(users);
      if (keys.isEmpty) return;
      await _host.api.provideSuggestedGroupKeys({rid: keys});
    } on Object catch (error) {
      _host.log('encryptKeyForOtherParticipants: ${_kind(error)}');
    }
  }

  /// Odpowiedź na prośbę o klucz z DDP (`provideKeyToUser`).
  Future<void> provideKeyToUser(String requestedKeyId) async {
    if (keyId != requestedKeyId || !isReady) return;
    await encryptKeyForOtherParticipants();
  }

  /// Szyfruje treść bieżącym kluczem.
  Future<E2eEncryptedContent> encrypt(Json payload) {
    final key = _key;
    if (key == null || !isReady) {
      throw const E2eBlockedException(E2eBlockReason.waitingForKey);
    }
    return encryptJson(key, payload);
  }

  /// Odszyfrowuje treść kluczem o id `kid` (stary klucz albo bieżący, jak w kliencie web).
  /// Id bieżącego klucza zawsze oznacza bieżący klucz.
  Future<Json> decrypt(DecodedContent content) async {
    final current = content.kid == keyId ? _key : null;
    if (content.kid == keyId && current == null) {
      throw const _NoKey(E2eFailureReason.waitingForKey);
    }
    final key = current ?? _oldKeys[content.kid] ?? _key;
    if (key == null) throw const _NoKey(E2eFailureReason.waitingForKey);
    try {
      return await decryptJson(key, content);
    } on CryptoFailure {
      if (identical(key, _key) && content.kid != keyId) {
        throw const _NoKey(E2eFailureReason.unknownKey);
      }
      rethrow;
    }
  }

  @override
  String toString() => 'E2eRoomSession($rid, ${state.name}, key: $keyId)';
}

/// Brak klucza do odszyfrowania.
final class _NoKey implements Exception {
  const _NoKey(this.reason);

  final E2eFailureReason reason;
}

/// Brak klucza do odszyfrowania: powód dla [E2eUndecryptable].
E2eFailureReason? missingKeyReason(Object error) =>
    error is _NoKey ? error.reason : null;

/// Typ błędu do logu (bez treści, która mogłaby zawierać dane).
String _kind(Object error) => switch (error) {
  RcException(:final message) => '${error.runtimeType}: $message',
  E2eException() => error.toString(),
  CryptoFailure() => error.toString(),
  _ => error.runtimeType.toString(),
};
