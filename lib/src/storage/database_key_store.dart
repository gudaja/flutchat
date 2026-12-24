import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/secret_store_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Magazynu haseł nie da się teraz odczytać ani zapisać (zablokowany, usługa nie wstała,
/// błąd systemu). Klucz może tam być.
final class DatabaseKeyStoreUnavailable implements Exception {
  const DatabaseKeyStoreUnavailable();

  @override
  String toString() => 'DatabaseKeyStoreUnavailable';
}

/// Klucze baz kont (F-09).
abstract interface class DatabaseKeyStore {
  /// Czy magazyn działa i zapis przetrwa zamknięcie programu.
  Future<bool> get available;

  /// Sprawdza magazyn od nowa (przed „Spróbuj ponownie”): zablokowany przy starcie pęk
  /// kluczy mógł zostać odblokowany.
  Future<void> refresh();

  /// Klucz konta albo null, gdy go nie ma. Rzuca [DatabaseKeyStoreUnavailable].
  Future<String?> read(String accountKey);

  /// Rzuca [DatabaseKeyStoreUnavailable].
  Future<void> write(String accountKey, String hexKey);

  /// Rzuca [DatabaseKeyStoreUnavailable].
  Future<void> delete(String accountKey);
}

/// Klucze w systemowym magazynie haseł, tym samym co tokeny (Keychain, Keystore, Secret
/// Service, Credential Manager), pod `flutchat.baza.<konto>`.
///
/// W przeciwieństwie do sesji nigdy nie przechodzi do pamięci: klucz, który zniknie po
/// zamknięciu programu, zamknąłby dostęp do bazy. Bez magazynu szyfrowania nie ma.
final class SecureDatabaseKeyStore implements DatabaseKeyStore {
  SecureDatabaseKeyStore({
    FlutterSecureStorage? storage,
    Future<bool> Function()? systemStoreUsable,
    Future<bool> Function()? recheck,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _usable = systemStoreUsable ?? systemSecretStoreUsable,
       _recheck = recheck ?? recheckSystemSecretStore;

  static const keyPrefix = 'flutchat.baza.';

  final FlutterSecureStorage _storage;
  final Future<bool> Function() _usable;
  final Future<bool> Function() _recheck;

  /// Wynik ostatniego [refresh]; do tego czasu wspólny wynik sprawdzenia z startu.
  Future<bool>? _refreshed;

  @override
  Future<bool> get available async {
    if (kIsWeb) return false;
    try {
      return await (_refreshed ?? _usable());
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> refresh() async {
    final next = _recheck();
    _refreshed = next;
    try {
      await next;
    } on Exception {
      // [available] zwróci fałsz.
    }
  }

  static String _key(String accountKey) => '$keyPrefix$accountKey';

  @override
  Future<String?> read(String accountKey) async {
    if (!await available) throw const DatabaseKeyStoreUnavailable();
    final String? value;
    try {
      value = await _storage.read(key: _key(accountKey));
    } catch (error) {
      _log('odczyt', error);
      throw const DatabaseKeyStoreUnavailable();
    }
    // Uszkodzony wpis to klucz, który nie otworzy bazy: tak samo jak brak.
    return value != null && hexKeyPattern.hasMatch(value) ? value : null;
  }

  @override
  Future<void> write(String accountKey, String hexKey) async {
    if (!await available) throw const DatabaseKeyStoreUnavailable();
    try {
      await _storage.write(key: _key(accountKey), value: hexKey);
    } catch (error) {
      _log('zapis', error);
      throw const DatabaseKeyStoreUnavailable();
    }
  }

  @override
  Future<void> delete(String accountKey) async {
    if (!await available) throw const DatabaseKeyStoreUnavailable();
    try {
      await _storage.delete(key: _key(accountKey));
    } catch (error) {
      _log('usunięcie', error);
      throw const DatabaseKeyStoreUnavailable();
    }
  }

  // Tylko rodzaj błędu: treść mogłaby zawierać dane wpisu.
  static void _log(String what, Object error) =>
      debugPrint('Klucz bazy: $what w magazynie haseł (${error.runtimeType})');
}

/// Klucze w pamięci (testy).
final class MemoryDatabaseKeyStore implements DatabaseKeyStore {
  MemoryDatabaseKeyStore({this.isAvailable = true});

  final keys = <String, String>{};
  bool isAvailable;

  /// Zapis udaje się, ale odczyt nie oddaje klucza (magazyn, który gubi wpisy).
  bool dropWrites = false;

  /// Błąd zapisu, odczytu i usunięcia mimo [isAvailable].
  bool failing = false;

  @override
  Future<bool> get available async => isAvailable;

  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;

  void _check() {
    if (!isAvailable || failing) throw const DatabaseKeyStoreUnavailable();
  }

  @override
  Future<String?> read(String accountKey) async {
    _check();
    return keys[accountKey];
  }

  @override
  Future<void> write(String accountKey, String hexKey) async {
    _check();
    if (!dropWrites) keys[accountKey] = hexKey;
  }

  @override
  Future<void> delete(String accountKey) async {
    _check();
    keys.remove(accountKey);
  }
}
