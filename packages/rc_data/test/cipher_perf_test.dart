import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart'
    show OpeningDetails, QueryExecutor, QueryExecutorUser, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:test/test.dart';

import 'support/perf_messages.dart';

/// Szyfrowanie bazy (F-09): otwarcie, przewijanie historii i szukanie na bazie jawnej
/// i zaszyfrowanej (SQLite3MultipleCiphers, ChaCha20, surowy klucz) z tymi samymi danymi.
/// Długi, więc tylko z `RC_PERF=1`; `RC_PERF_COUNT` zmienia liczbę wiadomości,
/// `RC_PERF_KEEP=<katalog>` zostawia tam jawną bazę (do pomiaru przełączania w aplikacji).
void main() {
  final count =
      int.tryParse(Platform.environment['RC_PERF_COUNT'] ?? '') ?? 300000;
  const hexKey =
      '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';

  test(
    'otwarcie, przewijanie i szukanie: jawna i zaszyfrowana ($count wiadomości)',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('rc_data_cipher');
      addTearDown(() => dir.delete(recursive: true));
      final plainFile = File('${dir.path}/jawna.sqlite');
      final messages = perfMessages(count);

      final fill = Stopwatch()..start();
      final writer = LocalStore(RcDatabase(NativeDatabase(plainFile)));
      for (var i = 0; i < messages.length; i += 500) {
        await writer.upsertMessages(
          messages.sublist(i, min(i + 500, messages.length)),
          fromHistory: true,
        );
      }
      await writer.db.customStatement('VACUUM');
      await writer.close();
      _print(
        'zapis $count wiadomości: ${fill.elapsedMilliseconds} ms, '
        'baza ${plainFile.lengthSync() ~/ (1024 * 1024)} MiB',
      );
      if (Platform.environment['RC_PERF_KEEP'] case final keep?) {
        await plainFile.copy('$keep/jawna.sqlite');
      }

      // Zaszyfrowana kopia tak jak w aplikacji: kopia obok i zmiana klucza.
      final encryptedFile = File('${dir.path}/zaszyfrowana.sqlite');
      final encrypt = Stopwatch()..start();
      final source = NativeDatabase(plainFile, enableMigrations: false);
      await source.ensureOpen(_RawUser());
      await source.runCustom('VACUUM INTO ?', [encryptedFile.path]);
      await source.close();
      final copy = NativeDatabase(
        encryptedFile,
        enableMigrations: false,
        setup: (db) => db.execute("PRAGMA cipher = 'chacha20'"),
      );
      await copy.ensureOpen(_RawUser());
      await copy.runCustom("PRAGMA rekey = 'raw:hex:$hexKey'");
      await copy.close();
      _print(
        'zaszyfrowanie (VACUUM INTO + rekey): ${encrypt.elapsedMilliseconds} ms, '
        'baza ${encryptedFile.lengthSync() ~/ (1024 * 1024)} MiB',
      );

      final byRoom = <String, List<Message>>{};
      for (final m in messages) {
        (byRoom[m.rid] ??= []).add(m);
      }
      final room = byRoom['r3']!..sort((a, b) => b.ts.compareTo(a.ts));

      Future<Map<String, double>> measure(String label, String? key) async {
        final results = <String, double>{};
        final open = Stopwatch()..start();
        final store = LocalStore(
          RcDatabase(
            NativeDatabase(
              key == null ? plainFile : encryptedFile,
              setup: key == null
                  ? null
                  : (db) {
                      db.execute("PRAGMA cipher = 'chacha20'");
                      db.execute("PRAGMA key = 'raw:hex:$key'");
                    },
            ),
          ),
        );
        // Otwarcie: pierwsze zapytanie listy pokoi i najnowsze okno pokoju.
        await store.db.customSelect('SELECT count(*) FROM rooms').get();
        final firstPage = await store.windowRows(
          'r3',
          _bound(room[49]),
          _bound(room[0]),
        );
        results['otwarcie i pierwsze okno'] = open.elapsedMicroseconds / 1000;
        expect(firstPage, hasLength(50));

        // Przewijanie: 200 kolejnych okien po 50 wiadomości w głąb historii.
        final scroll = Stopwatch()..start();
        var pages = 0;
        for (var i = 0; i + 50 <= room.length && pages < 200; i += 50) {
          final rows = await store.windowRows(
            'r3',
            _bound(room[i + 49]),
            _bound(room[i]),
          );
          for (final row in rows) {
            decodeMessage(row);
          }
          pages++;
        }
        results['przewijanie (okno 50, średnio)'] =
            scroll.elapsedMicroseconds / 1000 / pages;

        final search = SyncedLocalSearch(
          store: store,
          ready: Future.value(),
          config: const SyncConfig(),
          onError: (error, stackTrace) => fail('$error'),
        );
        for (final (name, query) in [
          ('szukanie: częste słowo', const MessageSearchQuery(text: 'projekt')),
          ('szukanie: fragment', const MessageSearchQuery(text: 'rojek')),
          (
            'szukanie: dwa słowa',
            const MessageSearchQuery(text: 'faktura łódź'),
          ),
          ('szukanie: brak trafień', const MessageSearchQuery(text: 'qqqxyz')),
        ]) {
          await search.search(query);
          final times = <int>[];
          for (var i = 0; i < 5; i++) {
            final watch = Stopwatch()..start();
            await search.search(query);
            times.add(watch.elapsedMicroseconds);
          }
          times.sort();
          results[name] = times[times.length ~/ 2] / 1000;
        }
        await search.close();
        await store.close();
        _print('$label: $results');
        return results;
      }

      // Na zmianę, żeby pamięć podręczna systemu plików nie faworyzowała żadnej.
      final plain = await measure('jawna', null);
      final encrypted = await measure('zaszyfrowana', hexKey);
      final plainAgain = await measure('jawna (2)', null);
      final encryptedAgain = await measure('zaszyfrowana (2)', hexKey);
      for (final name in plain.keys) {
        final a = min(plain[name]!, plainAgain[name]!);
        final b = min(encrypted[name]!, encryptedAgain[name]!);
        _print(
          '| $name | ${a.toStringAsFixed(1)} ms | ${b.toStringAsFixed(1)} ms '
          '| ${(b / a).toStringAsFixed(2)}× |',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 30)),
    skip: Platform.environment['RC_PERF'] == null ? 'tylko z RC_PERF=1' : false,
  );
}

Bound _bound(Message m) => (ts: m.ts.millisecondsSinceEpoch, id: m.id);

final class _RawUser implements QueryExecutorUser {
  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

// ignore: avoid_print
void _print(String line) => print(line);
