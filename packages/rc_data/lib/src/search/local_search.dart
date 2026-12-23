import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart' show guard;
import 'package:rc_data/src/search/search_text.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart' show ErrorReporter;

/// Szukanie w lokalnej bazie (SRCH-06) na indeksie trygramów `message_fts`.
///
/// Słowa krótsze niż trzy znaki indeks trygramów pomija, więc sprawdza je `LIKE` na
/// ujednoliconej treści dokumentu. Trafienia idą od najnowszych (kolejność `docid`), strona
/// kończy się na `limit` bez sortowania wszystkich trafień.
class SyncedLocalSearch implements LocalMessageSearch {
  SyncedLocalSearch({
    required this._store,
    required this._ready,
    required this._config,
    required this._onError,
    this._onResults,
  }) {
    _store.onUnindexedMany = purge;
  }

  final LocalStore _store;
  final Future<void> _ready;
  final SyncConfig _config;
  final ErrorReporter _onError;

  /// Pokoje z wyników [search], np. do sprawdzenia usunięć na serwerze.
  final void Function(Set<String> rids)? _onResults;
  final _state = StreamController<SearchIndexState>.broadcast();
  var _current = const SearchIndexState(ready: false);
  bool _building = false;
  bool _closed = false;

  RcDatabase get _db => _store.db;

  @override
  Future<MessageSearchPage> search(
    MessageSearchQuery query, {
    String? next,
    int limit = 30,
  }) => guard(() async {
    await _ready;
    // Strona mieści się w jednym zapytaniu `IN` o wiadomości.
    final size = limit.clamp(1, 200);
    final terms = searchTerms(query.text);
    final rows = await _select(
      query,
      terms,
      before: next == null ? null : int.tryParse(next),
      limit: size + 1,
    );
    final page = rows.take(size).toList();
    final hits = await _hits([for (final row in page) row.id], terms);
    _onResults?.call({for (final hit in hits) hit.message.rid});
    return MessageSearchPage(
      hits,
      next: rows.length > size ? '${page.last.docid}' : null,
    );
  });

  @override
  Future<List<MessageSearchHit>> recheck(
    MessageSearchQuery query,
    List<MessageSearchHit> hits,
  ) => guard(() async {
    await _ready;
    if (hits.isEmpty) return const [];
    final terms = searchTerms(query.text);
    final ids = [for (final hit in hits) hit.message.id];
    final found = <String>{};
    for (var i = 0; i < ids.length; i += 200) {
      final chunk = ids.sublist(i, min(i + 200, ids.length));
      for (final row in await _select(query, terms, ids: chunk)) {
        found.add(row.id);
      }
    }
    return _hits([
      for (final id in ids)
        if (found.contains(id)) id,
    ], terms);
  });

  @override
  Stream<Set<String>?> watchChanges() => _store.messageChanges;

  /// Dokumenty pasujące do [query] od najnowszego: przed [before] (`docid`), najwyżej
  /// [limit] albo tylko spośród wiadomości [ids].
  Future<List<({String id, int docid})>> _select(
    MessageSearchQuery query,
    List<String> terms, {
    int? before,
    int? limit,
    List<String>? ids,
  }) async {
    // Trygramy liczą znaki, nie jednostki UTF-16 (emoji to dwie jednostki).
    bool trigrams(String term) => term.runes.length >= 3;
    final indexed = [
      for (final term in terms)
        if (trigrams(term)) term,
    ];
    final docid = indexed.isEmpty ? 'd.docid' : 'message_fts.rowid';
    final where = <String>[];
    final args = <Object>[];
    final excluded = searchExclusions(query.exclude);
    // Z dodatnim słowem w indeksie wykluczenia od trzech znaków odrzuca indeks (`NOT`),
    // pozostałe sprawdza `NOT LIKE` na treści dokumentu już po filtrach.
    final excludedInIndex = indexed.isEmpty
        ? const <String>[]
        : [
            for (final term in excluded)
              if (trigrams(term)) term,
          ];
    if (indexed.isNotEmpty) {
      where.add('message_fts MATCH ?');
      // Każde słowo jako napis w cudzysłowie: zapytanie użytkownika nie jest składnią FTS5.
      String quoted(String t) => '"${t.replaceAll('"', '""')}"';
      final positive = indexed.map(quoted).join(' AND ');
      args.add(
        excludedInIndex.isEmpty
            ? positive
            : '($positive)${excludedInIndex.map((t) => ' NOT ${quoted(t)}').join()}',
      );
    }
    void range(String op, int? value) {
      if (value == null) return;
      where.add('$docid $op ?');
      args.add(value);
    }

    range('>=', _docid(query.from));
    range('<', _docid(query.to));
    range('<', before);
    void isIn(String column, Iterable<String> values) {
      where.add('$column IN (${List.filled(values.length, '?').join(', ')})');
      args.addAll(values);
    }

    if (query.rids case final rids?) {
      if (rids.isEmpty) return const [];
      isIn('d.rid', rids);
    }
    if (ids != null) isIn('d.message_id', ids);
    if (query.authorId case final author?) {
      where.add('d.author_id = ?');
      args.add(author);
    }
    final flags =
        (query.hasFile ? SearchFlags.file : 0) |
        (query.hasLink ? SearchFlags.link : 0) |
        (query.pinnedOnly ? SearchFlags.pinned : 0);
    if (flags != 0) {
      where.add('d.flags & ? = ?');
      args.addAll([flags, flags]);
    }
    String like(String term) =>
        '%${term.replaceAllMapped(RegExp(r'[%_\\]'), (m) => '\\${m[0]}')}%';
    for (final term in terms) {
      if (trigrams(term)) continue;
      where.add(r"d.body LIKE ? ESCAPE '\'");
      args.add(like(term));
    }
    for (final term in excluded) {
      if (excludedInIndex.contains(term)) continue;
      where.add(r"d.body NOT LIKE ? ESCAPE '\'");
      args.add(like(term));
    }
    final from = indexed.isEmpty
        ? 'search_docs d'
        : 'message_fts JOIN search_docs d ON d.docid = message_fts.rowid';
    final rows = await _db
        .customSelect(
          'SELECT d.message_id AS id, d.docid AS docid FROM $from'
          '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'} '
          'ORDER BY $docid DESC${limit == null ? '' : ' LIMIT ?'}',
          variables: [
            for (final arg in [...args, ?limit]) Variable(arg),
          ],
          readsFrom: {_db.searchDocs, _db.messageFts},
        )
        .get();
    return [
      for (final row in rows)
        (id: row.read<String>('id'), docid: row.read<int>('docid')),
    ];
  }

  /// Trafienia wiadomości [ids] w tej kolejności (bez tych, których już nie ma).
  Future<List<MessageSearchHit>> _hits(
    List<String> ids,
    List<String> terms,
  ) async {
    final messages = {
      for (final row in await (_db.select(
        _db.messages,
      )..where((m) => m.id.isIn(ids))).get())
        row.id: decodeMessage(row),
    };
    return [
      for (final id in ids)
        if (messages[id] case final message?)
          MessageSearchHit(message, searchHighlights(message, terms)),
    ];
  }

  @override
  Future<DateTime?> oldest({Set<String>? rids}) => guard(() async {
    await _ready;
    if (rids != null && rids.isEmpty) return null;
    final row = await _db
        .customSelect(
          'SELECT MIN(docid) AS docid FROM search_docs'
          '${rids == null ? '' : ' WHERE rid IN (${List.filled(rids.length, '?').join(', ')})'}',
          variables: [
            for (final rid in rids ?? const <String>{}) Variable(rid),
          ],
          readsFrom: {_db.searchDocs},
        )
        .getSingle();
    final docid = row.read<int?>('docid');
    return docid == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            docid ~/ LocalStore.docidsPerMs,
            isUtc: true,
          );
  });

  @override
  Future<List<UserRef>> authors({String text = '', int limit = 20}) =>
      guard(() async {
        await _ready;
        // Ostatnia wiadomość każdego autora z indeksu (author_id, docid) podaje jego nazwę.
        final rows = await _db
            .customSelect(
              'SELECT a.author_id AS id, '
              "json_extract(m.json, '\$.u.username') AS username, "
              "json_extract(m.json, '\$.u.name') AS name "
              'FROM (SELECT author_id, MAX(docid) AS last FROM search_docs '
              'GROUP BY author_id) a '
              'JOIN search_docs d ON d.docid = a.last '
              'JOIN messages m ON m.id = d.message_id '
              'ORDER BY a.last DESC',
              readsFrom: {_db.searchDocs, _db.messages},
            )
            .get();
        final key = foldForSearch(text.trim());
        return [
          for (final row in rows)
            if (UserRef(
                  id: row.read<String>('id'),
                  username: row.read<String?>('username'),
                  name: row.read<String?>('name'),
                )
                case final user
                when key.isEmpty ||
                    foldForSearch(user.username ?? '').contains(key) ||
                    foldForSearch(user.name ?? '').contains(key))
              user,
        ].take(limit).toList();
      });

  @override
  List<SearchHighlight> highlight(Message message, String text) =>
      searchHighlights(message, searchTerms(text));

  static int? _docid(DateTime? time) => time == null
      ? null
      : time.millisecondsSinceEpoch * LocalStore.docidsPerMs;

  @override
  Stream<SearchIndexState> watchIndex() async* {
    yield _current;
    yield* _state.stream;
  }

  void _emit(SearchIndexState state) {
    _current = state;
    if (!_state.isClosed) _state.add(state);
  }

  /// Buduje w tle indeks wiadomości zapisanych przed jego powstaniem (po migracji bazy),
  /// porcjami; przerwana budowa rusza po restarcie od zapisanego miejsca.
  Future<void> start() async {
    if (_building) return;
    _building = true;
    try {
      await _ready;
      var after = await _store.searchBuildCursor();
      var indexed = 0;
      _emit(SearchIndexState(ready: after == null));
      while (after != null && !_closed && !_store.isWiped) {
        final batch = await _store.indexBatch(after, _config.searchIndexBatch);
        if (batch == null) {
          await _store.saveSearchBuildCursor(null);
          _emit(SearchIndexState(ready: true, indexed: indexed));
          break;
        }
        indexed += batch.count;
        await _store.saveSearchBuildCursor(batch.last);
        _emit(SearchIndexState(ready: false, indexed: indexed));
        after = batch.last;
        await Future<void>.delayed(_config.searchIndexDelay);
      }
      purge();
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    } finally {
      _building = false;
    }
  }

  Future<void>? _purging;
  bool _purgeAgain = false;

  /// Zakończenie scalania indeksu w tle ([purge]). Do testów.
  Future<void> get purged => _purging ?? Future.value();

  /// Usuwa z pliku bazy stare wpisy indeksu szukania: po usunięciu wielu dokumentów naraz
  /// ([searchMergeMark]) i raz w bazie sprzed bezpiecznego usuwania ([searchScrubMark]), tu
  /// także treść z wolnych stron. Porcjami po [SyncConfig.searchScrubPages] stron
  /// z przerwami, więc baza nie jest zajęta na długo; przerwane rusza po restarcie.
  void purge() {
    if (_purging != null) {
      _purgeAgain = true;
      return;
    }
    _purging = _purge().whenComplete(() => _purging = null);
  }

  Future<void> _purge() async {
    bool going() => !_closed && !_store.isWiped;
    try {
      do {
        _purgeAgain = false;
        final scrub = await _store.scrubPending();
        final merge = await _store.mergeMark();
        if (!scrub && merge == null) return;
        // Pierwsze scalanie z ujemnym rozmiarem obejmuje wszystkie poziomy indeksu,
        // kolejne kończą to samo scalanie (dokumentacja FTS5, polecenie `merge`).
        var pages = -_config.searchScrubPages;
        while (going() && await _store.mergeSearchIndex(pages)) {
          pages = _config.searchScrubPages;
          await Future<void>.delayed(_config.searchIndexDelay);
        }
        while (scrub &&
            going() &&
            await _store.zeroFreePages(_config.searchScrubPages)) {
          await Future<void>.delayed(_config.searchIndexDelay);
        }
        if (going()) await _store.finishPurge(scrub: scrub, merge: merge);
      } while (_purgeAgain && going());
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    }
  }

  Future<void> close() async {
    _closed = true;
    await _state.close();
  }
}

/// Scalanie indeksu i czyszczenie pliku bazy ([searchScrubMark], [searchMergeMark]).
extension SearchPurgeStore on LocalStore {
  Expression<bool> _mark(
    $ServerCacheTable r,
    ({String kind, String id}) mark,
  ) => r.kind.equals(mark.kind) & r.id.equals(mark.id);

  Future<bool> scrubPending() async =>
      await (db.select(
        db.serverCache,
      )..where((r) => _mark(r, searchScrubMark))).getSingleOrNull() !=
      null;

  /// Wartość [searchMergeMark] albo null.
  Future<String?> mergeMark() async => (await (db.select(
    db.serverCache,
  )..where((r) => _mark(r, searchMergeMark))).getSingleOrNull())?.value;

  /// Usuwa znaczniki: [searchMergeMark] tylko z wartością [merge], bo nowsze usunięcie
  /// wymaga kolejnego scalenia.
  Future<void> finishPurge({required bool scrub, String? merge}) async {
    if (scrub) {
      await db.customStatement('DROP TABLE IF EXISTS search_scrub');
      await (db.delete(
        db.serverCache,
      )..where((r) => _mark(r, searchScrubMark))).go();
    }
    if (merge != null) {
      await (db.delete(
        db.serverCache,
      )..where((r) => _mark(r, searchMergeMark) & r.value.equals(merge))).go();
    }
  }

  Future<int> _pragma(String name) async =>
      (await db.customSelect('PRAGMA $name').getSingle()).data.values.first
          as int;

  /// Krok scalania indeksu szukania (około [pages] stron). Czy coś scalił.
  Future<bool> mergeSearchIndex(int pages) => db.transaction(() async {
    Future<int> changes() async =>
        (await db.customSelect('SELECT total_changes() AS n').getSingle())
            .read<int>('n');
    final before = await changes();
    await db.customStatement(
      "INSERT INTO message_fts (message_fts, rank) VALUES ('merge', ?)",
      [pages],
    );
    // Według dokumentacji FTS5 mniej niż dwie zmiany oznaczają, że nie było czego scalać.
    return await changes() - before >= 2;
  });

  /// Nadpisuje zerami do [pages] wolnych stron: wiersz z zerowym blobem zajmuje je, a po
  /// zajęciu wszystkich tabela znika (z `secure_delete` zwolnione strony są zerowane).
  /// Czy zostały jeszcze strony do nadpisania.
  Future<bool> zeroFreePages(int pages) => db.transaction(() async {
    final free = await _pragma('freelist_count');
    if (free > 0) {
      await db.customStatement(
        'CREATE TABLE IF NOT EXISTS search_scrub (data BLOB)',
      );
      // Strona przepełnienia mieści rozmiar strony bez 4 bajtów wskaźnika.
      await db.customStatement(
        'INSERT INTO search_scrub (data) VALUES (zeroblob(?))',
        [min(free, pages) * (await _pragma('page_size') - 4)],
      );
      // Bez ubytku wolnych stron plik by tylko rósł.
      if (await _pragma('freelist_count') < free) return true;
    }
    await db.customStatement('DROP TABLE IF EXISTS search_scrub');
    return false;
  });
}

/// Miejsce budowy indeksu w `server_cache` ([searchBuildMark]).
extension SearchBuildStore on LocalStore {
  /// `_id` ostatniej zaindeksowanej wiadomości (pusty napis: od początku) albo null, gdy
  /// budowa się skończyła.
  Future<String?> searchBuildCursor() async {
    final row =
        await (db.select(db.serverCache)..where(
              (r) =>
                  r.kind.equals(searchBuildMark.kind) &
                  r.id.equals(searchBuildMark.id),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final value = jsonDecode(row.value);
    return value is String ? value : '';
  }

  Future<void> saveSearchBuildCursor(String? after) async {
    if (isWiped) return;
    final where = db.delete(db.serverCache)
      ..where(
        (r) =>
            r.kind.equals(searchBuildMark.kind) &
            r.id.equals(searchBuildMark.id),
      );
    if (after == null) {
      await where.go();
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: searchBuildMark.kind,
            id: searchBuildMark.id,
            value: jsonEncode(after),
          ),
        );
  }
}
