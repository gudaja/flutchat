import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Zapamiętuje zapytania SELECT (z argumentami) i liczbę zwróconych wierszy.
class _Recorder extends QueryInterceptor {
  final selects = <String, List<Object?>>{};
  int rows = 0;
  bool on = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final result = await executor.runSelect(statement, args);
    if (on) {
      selects[statement] = args;
      rows += result.length;
    }
    return result;
  }

  Future<T> record<T>(Future<T> Function() action) async {
    selects.clear();
    rows = 0;
    on = true;
    try {
      return await action();
    } finally {
      on = false;
    }
  }
}

/// Liczy wszystkie polecenia wysłane do bazy.
class _Counter extends QueryInterceptor {
  int count = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    count++;
    return executor.runSelect(statement, args);
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    count++;
    return executor.runInsert(statement, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    count++;
    return executor.runUpdate(statement, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    count++;
    return executor.runDelete(statement, args);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) {
    count++;
    return executor.runBatched(statements);
  }

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    count++;
    return executor.runCustom(statement, args);
  }
}

void main() {
  // W przeglądarce każde polecenie to wymiana komunikatów z procesem bazy (milisekundy),
  // więc pierwsza strona pokoju nie może kosztować kilku poleceń na wiadomość.
  test('pierwsza strona pokoju to stała liczba poleceń bazy', () async {
    final counter = _Counter();
    final h = Harness(
      // Strona historii jak w aplikacji (50).
      config: const SyncConfig(),
      executor: NativeDatabase.memory().interceptWith(counter),
    );
    addTearDown(h.dispose);
    h.server.addRoom('r1');
    for (var i = 0; i < 120; i++) {
      h.server.post('r1', 'w$i');
    }
    await h.connect();
    await h.idle();
    counter.count = 0;
    await h.messages.openRoom('r1');
    await h.idle();
    expect(await h.timeline('r1'), hasLength(50));
    expect(counter.count, lessThan(40));
    expect(h.errors, isEmpty);
  });

  late Harness h;
  late _Recorder recorder;

  setUp(() async {
    recorder = _Recorder();
    h = Harness(
      config: const SyncConfig(
        historyPageSize: 10,
        retryDelay: Duration(milliseconds: 5),
      ),
      executor: NativeDatabase.memory().interceptWith(recorder),
    );
    h.server.addRoom('r1');
    for (var i = 0; i < 300; i++) {
      final m = h.server.post('r1', 'w$i');
      if (i % 50 == 0) {
        h.server.post('r1', 'odpowiedź $i', threadId: m.id);
      }
    }
    await h.connect();
    await h.messages.openRoom('r1');
  });

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  /// Linie planu, które przeglądają całą tabelę.
  Future<List<String>> scans() async => [
    for (final MapEntry(key: sql, value: args) in recorder.selects.entries)
      for (final row
          in await h.db
              .customSelect(
                'EXPLAIN QUERY PLAN $sql',
                variables: [for (final arg in args) Variable(arg)],
              )
              .get())
        if ((row.data['detail']! as String).startsWith('SCAN '))
          '${row.data['detail']} ← $sql',
  ];

  test('zapytania obserwowanej osi, wątku i okna bez pełnych skanów', () async {
    while (await h.messages.loadOlder('r1')) {}
    final parent = h.server.messages.values.firstWhere(
      (m) => m.threadCount > 0,
    );
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    final window = await h.operations.openWindow('r1', parent.id);

    await recorder.record(() async {
      await h.timeline('r1');
      await h.thread('r1', parent.id);
      await window.watch().first;
      await h.rooms.watchRoom('r1').first;
      // Zapis wiadomości ze zdarzenia (granica osi i okna wątku).
      h.realtime
        ..emit(MessageChanged(h.server.post('r1', 'nowa')))
        ..emit(
          MessageChanged(h.server.post('r1', 'w wątku', threadId: parent.id)),
        );
      await h.idle();
    });
    expect(recorder.selects, isNotEmpty);
    expect(await scans(), isEmpty);
    await window.close();
  });

  test('starsza strona osi nie czyta całego pokoju', () async {
    // Cała historia na osi, poza ostatnią stroną.
    for (var i = 0; i < 28; i++) {
      await h.messages.loadOlder('r1');
    }
    final onTimeline = (await h.timeline('r1')).length;
    expect(onTimeline, greaterThan(250));
    final rows = await recorder.record(() async {
      await h.messages.loadOlder('r1');
      return recorder.rows;
    });
    // Strona historii to 10 wiadomości; znane z osi nad stroną nie są potrzebne.
    expect(rows, lessThan(50));
  });
  // Licznik pobranych liczy pokój po zmianach jego wiadomości (ARC-12): warunek na stan
  // wysyłki wprost wybierał indeks `delivery` i czytał wiersze wszystkich pokoi.
  test('liczba wiadomości pokoju z indeksu pokoju, bez wysyłanych', () async {
    await h.db.customStatement(
      'INSERT INTO messages (id, rid, ts, show_in_channel, delivery, json) '
      "VALUES ('p1', 'r1', 1, 1, 1, '{}'), ('p2', 'r2', 1, 1, 3, '{}')",
    );
    final store = LocalStore(h.db);
    final sent =
        (await h.db
                .customSelect(
                  "SELECT count(*) AS n FROM messages WHERE rid = 'r1' "
                  'AND delivery = 0',
                )
                .getSingle())
            .read<int>('n');
    expect(sent, greaterThan(0));
    final counts = await recorder.record(
      () async => [
        await store.roomMessageCount('r1'),
        await store.roomMessageCount('r2'),
      ],
    );
    expect(counts, [sent, 0]);
    final plan = [
      for (final MapEntry(key: sql, value: args) in recorder.selects.entries)
        for (final row
            in await h.db
                .customSelect(
                  'EXPLAIN QUERY PLAN $sql',
                  variables: [for (final arg in args) Variable(arg)],
                )
                .get())
          row.data['detail']! as String,
    ];
    expect(plan, contains(contains('COVERING INDEX messages_timeline')));
    expect(plan, everyElement(isNot(contains('delivery=?'))));
    expect(plan, everyElement(isNot(startsWith('SCAN messages'))));
  });
}
