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

/// Magazyn, który pamięta sesje, których nie udało się skasować: zostałyby po ponownym
/// uruchomieniu, choć konto wylogowano.
abstract interface class DeletionAware {
  /// Klucze kont, których sesji nie udało się skasować w tym uruchomieniu.
  Set<String> get undeleted;

  /// Ponawia kasowanie [undeleted]; prawda, gdy niczego już nie zostało.
  Future<bool> retryDeletes();
}

/// Nie udało się skasować sesji z systemowego magazynu haseł; wpis zostaje do ponowienia
/// ([DeletionAware.retryDeletes]).
final class SessionDeleteFailed implements Exception {
  const SessionDeleteFailed();

  @override
  String toString() => 'SessionDeleteFailed';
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
///
/// Nieudane kasowanie nie jest połykane: [delete] rzuca [SessionDeleteFailed], a klucz zostaje
/// w [undeleted], bo wpis w magazynie wróciłby po ponownym uruchomieniu (np. po „Nie pamiętam
/// kodu” konto bez kodu).
final class SecureSessionStore
    implements SessionStore, PersistenceAware, DeletionAware {
  SecureSessionStore({
    FlutterSecureStorage? storage,
    Future<bool> Function()? systemStoreUsable,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _systemStoreUsable = systemStoreUsable ?? systemSecretStoreUsable;

  static const keyPrefix = 'flutchat.sesja.';

  final FlutterSecureStorage _storage;
  final Future<bool> Function() _systemStoreUsable;
  final _memory = <String, Session>{};
  final _undeleted = <String>{};

  /// Konta, których sesja w tym uruchomieniu była w magazynie systemowym.
  final _inSystem = <String>{};
  bool _systemAvailable = true;
  late final Future<bool> _usable = _checkUsable();

  @override
  bool get isPersistent => _systemAvailable;

  @override
  Set<String> get undeleted => Set.unmodifiable(_undeleted);

  @override
  Future<bool> retryDeletes() async {
    for (final key in _undeleted.toList()) {
      try {
        await delete(key);
      } on SessionDeleteFailed {
        // Zostaje w [undeleted].
      }
    }
    return _undeleted.isEmpty;
  }

  @override
  Future<List<Session>> readAll() async {
    if (await _useSystem()) {
      try {
        final entries = await _storage.readAll();
        final sessions = [
          for (final MapEntry(:key, :value) in entries.entries)
            if (key.startsWith(keyPrefix)) ?_decode(key, value),
        ];
        _inSystem.addAll(sessions.map((session) => session.accountKey));
        return sessions;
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
        // Nowe logowanie na to konto: wpis jest znowu potrzebny.
        _undeleted.remove(session.accountKey);
        _inSystem.add(session.accountKey);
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
    final usable = await _usable;
    if (!usable) {
      // Sesje od początku tylko w pamięci: w magazynie nic po nich nie zostało.
      _undeleted.remove(accountKey);
      return;
    }
    if (!_systemAvailable) {
      // Magazyn zawiódł w trakcie działania. Wpis sprzed błędu dalej tam jest, a drugi raz
      // do magazynu w tym uruchomieniu nie idziemy.
      if (!_inSystem.contains(accountKey)) return;
      _undeleted.add(accountKey);
      throw const SessionDeleteFailed();
    }
    try {
      await _storage.delete(key: _key(accountKey));
      _undeleted.remove(accountKey);
      _inSystem.remove(accountKey);
    } catch (error) {
      // Nie przechodzimy do pamięci: wpis dalej jest w magazynie i wróci po ponownym
      // uruchomieniu, więc wołający musi o tym wiedzieć.
      _undeleted.add(accountKey);
      debugPrint('Kasowanie sesji z magazynu haseł (${error.runtimeType})');
      throw const SessionDeleteFailed();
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
