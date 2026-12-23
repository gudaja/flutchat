import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:test/test.dart';

import 'support/perf_messages.dart';

/// Pomiar szukania lokalnego na 200 000 wiadomości (SRCH-06): czas wyszukiwania, narzut
/// zapisu i rozmiar bazy. Długi, więc tylko z `RC_PERF=1`.
void main() {
  final count =
      int.tryParse(Platform.environment['RC_PERF_COUNT'] ?? '') ?? 200000;

  test(
    'szukanie w $count wiadomościach (pomiar)',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('rc_data_perf');
      addTearDown(() => dir.delete(recursive: true));
      final messages = perfMessages(count);

      Future<(LocalStore, Duration, int)> fill(
        String name, {
        required bool index,
      }) async {
        final file = File('${dir.path}/$name.sqlite');
        final store = LocalStore(RcDatabase(NativeDatabase(file)));
        await store.db.customSelect('SELECT 1').get();
        if (!index) {
          // Porównanie bez indeksu: dokumenty szukania nie powstają.
          for (final trigger in [
            'search_docs_insert',
            'search_docs_update',
            'search_docs_delete',
          ]) {
            await store.db.customStatement('DROP TRIGGER $trigger');
          }
          await store.db.customStatement(
            'CREATE TRIGGER skip_docs BEFORE INSERT ON search_docs '
            'BEGIN SELECT RAISE(IGNORE); END',
          );
        }
        final watch = Stopwatch()..start();
        for (var i = 0; i < messages.length; i += 500) {
          await store.upsertMessages(
            messages.sublist(i, min(i + 500, messages.length)),
            fromHistory: true,
          );
        }
        watch.stop();
        await store.db.customStatement('VACUUM');
        return (store, watch.elapsed, file.lengthSync());
      }

      final (plain, plainTime, plainSize) = await fill('bez', index: false);
      await plain.close();
      final (store, time, size) = await fill('z', index: true);
      addTearDown(store.close);
      _print(
        'zapis $count: bez indeksu ${plainTime.inMilliseconds} ms, '
        'z indeksem ${time.inMilliseconds} ms '
        '(${(time.inMicroseconds / count).toStringAsFixed(1)} µs na wiadomość)',
      );
      _print(
        'rozmiar bazy: bez indeksu ${plainSize ~/ 1024} KiB, '
        'z indeksem ${size ~/ 1024} KiB',
      );

      // Zmiana treści 1000 wiadomości (edycje) z indeksem.
      final edits = [
        for (final m in messages.take(1000))
          m.copyWith(
            text: '${m.text} poprawione',
            updatedAt: m.updatedAt!.add(const Duration(days: 999)),
          ),
      ];
      final editWatch = Stopwatch()..start();
      await store.upsertMessages(edits);
      _print('edycja 1000: ${editWatch.elapsedMilliseconds} ms');

      final search = SyncedLocalSearch(
        store: store,
        ready: Future.value(),
        config: const SyncConfig(),
        onError: (error, stackTrace) => fail('$error'),
      );
      addTearDown(search.close);
      final last = messages.last.ts;
      final queries = <String, MessageSearchQuery>{
        'częste słowo': const MessageSearchQuery(text: 'projekt'),
        'fragment': const MessageSearchQuery(text: 'rojek'),
        'rzadkie słowo': const MessageSearchQuery(text: 'zażółć'),
        'brak trafień': const MessageSearchQuery(text: 'qqqxyz'),
        'dwa słowa': const MessageSearchQuery(text: 'spotkanie jutro'),
        'dwa rzadsze słowa': const MessageSearchQuery(text: 'faktura łódź'),
        'fraza': const MessageSearchQuery(text: '"spotkanie jutro"'),
        'krótkie słowo': const MessageSearchQuery(text: 'ok'),
        'krótkie bez trafień': const MessageSearchQuery(text: 'qz'),
        'autor': const MessageSearchQuery(authorId: 'u7'),
        'słowo i autor': const MessageSearchQuery(
          text: 'projekt',
          authorId: 'u7',
        ),
        'słowo i pokój': const MessageSearchQuery(
          text: 'faktura',
          rids: {'r3'},
        ),
        'słowo bez słowa': const MessageSearchQuery(
          text: 'projekt',
          exclude: ['jutro'],
        ),
        'słowo bez krótkiego': const MessageSearchQuery(
          text: 'projekt',
          exclude: ['ok'],
        ),
        'samo wykluczenie': const MessageSearchQuery(exclude: ['projekt']),
        'pliki': const MessageSearchQuery(hasFile: true),
        'przypięte rzadkie': const MessageSearchQuery(
          text: 'zażółć',
          pinnedOnly: true,
        ),
        'zakres dat': MessageSearchQuery(
          text: 'projekt',
          from: last.subtract(const Duration(days: 2)),
          to: last.subtract(const Duration(days: 1)),
        ),
      };
      for (final MapEntry(key: name, value: query) in queries.entries) {
        // Pierwsze zapytanie rozgrzewa pamięć podręczną stron bazy.
        await search.search(query);
        final times = <int>[];
        late MessageSearchPage page;
        for (var i = 0; i < 5; i++) {
          final watch = Stopwatch()..start();
          page = await search.search(query);
          times.add(watch.elapsedMicroseconds);
        }
        times.sort();
        final median = times[times.length ~/ 2] / 1000;
        final next = page.next == null
            ? null
            : await _time(() => search.search(query, next: page.next));
        _print(
          '$name: ${page.hits.length} trafień, mediana '
          '${median.toStringAsFixed(1)} ms'
          '${next == null ? '' : ', następna strona $next ms'}',
        );
        expect(median, lessThan(100), reason: name);
      }
    },
    timeout: const Timeout(Duration(minutes: 20)),
    skip: Platform.environment['RC_PERF'] == null ? 'tylko z RC_PERF=1' : false,
  );
}

Future<String> _time(Future<void> Function() action) async {
  final watch = Stopwatch()..start();
  await action();
  return (watch.elapsedMicroseconds / 1000).toStringAsFixed(1);
}

// ignore: avoid_print
void _print(String line) => print(line);
