import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

const config = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  archiveRequestDelay: Duration.zero,
  archiveRateLimitWait: Duration(milliseconds: 20),
  backgroundSyncRequests: 100000,
);

const rooms = 500;

/// Liczy zapytania do bazy.
class _Counter extends QueryInterceptor {
  int selects = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    selects++;
    return executor.runSelect(statement, args);
  }
}

/// Automat archiwum przy 500 pokojach (ARC-07).
void main() {
  late Directory dir;
  late File file;
  late FakeServer server;

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = await Directory.systemTemp.createTemp('rc_data_auto_perf');
    file = File('${dir.path}/konto.sqlite');
    server = FakeServer();
    for (var i = 0; i < rooms; i++) {
      final rid = 'r${i.toString().padLeft(3, '0')}';
      server.addRoom(rid);
      for (var j = 0; j < 3; j++) {
        server.post(rid, '$rid $j');
      }
    }
  });

  tearDownAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    await dir.delete(recursive: true);
  });

  /// Start konta na bazie z pliku: czas i liczba zapytań do pierwszej pełnej listy pokoi.
  Future<({Duration time, int selects})> startUntilRoomList() async {
    final counter = _Counter();
    final watch = Stopwatch()..start();
    final h = Harness(
      config: config,
      executor: NativeDatabase(file).interceptWith(counter),
      server: server,
    );
    await h.account.start();
    await h.rooms.watchRooms().firstWhere((list) => list.length == rooms);
    final result = (time: watch.elapsed, selects: counter.selects);
    await h.account.stop();
    expect(h.errors, isEmpty);
    await h.dispose();
    return result;
  }

  test('$rooms pokoi: pierwsze pobranie, przerwa w połowie, start i lista pokoi '
      'bez spowolnienia, potem praca od miejsca przerwania', () async {
    var h = Harness(
      config: config,
      executor: NativeDatabase(file),
      server: server,
    );
    await h.account.archive.setEnabled(enabled: true);
    final half = Completer<void>();
    final progress = h.account.archive.watchDownload().listen((p) {
      if (p.roomsDone >= rooms ~/ 2 && !half.isCompleted) half.complete();
    });
    final watch = Stopwatch()..start();
    await h.account.start();
    h.realtime.connect();
    await half.future;
    await progress.cancel();
    await h.account.stop();
    final firstRun = Map.of(h.server.calls.fold(<String, int>{}, _byRoom));
    final done = {
      for (final MapEntry(key: rid, value: p)
          in (await h.account.archive.watchDownload().first).rooms.entries)
        if (p.phase == ArchiveDownloadPhase.done) rid,
    };
    expect(done.length, greaterThanOrEqualTo(rooms ~/ 2));
    expect(h.errors, isEmpty);
    await h.dispose();

    // Start z 500 zleceniami: tyle samo zapytań przed listą pokoi co bez archiwum
    // (poza jednym odczytem zleceń), a czas w granicach rozrzutu.
    final withArchive = <({Duration time, int selects})>[];
    final without = <({Duration time, int selects})>[];
    for (var i = 0; i < 3; i++) {
      withArchive.add(await startUntilRoomList());
    }
    final calls = server.calls.length;
    h = Harness(config: config, executor: NativeDatabase(file), server: server);
    final before = await h.account.archive.watchDownload().first;
    expect(before.rooms.length, rooms);
    expect(before.roomsDone, done.length);
    await h.account.start();
    h.realtime.connect();
    await h.idle();
    watch.stop();
    final after = await h.account.archive.watchDownload().first;
    expect(after.done, isTrue);
    expect(after.rooms.length, rooms);
    // Pokoje pobrane przed przerwą nie są pobierane od nowa.
    final secondRun = server.calls.skip(calls).fold(<String, int>{}, _byRoom);
    for (final rid in done) {
      expect(secondRun[rid] ?? 0, 0, reason: rid);
    }
    expect(h.errors, isEmpty);
    await h.dispose();

    // Ta sama baza bez archiwum (wyłączenie usuwa zlecenia): punkt odniesienia.
    h = Harness(config: config, executor: NativeDatabase(file), server: server);
    await h.account.archive.setEnabled(enabled: false);
    await h.dispose();
    for (var i = 0; i < 3; i++) {
      without.add(await startUntilRoomList());
    }
    Duration best(List<({Duration time, int selects})> runs) =>
        runs.map((r) => r.time).reduce((a, b) => a < b ? a : b);
    final archived = best(withArchive);
    final plain = best(without);
    final requests = firstRun.values.fold(0, (a, b) => a + b);
    // ignore: avoid_print
    print(
      'ARC-07 $rooms pokoi: start do listy pokoi z archiwum $archived '
      '(${withArchive.first.selects} zapytań), bez $plain '
      '(${without.first.selects} zapytań); żądania pierwszej połowy: '
      '$requests; całość w atrapie: ${watch.elapsed}',
    );
    expect(
      withArchive.first.selects,
      lessThanOrEqualTo(without.first.selects + 2),
    );
    // Pilnuje liczba zapytań wyżej. Czas tylko z dużym zapasem, bo zależy od obciążenia.
    expect(archived, lessThan(plain * 2 + const Duration(seconds: 3)));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test(
    'żądania pierwszego pobrania na pokój przy domyślnych stronach',
    () async {
      final h = Harness(
        config: const SyncConfig(
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(milliseconds: 50),
          archiveRequestDelay: Duration.zero,
          backgroundSyncRequests: 100000,
        ),
      );
      addTearDown(h.dispose);
      const profiles = {'p0': 0, 'p30': 30, 'p200': 200, 'p1000': 1000};
      for (final MapEntry(key: rid, value: count) in profiles.entries) {
        h.server.addRoom(rid);
        for (var i = 0; i < count; i++) {
          h.server.post(rid, '$rid $i');
        }
      }
      // Wątek ze 150 odpowiedziami w pokoju ze 100 wiadomościami.
      h.server.addRoom('watek');
      for (var i = 0; i < 99; i++) {
        h.server.post('watek', 'w $i');
      }
      final parent = h.server.post('watek', 'rodzic');
      for (var i = 0; i < 150; i++) {
        h.server.post('watek', 'o $i', threadId: parent.id);
      }
      await h.account.archive.setEnabled(enabled: true);
      await h.connect();
      final perRoom = h.server.calls.fold(<String, int>{}, _byRoom);
      final threads = h.server.count('threadMessages');
      // ignore: avoid_print
      print('ARC-07 żądania na pokój: $perRoom, odpowiedzi w wątku: $threads');
      expect(perRoom['p0'], 1);
      expect(perRoom['p30'], 1);
      expect(perRoom['p200'], lessThanOrEqualTo(3));
      expect(perRoom['p1000'], lessThanOrEqualTo(11));
      expect(threads, 2);
      expect(h.errors, isEmpty);
    },
  );
}

/// Liczba żądań historii i uzgadniania na pokój.
Map<String, int> _byRoom(Map<String, int> counts, String call) {
  final parts = call.split(' ');
  if (parts.length > 1 &&
      (parts.first == 'history' ||
          parts.first == 'updatedMessages' ||
          parts.first == 'deletedMessages')) {
    counts[parts[1]] = (counts[parts[1]] ?? 0) + 1;
  }
  return counts;
}
