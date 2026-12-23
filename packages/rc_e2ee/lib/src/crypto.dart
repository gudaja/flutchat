// Cienka warstwa nad `webcrypto`: te same algorytmy i parametry co klient web Rocket.Chat 9.1.2
// (`client/lib/e2ee/crypto`). Pakiet nie implementuje żadnego prymitywu sam: wszystko liczy
// BoringSSL (natywnie) albo WebCrypto przeglądarki.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/errors.dart';
import 'package:webcrypto/webcrypto.dart';

/// Nieudana operacja kryptograficzna (zły klucz, zły tag GCM, złe dopełnienie). Bez
/// szczegółów: komunikaty bibliotek bywają różne na różnych platformach.
final class CryptoFailure implements Exception {
  const CryptoFailure(this.operation);

  final String operation;

  @override
  String toString() => 'CryptoFailure($operation)';
}

/// Wykonuje operację `webcrypto`; każdy jej błąd (także `OperationError`, który jest `Error`)
/// zamienia na [CryptoFailure]. Błędy formatu z pakietu przechodzą bez zmian.
Future<T> guardCrypto<T>(String operation, Future<T> Function() run) async {
  try {
    return await run();
  } on E2eException {
    rethrow;
  } catch (_) {
    throw CryptoFailure(operation);
  }
}

/// Losowe bajty z systemowego CSPRNG (`crypto.getRandomValues`).
Uint8List randomBytes(int length) {
  final out = Uint8List(length);
  fillRandomBytes(out);
  return out;
}

/// `crypto.randomUUID()`.
String randomUuid() => formatUuidV4(randomBytes(16));

/// PBKDF2-HMAC-SHA256, 32 bajty (`Pbkdf2.derive` klienta web).
Future<Uint8List> pbkdf2Sha256(
  List<int> password,
  List<int> salt,
  int iterations,
) => guardCrypto('pbkdf2', () async {
  final key = await Pbkdf2SecretKey.importRawKey(password);
  return key.deriveBits(256, Hash.sha256, salt, iterations);
});

Future<Uint8List> sha256(List<int> data) =>
    guardCrypto('sha256', () => Hash.sha256.digestBytes(data));

Future<Uint8List> sha256Stream(Stream<List<int>> data) =>
    guardCrypto('sha256', () => Hash.sha256.digestStream(data));

/// SHA-256 tekstu w UTF-8 jako hex (`createSha256HashFromText`).
Future<String> sha256HexOfText(String text) async =>
    hex(await sha256(utf8.encode(text)));

Future<Uint8List> aesGcmEncrypt(List<int> key, List<int> iv, List<int> data) =>
    guardCrypto('aes-gcm', () async {
      final k = await AesGcmSecretKey.importRawKey(key);
      return k.encryptBytes(data, iv);
    });

Future<Uint8List> aesGcmDecrypt(List<int> key, List<int> iv, List<int> data) =>
    guardCrypto('aes-gcm', () async {
      final k = await AesGcmSecretKey.importRawKey(key);
      return k.decryptBytes(data, iv);
    });

Future<Uint8List> aesCbcDecrypt(List<int> key, List<int> iv, List<int> data) =>
    guardCrypto('aes-cbc', () async {
      final k = await AesCbcSecretKey.importRawKey(key);
      return k.decryptBytes(data, iv);
    });

Future<Uint8List> aesCbcEncrypt(List<int> key, List<int> iv, List<int> data) =>
    guardCrypto('aes-cbc', () async {
      final k = await AesCbcSecretKey.importRawKey(key);
      return k.encryptBytes(data, iv);
    });

/// Algorytm klucza pokoju, z pola `alg` jego JWK.
enum RoomKeyAlgorithm {
  /// `A256GCM`: obecny (v2), IV 12 B.
  aesGcm256('A256GCM', 32, 12),

  /// `A128CBC`: stary (v1), IV 16 B. Tylko do odczytu starej historii.
  aesCbc128('A128CBC', 16, 16);

  const RoomKeyAlgorithm(this.jwa, this.keyLength, this.ivLength);

  final String jwa;
  final int keyLength;
  final int ivLength;
}

/// Klucz pokoju: AES i jego JWK. Klucz nie trafia do `toString`.
final class RoomKey {
  RoomKey._(this.keyId, this.algorithm, this._jwkString, this._gcm, this._cbc);

  /// Nowy klucz A256GCM z UUID jako id (`createNewGroupKey`).
  static Future<RoomKey> generate() async {
    final raw = randomBytes(32);
    return fromRaw(randomUuid(), RoomKeyAlgorithm.aesGcm256, raw);
  }

  static Future<RoomKey> fromRaw(
    String keyId,
    RoomKeyAlgorithm algorithm,
    List<int> raw,
  ) => guardCrypto('import room key', () async {
    if (raw.length != algorithm.keyLength) {
      throw const E2eFormatException('zła długość klucza pokoju');
    }
    final jwk = jsonEncode(octJwk(algorithm.jwa, raw));
    return switch (algorithm) {
      RoomKeyAlgorithm.aesGcm256 => RoomKey._(
        keyId,
        algorithm,
        jwk,
        await AesGcmSecretKey.importRawKey(raw),
        null,
      ),
      RoomKeyAlgorithm.aesCbc128 => RoomKey._(
        keyId,
        algorithm,
        jwk,
        null,
        await AesCbcSecretKey.importRawKey(raw),
      ),
    };
  });

  /// Import JWK (napis) odszyfrowanego z `E2EKey`. Zachowuje oryginalny napis, bo to on jest
  /// szyfrowany dla innych członków.
  static Future<RoomKey> fromJwkString(String keyId, String jwkString) async {
    final jwk = decodeJsonObject(jwkString);
    final algorithm = switch (jwk['alg']) {
      'A256GCM' => RoomKeyAlgorithm.aesGcm256,
      'A128CBC' => RoomKeyAlgorithm.aesCbc128,
      _ => throw const E2eFormatException('nieznany algorytm klucza pokoju'),
    };
    final k = jwk['k'];
    if (jwk['kty'] != 'oct' || k is! String) {
      throw const E2eFormatException('zły JWK klucza pokoju');
    }
    final key = await fromRaw(keyId, algorithm, decodeBase64Url(k));
    return RoomKey._(keyId, algorithm, jwkString, key._gcm, key._cbc);
  }

  final String keyId;
  final RoomKeyAlgorithm algorithm;
  final String _jwkString;
  final AesGcmSecretKey? _gcm;
  final AesCbcSecretKey? _cbc;

  /// JWK jako napis (szyfrowany RSA dla członków pokoju). Tajny.
  String get jwkString => _jwkString;

  /// Ten sam klucz pod innym id (gdy serwer zna go pod id pokoju, a nie prefiksu).
  RoomKey withId(String id) => RoomKey._(id, algorithm, _jwkString, _gcm, _cbc);

  /// Szyfruje losowym (albo podanym w testach) IV o długości zależnej od algorytmu.
  Future<({Uint8List iv, Uint8List ciphertext})> encrypt(
    List<int> plaintext, {
    List<int>? iv,
  }) => guardCrypto('encrypt', () async {
    final vector = Uint8List.fromList(iv ?? randomBytes(algorithm.ivLength));
    final ciphertext = switch (algorithm) {
      RoomKeyAlgorithm.aesGcm256 => await _gcm!.encryptBytes(plaintext, vector),
      RoomKeyAlgorithm.aesCbc128 => await _cbc!.encryptBytes(plaintext, vector),
    };
    return (iv: vector, ciphertext: ciphertext);
  });

  Future<Uint8List> decrypt(List<int> iv, List<int> ciphertext) => guardCrypto(
    'decrypt',
    () async {
      if (iv.length != algorithm.ivLength) {
        // GCM w przeglądarce przyjąłby inny IV, ale klient web zawsze daje 12 B (16 B CBC).
        throw const CryptoFailure('decrypt');
      }
      return switch (algorithm) {
        RoomKeyAlgorithm.aesGcm256 => await _gcm!.decryptBytes(ciphertext, iv),
        RoomKeyAlgorithm.aesCbc128 => await _cbc!.decryptBytes(ciphertext, iv),
      };
    },
  );

  @override
  String toString() => 'RoomKey($keyId, ${algorithm.jwa})';
}

/// Para kluczy RSA-OAEP-256 użytkownika. Klucz prywatny nie trafia do `toString`.
final class UserKeyPair {
  UserKeyPair._(this.publicKey, this._privateJwk, this._private);

  /// Nowa para RSA 2048, e = 65537, SHA-256 (`Rsa.generate`). Jednorazowa operacja (zwykle
  /// poniżej 0,2 s natywnie). Celowo bez `Isolate.run`: przy wielu izolatach naraz BoringSSL
  /// przez `webcrypto` zgłaszał w testach sporadyczne błędy generowania.
  static Future<UserKeyPair> generate() async {
    final jwks = await _generateJwks();
    return load(publicKey: jwks.$1, privateKey: jwks.$2);
  }

  static Future<(String, String)> _generateJwks() async {
    final pair = await guardCrypto(
      'rsa generate',
      () =>
          RsaOaepPrivateKey.generateKey(2048, BigInt.from(65537), Hash.sha256),
    );
    final private = await guardCrypto(
      'rsa export',
      pair.privateKey.exportJsonWebKey,
    );
    return (
      jsonEncode(rsaPublicJwk(private)),
      jsonEncode(rsaPrivateJwk(private)),
    );
  }

  /// Wczytuje parę z JWK (napisy). Zły klucz to [E2eFormatException], także klucz publiczny,
  /// który nie pasuje do prywatnego (inne `n` albo `e`): serwer, który go podmieni, inaczej
  /// dostałby moje klucze pokoi zaszyfrowane kluczem atakującego.
  static Future<UserKeyPair> load({
    required String publicKey,
    required String privateKey,
  }) async {
    final jwk = decodeJsonObject(privateKey);
    if (jwk['kty'] != 'RSA' || jwk['d'] is! String) {
      throw const E2eFormatException('zły klucz prywatny');
    }
    final public = decodeJsonObject(publicKey);
    if (public['n'] is! String ||
        public['n'] != jwk['n'] ||
        public['e'] != jwk['e']) {
      throw const E2eFormatException(
        'klucz publiczny nie pasuje do prywatnego',
      );
    }
    final RsaOaepPrivateKey key;
    try {
      key = await guardCrypto(
        'rsa import',
        () => RsaOaepPrivateKey.importJsonWebKey(_forImport(jwk), Hash.sha256),
      );
    } on CryptoFailure {
      throw const E2eFormatException('zły klucz prywatny');
    }
    return UserKeyPair._(publicKey, privateKey, key);
  }

  /// JWK klucza publicznego (napis), jak na serwerze.
  final String publicKey;
  final String _privateJwk;
  final RsaOaepPrivateKey _private;

  /// JWK klucza prywatnego (napis) do zapisania w bezpiecznym magazynie urządzenia. Tajny.
  String get privateKeyJwk => _privateJwk;

  /// Klucz publiczny wyliczony z prywatnego (gdy serwer go nie ma).
  static String publicFromPrivate(String privateKey) =>
      jsonEncode(rsaPublicJwk(decodeJsonObject(privateKey)));

  /// RSA-OAEP: odszyfrowuje klucz pokoju zapisany jako `PrefixedBase64`.
  Future<({String prefix, String jwkString})> unwrap(String prefixed) async {
    final decoded = decodePrefixed(prefixed);
    final plain = await guardCrypto(
      'rsa decrypt',
      () => _private.decryptBytes(decoded.data),
    );
    return (prefix: decoded.prefix, jwkString: latin1Text(plain));
  }

  @override
  String toString() => 'UserKeyPair(***)';
}

/// Szyfruje [jwkString] kluczem publicznym [publicKey] (JWK, napis) i zwraca `PrefixedBase64`
/// z [keyId] (`encryptGroupKeyForParticipant`).
Future<String> wrapForUser(
  String keyId,
  String jwkString,
  String publicKey,
) async {
  final jwk = decodeJsonObject(publicKey);
  if (jwk['kty'] != 'RSA' || jwk['n'] is! String || jwk['e'] is! String) {
    throw const E2eFormatException('zły klucz publiczny');
  }
  final encrypted = await guardCrypto('rsa encrypt', () async {
    final key = await RsaOaepPublicKey.importJsonWebKey(
      _forImport(jwk),
      Hash.sha256,
    );
    return key.encryptBytes(latin1Bytes(jwkString));
  });
  return encodePrefixed(keyId, encrypted);
}

/// Pola przekazywane do importu: bez `key_ops` i `ext`, które różne implementacje sprawdzają
/// różnie, i z `alg` właściwym dla SHA-256.
Map<String, dynamic> _forImport(Json jwk) => {
  for (final MapEntry(:key, :value) in jwk.entries)
    if (key != 'key_ops' && key != 'ext' && key != 'use') key: value,
  'alg': 'RSA-OAEP-256',
};

/// Publiczny JWK w kolejności pól z przeglądarki (`exportKey('jwk')`).
Json rsaPublicJwk(Map<String, Object?> jwk) => {
  'alg': 'RSA-OAEP-256',
  'e': jwk['e'],
  'ext': true,
  'key_ops': ['encrypt'],
  'kty': 'RSA',
  'n': jwk['n'],
};

Json rsaPrivateJwk(Map<String, Object?> jwk) => {
  'alg': 'RSA-OAEP-256',
  'd': jwk['d'],
  'dp': jwk['dp'],
  'dq': jwk['dq'],
  'e': jwk['e'],
  'ext': true,
  'key_ops': ['decrypt'],
  'kty': 'RSA',
  'n': jwk['n'],
  'p': jwk['p'],
  'q': jwk['q'],
  'qi': jwk['qi'],
};

/// Klucz pliku AES-CTR 256 z licznikiem 16 B i `length: 64` (`encryptFile`, `enc.js`).
final class FileKey {
  FileKey._(this._jwk, this.iv, this._key);

  /// Nowy losowy klucz i licznik.
  static Future<FileKey> generate() =>
      fromRaw(randomBytes(32), randomBytes(16));

  static Future<FileKey> fromRaw(List<int> raw, List<int> iv) =>
      guardCrypto('import file key', () async {
        if (raw.length != 32 || iv.length != 16) {
          throw const E2eFormatException('zły klucz pliku');
        }
        return FileKey._(
          octJwk('A256CTR', raw),
          Uint8List.fromList(iv),
          await AesCtrSecretKey.importRawKey(raw),
        );
      });

  /// Z metadanych pliku: `encryption: {key: <JWK>, iv: <base64>}`.
  static Future<FileKey> fromEncryption(Object? encryption) async {
    if (encryption case {
      'key': {'k': final String k, 'kty': 'oct'},
      'iv': final String iv,
    }) {
      return fromRaw(decodeBase64Url(k), decodeBase64(iv));
    }
    throw const E2eFormatException('brak klucza pliku');
  }

  final Json _jwk;
  final Uint8List iv;
  final AesCtrSecretKey _key;

  /// `{key: <JWK>, iv: <base64>}` do metadanych i załącznika. Tajne.
  Json get encryption => {'key': _jwk, 'iv': base64.encode(iv)};

  /// Licznik zwiększa się tylko w prawych 64 bitach, jak w WebCrypto klienta web.
  static const counterLength = 64;

  Stream<Uint8List> encryptStream(Stream<List<int>> data) =>
      _key.encryptStream(data, iv, counterLength);

  Stream<Uint8List> decryptStream(Stream<List<int>> data) =>
      _key.decryptStream(data, iv, counterLength);

  Future<Uint8List> encryptBytes(List<int> data) =>
      guardCrypto('aes-ctr', () => _key.encryptBytes(data, iv, counterLength));

  Future<Uint8List> decryptBytes(List<int> data) =>
      guardCrypto('aes-ctr', () => _key.decryptBytes(data, iv, counterLength));

  @override
  String toString() => 'FileKey(***)';
}
