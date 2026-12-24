// F-09: proces do prób z zabijaniem (SIGKILL) w trakcie przełączania szyfrowania.
//
// Uruchamia go `tool/database_cipher_kill.py` (osobny proces na każdą próbę), a bez zmiennej
// F42_KILL_DIR test się pomija. Każde uruchomienie to „następny start aplikacji”: najpierw
// sprawdza, co zostawiło poprzednie zabicie (baza się otwiera, są wszystkie potwierdzone
// wiersze, przy włączonym szyfrowaniu po dokończeniu zmiany nie ma jawnej treści), a potem
// przełącza szyfrowanie w kółko przy ciągłych zapisach, aż zostanie zabity.
//
// Klucze i wybór leżą w plikach zapisywanych jak przez magazyn haseł (zapis, potem zmiana
// nazwy), bo magazyn systemu nie przetrwałby osobnych procesów testu.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';

import '../helpers/fakes.dart';
import 'database_cipher_process_support.dart';

/// Tekst każdego wiersza; nie może go być w plikach zaszyfrowanej bazy.
const secret = 'F42SEKRET';

final class _FilePreference implements DatabaseEncryptionPreference {
  _FilePreference(this.path);

  final String path;

  @override
  bool read() =>
      File(path).existsSync() && File(path).readAsStringSync() == '1';

  @override
  Future<void> write(bool enabled) async {
    final tmp = File('$path.tmp')
      ..writeAsStringSync(enabled ? '1' : '0', flush: true);
    tmp.renameSync(path);
  }
}

final class _Account {
  _Account(this.session, this.root, this.dbDir);

  final Session session;
  final String root;
  final String dbDir;
  late final DatabaseKeyHolder key;
  late final RcDatabase db;
  late final SwitchableExecutor executor;

  String get name => accountDatabaseName(session.accountKey);
  File get acked => File('$root/acked-$name');

  int readAcked() {
    if (!acked.existsSync()) return 0;
    final lines = acked.readAsLinesSync().where((l) => l.isNotEmpty);
    return lines.isEmpty ? 0 : int.parse(lines.last);
  }

  void open(String? hexKey) {
    key = DatabaseKeyHolder(hexKey);
    final connection = openAccountDatabase(
      session.accountKey,
      key: key,
      directory: dbDir,
    );
    executor = connection.executor as SwitchableExecutor;
    db = RcDatabase(connection);
  }

  Future<void> createTable() => db.customStatement(
    'CREATE TABLE IF NOT EXISTS big (id INTEGER PRIMARY KEY, text TEXT)',
  );

  static String rowText(int id) =>
      '$secret-$id ${'abcdefghij' * 40}${id.toRadixString(36)}';

  Future<void> fill(int rows) async {
    const batchSize = 2000;
    for (var start = 1; start <= rows; start += batchSize) {
      await db.batch((batch) {
        for (var id = start; id < start + batchSize && id <= rows; id++) {
          batch.customStatement('INSERT INTO big (id, text) VALUES (?, ?)', [
            id,
            rowText(id),
          ]);
        }
      });
    }
    acked.writeAsStringSync('$rows\n');
  }

  /// Zapisuje wiersze po jednym aż do zabicia; po każdym zatwierdzonym dopisuje numer.
  Future<void> writeForever(int Function() next) async {
    while (true) {
      final id = next();
      await db.customStatement('INSERT INTO big (id, text) VALUES (?, ?)', [
        id,
        rowText(id),
      ]);
      acked.writeAsStringSync('$id\n', mode: FileMode.append);
    }
  }
}

void main() {
  final root = Platform.environment['F42_KILL_DIR'];
  final bigRows =
      int.tryParse(Platform.environment['F42_KILL_ROWS'] ?? '') ?? 200000;

  test(
    'przełączanie zabijane w losowych chwilach',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final dbDir = '$root/db';
      Directory(dbDir).createSync(recursive: true);
      Directory('$root/keys').createSync(recursive: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => '$root/tmp',
          );
      Directory('$root/tmp').createSync(recursive: true);
      final events = File('$root/events');
      final results = File('$root/results.log');
      void event(String text) => events.writeAsStringSync(
        '${DateTime.now().microsecondsSinceEpoch} $text\n',
        mode: FileMode.append,
        flush: true,
      );
      void result(String text) =>
          results.writeAsStringSync('$text\n', mode: FileMode.append);
      event('PID $pid');

      final encryption = DatabaseEncryption(
        keys: FileDatabaseKeys('$root/keys'),
        preference: _FilePreference('$root/pref'),
        directory: () => dbDir,
      );
      // Krok, w którym trafiło zabicie (statystyka skryptu).
      DatabaseConversionStep? lastStep;
      encryption.addListener(() {
        final step = encryption.conversion?.step;
        if (step != lastStep && step != null) event('STEP ${step.name}');
        lastStep = step;
      });
      final accounts = [
        _Account(testSession(), root!, dbDir),
        _Account(
          testSession(userId: 'uBartek', username: 'bartek'),
          root,
          dbDir,
        ),
      ];
      final fresh = !File('$root/init').existsSync();

      // 1. Otwarcie jak przy starcie aplikacji.
      for (final account in accounts) {
        final String? key;
        try {
          key = await encryption.prepare(account.session);
        } on DatabaseKeyException catch (error) {
          result('FAIL ${account.name} otwarcie: $error');
          event('FAIL');
          fail('$error');
        }
        account.open(key);
        await account.createTable();
      }
      if (fresh) {
        await accounts[0].fill(bigRows);
        await accounts[1].fill(bigRows ~/ 50);
        File('$root/init').writeAsStringSync('');
        event('INIT');
      }

      // 2. Komplet wierszy potwierdzonych przed zabiciem.
      for (final account in accounts) {
        final acked = account.readAcked();
        final row = await account.db
            .customSelect(
              'SELECT count(*) AS n, max(id) AS m FROM big WHERE id <= ?',
              variables: [Variable.withInt(acked)],
            )
            .getSingle();
        final check = await account.db.customSelect('PRAGMA quick_check').get();
        final ok =
            row.read<int>('n') == acked &&
            check.length == 1 &&
            check.single.data.values.single == 'ok';
        final last = acked == 0
            ? null
            : await account.db
                  .customSelect(
                    'SELECT text FROM big WHERE id = ?',
                    variables: [Variable.withInt(acked)],
                  )
                  .getSingleOrNull();
        if (!ok ||
            (acked > 0 &&
                last?.read<String>('text') != _Account.rowText(acked))) {
          result(
            'FAIL ${account.name} wiersze: ${row.read<int>('n')} z $acked, '
            'sprawdzenie ${check.map((r) => r.data).toList()}',
          );
          event('FAIL');
          fail('brak wierszy');
        }
      }

      // 3. Dokończenie przerwanej zmiany jak po starcie i sprawdzenie plików.
      for (final account in accounts) {
        encryption.attach(account.session, account.executor, account.key);
      }
      event('RECONCILE');
      await encryption.settled;
      final enabled = encryption.enabled;
      final failures = encryption.failures;
      final states = [
        for (final account in accounts)
          DatabaseFiles(dbDir, account.name).state(),
      ];
      final expected = enabled
          ? DatabaseFileState.encrypted
          : DatabaseFileState.plain;
      if (failures.isNotEmpty || states.any((s) => s != expected)) {
        result('FAIL stan: wybór $enabled, pliki $states, błędy $failures');
        event('FAIL');
        fail('stan');
      }
      if (enabled) {
        final leaks = <String>[];
        for (final entity in Directory(dbDir).listSync()) {
          if (entity is! File) continue;
          final text = latin1.decode(entity.readAsBytesSync());
          if (text.startsWith('SQLite format 3') || text.contains(secret)) {
            leaks.add(entity.uri.pathSegments.last);
          }
        }
        if (leaks.isNotEmpty) {
          result('FAIL jawna treść: $leaks');
          event('FAIL');
          fail('jawna treść');
        }
      }
      result(
        'OK wybór=$enabled wiersze='
        '${[for (final a in accounts) a.readAcked()]}',
      );
      event('READY');

      // 4. Przełączanie w kółko przy zapisach, aż do zabicia.
      for (final account in accounts) {
        // Wiersz mógł się zapisać tuż przed zabiciem, bez potwierdzenia.
        var id =
            (await account.db
                    .customSelect('SELECT max(id) AS m FROM big')
                    .getSingle())
                .read<int>('m');
        unawaited(
          account.writeForever(() => ++id).catchError((Object error) {
            result('FAIL zapis ${account.name}: ${error.runtimeType}');
            event('FAIL');
          }),
        );
      }
      final random = Random();
      // Zabicie trafia też w same zapisy, przed pierwszym przełączeniem.
      await Future<void>.delayed(Duration(milliseconds: random.nextInt(800)));
      while (true) {
        final target = !encryption.enabled;
        event('CONV ${target ? 'on' : 'off'}');
        await encryption.setEnabled(target);
        if (encryption.failures.isNotEmpty) {
          result('FAIL przełączenie: ${encryption.failures}');
          event('FAIL');
        }
        event('CONVDONE');
        await Future<void>.delayed(Duration(milliseconds: random.nextInt(300)));
      }
    },
    skip: root == null
        ? 'tylko z F42_KILL_DIR (tool/database_cipher_kill.py)'
        : false,
    timeout: Timeout.none,
  );
}
