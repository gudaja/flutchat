import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webcrypto/webcrypto.dart';

/// Długość kodu PIN: sześć cyfr, jak `PASSCODE_LENGTH` w aplikacji mobilnej Rocket.Chat.
const pinLength = 6;

/// Liczba przebiegów PBKDF2-HMAC-SHA256 dla nowych kodów (zalecenie OWASP z 2023 r.).
/// Zapisana razem ze skrótem, więc późniejsza zmiana nie unieważnia starych kodów.
const pinIterations = 600000;

/// Czy [pin] ma postać kodu PIN: dokładnie [pinLength] cyfr ASCII.
bool isValidPin(String pin) =>
    pin.length == pinLength && pin.codeUnits.every((c) => c >= 48 && c <= 57);

/// Skrót kodu PIN: losowa sól i PBKDF2. Sam kod nigdzie nie jest zapisywany.
@immutable
final class PinHash {
  const PinHash({
    required this.salt,
    required this.hash,
    required this.iterations,
  });

  final Uint8List salt;
  final Uint8List hash;
  final int iterations;

  /// Nowy skrót [pin] z losową solą 16 bajtów.
  static Future<PinHash> create(
    String pin, {
    int iterations = pinIterations,
  }) async {
    final salt = Uint8List(16);
    fillRandomBytes(salt);
    return PinHash(
      salt: salt,
      hash: await _derive(pin, salt, iterations),
      iterations: iterations,
    );
  }

  /// Czy [pin] daje ten skrót. Porównanie w stałym czasie.
  Future<bool> matches(String pin) async {
    final candidate = await _derive(pin, salt, iterations);
    if (candidate.length != hash.length) return false;
    var diff = 0;
    for (var i = 0; i < hash.length; i++) {
      diff |= candidate[i] ^ hash[i];
    }
    return diff == 0;
  }

  static Future<Uint8List> _derive(
    String pin,
    List<int> salt,
    int iterations,
  ) async {
    final key = await Pbkdf2SecretKey.importRawKey(utf8.encode(pin));
    return key.deriveBits(256, Hash.sha256, salt, iterations);
  }

  Map<String, Object?> toJson() => {
    'salt': base64Encode(salt),
    'hash': base64Encode(hash),
    'iterations': iterations,
  };

  static PinHash fromJson(Map<String, Object?> json) => PinHash(
    salt: base64Decode(json['salt']! as String),
    hash: base64Decode(json['hash']! as String),
    iterations: json['iterations']! as int,
  );

  // Bez soli i skrótu: obiekt może trafić do logów.
  @override
  String toString() => 'PinHash(iterations: $iterations)';
}
