// Klucz prywatny zaszyfrowany hasłem E2E (`client/lib/e2ee/keychain.ts`).
//
// v1 (tylko odczyt): `{"$binary": base64(iv[16] ‖ AES-256-CBC)}`, PBKDF2 z solą = userId, 1000
// iteracji. v2: `{"iv", "ciphertext", "salt": "v2:<userId>:<uuid>", "iterations": 100000}`,
// AES-256-GCM. Algorytm wybiera długość IV. Hasło i sól to bajty Latin-1, jak w kliencie web.

import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/errors.dart';

/// Liczba iteracji PBKDF2 dla nowych zapisów.
const keychainIterations = 100000;

/// Najwięcej iteracji przyjmowanych z serwera (10 razy więcej niż zapisuje klient web).
/// Liczbę podaje serwer, a PBKDF2 liczy się w bieżącym izolacie: ogromna wartość
/// zawieszałaby aplikację przy każdej próbie hasła.
const maxKeychainIterations = 1000000;

/// Odrzuca hasła, których klient web nie umie użyć.
void checkE2ePassword(String password) {
  if (password.isEmpty) {
    throw const E2eInvalidPasswordException('puste hasło');
  }
  if (!isLatin1(password)) {
    throw const E2eInvalidPasswordException(
      'hasło ze znakami spoza Latin-1 nie zadziała w kliencie web',
    );
  }
}

/// Szyfruje [privateKeyJwk] hasłem (format v2). [salt], [iv] i [iterations] tylko w testach.
Future<Json> encryptPrivateKey(
  String privateKeyJwk,
  String password,
  String userId, {
  String? salt,
  List<int>? iv,
  int iterations = keychainIterations,
}) async {
  checkE2ePassword(password);
  final saltText = salt ?? 'v2:$userId:${randomUuid()}';
  final key = await pbkdf2Sha256(
    latin1Bytes(password),
    latin1Bytes(saltText),
    iterations,
  );
  final vector = Uint8List.fromList(iv ?? randomBytes(12));
  final ciphertext = await aesGcmEncrypt(
    key,
    vector,
    latin1Bytes(privateKeyJwk),
  );
  return {
    'iv': base64.encode(vector),
    'ciphertext': base64.encode(ciphertext),
    'salt': saltText,
    'iterations': iterations,
  };
}

/// Zapisany klucz prywatny rozłożony na części.
typedef _StoredKey = ({
  Uint8List iv,
  Uint8List ciphertext,
  String salt,
  int iterations,
});

_StoredKey _parseStored(String stored, String userId) {
  final json = decodeJsonObject(stored);
  if (json case {r'$binary': final String binary}) {
    final bytes = decodeBase64(binary);
    if (bytes.length <= 16) {
      throw const E2eFormatException('za krótki klucz v1');
    }
    return (
      iv: Uint8List.sublistView(bytes, 0, 16),
      ciphertext: Uint8List.sublistView(bytes, 16),
      salt: userId,
      iterations: 1000,
    );
  }
  if (json
      case {
        'iv': final String iv,
        'ciphertext': final String ciphertext,
        'salt': final String salt,
        'iterations': final num iterations,
      }
      when iterations >= 1 && iterations <= maxKeychainIterations) {
    return (
      iv: decodeBase64(iv),
      ciphertext: decodeBase64(ciphertext),
      salt: salt,
      iterations: iterations.toInt(),
    );
  }
  throw const E2eFormatException('nieznany format klucza prywatnego');
}

/// Odszyfrowuje klucz prywatny (v1 albo v2) hasłem i zwraca JWK jako napis.
///
/// Złe hasło: [E2eWrongPasswordException]. Uszkodzony zapis: [E2eFormatException].
Future<String> decryptPrivateKey(
  String stored,
  String password,
  String userId,
) async {
  final parsed = _parseStored(stored, userId);
  if (!isLatin1(password)) throw const E2eWrongPasswordException();
  final key = await pbkdf2Sha256(
    latin1Bytes(password),
    latin1Bytes(parsed.salt),
    parsed.iterations,
  );
  final Uint8List plain;
  try {
    plain = parsed.iv.length == 16
        ? await aesCbcDecrypt(key, parsed.iv, parsed.ciphertext)
        : await aesGcmDecrypt(key, parsed.iv, parsed.ciphertext);
  } on CryptoFailure {
    throw const E2eWrongPasswordException();
  }
  final text = latin1Text(plain);
  // CBC nie ma uwierzytelnienia: złe hasło może dać poprawne dopełnienie i śmieci.
  try {
    decodeJsonObject(text);
  } on E2eFormatException {
    throw const E2eWrongPasswordException();
  }
  return text;
}
