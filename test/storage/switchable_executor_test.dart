import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutchat/src/storage/switchable_executor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'database_cipher_support.dart';

/// Baza testu z tabelą `t`.
class _Db extends GeneratedDatabase {
  _Db(super.executor);

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => customStatement('CREATE TABLE t (x INTEGER)'),
    beforeOpen: (_) async => opens++,
  );

  int opens = 0;
}

void main() {
  late Directory dir;
  late String path;
  var opened = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('f42_switch');
    path = '${dir.path}/baza.sqlite';
    opened = 0;
  });

  tearDown(() => dir.delete(recursive: true));

  SwitchableExecutor executor() => SwitchableExecutor(
    NativeDatabase(File(path)),
    open: () {
      opened++;
      return NativeDatabase(File(path));
    },
  );

  Future<int> count(_Db db) async =>
      (await db.customSelect('SELECT count(*) AS n FROM t').getSingle())
          .read<int>('n');

  test('wymiana czeka na trwającą transakcję i otwiera bazę od nowa', () async {
    final switchable = executor();
    final db = _Db(switchable);
    addTearDown(db.close);
    await count(db);

    final inside = Completer<void>();
    final finish = Completer<void>();
    final transaction = db.transaction(() async {
      await db.customStatement('INSERT INTO t VALUES (1)');
      inside.complete();
      await finish.future;
      await db.customStatement('INSERT INTO t VALUES (2)');
    });
    await inside.future;

    var worked = false;
    final replacing = switchable.replace(() async {
      // Transakcja już zatwierdzona, a baza zamknięta: plik jest cały.
      expect(await readRows(path), [1, 2]);
      worked = true;
    });
    // Zapytanie spoza transakcji czeka na koniec wymiany.
    final later = db.customStatement('INSERT INTO t VALUES (3)');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(worked, isFalse);
    finish.complete();
    await transaction;
    await replacing;
    await later;

    expect(worked, isTrue);
    expect(opened, 1);
    expect(db.opens, 2);
    expect(await count(db), 3);
  });

  test('zapis wydany zaraz po rozpoczęciu wymiany czeka na nią '
      '(nie trafia na zamykane połączenie)', () async {
    final switchable = executor();
    final db = _Db(switchable);
    addTearDown(db.close);
    await count(db);

    final rowsDuringWork = <int>[];
    final replacing = switchable.replace(() async {
      rowsDuringWork.addAll(await readRows(path));
    });
    // W tej samej turze pętli zdarzeń, zanim wymiana zdążyła wstrzymać zapytania.
    final write = switchable.runInsert('INSERT INTO t VALUES (7)', []);
    final second = switchable.replace(() async {});
    await replacing;
    await second;
    await write;

    expect(rowsDuringWork, isEmpty);
    expect(await count(db), 1);
  });

  test('dwie wymiany wydane naraz idą po kolei', () async {
    final switchable = executor();
    final db = _Db(switchable);
    addTearDown(db.close);
    await count(db);
    var running = 0;
    var overlap = false;
    Future<void> work() async {
      running++;
      if (running > 1) overlap = true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      running--;
    }

    await Future.wait([switchable.replace(work), switchable.replace(work)]);
    expect(overlap, isFalse);
    expect(await count(db), 0);
  });

  test(
    'wymiana czekająca na poprzednią nie rusza po zamknięciu bazy',
    () async {
      final switchable = executor();
      final db = _Db(switchable);
      await count(db);
      final release = Completer<void>();
      final first = switchable.replace(() => release.future);
      final closing = switchable.close();
      var worked = false;
      final second = expectLater(
        switchable.replace(() async => worked = true),
        throwsStateError,
      );
      release.complete();
      await first;
      await closing;
      await second;
      expect(worked, isFalse);
      expect(opened, 1);
      await db.close();
    },
  );

  test('błąd pracy: baza otwiera się znowu, błąd leci dalej', () async {
    final switchable = executor();
    final db = _Db(switchable);
    addTearDown(db.close);
    await db.customStatement('INSERT INTO t VALUES (1)');

    await expectLater(
      switchable.replace<void>(() async => throw StateError('praca')),
      throwsStateError,
    );

    expect(switchable.replacing, isFalse);
    expect(await count(db), 1);
  });

  test('zamknięcie czeka na trwającą transakcję', () async {
    final switchable = executor();
    final db = _Db(switchable);
    await count(db);
    final inside = Completer<void>();
    final finish = Completer<void>();
    final transaction = db.transaction(() async {
      await db.customStatement('INSERT INTO t VALUES (1)');
      inside.complete();
      await finish.future;
      await db.customStatement('INSERT INTO t VALUES (2)');
    });
    await inside.future;
    final closing = db.close();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    finish.complete();
    await transaction;
    await closing;
    expect(await readRows(path), [1, 2]);
  });

  test('zamknięcie czeka na wymianę; po zamknięciu wymiany nie ma', () async {
    final switchable = executor();
    final db = _Db(switchable);
    await count(db);
    final release = Completer<void>();
    final replacing = switchable.replace(() => release.future);
    final closing = db.close();
    release.complete();
    await replacing;
    await closing;
    await expectLater(switchable.replace(() async {}), throwsStateError);
  });
}

Future<List<int>> readRows(String path) async {
  final db = openRaw(path);
  try {
    await db.ensureOpen(const RawUser());
    return [
      for (final row in await db.runSelect('SELECT x FROM t ORDER BY x', []))
        row['x']! as int,
    ];
  } finally {
    await db.close();
  }
}
