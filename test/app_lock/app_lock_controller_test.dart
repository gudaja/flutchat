import 'dart:convert';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

/// Mało przebiegów PBKDF2, żeby testy były szybkie; algorytm ten sam.
const _iterations = 10;

class _Clock {
  DateTime now = DateTime(2026, 12, 24, 12);
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

/// [_Storage], którego odczyt można chwilowo zepsuć (zablokowany pęk kluczy).
class _ThrowingStorage extends _Storage {
  bool readFails = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (readFails) throw PlatformException(code: 'locked');
    return super.read(key: key);
  }
}

class _Storage extends Fake implements FlutterSecureStorage {
  final values = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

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
  }) async => value == null ? values.remove(key) : values[key] = value;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values.remove(key);
}

/// Magazyn w pamięci, którego odczyt i zapis można chwilowo zepsuć.
class _FlakyStore implements AppLockStore {
  final _memory = MemoryAppLockStore();
  bool readFails = false;
  bool writeFails = false;

  AppLockRecord? get record => _memory.record;

  @override
  Future<bool> get available async => true;

  @override
  Future<AppLockRecord?> read() async {
    if (readFails) throw const AppLockStoreUnreadable();
    return _memory.read();
  }

  @override
  Future<void> write(AppLockRecord record) async {
    if (writeFails) throw StateError('magazyn niedostępny');
    await _memory.write(record);
  }

  @override
  Future<void> delete() => _memory.delete();
}

Future<AppLockController> _controller(AppLockStore store, _Clock clock) async {
  final lock = AppLockController(
    store: store,
    clock: clock.call,
    iterations: _iterations,
  );
  addTearDown(lock.dispose);
  await lock.load();
  return lock;
}

void main() {
  group('PinHash', () {
    test('sól jest losowa, kod nie jest zapisany jawnie', () async {
      final a = await PinHash.create('123456', iterations: _iterations);
      final b = await PinHash.create('123456', iterations: _iterations);
      expect(a.salt, isNot(b.salt));
      expect(a.hash, isNot(b.hash));
      final json = jsonEncode(a.toJson());
      expect(json, isNot(contains('123456')));
      expect(await a.matches('123456'), isTrue);
      expect(await a.matches('123457'), isFalse);
      final restored = PinHash.fromJson(
        jsonDecode(json) as Map<String, Object?>,
      );
      expect(await restored.matches('123456'), isTrue);
    });

    test('skrót to PBKDF2-HMAC-SHA256 z zapisaną liczbą przebiegów', () async {
      // Wektor z RFC 7914, §11 (PBKDF2-HMAC-SHA256, P="passwd", S="salt", c=1).
      final hash = PinHash(
        salt: utf8.encode('salt'),
        hash: _hex(
          '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
        ),
        iterations: 1,
      );
      expect(await hash.matches('passwd'), isTrue);
      expect(pinIterations, greaterThanOrEqualTo(600000));
    });

    test('kod to dokładnie sześć cyfr', () {
      expect(isValidPin('123456'), isTrue);
      expect(isValidPin('12345'), isFalse);
      expect(isValidPin('1234567'), isFalse);
      expect(isValidPin('12345a'), isFalse);
      expect(isValidPin('١٢٣٤٥٦'), isFalse);
    });
  });

  group('zasady', () {
    test('przerwa rośnie po kolejnych błędach', () {
      expect(
        [for (var i = 1; i <= 10; i++) retryDelay(i).inSeconds],
        [0, 0, 0, 0, 30, 60, 300, 900, 3600, 3600],
      );
    });

    test('wymóg serwera jak w aplikacji mobilnej', () {
      ServerLockRule rule(bool force, int after) => ServerLockRule.fromSettings(
        ServerSettings({
          'Force_Screen_Lock': force,
          'Force_Screen_Lock_After': after,
        }),
      );
      expect(rule(false, 60).maxTimeout, isNull);
      expect(rule(true, 0).maxTimeout, isNull);
      expect(rule(true, 120).maxTimeout, 120);
      final combined = LockRequirement.combine({
        'a': rule(true, 600),
        'b': rule(true, 120),
        'c': rule(false, 5),
      });
      expect(combined.forced, isTrue);
      expect(combined.maxTimeout, 120);
      expect(combined.servers, ['a', 'b']);
      expect(combined.effectiveTimeout(1800), 120);
      expect(combined.effectiveTimeout(60), 60);
    });
  });

  group('AppLockController', () {
    late _Clock clock;
    setUp(() => clock = _Clock());

    test(
      'bez kodu aplikacja jest otwarta, z kodem zablokowana po starcie',
      () async {
        final store = MemoryAppLockStore();
        final open = await _controller(store, clock);
        expect(open.status, AppLockStatus.unlocked);
        expect(open.enabled, isFalse);
        await open.setPin('246810');
        expect(open.isLocked, isFalse);

        final restarted = await _controller(store, clock);
        expect(restarted.status, AppLockStatus.locked);
        expect(await restarted.unlock('246810'), isA<Unlocked>());
        expect(restarted.status, AppLockStatus.unlocked);
      },
    );

    test('do wczytania zapisu treść jest zakryta', () {
      final lock = AppLockController(store: MemoryAppLockStore());
      addTearDown(lock.dispose);
      expect(lock.status, AppLockStatus.checking);
      expect(lock.isLocked, isTrue);
    });

    test('cofnięty zegar nie wydłuża przerwy po błędach', () async {
      final store = MemoryAppLockStore();
      await (await _controller(store, clock)).setPin('246810');
      final lock = await _controller(store, clock);
      for (var i = 0; i <= freeAttempts; i++) {
        await lock.unlock('000000');
      }
      expect(lock.retryAt, clock.now.add(const Duration(seconds: 30)));
      // Zła próba przy zegarze w przyszłości (np. czas lokalny w RTC), potem korekta.
      clock.advance(const Duration(days: -1));
      expect(
        lock.retryAt!.difference(clock.now),
        lessThanOrEqualTo(const Duration(seconds: 30)),
      );
      clock.advance(const Duration(seconds: 31));
      expect(await lock.unlock('246810'), isA<Unlocked>());
    });

    test('przerwa po błędach przetrwa ponowne uruchomienie', () async {
      final store = MemoryAppLockStore();
      await (await _controller(store, clock)).setPin('246810');
      var lock = await _controller(store, clock);
      for (var i = 1; i <= freeAttempts; i++) {
        final result = await lock.unlock('000000');
        expect(result, isA<WrongPin>());
        expect((result as WrongPin).retryAt, isNull);
      }
      final fifth = await lock.unlock('000000') as WrongPin;
      expect(fifth.failures, 5);
      expect(fifth.retryAt, clock.now.add(const Duration(seconds: 30)));

      // Nowe uruchomienie nie zeruje licznika ani przerwy.
      lock = await _controller(store, clock);
      expect(lock.failures, 5);
      expect(await lock.unlock('246810'), isA<MustWait>());
      clock.advance(const Duration(seconds: 31));
      final sixth = await lock.unlock('111111') as WrongPin;
      expect(sixth.retryAt, clock.now.add(const Duration(minutes: 1)));
      clock.advance(const Duration(minutes: 2));
      expect(await lock.unlock('246810'), isA<Unlocked>());
      expect(lock.failures, 0);
      expect(store.record!.failures, 0);
    });

    test('blokuje się po czasie w tle', () async {
      final store = MemoryAppLockStore();
      final lock = await _controller(store, clock);
      await lock.setPin('246810', timeoutSeconds: 300);
      lock.lifecycleChanged(AppLifecycleState.inactive);
      lock.lifecycleChanged(AppLifecycleState.hidden);
      lock.lifecycleChanged(AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 4));
      expect(lock.hidesContent, isFalse);
      lock
        ..lifecycleChanged(AppLifecycleState.resumed)
        ..reportActivity();
      expect(lock.isLocked, isFalse);

      lock.lifecycleChanged(AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 5));
      // Powiadomienia już bez treści, zanim użytkownik wróci.
      expect(lock.hidesContent, isTrue);
      lock.lifecycleChanged(AppLifecycleState.resumed);
      expect(lock.status, AppLockStatus.locked);
    });

    test('„od razu” blokuje przy wyjściu z aplikacji', () async {
      final lock = await _controller(MemoryAppLockStore(), clock);
      await lock.setPin('246810', timeoutSeconds: 0);
      lock.lifecycleChanged(AppLifecycleState.inactive);
      expect(lock.isLocked, isFalse);
      lock.lifecycleChanged(AppLifecycleState.hidden);
      expect(lock.status, AppLockStatus.locked);
    });

    test(
      'zamknięcie okna („wstecz” na Androidzie) blokuje bez czekania',
      () async {
        // Silnik przeżywa aktywność, więc powrót nie zaczyna od nowego uruchomienia.
        final lock = await _controller(MemoryAppLockStore(), clock);
        await lock.setPin('246810', timeoutSeconds: 300);
        lock
          ..lifecycleChanged(AppLifecycleState.inactive)
          ..lifecycleChanged(AppLifecycleState.hidden)
          ..lifecycleChanged(AppLifecycleState.paused);
        expect(lock.isLocked, isFalse);
        lock.lifecycleChanged(AppLifecycleState.detached);
        expect(lock.status, AppLockStatus.locked);
      },
    );

    test('blokuje się po czasie bez użycia', () async {
      final lock = await _controller(MemoryAppLockStore(), clock);
      await lock.setPin('246810', timeoutSeconds: 60);
      clock.advance(const Duration(seconds: 50));
      lock.reportActivity();
      clock.advance(const Duration(seconds: 50));
      lock.lifecycleChanged(AppLifecycleState.resumed);
      expect(lock.isLocked, isFalse);
      clock.advance(const Duration(seconds: 11));
      expect(lock.hidesContent, isTrue);
      lock.lifecycleChanged(AppLifecycleState.resumed);
      expect(lock.status, AppLockStatus.locked);
    });

    test(
      'pierwszy ruch po uśpieniu komputera blokuje, a nie liczy od nowa',
      () async {
        final lock = await _controller(MemoryAppLockStore(), clock);
        await lock.setPin('246810', timeoutSeconds: 300);
        // Uśpienie: zegar ścienny idzie, a zegar monotoniczny i liczniki czasu stoją;
        // na pulpicie po wybudzeniu nie musi przyjść zmiana stanu aplikacji.
        clock.advance(const Duration(hours: 8));
        lock.reportActivity();
        expect(lock.status, AppLockStatus.locked);
      },
    );

    testWidgets('po wybudzeniu komputera blokuje się sama, bez ruchu', (
      tester,
    ) async {
      final lock = AppLockController(
        store: MemoryAppLockStore(),
        clock: clock.call,
        iterations: _iterations,
      );
      addTearDown(lock.dispose);
      await tester.runAsync(() async {
        await lock.load();
        await lock.setPin('246810', timeoutSeconds: 1800);
      });
      // Licznik czasu w udawanym czasie testu.
      lock.reportActivity();
      await tester.pump(const Duration(minutes: 5));
      expect(lock.isLocked, isFalse);
      // Uśpienie: zegar ścienny poszedł o godziny, licznik czasu stał.
      clock.advance(const Duration(hours: 8));
      await tester.pump(const Duration(minutes: 1));
      expect(lock.status, AppLockStatus.locked);
    });

    test('blokada w trakcie wyłączania nie zostawia ekranu bez kodu', () async {
      final lock = await _controller(MemoryAppLockStore(), clock);
      await lock.setPin('246810', timeoutSeconds: 0);
      // Okno „Wyłącz blokadę” sprawdziło kod, a zanim wyłączyło, aplikacja zeszła w tło.
      expect(await lock.verify('246810'), isTrue);
      lock.lifecycleChanged(AppLifecycleState.hidden);
      expect(lock.status, AppLockStatus.locked);
      expect(await lock.disable(), isTrue);
      lock.lifecycleChanged(AppLifecycleState.resumed);
      // Bez kodu nie ma czym odblokować: ekran blokady zostałby na zawsze.
      expect(lock.isLocked, isFalse);
    });

    test('ręczna blokada tylko z kodem', () async {
      final lock = await _controller(MemoryAppLockStore(), clock);
      lock.lockNow();
      expect(lock.isLocked, isFalse);
      await lock.setPin('246810');
      lock.lockNow();
      expect(lock.status, AppLockStatus.locked);
    });

    test('akcje czekają na odblokowanie', () async {
      final store = MemoryAppLockStore();
      await (await _controller(store, clock)).setPin('246810');
      final lock = await _controller(store, clock);
      final done = <String>[];
      lock
        ..whenUnlocked(() => done.add('link'))
        ..whenUnlocked(() => done.add('powiadomienie'));
      expect(done, isEmpty);
      await lock.unlock('000000');
      expect(done, isEmpty);
      await lock.unlock('246810');
      expect(done, ['link', 'powiadomienie']);
      lock.whenUnlocked(() => done.add('od razu'));
      expect(done.last, 'od razu');
    });

    test('serwer wymusza blokadę i skraca czas', () async {
      final store = MemoryAppLockStore();
      final lock = await _controller(store, clock);
      final waiting = <String>[];
      lock.setServerRules({
        'konto': const ServerLockRule(force: true, afterSeconds: 120),
      });
      expect(lock.needsSetup, isTrue);
      lock.whenUnlocked(() => waiting.add('powiadomienie'));
      expect(waiting, isEmpty);
      await lock.setPin('246810', timeoutSeconds: 1800);
      expect(lock.needsSetup, isFalse);
      expect(waiting, ['powiadomienie']);
      expect(lock.chosenTimeout, 1800);
      expect(lock.timeout, 120);
      // Wymaganej blokady nie da się wyłączyć.
      expect(await lock.disable(), isFalse);
      expect(lock.enabled, isTrue);

      // Serwer przestał wymagać: blokada zostaje, jak w oryginale.
      lock.setServerRules({
        'konto': const ServerLockRule(force: false, afterSeconds: 120),
      });
      expect(lock.enabled, isTrue);
      expect(lock.timeout, 1800);
      expect(await lock.disable(), isTrue);
      expect(store.record, isNull);
    });

    test('bez magazynu haseł blokady nie da się włączyć ani wymusić', () async {
      final lock = await _controller(MemoryAppLockStore(null, false), clock);
      expect(lock.available, isFalse);
      lock.setServerRules({
        'konto': const ServerLockRule(force: true, afterSeconds: 0),
      });
      expect(lock.needsSetup, isFalse);
      expect(() => lock.setPin('246810'), throwsStateError);
    });

    test('reset po zapomnianym kodzie usuwa kod i odłożone akcje', () async {
      final store = MemoryAppLockStore();
      await (await _controller(store, clock)).setPin('246810');
      final lock = await _controller(store, clock);
      final done = <String>[];
      lock.whenUnlocked(() => done.add('powiadomienie'));
      await lock.reset();
      expect(lock.status, AppLockStatus.unlocked);
      expect(lock.enabled, isFalse);
      expect(store.record, isNull);
      expect(done, isEmpty);
    });

    test('chwilowy błąd odczytu magazynu to nie uszkodzony zapis', () async {
      final storage = _ThrowingStorage();
      final store = SecureAppLockStore(
        storage: storage,
        systemStoreUsable: () async => true,
      );
      await (await _controller(store, clock)).setPin('246810');
      storage.readFails = true;

      final lock = await _controller(store, clock);
      expect(lock.status, AppLockStatus.locked, reason: 'treść zakryta');
      expect(lock.unreadable, isTrue);
      expect(lock.corrupted, isFalse);
      expect(lock.enabled, isTrue);
      expect(await lock.retryRead(), isFalse);
      expect(lock.isLocked, isTrue);

      storage.readFails = false;
      expect(await lock.retryRead(), isTrue);
      expect(lock.unreadable, isFalse);
      expect(lock.status, AppLockStatus.locked, reason: 'trzeba wpisać kod');
      expect(await lock.unlock('246810'), isA<Unlocked>());
      expect(storage.values, isNotEmpty, reason: 'kod nie został skasowany');
    });

    test('powrót aplikacji na wierzch ponawia odczyt magazynu', () async {
      final store = _FlakyStore();
      await (await _controller(store, clock)).setPin('246810');
      store.readFails = true;
      final lock = await _controller(store, clock);
      expect(lock.unreadable, isTrue);

      store.readFails = false;
      lock
        ..lifecycleChanged(AppLifecycleState.hidden)
        ..lifecycleChanged(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(lock.unreadable, isFalse);
      expect(lock.status, AppLockStatus.locked);
      expect(lock.enabled, isTrue);
    });

    test('odczyt po błędzie bez kodu w magazynie otwiera aplikację', () async {
      final store = _FlakyStore()..readFails = true;
      final lock = await _controller(store, clock);
      expect(lock.isLocked, isTrue);
      store.readFails = false;
      expect(await lock.retryRead(), isTrue);
      expect(lock.status, AppLockStatus.unlocked);
    });

    test('druga kopia programu nie dodaje darmowych prób', () async {
      final store = MemoryAppLockStore();
      await (await _controller(store, clock)).setPin('246810');
      // Dwie karty albo dwie kopie programu wczytały zapis jednocześnie.
      final first = await _controller(store, clock);
      final second = await _controller(store, clock);
      for (var i = 0; i < freeAttempts; i++) {
        await first.unlock('000000');
      }
      expect(store.record!.failures, freeAttempts);

      final result = await second.unlock('000000') as WrongPin;
      expect(result.failures, freeAttempts + 1);
      expect(result.retryAt, clock.now.add(const Duration(seconds: 30)));
      expect(await first.unlock('246810'), isA<MustWait>());
    });

    test(
      'przerwa zapisana przez inną kopię obowiązuje przed sprawdzeniem kodu',
      () async {
        final store = MemoryAppLockStore();
        await (await _controller(store, clock)).setPin('246810');
        final first = await _controller(store, clock);
        final second = await _controller(store, clock);
        for (var i = 0; i <= freeAttempts; i++) {
          await first.unlock('000000');
        }
        // Nawet dobry kod nie jest sprawdzany w czasie przerwy z innej kopii.
        expect(await second.unlock('246810'), isA<MustWait>());
        expect(second.failures, freeAttempts + 1);
      },
    );

    test('nieudany zapis licznika: próba się liczy, kolejna czeka', () async {
      final store = _FlakyStore();
      await (await _controller(store, clock)).setPin('246810');
      final lock = await _controller(store, clock);
      store.writeFails = true;

      final wrong = await lock.unlock('000000') as WrongPin;
      expect(wrong.failures, 1);
      expect(lock.counterUnsaved, isTrue);
      expect(lock.retryAt, clock.now.add(AppLockController.unsavedPause));
      // Zapis dalej nie działa: kolejne sprawdzenie dopiero po przerwie.
      expect(await lock.unlock('246810'), isA<MustWait>());
      clock.advance(AppLockController.unsavedPause);
      expect(await lock.unlock('246810'), isA<Unlocked>());
    });

    test('po udanym zapisie licznika kolejna próba bez czekania', () async {
      final store = _FlakyStore();
      await (await _controller(store, clock)).setPin('246810');
      final lock = await _controller(store, clock);
      store.writeFails = true;
      await lock.unlock('000000');
      expect(lock.retryAt, isNotNull);

      store.writeFails = false;
      final second = await lock.unlock('111111') as WrongPin;
      expect(second.failures, 2);
      expect(second.retryAt, isNull);
      expect(store.record!.failures, 2);
      expect(lock.counterUnsaved, isFalse);
    });

    test('uszkodzony zapis nie otwiera aplikacji', () async {
      final storage = _Storage()
        ..values[SecureAppLockStore.key] = '{"zepsuty":';
      final store = SecureAppLockStore(
        storage: storage,
        systemStoreUsable: () async => true,
      );
      final lock = await _controller(store, clock);
      expect(lock.status, AppLockStatus.locked);
      expect(lock.corrupted, isTrue);
      expect(await lock.unlock('246810'), isA<WrongPin>());
      await lock.reset();
      expect(storage.values, isEmpty);
    });

    test('zapis w magazynie haseł bez kodu jawnie', () async {
      final storage = _Storage();
      final store = SecureAppLockStore(
        storage: storage,
        systemStoreUsable: () async => true,
      );
      final lock = await _controller(store, clock);
      await lock.setPin('975310');
      final saved = storage.values[SecureAppLockStore.key]!;
      expect(saved, isNot(contains('975310')));
      expect(jsonDecode(saved), containsPair('timeout', defaultLockTimeout));
      expect((await _controller(store, clock)).status, AppLockStatus.locked);
    });
  });
}

Uint8List _hex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);
