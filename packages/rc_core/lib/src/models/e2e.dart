// --- Szyfrowanie end-to-end (zadanie f6-e2ee) ----------------------------------------------
//
// Modele pól E2EE z serwera Rocket.Chat 9.1 (research/05 §1.4, §1.5). Pola pokoju i subskrypcji
// czytane są z surowego JSON-a, bo [Room] i [Subscription] ich nie mają. Klucze w tych modelach
// są zawsze zaszyfrowane (RSA albo hasłem), ale i tak nie trafiają do `toString`.

import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room.dart';

/// Para kluczy użytkownika z `e2e.fetchMyKeys`. Oba pola to napisy z JSON-em w środku.
final class E2eUserKeys {
  const E2eUserKeys({this.publicKey, this.privateKey});

  /// Odpowiedź `e2e.fetchMyKeys`; brak kluczy to oba pola null.
  factory E2eUserKeys.fromJson(Json json) => E2eUserKeys(
    publicKey: _nonEmpty(json['public_key']),
    privateKey: _nonEmpty(json['private_key']),
  );

  /// Klucz publiczny RSA jako JWK (napis).
  final String? publicKey;

  /// Klucz prywatny zaszyfrowany hasłem E2E (napis JSON v1 `{$binary}` albo v2).
  final String? privateKey;

  bool get isEmpty => publicKey == null && privateKey == null;

  @override
  String toString() =>
      'E2eUserKeys(public: ${publicKey != null}, private: ${privateKey != null})';
}

/// Użytkownik czekający na klucz pokoju (`usersWaitingForE2EKeys` pokoju).
final class E2eWaitingUser {
  const E2eWaitingUser({required this.userId, this.ts});

  final String userId;
  final DateTime? ts;

  @override
  String toString() => 'E2eWaitingUser($userId)';
}

/// Pola E2EE pokoju (`rooms.info`, `rooms.get`, `rooms-changed`).
final class E2eRoomInfo {
  const E2eRoomInfo({
    required this.rid,
    required this.type,
    this.encrypted = false,
    this.e2eKeyId,
    this.usersWaitingForKeys = const [],
  });

  /// Surowy obiekt pokoju z serwera. Null, gdy nie ma `_id`.
  static E2eRoomInfo? fromRoomJson(Json json) {
    final rid = json['_id'];
    if (rid is! String || rid.isEmpty) return null;
    return E2eRoomInfo(
      rid: rid,
      type: _roomType(json['t']),
      encrypted: json['encrypted'] == true,
      e2eKeyId: _nonEmpty(json['e2eKeyId']),
      usersWaitingForKeys: [
        for (final item in _list(json['usersWaitingForE2EKeys']))
          if (item case {'userId': final String id} when id.isNotEmpty)
            E2eWaitingUser(userId: id, ts: parseRcDate(item['ts'])),
      ],
    );
  }

  final String rid;
  final RoomType type;

  /// Flaga szyfrowania pokoju. Subskrypcja jej nie ma: zawsze z pokoju.
  final bool encrypted;

  /// Id bieżącego klucza pokoju; null, dopóki nikt go nie utworzył.
  final String? e2eKeyId;
  final List<E2eWaitingUser> usersWaitingForKeys;

  /// Szyfrowanie jest możliwe tylko w grupach prywatnych i rozmowach bezpośrednich.
  bool get supportsEncryption =>
      type == RoomType.privateGroup || type == RoomType.direct;

  E2eRoomInfo copyWith({
    bool? encrypted,
    String? e2eKeyId,
    List<E2eWaitingUser>? usersWaitingForKeys,
  }) => E2eRoomInfo(
    rid: rid,
    type: type,
    encrypted: encrypted ?? this.encrypted,
    e2eKeyId: e2eKeyId ?? this.e2eKeyId,
    usersWaitingForKeys: usersWaitingForKeys ?? this.usersWaitingForKeys,
  );

  @override
  String toString() =>
      'E2eRoomInfo($rid, encrypted: $encrypted, keyId: $e2eKeyId, '
      'waiting: ${usersWaitingForKeys.length})';
}

/// Stary klucz pokoju (po resecie) zaszyfrowany kluczem publicznym użytkownika.
final class E2eOldRoomKey {
  const E2eOldRoomKey({required this.e2eKeyId, required this.e2eKey, this.ts});

  static E2eOldRoomKey? fromJson(Object? json) {
    if (json case {'e2eKeyId': final String id, 'E2EKey': final String key}
        when id.isNotEmpty && key.isNotEmpty) {
      return E2eOldRoomKey(
        e2eKeyId: id,
        e2eKey: key,
        ts: parseRcDate(json['ts']),
      );
    }
    return null;
  }

  final String e2eKeyId;

  /// `PrefixedBase64`: id klucza i 344 znaki base64 szyfrogramu RSA.
  final String e2eKey;
  final DateTime? ts;

  Json toJson() => {
    'e2eKeyId': e2eKeyId,
    'ts': (ts ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
        .toUtc()
        .toIso8601String(),
    'E2EKey': e2eKey,
  };

  @override
  String toString() => 'E2eOldRoomKey($e2eKeyId)';
}

/// Pola E2EE subskrypcji (`subscriptions.getOne`, `subscriptions.get`, `subscriptions-changed`).
final class E2eSubscriptionKeys {
  const E2eSubscriptionKeys({
    required this.rid,
    this.e2eKey,
    this.suggestedKey,
    this.oldRoomKeys = const [],
    this.suggestedOldRoomKeys = const [],
  });

  /// Surowa subskrypcja z serwera. Null, gdy nie ma `rid`.
  static E2eSubscriptionKeys? fromSubscriptionJson(Json json) {
    final rid = json['rid'];
    if (rid is! String || rid.isEmpty) return null;
    return E2eSubscriptionKeys(
      rid: rid,
      e2eKey: _nonEmpty(json['E2EKey']),
      suggestedKey: _nonEmpty(json['E2ESuggestedKey']),
      oldRoomKeys: [
        for (final item in _list(json['oldRoomKeys']))
          ?E2eOldRoomKey.fromJson(item),
      ],
      suggestedOldRoomKeys: [
        for (final item in _list(json['suggestedOldRoomKeys']))
          ?E2eOldRoomKey.fromJson(item),
      ],
    );
  }

  final String rid;

  /// Mój klucz pokoju zaszyfrowany moim kluczem publicznym (`E2EKey`).
  final String? e2eKey;

  /// Klucz zaproponowany przez innego członka (`E2ESuggestedKey`), do przyjęcia albo odrzucenia.
  final String? suggestedKey;
  final List<E2eOldRoomKey> oldRoomKeys;
  final List<E2eOldRoomKey> suggestedOldRoomKeys;

  @override
  String toString() =>
      'E2eSubscriptionKeys($rid, key: ${e2eKey != null}, '
      'suggested: ${suggestedKey != null}, old: ${oldRoomKeys.length})';
}

/// Klucz publiczny innego użytkownika (`e2e.getUsersOfRoomWithoutKey`,
/// `e2e.fetchUsersWaitingForGroupKey`).
final class E2eUserPublicKey {
  const E2eUserPublicKey({required this.userId, required this.publicKey});

  final String userId;

  /// JWK klucza publicznego RSA jako napis.
  final String publicKey;

  @override
  String toString() => 'E2eUserPublicKey($userId)';
}

/// Klucz pokoju zaszyfrowany dla jednego użytkownika (`e2e.provideUsersSuggestedGroupKeys`).
final class E2eSuggestedGroupKey {
  const E2eSuggestedGroupKey({
    required this.userId,
    required this.key,
    this.oldKeys = const [],
  });

  final String userId;
  final String key;
  final List<E2eOldRoomKey> oldKeys;

  Json toJson() => {
    '_id': userId,
    'key': key,
    if (oldKeys.isNotEmpty) 'oldKeys': [for (final k in oldKeys) k.toJson()],
  };

  @override
  String toString() => 'E2eSuggestedGroupKey($userId)';
}

/// Zaszyfrowana treść (`content` wiadomości, `fileContent`, `content` pliku).
///
/// v2 (`rc.v2.aes-sha2`) ma osobne [kid] i [iv]; v1 (`rc.v1.aes-sha2`) ma wszystko w
/// [ciphertext]: 12 znaków id klucza i base64(iv ‖ szyfrogram).
final class E2eEncryptedContent {
  const E2eEncryptedContent({
    required this.algorithm,
    required this.ciphertext,
    this.kid,
    this.iv,
  });

  static const v1 = 'rc.v1.aes-sha2';
  static const v2 = 'rc.v2.aes-sha2';

  /// Null, gdy wartość nie jest obiektem z napisami `algorithm` i `ciphertext`.
  static E2eEncryptedContent? fromJson(Object? json) {
    if (json case {
      'algorithm': final String algorithm,
      'ciphertext': final String ciphertext,
    }) {
      return E2eEncryptedContent(
        algorithm: algorithm,
        ciphertext: ciphertext,
        kid: switch (json['kid']) {
          final String kid => kid,
          _ => null,
        },
        iv: switch (json['iv']) {
          final String iv => iv,
          _ => null,
        },
      );
    }
    return null;
  }

  final String algorithm;
  final String ciphertext;
  final String? kid;
  final String? iv;

  Json toJson() => {
    'algorithm': algorithm,
    'kid': ?kid,
    'iv': ?iv,
    'ciphertext': ciphertext,
  };

  @override
  bool operator ==(Object other) =>
      other is E2eEncryptedContent &&
      other.algorithm == algorithm &&
      other.ciphertext == ciphertext &&
      other.kid == kid &&
      other.iv == iv;

  @override
  int get hashCode => Object.hash(algorithm, ciphertext, kid, iv);

  @override
  String toString() => 'E2eEncryptedContent($algorithm, kid: $kid)';
}

/// Jawne wzmianki wiadomości szyfrowanej (`e2eMentions`): serwer liczy z nich powiadomienia.
final class E2eMentions {
  const E2eMentions({
    this.userMentions = const [],
    this.channelMentions = const [],
  });

  /// Np. `@bob`, `@all`.
  final List<String> userMentions;

  /// Np. `#general`.
  final List<String> channelMentions;

  bool get isEmpty => userMentions.isEmpty && channelMentions.isEmpty;

  Json toJson() => {
    'e2eUserMentions': userMentions,
    'e2eChannelMentions': channelMentions,
  };

  @override
  bool operator ==(Object other) =>
      other is E2eMentions &&
      _sameList(other.userMentions, userMentions) &&
      _sameList(other.channelMentions, channelMentions);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(userMentions),
    Object.hashAll(channelMentions),
  );

  @override
  String toString() => 'E2eMentions($userMentions, $channelMentions)';
}

/// Publiczne ustawienia E2EE serwera (`settings.public`, wszystkie `public: true`).
final class E2eSettings {
  const E2eSettings({
    this.enabled = false,
    this.allowUnencryptedMessages = false,
    this.encryptFiles = true,
    this.mentions = true,
    this.defaultDirectRooms = false,
    this.defaultPrivateRooms = false,
    this.forcePrivateRooms = false,
  });

  /// Z wartości ustawień (`ServerSettings.values`); brakujące mają domyślne wartości serwera.
  factory E2eSettings.fromValues(Map<String, Object?> values) {
    bool flag(String id, bool orElse) => switch (values[id]) {
      final bool value => value,
      _ => orElse,
    };
    return E2eSettings(
      enabled: flag('E2E_Enable', false),
      allowUnencryptedMessages: flag('E2E_Allow_Unencrypted_Messages', false),
      encryptFiles: flag('E2E_Enable_Encrypt_Files', true),
      mentions: flag('E2E_Enabled_Mentions', true),
      defaultDirectRooms: flag('E2E_Enabled_Default_DirectRooms', false),
      defaultPrivateRooms: flag('E2E_Enabled_Default_PrivateRooms', false),
      forcePrivateRooms: flag('E2E_Force_Encryption_For_Private_Rooms', false),
    );
  }

  final bool enabled;
  final bool allowUnencryptedMessages;
  final bool encryptFiles;
  final bool mentions;
  final bool defaultDirectRooms;
  final bool defaultPrivateRooms;
  final bool forcePrivateRooms;

  @override
  String toString() => 'E2eSettings(enabled: $enabled, files: $encryptFiles)';
}

/// Kody błędów serwera dla operacji E2EE.
abstract final class E2eErrorCodes {
  static const keysAlreadySet = 'error-keys-already-set';
  static const roomKeyAlreadyExists = 'error-room-e2e-key-already-exists';
  static const noSuggestedKey = 'error-no-suggested-key-available';
  static const resetInProgress = 'error-e2e-key-reset-in-progress';
  static const resetFailed = 'error-e2e-key-reset-failed';
  static const encryptedRoomsEnforced =
      'error-encrypted-private-rooms-enforced';
  static const notAllowed = 'error-not-allowed';
}

String? _nonEmpty(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

List<Object?> _list(Object? value) => value is List<Object?> ? value : const [];

RoomType _roomType(Object? value) => switch (value) {
  'c' => RoomType.channel,
  'p' => RoomType.privateGroup,
  'd' => RoomType.direct,
  'l' => RoomType.omnichannel,
  _ => RoomType.unknown,
};

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
