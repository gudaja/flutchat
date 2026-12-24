import 'dart:convert';

import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/storage/secret_store_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Zapis blokady: skrót kodu, wybrany czas i licznik błędnych prób. Licznik leży obok
/// skrótu, żeby przerwa po błędach przetrwała ponowne uruchomienie.
@immutable
final class AppLockRecord {
  const AppLockRecord({
    required this.pin,
    this.timeoutSeconds = defaultLockTimeout,
    this.failures = 0,
    this.lastFailure,
    this.biometric = false,
  });

  final PinHash pin;
  final int timeoutSeconds;

  /// Kolejne błędne próby od ostatniego poprawnego kodu.
  final int failures;

  /// Czas ostatniej błędnej próby (zegar urządzenia).
  final DateTime? lastFailure;

  /// Odblokowanie odciskiem palca albo twarzą włączone (obok kodu, który zawsze działa).
  /// Leży w tym samym zapisie co skrót kodu, więc nie da się go włączyć bez magazynu haseł.
  final bool biometric;

  AppLockRecord copyWith({
    PinHash? pin,
    int? timeoutSeconds,
    int? failures,
    DateTime? Function()? lastFailure,
    bool? biometric,
  }) => AppLockRecord(
    pin: pin ?? this.pin,
    timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
    failures: failures ?? this.failures,
    lastFailure: lastFailure == null ? this.lastFailure : lastFailure(),
    biometric: biometric ?? this.biometric,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'pin': pin.toJson(),
    'timeout': timeoutSeconds,
    'failures': failures,
    'lastFailure': lastFailure?.millisecondsSinceEpoch,
    if (biometric) 'biometric': true,
  };

  static AppLockRecord fromJson(Map<String, Object?> json) => AppLockRecord(
    pin: PinHash.fromJson(json['pin']! as Map<String, Object?>),
    timeoutSeconds: json['timeout'] as int? ?? defaultLockTimeout,
    failures: json['failures'] as int? ?? 0,
    lastFailure: switch (json['lastFailure']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    biometric: json['biometric'] == true,
  );
}

/// Gdzie leży [AppLockRecord].
abstract interface class AppLockStore {
  /// Czy zapis przetrwa zamknięcie programu. Bez tego blokady nie da się włączyć.
  Future<bool> get available;

  /// Zapis albo null, gdy kodu nie ma. Rzuca [AppLockStoreUnreadable], gdy magazynu nie da się
  /// teraz odczytać, i [AppLockStoreCorrupted], gdy zapis jest zepsuty.
  Future<AppLockRecord?> read();

  Future<void> write(AppLockRecord record);

  Future<void> delete();
}

/// Uszkodzony zapis blokady. Nie traktujemy go jak braku kodu: to otwierałoby aplikację
/// każdemu, kto zepsuje wpis.
class AppLockStoreCorrupted implements Exception {
  const AppLockStoreCorrupted();
}

/// Magazynu haseł nie da się teraz odczytać (zablokowany pęk kluczy, wolno wstająca
/// usługa, chwilowy błąd systemu). Zapis może być cały, więc to nie jest [AppLockStoreCorrupted]:
/// treść zostaje zakryta, a odczyt można ponowić.
class AppLockStoreUnreadable implements Exception {
  const AppLockStoreUnreadable();
}

/// [AppLockStore] w systemowym magazynie haseł (Keychain, Keystore, Secret Service,
/// Credential Manager). Na Linuksie bez Secret Service blokada jest niedostępna.
final class SecureAppLockStore implements AppLockStore {
  SecureAppLockStore({
    FlutterSecureStorage? storage,
    Future<bool> Function()? systemStoreUsable,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _usable = systemStoreUsable ?? systemSecretStoreUsable;

  static const key = 'flutchat.blokada';

  final FlutterSecureStorage _storage;
  final Future<bool> Function() _usable;
  late final Future<bool> _available = _check();

  Future<bool> _check() async {
    try {
      return await _usable();
    } on Exception {
      return false;
    }
  }

  @override
  Future<bool> get available => _available;

  @override
  Future<AppLockRecord?> read() async {
    if (!await available) return null;
    final String? value;
    try {
      value = await _storage.read(key: key);
    } catch (error) {
      debugPrint('Blokada: odczyt magazynu (${error.runtimeType})');
      throw const AppLockStoreUnreadable();
    }
    if (value == null) return null;
    try {
      return AppLockRecord.fromJson(jsonDecode(value) as Map<String, Object?>);
    } catch (_) {
      throw const AppLockStoreCorrupted();
    }
  }

  @override
  Future<void> write(AppLockRecord record) async {
    if (!await available) throw StateError('brak magazynu haseł');
    await _storage.write(key: key, value: jsonEncode(record.toJson()));
  }

  @override
  Future<void> delete() async {
    if (!await available) return;
    await _storage.delete(key: key);
  }
}

/// [AppLockStore] w pamięci (testy).
final class MemoryAppLockStore implements AppLockStore {
  MemoryAppLockStore([this.record, this.isAvailable = true]);

  AppLockRecord? record;
  bool isAvailable;

  @override
  Future<bool> get available async => isAvailable;

  @override
  Future<AppLockRecord?> read() async => record;

  @override
  Future<void> write(AppLockRecord record) async => this.record = record;

  @override
  Future<void> delete() async => record = null;
}
