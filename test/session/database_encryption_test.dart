// F-09: wybór szyfrowania baz, klucze kont, przełączanie otwartych baz, brak klucza.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/session/account_database_files.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';

import '../helpers/fakes.dart';
import '../storage/database_cipher_support.dart';

/// Otwarta baza konta jak w aplikacji: RcDatabase na wymiennym wykonawcy z kluczem.
final class _OpenAccount {
  _OpenAccount(this.path, this.key)
    : executor = SwitchableExecutor(
        _native(path, key),
        open: () => _native(path, key),
      ) {
    db = RcDatabase(executor);
  }

  final String path;
  final DatabaseKeyHolder key;
  final SwitchableExecutor executor;
  late final RcDatabase db;

  static NativeDatabase _native(String path, DatabaseKeyHolder key) =>
      NativeDatabase(
        File(path),
        setup: key.key == null
            ? null
            : (db) => applyDatabaseKey(db.execute, key.key),
      );

  Future<void> put(String id, String value) => db.customStatement(
    'INSERT OR REPLACE INTO server_cache (kind, id, value) VALUES (?, ?, ?)',
    ['test', id, value],
  );

  Future<List<String>> values() async => [
    for (final row
        in await db
            .customSelect(
              "SELECT value FROM server_cache WHERE kind = 'test' ORDER BY id",
            )
            .get())
      row.read<String>('value'),
  ];
}

void main() {
  late Directory dir;
  late MemoryDatabaseKeyStore keys;
  late MemoryDatabaseEncryptionPreference preference;
  final anna = testSession();
  final bartek = testSession(userId: 'uBartek', username: 'bartek');

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDownAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('f42_enc');
    keys = MemoryDatabaseKeyStore();
    preference = MemoryDatabaseEncryptionPreference();
  });

  tearDown(() => dir.delete(recursive: true));

  DatabaseEncryption create({bool cipher = true, bool supported = true}) {
    final encryption = DatabaseEncryption(
      keys: keys,
      preference: preference,
      directory: () => dir.path,
      cipherAvailable: () async => cipher,
      supported: supported,
    );
    addTearDown(encryption.dispose);
    return encryption;
  }

  String pathOf(Session session) =>
      '${dir.path}/${accountDatabaseName(session.accountKey)}.sqlite';

  Future<_OpenAccount> open(
    DatabaseEncryption encryption,
    Session session,
  ) async {
    final holder = DatabaseKeyHolder(await encryption.prepare(session));
    final account = _OpenAccount(pathOf(session), holder);
    addTearDown(account.db.close);
    await account.values();
    encryption.attach(session, account.executor, holder);
    return account;
  }

  group('wyłączone (domyślnie)', () {
    test('zwykła i nowa baza otwierają się bez magazynu haseł', () async {
      keys.failing = true;
      final encryption = create();
      expect(encryption.enabled, isFalse);
      expect(await encryption.prepare(anna), isNull);
      await createSampleDatabase(pathOf(anna));
      expect(await encryption.prepare(anna), isNull);
    });

    test('przeglądarka: bez przełącznika i bez szyfrowania', () async {
      preference.value = true;
      final encryption = create(supported: false);
      await encryption.load();
      expect(
        encryption.availability,
        DatabaseEncryptionAvailability.unsupported,
      );
      expect(await encryption.prepare(anna), isNull);
      expect(keys.keys, isEmpty);
    });

    test(
      'bez magazynu haseł (Linux bez Secret Service) włączyć się nie da',
      () async {
        keys.isAvailable = false;
        final encryption = create();
        await encryption.setEnabled(true);
        expect(
          encryption.availability,
          DatabaseEncryptionAvailability.noSecretStore,
        );
        expect(encryption.enabled, isFalse);
        expect(preference.value, isFalse);
      },
    );

    test('biblioteka SQLite bez szyfrowania: włączyć się nie da', () async {
      final encryption = create(cipher: false);
      await encryption.setEnabled(true);
      expect(encryption.availability, DatabaseEncryptionAvailability.noCipher);
      expect(encryption.enabled, isFalse);
    });
  });

  group('włączone', () {
    test(
      'nowa baza od razu zaszyfrowana, osobny klucz dla każdego konta',
      () async {
        preference.value = true;
        final encryption = create();
        final first = await open(encryption, anna);
        final second = await open(encryption, bartek);
        await first.put('a', secretText);
        await second.put('b', secretText);

        expect(first.key.key, matches(hexKeyPattern));
        expect(second.key.key, matches(hexKeyPattern));
        expect(first.key.key, isNot(second.key.key));
        expect(keys.keys[anna.accountKey], first.key.key);
        expect(keys.keys[bartek.accountKey], second.key.key);
        expectNoPlaintext(dir);
      },
    );

    test(
      'włączenie przełącza otwarte bazy w tle, zapytania czekają i działają',
      () async {
        final encryption = create();
        final first = await open(encryption, anna);
        final second = await open(encryption, bartek);
        for (var i = 0; i < 200; i++) {
          await first.put('$i', '$secretText $i');
        }
        await second.put('x', secretText);
        final progress = <double>[];
        encryption.addListener(() {
          if (encryption.conversion case final c?) progress.add(c.fraction);
        });

        final switching = encryption.setEnabled(true);
        // Zapisy w trakcie przełączania nie giną.
        final writes = [
          for (var i = 200; i < 220; i++) first.put('$i', '$secretText $i'),
        ];
        await switching;
        await Future.wait(writes);

        expect(encryption.failures, isEmpty);
        expect(preference.value, isTrue);
        expect(databaseFileState(first.path), DatabaseFileState.encrypted);
        expect(databaseFileState(second.path), DatabaseFileState.encrypted);
        expect(await first.values(), hasLength(220));
        expect(await second.values(), [secretText]);
        expect(keys.keys.keys, {anna.accountKey, bartek.accountKey});
        expect(progress, isNotEmpty);
        expect(progress.last, 1);
        await first.db.close();
        await second.db.close();
        expectNoPlaintext(dir);
      },
    );

    test('wyłączenie odszyfrowuje bazy i usuwa klucze', () async {
      preference.value = true;
      final encryption = create();
      final first = await open(encryption, anna);
      await first.put('a', secretText);

      await encryption.setEnabled(false);

      expect(databaseFileState(first.path), DatabaseFileState.plain);
      expect(first.key.key, isNull);
      expect(await first.values(), [secretText]);
      expect(keys.keys, isEmpty);
      expect(preference.value, isFalse);
    });

    test('przerwana zmiana kończy się przy następnym otwarciu konta', () async {
      await createSampleDatabase(pathOf(anna));
      // Wybór zapisany, a aplikacja zamknięta, zanim baza się przełączyła.
      preference.value = true;
      final encryption = create();
      final holder = DatabaseKeyHolder(await encryption.prepare(anna));
      expect(holder.key, isNull);
      final executor = SwitchableExecutor(
        openRaw(pathOf(anna)),
        open: () => openRaw(pathOf(anna), key: holder.key),
      );
      addTearDown(executor.close);
      await executor.ensureOpen(const RawUser());
      encryption.attach(anna, executor, holder);
      await encryption.settled;

      expect(databaseFileState(pathOf(anna)), DatabaseFileState.encrypted);
      expect(holder.key, keys.keys[anna.accountKey]);
      final rows = await executor.runSelect(
        'SELECT count(*) AS n FROM messages',
        [],
      );
      expect(rows.single['n'], 50);
    });

    test(
      'magazyn nie zapisał klucza: baza zostaje jawna i działa, błąd widać',
      () async {
        final encryption = create();
        final first = await open(encryption, anna);
        await first.put('a', secretText);
        keys.dropWrites = true;

        await encryption.setEnabled(true);

        expect(encryption.failures, {
          anna.accountKey: DatabaseConversionError.keyStore,
        });
        expect(encryption.failedSession(anna.accountKey), anna);
        expect(databaseFileState(first.path), DatabaseFileState.plain);
        expect(await first.values(), [secretText]);

        // Ponowienie, gdy magazyn znów działa.
        keys.dropWrites = false;
        await encryption.retry();
        expect(keys.refreshes, 1);
        expect(encryption.failures, isEmpty);
        expect(databaseFileState(first.path), DatabaseFileState.encrypted);
        expect(await first.values(), [secretText]);
      },
    );

    test('brak miejsca w trakcie: stara baza działa dalej', () async {
      final encryption = DatabaseEncryption(
        keys: keys,
        preference: preference,
        directory: () => dir.path,
        cipherAvailable: () async => true,
        supported: true,
        checkpoint: (step) {
          if (step == DatabaseConversionStep.rekey) {
            throw const FileSystemException(
              'zapis',
              'x',
              OSError('No space left on device', 28),
            );
          }
        },
      );
      addTearDown(encryption.dispose);
      final first = await open(encryption, anna);
      await first.put('a', secretText);

      await encryption.setEnabled(true);

      expect(encryption.failures, {
        anna.accountKey: DatabaseConversionError.noSpace,
      });
      expect(databaseFileState(first.path), DatabaseFileState.plain);
      expect(first.key.key, isNull);
      expect(await first.values(), [secretText]);
      expect(listFiles(dir), [
        '${accountDatabaseName(anna.accountKey)}.sqlite',
      ]);
    });
  });

  group('brak klucza', () {
    Future<List<int>> encryptedAccount(DatabaseEncryption encryption) async {
      final account = await open(encryption, anna);
      await account.put('a', secretText);
      await account.db.close();
      return File(pathOf(anna)).readAsBytesSync();
    }

    test('wyczyszczony magazyn: utrata, nic nie znika samo', () async {
      preference.value = true;
      final encryption = create();
      final before = await encryptedAccount(encryption);
      keys.keys.clear();

      await expectLater(
        encryption.prepare(anna),
        throwsA(
          isA<DatabaseKeyException>().having(
            (e) => e.kind,
            'kind',
            DatabaseKeyProblemKind.lost,
          ),
        ),
      );
      expect(
        encryption.problems[anna.accountKey]?.kind,
        DatabaseKeyProblemKind.lost,
      );
      expect(encryption.pendingProblems.single.session, anna);
      expect(File(pathOf(anna)).readAsBytesSync(), before);
    });

    test('zły klucz (baza z innego urządzenia): utrata', () async {
      preference.value = true;
      final encryption = create();
      await encryptedAccount(encryption);
      keys.keys[anna.accountKey] = generateDatabaseKey();

      await expectLater(
        encryption.prepare(anna),
        throwsA(isA<DatabaseKeyException>()),
      );
      expect(
        encryption.problems[anna.accountKey]?.kind,
        DatabaseKeyProblemKind.lost,
      );
    });

    test(
      'magazyn chwilowo niedostępny: stan chwilowy, po odblokowaniu działa',
      () async {
        preference.value = true;
        final encryption = create();
        final before = await encryptedAccount(encryption);
        keys.failing = true;

        await expectLater(
          encryption.prepare(anna),
          throwsA(
            isA<DatabaseKeyException>().having(
              (e) => e.kind,
              'kind',
              DatabaseKeyProblemKind.unavailable,
            ),
          ),
        );
        expect(
          encryption.problems[anna.accountKey]?.kind,
          DatabaseKeyProblemKind.unavailable,
        );
        expect(File(pathOf(anna)).readAsBytesSync(), before);

        keys.failing = false;
        await encryption.refreshKeys();
        expect(await encryption.prepare(anna), keys.keys[anna.accountKey]);
        expect(encryption.problems, isEmpty);
      },
    );

    test(
      'magazyn bez Secret Service, baza zaszyfrowana: stan chwilowy',
      () async {
        preference.value = true;
        final encryption = create();
        await encryptedAccount(encryption);
        keys.isAvailable = false;
        await expectLater(
          encryption.prepare(anna),
          throwsA(
            isA<DatabaseKeyException>().having(
              (e) => e.kind,
              'kind',
              DatabaseKeyProblemKind.unavailable,
            ),
          ),
        );
      },
    );

    test(
      '„Nie teraz” chowa problem; „Zacznij od nowa” usuwa bazę i klucz',
      () async {
        preference.value = true;
        final encryption = create();
        await encryptedAccount(encryption);
        keys.keys[anna.accountKey] = generateDatabaseKey();
        await expectLater(encryption.prepare(anna), throwsA(anything));

        encryption.dismiss(anna.accountKey);
        expect(encryption.pendingProblems, isEmpty);
        expect(encryption.problems, hasLength(1));
        encryption.showProblems();
        expect(encryption.pendingProblems, hasLength(1));

        await encryption.discard(anna.accountKey);
        expect(File(pathOf(anna)).existsSync(), isFalse);
        expect(keys.keys, isEmpty);
        expect(encryption.problems, isEmpty);
        // Od nowa: nowa, zaszyfrowana baza z nowym kluczem.
        final account = await open(encryption, anna);
        expect(account.key.key, keys.keys[anna.accountKey]);
      },
    );
  });

  test(
    'wylogowanie w trakcie szyfrowania: zmiana kończy się przed zamknięciem, '
    'potem znikają pliki i klucz tylko tego konta',
    () async {
      final paused = Completer<void>();
      final release = Completer<void>();
      final encryption = DatabaseEncryption(
        keys: keys,
        preference: preference,
        directory: () => dir.path,
        cipherAvailable: () async => true,
        supported: true,
        checkpoint: (step) async {
          if (step == DatabaseConversionStep.rekey && !paused.isCompleted) {
            paused.complete();
            await release.future;
          }
        },
      );
      addTearDown(encryption.dispose);
      final anne = await open(encryption, anna);
      final bart = await open(encryption, bartek);
      await anne.put('a', secretText);
      await bart.put('b', secretText);

      final enabling = encryption.setEnabled(true);
      await paused.future;
      // Wylogowanie jak w `openAccount`: odłączenie, zamknięcie, usunięcie plików i klucza.
      encryption.detach(anna.accountKey, anne.executor);
      final closing = anne.db.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      release.complete();
      await closing;
      await deleteAccountDatabase(
        accountDatabaseName(anna.accountKey),
        directory: dir.path,
      );
      await encryption.forget(anna.accountKey);
      await enabling;

      expect(encryption.failures, isEmpty);
      expect(keys.keys.keys, [bartek.accountKey]);
      expect(listFiles(dir), [
        '${accountDatabaseName(bartek.accountKey)}.sqlite',
      ]);
      expect(databaseFileState(bart.path), DatabaseFileState.encrypted);
      expect(await bart.values(), [secretText]);
    },
  );

  test('wylogowanie: klucz znika z magazynu', () async {
    preference.value = true;
    final encryption = create();
    final account = await open(encryption, anna);
    await open(encryption, bartek);
    await account.db.close();
    encryption.detach(anna.accountKey, account.executor);

    await encryption.forget(anna.accountKey);

    expect(keys.keys.keys, [bartek.accountKey]);
  });
}
