@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/search/local_search.dart';
import 'package:test/test.dart';

/// ARC-05: treść ręcznie usuniętej wiadomości nie zostaje w pliku bazy: ani tekst, ani
/// ujednolicona treść dokumentu szukania, ani trygramy indeksu pełnotekstowego.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rc-secure-');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  tearDown(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    await dir.delete(recursive: true);
  });

  // Litery v, q, x i w występują tylko w znaczniku, więc jego trygramy w indeksie nie
  // dzielą początku z sąsiednimi hasłami i są w pliku w całości.
  const text = 'Źdźbło vqxwz';
  const folded = 'zdzblo vqxwz';
  const trigrams = ['vqx', 'qxw', 'xwz'];

  /// Wszystkie pliki bazy (także `-wal`) zawierają [marker].
  bool inFiles(String marker) {
    final needle = utf8.encode(marker);
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final bytes = entity.readAsBytesSync();
      outer:
      for (var i = 0; i + needle.length <= bytes.length; i++) {
        for (var j = 0; j < needle.length; j++) {
          if (bytes[i + j] != needle[j]) continue outer;
        }
        return true;
      }
    }
    return false;
  }

  List<String> found() => [
    for (final marker in [text, folded, ...trigrams])
      if (inFiles(marker)) marker,
  ];

  LocalStore open() => LocalStore(
    RcDatabase(
      NativeDatabase(
        File('${dir.path}/konto.sqlite'),
        setup: (db) => db.execute('PRAGMA journal_mode = WAL'),
      ),
    ),
  );

  Future<void> checkpoint(LocalStore store) =>
      store.db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');

  const author = UserRef(id: 'u1', username: 'jan', name: 'Jan');
  Message message(int i, String body) => Message(
    id: 'm${i.toString().padLeft(4, '0')}',
    rid: 'r1',
    text: body,
    ts: DateTime.utc(2026, 1, 1, 0, 0, i),
    updatedAt: DateTime.utc(2026, 1, 1, 0, 0, i),
    author: author,
  );

  /// Kilka stron zwykłych wiadomości i znacznik w środku.
  Future<void> fill(LocalStore store) async {
    await store.upsertMessages([
      for (var i = 0; i < 300; i++)
        message(i, i == 150 ? text : 'alfa beta gamma $i ${'abc ' * 30}'),
    ], fromHistory: true);
    await checkpoint(store);
    expect(found(), [
      text,
      folded,
      ...trigrams,
    ], reason: 'kontrola: są w pliku');
  }

  test('usunięta wiadomość znika z pliku bazy z WAL', () async {
    final store = open();
    await fill(store);

    await store.tombstone('r1', [message(150, text).id], manual: true);
    await checkpoint(store);
    await store.close();

    expect(found(), isEmpty);
  });

  // Pojedyncze usunięcia sprzed zmiany zostają w wolnym miejscu stron, które nadal mają
  // dane: usunąłby je dopiero VACUUM, który zajmuje bazę na cały czas przebudowy.
  test('baza sprzed zmiany: usunięte strony i stare wpisy indeksu znikają po '
      'jednorazowym czyszczeniu w tle', () async {
    // Baza jak przed zmianą: bez bezpiecznego usuwania w SQLite i FTS5.
    var store = open();
    await store.db.customStatement('PRAGMA secure_delete = OFF');
    await store.db.customStatement(
      "INSERT INTO message_fts (message_fts, rank) VALUES ('secure-delete', 0)",
    );
    await fill(store);
    // Czyszczenie zakresu historii zwalnia całe strony.
    await store.tombstone('r1', [
      for (var i = 100; i < 200; i++) message(i, '').id,
    ]);
    await checkpoint(store);
    await store.close();
    expect(found(), isNotEmpty, reason: 'kontrola: treść zostaje bez zmiany');

    store = open();
    final search = SyncedLocalSearch(
      store: store,
      ready: Future.value(),
      config: const SyncConfig(searchScrubPages: 4),
      onError: (error, stackTrace) => fail('$error'),
    );
    expect(await store.scrubPending(), isTrue);
    await search.start();
    await search.purged;
    expect(await store.scrubPending(), isFalse);
    // Szukanie działa dalej.
    final page = await search.search(const MessageSearchQuery(text: 'gamma'));
    expect(page.hits, hasLength(30));
    await search.close();
    await checkpoint(store);
    await store.close();

    expect(found(), isEmpty);
  });

  test('usunięcie wielu naraz: znaczniki usunięcia w indeksie, potem scalenie '
      'w tle usuwa trygramy', () async {
    final store = open();
    final search = SyncedLocalSearch(
      store: store,
      ready: Future.value(),
      config: const SyncConfig(searchScrubPages: 4),
      onError: (error, stackTrace) => fail('$error'),
    );
    await fill(store);
    final ids = [
      for (var i = 0; i < LocalStore.unindexManyFrom; i++)
        message(i + 50, '').id,
    ];
    final watch = Stopwatch()..start();
    await store.tombstone('r1', ids, manual: true);
    // Bez przepisywania stron indeksu dla każdego dokumentu.
    expect(await store.mergeMark(), isNotNull);
    await checkpoint(store);
    expect(found(), containsAll(trigrams), reason: 'jeszcze przed scaleniem');
    await search.purged;
    expect(await store.mergeMark(), isNull);
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    final page = await search.search(const MessageSearchQuery(text: 'gamma'));
    expect(page.hits, hasLength(30));
    await search.close();
    await checkpoint(store);
    await store.close();

    expect(found(), isEmpty);
  });

  test('nowa baza nie potrzebuje czyszczenia', () async {
    final store = open();
    await store.db.customSelect('SELECT 1').get();
    expect(await store.scrubPending(), isFalse);
    final option = await store.db
        .customSelect(
          "SELECT v FROM message_fts_config WHERE k = 'secure-delete'",
        )
        .getSingle();
    expect(option.read<int>('v'), 1);
    await store.close();
  });
}
