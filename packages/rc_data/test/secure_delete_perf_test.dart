import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:test/test.dart';

import 'support/perf_messages.dart';

/// Koszt bezpiecznego usuwania (ARC-05) na 200 000 wiadomości: zapis, edycje, usuwanie
/// pojedyncze i całego pokoju przy `secure_delete` OFF, FAST i ON oraz z opcją
/// `secure-delete` FTS5 i bez niej. Długi, więc tylko z `RC_PERF=1`.
void main() {
  final count =
      int.tryParse(Platform.environment['RC_PERF_COUNT'] ?? '') ?? 200000;

  test(
    'bezpieczne usuwanie przy $count wiadomościach (pomiar)',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('rc_data_perf');
      addTearDown(() => dir.delete(recursive: true));
      final messages = perfMessages(count);
      final random = Random(3);
      final single = {
        for (var i = 0; i < 1000; i++)
          messages[random.nextInt(messages.length)].id,
      };

      for (final (pragma, fts, optimize) in [
        ('OFF', 0, false),
        ('FAST', 0, false),
        ('ON', 0, false),
        ('ON', 1, false),
        ('ON', 1, true),
      ]) {
        final file = File('${dir.path}/$pragma$fts$optimize.sqlite');
        final store = LocalStore(RcDatabase(NativeDatabase(file)));
        await store.db.customStatement('PRAGMA secure_delete = $pragma');
        await store.db.customStatement(
          "INSERT INTO message_fts (message_fts, rank) VALUES ('secure-delete', $fts)",
        );
        Future<int> time(Future<void> Function() action) async {
          final watch = Stopwatch()..start();
          await action();
          return watch.elapsedMilliseconds;
        }

        final write = await time(() async {
          for (var i = 0; i < messages.length; i += 500) {
            await store.upsertMessages(
              messages.sublist(i, min(i + 500, messages.length)),
              fromHistory: true,
            );
          }
        });
        final merge = optimize
            ? await time(
                () => store.db.customStatement(
                  "INSERT INTO message_fts (message_fts) VALUES ('optimize')",
                ),
              )
            : null;
        final edit = await time(
          () => store.upsertMessages([
            for (final m in messages.take(1000))
              m.copyWith(
                text: '${m.text} poprawione',
                updatedAt: m.updatedAt!.add(const Duration(days: 999)),
              ),
          ]),
        );
        final deleteOne = await time(() async {
          for (final id in single) {
            final m = messages.firstWhere((m) => m.id == id);
            await store.tombstone(m.rid, [id], manual: true);
          }
        });
        final clearRoom = await time(() => store.resetRoomMessages('r0'));
        // Wiele dokumentów naraz: scalenie indeksu w tle (porcje z przerwami).
        final search = SyncedLocalSearch(
          store: store,
          ready: Future.value(),
          config: const SyncConfig(),
          onError: (error, stackTrace) => fail('$error'),
        );
        final purge = await time(() async {
          search.purge();
          await search.purged;
        });
        await search.close();
        final size = file.lengthSync() ~/ (1024 * 1024);
        // ignore: avoid_print
        print(
          'secure_delete $pragma, FTS5 secure-delete $fts: zapis $count '
          '$write ms${merge == null ? '' : ', scalenie indeksu $merge ms'}, edycja 1000 $edit ms, usunięcie ${single.length} '
          'pojedynczo $deleteOne ms, wyczyszczenie pokoju $clearRoom ms '
          '(scalenie w tle $purge ms), '
          'plik $size MiB',
        );
        await store.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 60)),
    skip: Platform.environment['RC_PERF'] == null ? 'tylko z RC_PERF=1' : false,
  );
}
