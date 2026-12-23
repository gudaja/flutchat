/// Klucze użytkownika zapisane na urządzeniu.
///
/// Klucz prywatny jest tu jawny (JWK), dlatego magazyn musi być bezpieczny (systemowy pęk
/// kluczy). `toString` niczego nie ujawnia.
final class E2eLocalKeys {
  const E2eLocalKeys({
    required this.publicKey,
    required this.privateKey,
    this.randomPassword,
  });

  /// JWK klucza publicznego (napis).
  final String publicKey;

  /// JWK klucza prywatnego (napis).
  final String privateKey;

  /// Losowe hasło E2E, dopóki użytkownik nie potwierdzi, że je zapisał (stan
  /// `savePassword`). Klient web trzyma je tak samo w pamięci przeglądarki.
  final String? randomPassword;

  E2eLocalKeys withoutRandomPassword() =>
      E2eLocalKeys(publicKey: publicKey, privateKey: privateKey);

  E2eLocalKeys withRandomPassword(String password) => E2eLocalKeys(
    publicKey: publicKey,
    privateKey: privateKey,
    randomPassword: password,
  );

  @override
  String toString() =>
      'E2eLocalKeys(***, randomPassword: ${randomPassword != null})';
}

/// Bezpieczne przechowywanie kluczy jednego konta. Implementuje aplikacja (np.
/// `flutter_secure_storage`, na web pamięć przeglądarki jak klient web).
abstract interface class E2eKeyStore {
  Future<E2eLocalKeys?> read();

  Future<void> write(E2eLocalKeys keys);

  Future<void> delete();
}

/// Magazyn w pamięci: do testów i sesji bez trwałego zapisu.
final class MemoryE2eKeyStore implements E2eKeyStore {
  MemoryE2eKeyStore([this._keys]);

  E2eLocalKeys? _keys;

  @override
  Future<E2eLocalKeys?> read() async => _keys;

  @override
  Future<void> write(E2eLocalKeys keys) async => _keys = keys;

  @override
  Future<void> delete() async => _keys = null;

  @override
  String toString() => 'MemoryE2eKeyStore(${_keys != null})';
}
