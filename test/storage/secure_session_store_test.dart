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

  SecureSessionStore storeOver(
    FakeSecureStorage system, {
    Future<bool> Function()? usable,
  }) => SecureSessionStore(
    storage: system,
    systemStoreUsable: usable ?? () async => true,
  );

  setUp(() {
    system = FakeSecureStorage();
    store = storeOver(system);
  });

  test('zapisuje, odczytuje i zastępuje sesję po kluczu konta', () async {
    await store.write(testSession(token: 'pierwszy'));
    await store.write(testSession(token: 'drugi'));
    await store.write(testSession(userId: 'inny', username: 'bartek'));

    final sessions = await storeOver(system).readAll();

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

  test('nieudane kasowanie jest zgłaszane i zostaje do ponowienia', () async {
    await store.write(testSession());
    system.unavailable = true;

    await expectLater(
      store.delete(testSession().accountKey),
      throwsA(isA<SessionDeleteFailed>()),
    );
    expect(store.undeleted, {testSession().accountKey});
    expect(await store.retryDeletes(), isFalse);

    // Sesja dalej jest w magazynie: po ponownym uruchomieniu konto by wróciło.
    system.unavailable = false;
    expect(await storeOver(system).readAll(), [testSession()]);

    expect(await store.retryDeletes(), isTrue);
    expect(store.undeleted, isEmpty);
    expect(system.data, isEmpty);
  });

  test(
    'po błędzie magazynu w trakcie sesja sprzed błędu nie znika po cichu',
    () async {
      await store.write(testSession());
      system.unavailable = true;
      // Zapis innego konta przenosi magazyn do pamięci.
      await store.write(testSession(userId: 'inny', username: 'bartek'));
      expect(store.isPersistent, isFalse);

      await expectLater(
        store.delete(testSession().accountKey),
        throwsA(isA<SessionDeleteFailed>()),
      );
      // Konto tylko z pamięci kasuje się bez błędu.
      await store.delete(
        testSession(userId: 'inny', username: 'bartek').accountKey,
      );
      expect(store.undeleted, {testSession().accountKey});
    },
  );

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
      expect(await storeOver(system).readAll(), isEmpty);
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

  group('sprawdzenie magazynu przed użyciem', () {
    test('niedostępny: wtyczka w ogóle nie jest wołana', () async {
      store = storeOver(system, usable: () async => false);

      await store.write(testSession());

      expect(await store.readAll(), [testSession()]);
      expect(store.isPersistent, isFalse);
      expect(system.calls, 0);
    });

    test('błąd sprawdzenia traktuje jak brak magazynu', () async {
      store = storeOver(system, usable: () => Future.error(Exception('x')));

      expect(await store.readAll(), isEmpty);
      expect(store.isPersistent, isFalse);
      expect(system.calls, 0);
    });

    test('sprawdza tylko raz', () async {
      var checks = 0;
      store = storeOver(
        system,
        usable: () async {
          checks++;
          return true;
        },
      );

      await store.readAll();
      await store.write(testSession());
      await store.delete(testSession().accountKey);

      expect(checks, 1);
      expect(store.isPersistent, isTrue);
    });
  });
}
