// F-09: przełączanie szyfrowania pliku bazy (kopia obok, sprawdzenie, podmiana) na
// prawdziwej bibliotece SQLite3MultipleCiphers z `hooks: user_defines` w pubspec.yaml.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_data/rc_data.dart';

import 'database_cipher_support.dart';

void main() {
  late Directory dir;
  late DatabaseFiles files;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('f42_cipher');
    files = DatabaseFiles(dir.path, 'konto_test');
  });

  tearDown(() => dir.delete(recursive: true));

  test('biblioteka to SQLite3MultipleCiphers z FTS5', () async {
    expect(await cipherLibraryAvailable(), isTrue);
    final db = NativeDatabase.memory();
    addTearDown(db.close);
    await db.ensureOpen(const RawUser());
    await db.runCustom('CREATE VIRTUAL TABLE t USING fts5(x)');
  });

  test('klucz: 64 znaki szesnastkowe, za każdym razem inny', () {
    final keys = {for (var i = 0; i < 20; i++) generateDatabaseKey()};
    expect(keys, hasLength(20));
    expect(keys, everyElement(matches(hexKeyPattern)));
  });

  test('zły format klucza nie trafia do polecenia', () {
    final statements = <String>[];
    expect(
      () => applyDatabaseKey(statements.add, "abc'; DROP TABLE x; --"),
      throwsArgumentError,
    );
    expect(statements, isEmpty);
  });

  test('błąd ustawienia klucza nie powtarza polecenia z kluczem', () {
    final key = generateDatabaseKey();
    Object? caught;
    try {
      applyDatabaseKey((sql) {
        if (sql.contains('key')) throw Exception('SqliteException: $sql');
      }, key);
    } on Object catch (error) {
      caught = error;
    }
    expect(caught, isA<DatabaseConversionFailed>());
    expect('$caught', isNot(contains(key)));
  });

  test('stan pliku: brak, pusty, jawny, zaszyfrowany', () async {
    expect(files.state(), DatabaseFileState.missing);
    File(files.path).writeAsBytesSync([]);
    expect(files.state(), DatabaseFileState.missing);
    File(files.path).deleteSync();
    await createSampleDatabase(files.path);
    expect(files.state(), DatabaseFileState.plain);
    await convertDatabase(files, fromKey: null, toKey: generateDatabaseKey());
    expect(files.state(), DatabaseFileState.encrypted);
  });

  group('włączenie i wyłączenie', () {
    test('zaszyfrowany plik: bez nagłówka SQLite i bez tekstu wiadomości, '
        'bez jawnych pozostałości obok', () async {
      await createSampleDatabase(files.path);
      final before = await readSample(files.path);
      final key = generateDatabaseKey();
      final steps = <DatabaseConversionStep>[];
      await convertDatabase(
        files,
        fromKey: null,
        toKey: key,
        onProgress: (step, _) => steps.add(step),
      );

      expectNoPlaintext(dir);
      expect(listFiles(dir), ['konto_test.sqlite']);
      expect(steps.toSet(), DatabaseConversionStep.values.toSet());
      // Zaszyfrowana baza: te same dane, szukanie pełnotekstowe działa.
      expect(await readSample(files.path, key: key), before);
      expect(await searchSample(files.path, key: key, 'kota'), [1]);
    });

    test('bez klucza i ze złym kluczem baza się nie otwiera', () async {
      await createSampleDatabase(files.path);
      final key = generateDatabaseKey();
      await convertDatabase(files, fromKey: null, toKey: key);

      expect(await databaseKeyMatches(files.path, key), isTrue);
      expect(
        await databaseKeyMatches(files.path, generateDatabaseKey()),
        isFalse,
      );
      await expectLater(readSample(files.path), throwsA(anything));
    });

    test('wyłączenie przywraca zwykłą bazę z tymi samymi danymi', () async {
      await createSampleDatabase(files.path);
      final before = await readSample(files.path);
      final key = generateDatabaseKey();
      await convertDatabase(files, fromKey: null, toKey: key);
      await convertDatabase(files, fromKey: key, toKey: null);

      expect(files.state(), DatabaseFileState.plain);
      expect(await readSample(files.path), before);
      expect(await searchSample(files.path, 'kota'), [1]);
      expect(listFiles(dir), ['konto_test.sqlite']);
    });

    test(
      'baza konta (RcDatabase): wersja schematu i dane przechodzą',
      () async {
        final key = generateDatabaseKey();
        final plain = RcDatabase(NativeDatabase(File(files.path)));
        await plain.customStatement(
          'INSERT INTO server_cache (kind, id, value) VALUES (?, ?, ?)',
          ['test', 'a', '"$secretText"'],
        );
        await plain.close();

        await convertDatabase(files, fromKey: null, toKey: key);
        expectNoPlaintext(dir);

        final encrypted = RcDatabase(
          NativeDatabase(
            File(files.path),
            setup: (db) => applyDatabaseKey(db.execute, key),
          ),
        );
        addTearDown(encrypted.close);
        final rows = await encrypted
            .customSelect("SELECT value FROM server_cache WHERE kind = 'test'")
            .get();
        expect(rows.single.read<String>('value'), '"$secretText"');
        final version = await encrypted
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.data.values.single, RcDatabase.currentSchemaVersion);
      },
    );

    test(
      'zmiany zapisane w zaszyfrowanej bazie (też dziennik) są szyfrowane',
      () async {
        final key = generateDatabaseKey();
        await createSampleDatabase(files.path);
        await convertDatabase(files, fromKey: null, toKey: key);
        final db = NativeDatabase(
          File(files.path),
          setup: (db) {
            applyDatabaseKey(db.execute, key);
            db.execute('PRAGMA journal_mode = WAL');
          },
        );
        await db.ensureOpen(const RawUser());
        await db.runInsert('INSERT INTO messages (id, text) VALUES (?, ?)', [
          1000,
          'drugi $secretText w dzienniku',
        ]);
        // Dziennik WAL jest jeszcze otwarty: jego treść też ma być nieczytelna.
        expect(File('${files.path}-wal').existsSync(), isTrue);
        expectNoPlaintext(dir);
        await db.close();
        expectNoPlaintext(dir);
      },
    );
  });

  group('przerwanie w każdym kroku zostawia działającą starą bazę', () {
    for (final encrypting in [true, false]) {
      for (final step in DatabaseConversionStep.values) {
        test('${encrypting ? 'włączanie' : 'wyłączanie'}, krok ${step.name}', () async {
          final key = generateDatabaseKey();
          await createSampleDatabase(files.path);
          if (!encrypting)
            await convertDatabase(files, fromKey: null, toKey: key);
          final oldKey = encrypting ? null : key;
          final before = await readSample(files.path, key: oldKey);

          // Zabicie aplikacji: praca staje w miejscu i nigdy nie wraca, nic nie sprząta.
          final reached = Completer<void>();
          unawaited(
            convertDatabase(
              files,
              fromKey: oldKey,
              toKey: encrypting ? key : null,
              checkpoint: (current) {
                if (current != step) return null;
                reached.complete();
                return Completer<void>().future;
              },
            ),
          );
          await reached.future;
          // Kopia mogła powstać tylko w połowie: kolejne uruchomienie ją usuwa.
          if (step.index > DatabaseConversionStep.copy.index) {
            expect(File(files.copyPath).existsSync(), isTrue);
          }
          File('${files.copyPath}-journal').writeAsStringSync('urwany zapis');

          files.removeLeftovers();
          expect(files.hasLeftovers, isFalse);
          expect(
            files.state(),
            encrypting ? DatabaseFileState.plain : DatabaseFileState.encrypted,
          );
          expect(await readSample(files.path, key: oldKey), before);
          // A następna próba przechodzi.
          await convertDatabase(
            files,
            fromKey: oldKey,
            toKey: encrypting ? key : null,
          );
          expect(
            await readSample(files.path, key: encrypting ? key : null),
            before,
          );
        });
      }
    }

    test('kopia urwana w połowie (śmieci w pliku kopii) nie szkodzi', () async {
      await createSampleDatabase(files.path);
      File(files.copyPath).writeAsBytesSync(List.filled(5000, 7));
      File('${files.copyPath}-wal').writeAsStringSync('x');
      final key = generateDatabaseKey();
      await convertDatabase(files, fromKey: null, toKey: key);
      expect(await searchSample(files.path, key: key, 'kota'), [1]);
      expect(listFiles(dir), ['konto_test.sqlite']);
    });
  });

  group('błąd w trakcie: stara baza zostaje, kopia znika', () {
    for (final step in DatabaseConversionStep.values) {
      test('brak miejsca na dysku w kroku ${step.name}', () async {
        await createSampleDatabase(files.path);
        final before = await readSample(files.path);
        await expectLater(
          convertDatabase(
            files,
            fromKey: null,
            toKey: generateDatabaseKey(),
            checkpoint: (current) {
              if (current == step) {
                throw const FileSystemException(
                  'zapis',
                  'x',
                  OSError('No space left on device', 28),
                );
              }
            },
          ),
          throwsA(
            isA<DatabaseConversionFailed>().having(
              (e) => e.reason,
              'reason',
              DatabaseConversionError.noSpace,
            ),
          ),
        );
        expect(files.state(), DatabaseFileState.plain);
        expect(await readSample(files.path), before);
        expect(listFiles(dir), ['konto_test.sqlite']);
      });
    }

    test('kopia różna od bazy nie zastępuje jej', () async {
      await createSampleDatabase(files.path);
      final before = await readSample(files.path);
      final key = generateDatabaseKey();
      await expectLater(
        convertDatabase(
          files,
          fromKey: null,
          toKey: key,
          checkpoint: (step) async {
            if (step != DatabaseConversionStep.verify) return;
            // Kopia zgubiła wiersz.
            final copy = NativeDatabase(
              File(files.copyPath),
              setup: (db) => applyDatabaseKey(db.execute, key),
            );
            await copy.ensureOpen(const RawUser());
            await copy.runDelete('DELETE FROM messages WHERE id = 2', []);
            await copy.close();
          },
        ),
        throwsA(
          isA<DatabaseConversionFailed>().having(
            (e) => e.reason,
            'reason',
            DatabaseConversionError.verification,
          ),
        ),
      );
      expect(files.state(), DatabaseFileState.plain);
      expect(await readSample(files.path), before);
      expect(listFiles(dir), ['konto_test.sqlite']);
    });

    test('błąd SQLite nie wynosi klucza w treści wyjątku', () async {
      await createSampleDatabase(files.path);
      final key = generateDatabaseKey();
      Object? caught;
      try {
        // Zły klucz źródła: odczyt się nie uda.
        await convertDatabase(
          files,
          fromKey: generateDatabaseKey(),
          toKey: key,
        );
      } on Object catch (error) {
        caught = error;
      }
      expect(caught, isA<DatabaseConversionFailed>());
      expect('$caught', isNot(contains(key)));
      expect(listFiles(dir), ['konto_test.sqlite']);
    });
  });
}
