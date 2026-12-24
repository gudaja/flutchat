import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/e2ee/e2e_sync.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Liczy polecenia wysłane do bazy.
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

/// Zwykłe (nieszyfrowane) pokoje po podłączeniu E2EE: tyle samo poleceń bazy co przed nim
/// i porównywalny czas. Liczby z pomiaru przed zmianą są w raporcie f8-e2ee-synchronizacja.
void main() {
  test('1000 zwykłych wiadomości: liczba poleceń bazy bez zmian', () async {
    final counter = _Counter();
    final h = Harness(
      config: const SyncConfig(historyPageSize: 100),
      executor: NativeDatabase.memory().interceptWith(counter),
    );
    addTearDown(h.dispose);
    h.server.addRoom('r1');
    for (var i = 0; i < 1000; i++) {
      h.server.post('r1', 'wiadomość $i');
    }
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();

    // Cała historia pokoju stronami po 100.
    counter.count = 0;
    while (await h.messages.loadOlder('r1')) {}
    await h.idle();
    final history = counter.count;

    // 1000 wiadomości na żywo, każda osobnym zdarzeniem.
    counter.count = 0;
    for (var i = 0; i < 1000; i++) {
      h.realtime.emit(MessageChanged(h.server.post('r1', 'na żywo $i')));
    }
    await h.idle();
    final live = counter.count;

    expect(await h.timeline('r1'), hasLength(2000));
    // ignore: avoid_print
    print('polecenia bazy: historia $history, na żywo $live');
    // Wartości zmierzone przed podłączeniem E2EE (ten sam test na poprzednim kodzie): 109,
    // a od lokalnego archiwum (ARC-01) o 6 więcej: na końcu historii z serwera oś sprawdza,
    // czy pod nią jest archiwum do odsłonięcia.
    expect(history, 115);
    expect(live, 8000);
    expect(h.errors, isEmpty);
    // Seria 1000 zdarzeń zajmuje kilka sekund. Przy koszcie rosnącym z kwadratem długości
    // kolejki (łańcuch Future zamiast kolejki w SyncEngine) trwała ponad dwie minuty.
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('czas zapisu i odczytu 1000 zwykłych wiadomości (pomiar)', () async {
    final store = LocalStore(RcDatabase(NativeDatabase.memory()));
    addTearDown(store.close);
    final base = DateTime.utc(2026);
    final messages = [
      for (var i = 0; i < 1000; i++)
        Message(
          id: 'm$i',
          rid: 'r1',
          text: 'wiadomość $i z odrobiną tekstu, żeby przypominała prawdziwą',
          ts: base.add(Duration(seconds: i)),
          updatedAt: base.add(Duration(seconds: i)),
          author: const UserRef(id: 'u1', username: 'alice'),
        ),
    ];
    final writes = <int>[];
    final reads = <int>[];
    for (var round = 0; round < 9; round++) {
      final batch = [
        for (final m in messages)
          m.copyWith(
            text: '${m.text} ($round)',
            updatedAt: m.ts.add(Duration(hours: round + 1)),
          ),
      ];
      final watch = Stopwatch()..start();
      await store.upsertMessages(batch, fromHistory: true);
      writes.add(watch.elapsedMicroseconds);
      watch
        ..reset()
        ..start();
      final timeline = [
        for (final row in await store.timelineRows('r1')) decodeMessage(row),
      ];
      expect(timeline, hasLength(1000));
      reads.add(watch.elapsedMicroseconds);
    }
    writes.sort();
    reads.sort();
    // ignore: avoid_print
    print(
      'zapis 1000: mediana ${writes[4] ~/ 1000} ms; '
      'odczyt i rozkodowanie osi 1000: mediana ${reads[4] ~/ 1000} ms',
    );
  });

  test('ponowne odszyfrowanie tysięcy wiadomości: porcjami, paczka poleceń na porcję', () async {
    final counter = _Counter();
    late FakeCipher cipher;
    final h = Harness(
      executor: NativeDatabase.memory().interceptWith(counter),
      e2ee: (server) => cipher = FakeCipher(server),
    );
    addTearDown(h.dispose);
    h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
    await h.connect();
    const count = 2000;
    final base = DateTime.utc(2026);
    final content = fakeEncrypt('k1', {'msg': 'tajne'});
    await h.db.batch((batch) {
      for (var i = 0; i < count; i++) {
        final ts = base.add(Duration(seconds: i));
        final message = Message(
          id: 'm${i.toString().padLeft(5, '0')}',
          rid: 'r1',
          ts: ts,
          updatedAt: ts,
          author: const UserRef(id: 'u1', username: 'alice'),
          systemType: 'e2e',
          e2eContent: content,
        );
        batch.insert(
          h.db.messages,
          MessagesCompanion.insert(
            id: message.id,
            rid: 'r1',
            ts: ts.millisecondsSinceEpoch,
            showInChannel: false,
            delivery: DeliveryStatus.sent.index,
            json: jsonEncode(message.toJson()),
            e2e: Value(E2eMessageState.waitingForKey.index),
          ),
        );
      }
    });

    counter.count = 0;
    cipher.giveKey('r1');
    await h.account.whenDecrypted();
    await h.idle();
    final rows = await h.stored('r1');
    expect(
      rows.where((m) => m.e2e == E2eMessageState.encrypted),
      hasLength(count),
    );
    expect(rows.first.text, 'tajne');
    // Porcja to odczyt i jedna paczka zapisu, a nie polecenie na wiadomość.
    final chunks = (count / E2eSync.retryChunk).ceil();
    // ignore: avoid_print
    print('polecenia bazy przy ponowieniu $count wiadomości: ${counter.count}');
    expect(counter.count, lessThanOrEqualTo(2 * chunks + 6));
    expect(h.errors, isEmpty);
  });
}
