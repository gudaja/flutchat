import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Strony osi po 5, pobieranie archiwum po 4, bez przerw między żądaniami.
const config = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  historyPageSize: 5,
  archivePageSize: 4,
  archiveRequestDelay: Duration.zero,
  archiveRateLimitWait: Duration(milliseconds: 20),
  backgroundSyncRequests: 1000,
);

/// Pobieranie pełnej historii w tle (ARC-02).
void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  /// Pokój `r1`: 20 wiadomości, w środku wątek z 6 odpowiedziami (bez kanału), na końcu
  /// 3 nowe.
  late Message parent;
  void fill(FakeServer server) {
    server.addRoom('r1');
    for (var i = 0; i < 10; i++) {
      server.post('r1', 'a$i');
    }
    parent = server.post('r1', 'wątek');
    for (var i = 0; i < 6; i++) {
      server.post('r1', 'odp $i', threadId: parent.id);
    }
    for (var i = 0; i < 10; i++) {
      server.post('r1', 'b$i');
    }
  }

  Future<ArchiveDownloadProgress> progress() =>
      h.account.archive.watchDownload().first;

  test(
    'pobiera całą historię z wątkami bez zmiany osi, znaczników i przeczytania',
    () async {
      h = Harness(config: config);
      fill(h.server);
      h.server.addRoom('r2');
      h.server.post('r2', 'w drugim');
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      final sync = await h.roomSync('r1');
      final timeline = await h.timelineTexts('r1');
      expect(timeline, hasLength(5));

      final recorder = Recorder(h.account.archive.watchDownload());
      addTearDown(recorder.cancel);
      await h.account.archive.download(rids: {'r1'});
      await h.idle();

      final stored = await h.stored('r1');
      expect(stored, hasLength(h.server.roomMessages('r1').length));
      expect(stored.where((m) => m.threadId == parent.id), hasLength(6));
      // Oś i jej znaczniki bez zmian: pobrane leżą pod osią do czasu stronicowania.
      expect(await h.roomSync('r1'), sync);
      expect(await h.timelineTexts('r1'), timeline);
      expect(await h.stored('r2'), isEmpty);
      for (final method in ['markRead', 'readThread', 'openRoom']) {
        expect(h.server.count(method), 0, reason: method);
      }
      expect(h.server.count('threadMessages'), 2);

      final last = recorder.values.last;
      expect(last.done, isTrue);
      expect(last.rooms['r1']!.phase, ArchiveDownloadPhase.done);
      expect(last.roomsDone, 1);
      expect(last.messages, greaterThanOrEqualTo(stored.length - 5));
      expect(
        recorder.values.map((p) => p.rooms['r1']?.phase).toSet(),
        containsAll([
          ArchiveDownloadPhase.history,
          ArchiveDownloadPhase.threads,
          ArchiveDownloadPhase.done,
        ]),
      );

      // Stronicowanie osi dochodzi do pobranych bez luk i powtórzeń.
      while (await h.messages.loadOlder('r1')) {}
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(await h.timelineTexts('r1'), [
        for (var i = 9; i >= 0; i--) 'b$i',
        'wątek',
        for (var i = 9; i >= 0; i--) 'a$i',
      ]);
      expect(await h.replyTexts('r1', parent.id), [
        for (var i = 0; i < 6; i++) 'odp $i',
      ]);
    },
  );

  test('wszystkie pokoje, anulowanie', () async {
    h = Harness(config: config);
    fill(h.server);
    h.server.addRoom('r2');
    h.server.post('r2', 'w drugim');
    await h.connect();
    await h.account.archive.download();
    await h.idle();
    expect(await h.stored('r2'), hasLength(1));
    expect(await h.stored('r1'), hasLength(h.server.roomMessages('r1').length));
    expect((await progress()).rooms.keys, unorderedEquals(['r1', 'r2']));
    await h.account.archive.cancelDownload(rids: {'r2'});
    expect((await progress()).rooms.keys, ['r1']);
    await h.account.archive.cancelDownload();
    expect((await progress()).rooms, isEmpty);
  });

  test('po odmowie z limitem żądań czeka i kończy', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    h.server.fail(
      'history',
      const RcRateLimitedException(
        'za dużo',
        retryAfter: Duration(milliseconds: 30),
      ),
    );
    final watch = Stopwatch()..start();
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    expect(
      watch.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 30)),
    );
    expect(await h.stored('r1'), hasLength(h.server.roomMessages('r1').length));
    expect((await progress()).done, isTrue);
  });

  test('bez sieci czeka na połączenie', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    h.realtime.disconnect();
    final calls = h.server.calls.length;
    await h.account.archive.download(rids: {'r1'});
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
    expect((await progress()).waitingForNetwork, isTrue);
    expect(h.server.calls.length, calls);

    h.realtime.connect();
    await h.idle();
    expect((await progress()).waitingForNetwork, isFalse);
    expect((await progress()).done, isTrue);
    expect(await h.stored('r1'), hasLength(h.server.roomMessages('r1').length));
  });

  test('wznawia po restarcie od zapisanego miejsca', () async {
    final dir = await Directory.systemTemp.createTemp('rc_data_download');
    addTearDown(() => dir.delete(recursive: true));
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );
    final file = File('${dir.path}/konto.sqlite');
    h = Harness(config: config, executor: NativeDatabase(file));
    fill(h.server);
    await h.connect();
    final halfway = Completer<void>();
    final subscription = h.account.archive.watchDownload().listen((p) {
      if ((p.rooms['r1']?.messages ?? 0) >= 8 && !halfway.isCompleted) {
        halfway.complete();
      }
    });
    await h.account.archive.download(rids: {'r1'});
    await halfway.future;
    await subscription.cancel();
    await h.account.stop();
    final server = h.server;
    final firstRun = server.count('history');
    expect(h.errors, isEmpty);
    await h.dispose();

    h = Harness(config: config, executor: NativeDatabase(file), server: server);
    final before = await progress();
    expect(before.rooms['r1']!.phase, isNot(ArchiveDownloadPhase.done));
    await h.connect();
    await h.idle();
    expect((await progress()).done, isTrue);
    expect(await h.stored('r1'), hasLength(server.roomMessages('r1').length));
    // Druga część nie zaczyna od najnowszej strony: 26 wiadomości w kanale to 7 stron
    // po 4 (plus strona osi przy każdym połączeniu).
    expect(server.count('history') - firstRun, lessThan(7));
  });

  test(
    'wstrzymanie zatrzymuje żądania, wznowienie kończy od miejsca przerwania, '
    'także po restarcie',
    () async {
      final dir = await Directory.systemTemp.createTemp('rc_data_pause');
      addTearDown(() => dir.delete(recursive: true));
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final file = File('${dir.path}/konto.sqlite');
      h = Harness(config: config, executor: NativeDatabase(file));
      fill(h.server);
      await h.connect();
      final halfway = Completer<void>();
      final subscription = h.account.archive.watchDownload().listen((p) {
        if ((p.rooms['r1']?.messages ?? 0) >= 8 && !halfway.isCompleted) {
          halfway.complete();
        }
      });
      await h.account.archive.download(rids: {'r1'});
      await halfway.future;
      await subscription.cancel();
      await h.account.archive.setDownloadPaused(paused: true);
      await h.idle();
      final paused = await progress();
      expect(paused.paused, isTrue);
      expect(paused.done, isFalse);
      final requests = h.server.count('history');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(h.server.count('history'), requests);

      // Wstrzymanie przeżywa restart.
      await h.account.stop();
      final server = h.server;
      expect(h.errors, isEmpty);
      await h.dispose();
      h = Harness(
        config: config,
        executor: NativeDatabase(file),
        server: server,
      );
      await h.connect();
      await h.idle();
      expect((await progress()).paused, isTrue);
      expect((await progress()).done, isFalse);

      await h.account.archive.setDownloadPaused(paused: false);
      await h.idle();
      final resumed = await progress();
      expect(resumed.paused, isFalse);
      expect(resumed.done, isTrue);
      expect(await h.stored('r1'), hasLength(server.roomMessages('r1').length));
      // Bez pobierania od nowa: 26 wiadomości w kanale to 7 stron po 4 (plus strona osi
      // przy każdym połączeniu).
      expect(server.count('history') - requests, lessThan(7));
    },
  );

  test('anulowanie wszystkiego zdejmuje wstrzymanie', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    await h.account.archive.setDownloadPaused(paused: true);
    await h.account.archive.cancelDownload();
    expect((await progress()).paused, isFalse);
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    expect((await progress()).done, isTrue);
  });

  test('zajęte miejsce: wiadomości, zachowane i rozmiar bazy', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    final before = await h.account.archive.usage();
    expect(before.messages, (await h.stored('r1')).length);
    expect(before.archived, 0);
    expect(before.bytes, greaterThan(0));
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    final after = await h.account.archive.usage();
    expect(after.messages, h.server.roomMessages('r1').length);
    expect(after.bytes, greaterThanOrEqualTo(before.bytes));
  });

  test('uzgadnia zmiany i usunięcia pobranych, a pobranie pokoju od nowa ich nie usuwa', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    final all = h.server.roomMessages('r1').length;
    final a1 = h.server.roomMessages('r1').firstWhere((m) => m.text == 'a1');
    final a2 = h.server.roomMessages('r1').firstWhere((m) => m.text == 'a2');

    // Nieotwarty pokój pobierany od nowa: pobrane zostają.
    h.realtime.emit(const MessagesDeleted('r1'));
    await h.idle();
    expect(await h.roomSync('r1'), isNull);
    expect(await h.stored('r1'), hasLength(all));

    h.realtime.disconnect();
    h.server.edit(a1.id, 'a1 poprawione');
    h.server.remove(a2.id);
    h.realtime.connect();
    await h.idle();
    expect((await h.local(a1.id))!.text, 'a1 poprawione');
    expect(await h.local(a2.id), isNull);
    expect(await h.stored('r1'), hasLength(all - 1));
  });

  group('uzgadnianie pobranych pokoi', () {
    /// Pokoje `r1` i `r2` pobrane; w `r2` wiadomość, którą serwer usunie w przerwie.
    Future<Message> downloaded(SyncConfig config) async {
      h = Harness(config: config);
      fill(h.server);
      h.server.addRoom('r2');
      final gone = h.server.post('r2', 'do usunięcia');
      h.server.post('r2', 'zostaje');
      await h.connect();
      await h.account.archive.download(rids: {'r1', 'r2'});
      await h.idle();
      expect(await h.local(gone.id), isNotNull);
      h.realtime.disconnect();
      h.server.remove(gone.id);
      return gone;
    }

    test('odmowa w jednym pokoju nie wstrzymuje pozostałych', () async {
      final gone = await downloaded(config);
      // `r1`: serwer odmawia (np. brak dostępu do pokoju).
      h.server.during = (method) {
        if (method == 'updatedMessages' &&
            h.server.calls
                .lastWhere((c) => c.startsWith('updatedMessages '))
                .startsWith('updatedMessages r1 ')) {
          throw const RcApiException('error-not-allowed', statusCode: 400);
        }
      };
      h.realtime.connect();
      await h.idle();
      expect(await h.local(gone.id), isNull);
    });

    test('po odmowie z limitem żądań dokańcza rundę', () async {
      final gone = await downloaded(config);
      h.server.fail(
        'updatedMessages',
        const RcRateLimitedException(
          'za dużo',
          retryAfter: Duration(milliseconds: 20),
        ),
      );
      h.realtime.connect();
      await h.idle();
      expect(await h.local(gone.id), isNull);
    });

    test('zachowuje odstęp między żądaniami, także między pokojami', () async {
      const delay = Duration(milliseconds: 40);
      await downloaded(
        const SyncConfig(
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(milliseconds: 50),
          historyPageSize: 5,
          archivePageSize: 50,
          archiveRequestDelay: delay,
        ),
      );
      // Oba pokoje zmienione w przerwie: runda uzgadnia oba (pokój bez zmian pomija).
      h.server.post('r1', 'w przerwie');
      final watch = Stopwatch()..start();
      final times = <Duration>[];
      h.server.during = (method) {
        if (method case 'updatedMessages' || 'deletedMessages') {
          times.add(watch.elapsed);
        }
      };
      h.realtime.connect();
      await h.idle();
      expect(times, hasLength(4));
      for (var i = 1; i < times.length; i++) {
        expect(
          times[i] - times[i - 1],
          greaterThanOrEqualTo(delay * 0.9),
          reason: 'żądanie $i',
        );
      }
    });

    test('dopisuje wiadomości wysłane w przerwie połączenia', () async {
      await downloaded(config);
      final late = h.server.post('r2', 'w przerwie');
      h.realtime.connect();
      await h.idle();
      expect((await h.local(late.id))?.text, 'w przerwie');
    });

    test('opuszczony pokój wypada z pobierania', () async {
      await downloaded(config);
      h.server.kick('r1');
      h.realtime.connect();
      await h.idle();
      final calls = h.server.count('updatedMessages r1');
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      expect((await progress()).rooms.keys, ['r2']);
      expect(h.server.count('updatedMessages r1'), calls);
    });
  });

  test('przejściowy błąd serwera nie kończy pobierania', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    // Druga strona pobierania (pierwsza to najnowsza strona pokoju).
    h.server.failAt['history'] = {
      h.server.count('history') + 2: const RcApiException(
        'Bad Gateway',
        statusCode: 502,
      ),
    };
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    expect((await progress()).done, isTrue);
    expect(await h.stored('r1'), hasLength(h.server.roomMessages('r1').length));
  });

  test('domyślne tempo zostawia bieżącej synchronizacji połowę limitu', () {
    // Domyślny limit Rocket.Chat: 10 żądań na minutę na ścieżkę i adres
    // (`API_Enable_Rate_Limiter_Limit_Calls_Default`), wspólny z bieżącą synchronizacją.
    expect(
      const SyncConfig().archiveRequestDelay * 5,
      greaterThanOrEqualTo(const Duration(minutes: 1)),
    );
  });

  test('opuszczony pokój przestaje być pobierany', () async {
    h = Harness(config: config);
    fill(h.server);
    await h.connect();
    h.server.kick('r1');
    await h.idle();
    await h.account.archive.download(rids: {'r1'});
    await h.idle();
    expect((await progress()).rooms, isEmpty);
    expect(h.server.count('history'), 0);
  });
}
