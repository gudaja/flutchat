// F-09: prawdziwe błędy zapisu (brak miejsca, błąd we/wy, nieudane fsync i zmiana nazwy)
// w trakcie przełączania szyfrowania i kolejność utrwalania przed usunięciem klucza.
// Uruchamia go `tool/database_cipher_fault.sh` z biblioteką LD_PRELOAD
// (`tool/database_cipher_fault.c`) sterowaną plikiem F42_FAULT_CTL i dziennikiem F42_TRACE;
// bez tych zmiennych testy się pomijają.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_data/rc_data.dart';

import '../helpers/fakes.dart';
import 'database_cipher_process_support.dart';

const _secret = 'F42SEKRET';

void main() {
  final control = Platform.environment['F42_FAULT_CTL'];
  final trace = Platform.environment['F42_TRACE'];

  test(
    'po odszyfrowaniu podmiana jest utrwalona, zanim zniknie klucz',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final root = Directory.systemTemp.createTempSync('f42_trace');
      addTearDown(() => root.deleteSync(recursive: true));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => root.path,
          );
      final session = testSession();
      final dir = '${root.path}/db';
      final keysDir = Directory('${root.path}/keys')..createSync();
      final encryption = DatabaseEncryption(
        keys: FileDatabaseKeys(keysDir.path),
        preference: MemoryDatabaseEncryptionPreference(true),
        directory: () => dir,
      );
      final holder = DatabaseKeyHolder(await encryption.prepare(session));
      final connection = openAccountDatabase(
        session.accountKey,
        key: holder,
        directory: dir,
      );
      final db = RcDatabase(connection);
      await db.customStatement('CREATE TABLE t (x TEXT)');
      await db.customStatement("INSERT INTO t VALUES ('$_secret')");
      encryption.attach(
        session,
        connection.executor as SwitchableExecutor,
        holder,
      );
      final log = File(trace!)..writeAsStringSync('');
      await encryption.setEnabled(false);
      final lines = log.readAsLinesSync();
      await db.close();
      final path = DatabaseFiles(
        dir,
        accountDatabaseName(session.accountKey),
      ).path;
      final renamed = lines.indexWhere(
        (l) => l.startsWith('rename ') && l.endsWith(' $path'),
      );
      final keyGone = lines.indexWhere(
        (l) => l.startsWith('unlink ${keysDir.path}/'),
        renamed,
      );
      expect(renamed, isNonNegative, reason: lines.join('\n'));
      expect(keyGone, greaterThan(renamed), reason: lines.join('\n'));
      expect(
        lines.sublist(renamed, keyGone),
        contains('fsync $path -'),
        reason: lines.join('\n'),
      );
    },
    skip: trace == null ? 'tylko z F42_TRACE i LD_PRELOAD' : false,
  );

  test(
    'błędy zapisu w każdym kroku nie ruszają bazy ani klucza',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final root = Directory.systemTemp.createTempSync('f42_fault');
      addTearDown(() => root.deleteSync(recursive: true));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => root.path,
          );
      final session = testSession();
      final name = accountDatabaseName(session.accountKey);
      final cases = <(String, int, int, String)>[
        for (final errno in [28, 5])
          for (final after in [0, 65536, 2 << 20])
            for (final pattern in ['.nowa', '.nowa-journal'])
              (pattern, after, errno, 'write'),
        ('.nowa', 0, 5, 'fsync'),
        ('.nowa-journal', 0, 5, 'fsync'),
        ('.nowa', 0, 5, 'rename'),
        ('.nowa', 0, 28, 'rename'),
      ];
      var run = 0;
      final report = <String>[];
      for (final encrypted in [false, true]) {
        for (final (pattern, after, errno, op) in cases) {
          run++;
          final dir = '${root.path}/r$run';
          Directory(dir).createSync();
          final keys = MemoryDatabaseKeyStore();
          final encryption = DatabaseEncryption(
            keys: keys,
            preference: MemoryDatabaseEncryptionPreference(encrypted),
            directory: () => dir,
          );
          // Baza w stanie wyjściowym: jawna albo od razu zaszyfrowana.
          final holder = DatabaseKeyHolder(await encryption.prepare(session));
          final connection = openAccountDatabase(
            session.accountKey,
            key: holder,
            directory: dir,
          );
          final db = RcDatabase(connection);
          await db.customStatement(
            'CREATE TABLE big (id INTEGER PRIMARY KEY, text TEXT)',
          );
          await db.batch((b) {
            for (var i = 1; i <= 20000; i++) {
              b.customStatement('INSERT INTO big VALUES (?, ?)', [
                i,
                '$_secret-$i ${'x' * 300}',
              ]);
            }
          });
          final files = DatabaseFiles(dir, name);
          final before = files.state();
          final keyBefore = keys.keys[session.accountKey];
          encryption.attach(
            session,
            connection.executor as SwitchableExecutor,
            holder,
          );
          File(control!).writeAsStringSync('$pattern $after $errno $op');
          await encryption.setEnabled(!encrypted);
          File(control).deleteSync();
          final failed = encryption.failures[session.accountKey];
          final count = await db
              .customSelect('SELECT count(*) AS n FROM big')
              .getSingle();
          await db.customStatement('INSERT INTO big VALUES (?, ?)', [
            20001,
            'po błędzie',
          ]);
          final problems = <String>[
            if (failed == null) 'brak błędu',
            if (files.state() != before) 'stan ${files.state()}',
            if (count.read<int>('n') != 20000)
              'wiersze ${count.read<int>('n')}',
            if (files.hasLeftovers) 'pozostałości',
            if (keys.keys[session.accountKey] != keyBefore && encrypted)
              'klucz zmieniony',
            if (holder.key != keyBefore && encrypted) 'klucz w bazie',
          ];
          // Ponowienie bez błędów kończy zmianę.
          await encryption.retry();
          final after2 = await db
              .customSelect('SELECT count(*) AS n FROM big')
              .getSingle();
          if (encryption.failures.isNotEmpty) problems.add('ponowienie');
          if (after2.read<int>('n') != 20001) problems.add('po ponowieniu');
          if (files.state() ==
              (encrypted
                  ? DatabaseFileState.encrypted
                  : DatabaseFileState.plain)) {
            problems.add('ponowienie nie zmieniło stanu');
          }
          await db.close();
          if (!encrypted) {
            for (final entity in Directory(dir).listSync()) {
              if (entity is! File) continue;
              final text = latin1.decode(entity.readAsBytesSync());
              if (text.contains(_secret)) problems.add('jawne ${entity.path}');
            }
          }
          report.add(
            '${encrypted ? 'wył' : 'wł'} $pattern $after errno=$errno $op: '
            '${failed?.name} ${problems.isEmpty ? 'OK' : problems}',
          );
        }
      }
      // Wynik do pliku obok sterowania (wypis testu bywa ucinany).
      File('$control.wynik').writeAsStringSync(report.join('\n'));
      expect(report.where((r) => !r.endsWith('OK')), isEmpty);
    },
    skip: control == null ? 'tylko z F42_FAULT_CTL i LD_PRELOAD' : false,
    timeout: Timeout.none,
  );
}
