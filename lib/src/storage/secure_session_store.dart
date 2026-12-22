import 'dart:convert';

import 'package:flutchat/src/storage/secret_store_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:rc_core/rc_core.dart';

/// Magazyn, który wie, czy zapisane dane przetrwają zamknięcie programu.
abstract interface class PersistenceAware {
  /// Fałsz, gdy dane są tylko w pamięci i znikną po zamknięciu programu.
  bool get isPersistent;
}

/// Sesje w systemowym magazynie haseł (Keychain, Keystore, Secret Service, Credential Manager,
/// na web zaszyfrowany localStorage).
///
/// Gdy magazyn systemowy jest niedostępny (np. Linux bez Secret Service), do końca działania
/// programu sesje są tylko w pamięci, a [isPersistent] zwraca fałsz. Uszkodzony wpis jest
/// pomijany, żeby nie blokował startu.
///
/// Przed pierwszym użyciem magazyn jest sprawdzany (`systemStoreUsable`); domyślnie na Linuksie
/// przez D-Bus, bo tam błąd wtyczki kończy program, zamiast wrócić jako wyjątek.
final class SecureSessionStore implements SessionStore, PersistenceAware {
  SecureSessionStore({
    FlutterSecureStorage? storage,
    Future<bool> Function()? systemStoreUsable,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _systemStoreUsable = systemStoreUsable ?? systemSecretStoreUsable;

  static const keyPrefix = 'flutchat.sesja.';

  final FlutterSecureStorage _storage;
  final Future<bool> Function() _systemStoreUsable;
  final _memory = <String, Session>{};
  bool _systemAvailable = true;
  late final Future<bool> _usable = _checkUsable();

  @override
  bool get isPersistent => _systemAvailable;

  @override
  Future<List<Session>> readAll() async {
    if (await _useSystem()) {
      try {
        final entries = await _storage.readAll();
        return [
          for (final MapEntry(:key, :value) in entries.entries)
            if (key.startsWith(keyPrefix)) ?_decode(key, value),
        ];
      } catch (error) {
        _fallBackToMemory(error);
      }
    }
    return _memory.values.toList();
  }

  @override
  Future<void> write(Session session) async {
    if (await _useSystem()) {
      try {
        await _storage.write(
          key: _key(session.accountKey),
          value: jsonEncode(session.toJson()),
        );
        return;
      } catch (error) {
        _fallBackToMemory(error);
      }
    }
    _memory[session.accountKey] = session;
  }

  @override
  Future<void> delete(String accountKey) async {
    _memory.remove(accountKey);
    if (!await _useSystem()) return;
    try {
      await _storage.delete(key: _key(accountKey));
    } catch (error) {
      _fallBackToMemory(error);
    }
  }

  Future<bool> _useSystem() async => _systemAvailable && await _usable;

  Future<bool> _checkUsable() async {
    final bool usable;
    try {
      usable = await _systemStoreUsable();
    } on Exception catch (error) {
      _fallBackToMemory(error);
      return false;
    }
    if (!usable) _fallBackToMemory('brak Secret Service');
    return usable;
  }

  static String _key(String accountKey) => '$keyPrefix$accountKey';

  // Wpis może być uszkodzony na wiele sposobów (zły JSON, brak pola, zły typ pola, czyli
  // TypeError), dlatego łapiemy wszystko: taki wpis pomijamy, zamiast blokować start.
  Session? _decode(String key, String value) {
    try {
      return Session.fromJson(jsonDecode(value) as Map<String, Object?>);
    } catch (_) {
      debugPrint('Pominięto uszkodzony wpis sesji ($key).');
      return null;
    }
  }

  // Każdy błąd magazynu (PlatformException, brak wtyczki, błąd WebCrypto) oznacza to samo:
  // dalej pracujemy w pamięci. Nie wracamy do magazynu systemowego w tym uruchomieniu,
  // żeby sesje nie były rozrzucone między dwa miejsca.
  void _fallBackToMemory(Object error) {
    _systemAvailable = false;
    debugPrint(
      'Systemowy magazyn haseł niedostępny '
      '(${error is String ? error : error.runtimeType}); sesje tylko w pamięci.',
    );
  }
}
