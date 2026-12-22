import 'dart:convert';

import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// Systemowy magazyn w pamięci; może udawać brak Secret Service.
class FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final data = <String, String>{};
  bool unavailable = false;
  int calls = 0;

  void _check() {
    calls++;
    if (unavailable) {
      throw PlatformException(
        code: 'Libsecret error',
        message: 'The name org.freedesktop.secrets was not provided',
      );
    }
  }

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    return Map.of(data);
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    data[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    data.remove(key);
  }
}

void main() {
  late FakeSecureStorage system;
  late SecureSessionStore store;

  setUp(() {
    system = FakeSecureStorage();
    store = SecureSessionStore(system);
  });

  test('zapisuje, odczytuje i zastępuje sesję po kluczu konta', () async {
    await store.write(testSession(token: 'pierwszy'));
    await store.write(testSession(token: 'drugi'));
    await store.write(testSession(userId: 'inny', username: 'bartek'));

    final sessions = await SecureSessionStore(system).readAll();

    expect(sessions, hasLength(2));
    expect(
      sessions.firstWhere((s) => s.userId == 'uAbC123').authToken,
      'drugi',
    );
    expect(store.isPersistent, isTrue);
    expect(
      system.data.keys,
      everyElement(startsWith(SecureSessionStore.keyPrefix)),
    );
  });

  test('usuwa sesję', () async {
    await store.write(testSession());
    await store.delete(testSession().accountKey);

    expect(await store.readAll(), isEmpty);
    expect(system.data, isEmpty);
  });

  test('pomija uszkodzone wpisy i cudze klucze', () async {
    await store.write(testSession());
    system.data['${SecureSessionStore.keyPrefix}zly-json'] = '{nie json';
    system.data['${SecureSessionStore.keyPrefix}zle-pola'] = jsonEncode({
      'baseUrl': 5,
      'userId': null,
    });
    system.data['${SecureSessionStore.keyPrefix}tablica'] = '[1, 2]';
    system.data['inna.aplikacja'] = 'cokolwiek';

    final sessions = await store.readAll();

    expect(sessions.map((s) => s.accountKey), [testSession().accountKey]);
    expect(store.isPersistent, isTrue);
  });

  group('bez systemowego magazynu haseł', () {
    setUp(() => system.unavailable = true);

    test('odczyt nie rzuca i zgłasza brak trwałości', () async {
      expect(await store.readAll(), isEmpty);
      expect(store.isPersistent, isFalse);
    });

    test('sesja działa w pamięci do końca działania programu', () async {
      await store.write(testSession());

      expect(store.isPersistent, isFalse);
      expect(await store.readAll(), [testSession()]);

      // Nowy magazyn to nowe uruchomienie programu: sesji już nie ma.
      system.unavailable = false;
      expect(await SecureSessionStore(system).readAll(), isEmpty);
    });

    test('usuwanie działa w pamięci', () async {
      await store.write(testSession());
      await store.delete(testSession().accountKey);

      expect(await store.readAll(), isEmpty);
    });

    test('po pierwszym błędzie nie wraca do magazynu systemowego', () async {
      await store.readAll();
      final calls = system.calls;
      system.unavailable = false;

      await store.write(testSession());
      await store.readAll();

      expect(system.calls, calls);
      expect(system.data, isEmpty);
    });
  });

  test('błąd zapisu po udanym odczycie przenosi sesje do pamięci', () async {
    await store.readAll();
    system.unavailable = true;

    await store.write(testSession());

    expect(store.isPersistent, isFalse);
    expect(await store.readAll(), [testSession()]);
  });
}
