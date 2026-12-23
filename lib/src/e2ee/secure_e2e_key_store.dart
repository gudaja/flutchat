import 'dart:convert';

import 'package:flutchat/src/storage/secret_store_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Klucze E2EE jednego konta w systemowym magazynie haseł (jak sesje w `SecureSessionStore`):
/// klucz prywatny (JWK) i losowe hasło E2E do czasu potwierdzenia, że użytkownik je zapisał.
///
/// Nigdy nie trafiają do bazy konta ani do logów. Gdy magazyn systemowy jest niedostępny (np.
/// Linux bez Secret Service), klucze są tylko w pamięci: po ponownym uruchomieniu trzeba
/// podać hasło E2E. Uszkodzony wpis jest traktowany jak brak kluczy.
final class SecureE2eKeyStore implements E2eKeyStore {
  SecureE2eKeyStore(
    this.accountKey, {
    FlutterSecureStorage? storage,
    Future<bool> Function()? systemStoreUsable,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _systemStoreUsable = systemStoreUsable ?? systemSecretStoreUsable;

  static const keyPrefix = 'flutchat.e2e.';

  /// Konto (`Session.accountKey`): każde ma osobny wpis.
  final String accountKey;
  final FlutterSecureStorage _storage;
  final Future<bool> Function() _systemStoreUsable;
  E2eLocalKeys? _memory;
  bool _systemAvailable = true;
  late final Future<bool> _usable = _checkUsable();

  String get _key => '$keyPrefix$accountKey';

  /// Fałsz, gdy klucze są tylko w pamięci i znikną po zamknięciu programu.
  bool get isPersistent => _systemAvailable;

  @override
  Future<E2eLocalKeys?> read() async {
    if (await _useSystem()) {
      try {
        final value = await _storage.read(key: _key);
        return value == null ? null : _decode(value);
      } catch (error) {
        _fallBackToMemory(error);
      }
    }
    return _memory;
  }

  @override
  Future<void> write(E2eLocalKeys keys) async {
    if (await _useSystem()) {
      try {
        await _storage.write(key: _key, value: _encode(keys));
        return;
      } catch (error) {
        _fallBackToMemory(error);
      }
    }
    _memory = keys;
  }

  @override
  Future<void> delete() async {
    _memory = null;
    if (!await _useSystem()) return;
    try {
      await _storage.delete(key: _key);
    } catch (error) {
      _fallBackToMemory(error);
    }
  }

  static String _encode(E2eLocalKeys keys) => jsonEncode({
    'publicKey': keys.publicKey,
    'privateKey': keys.privateKey,
    'randomPassword': ?keys.randomPassword,
  });

  // Wpis może być uszkodzony na wiele sposobów (zły JSON, brak pola, zły typ): wtedy brak
  // kluczy, a klient poprosi o hasło E2E.
  E2eLocalKeys? _decode(String value) {
    try {
      final json = jsonDecode(value) as Map<String, Object?>;
      return E2eLocalKeys(
        publicKey: json['publicKey']! as String,
        privateKey: json['privateKey']! as String,
        randomPassword: json['randomPassword'] as String?,
      );
    } catch (_) {
      debugPrint('Pominięto uszkodzony wpis kluczy E2EE.');
      return null;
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

  // Jak w `SecureSessionStore`: po pierwszym błędzie do końca działania tylko pamięć, żeby
  // klucze nie były rozrzucone między dwa miejsca. Treść błędu bez szczegółów (mogłaby
  // zawierać dane wpisu).
  void _fallBackToMemory(Object error) {
    _systemAvailable = false;
    debugPrint(
      'Systemowy magazyn haseł niedostępny '
      '(${error is String ? error : error.runtimeType}); klucze E2EE tylko w pamięci.',
    );
  }
}
