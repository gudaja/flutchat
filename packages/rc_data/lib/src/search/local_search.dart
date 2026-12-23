import 'dart:async';
import 'dart:convert';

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
  });

  final LocalStore _store;
  final Future<void> _ready;
  final SyncConfig _config;
  final ErrorReporter _onError;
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
    // Trygramy liczą znaki, nie jednostki UTF-16 (emoji to dwie jednostki).
    bool trigrams(String term) => term.runes.length >= 3;
    final indexed = [
      for (final term in terms)
        if (trigrams(term)) term,
    ];
    final docid = indexed.isEmpty ? 'd.docid' : 'message_fts.rowid';
    final where = <String>[];
    final args = <Object>[];
    if (indexed.isNotEmpty) {
      where.add('message_fts MATCH ?');
      // Każde słowo jako napis w cudzysłowie: zapytanie użytkownika nie jest składnią FTS5.
      args.add(
        indexed.map((t) => '"${t.replaceAll('"', '""')}"').join(' AND '),
      );
    }
    void range(String op, int? value) {
      if (value == null) return;
      where.add('$docid $op ?');
      args.add(value);
    }

    range('>=', _docid(query.from));
    range('<', _docid(query.to));
    range('<', next == null ? null : int.tryParse(next));
    if (query.rids case final rids?) {
      if (rids.isEmpty) return const MessageSearchPage([]);
      where.add('d.rid IN (${List.filled(rids.length, '?').join(', ')})');
      args.addAll(rids);
    }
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
    for (final term in terms) {
      if (trigrams(term)) continue;
      where.add(r"d.body LIKE ? ESCAPE '\'");
      args.add(
        '%${term.replaceAllMapped(RegExp(r'[%_\\]'), (m) => '\\${m[0]}')}%',
      );
    }
    final from = indexed.isEmpty
        ? 'search_docs d'
        : 'message_fts JOIN search_docs d ON d.docid = message_fts.rowid';
    final rows = await _db
        .customSelect(
          'SELECT d.message_id AS id, d.docid AS docid FROM $from'
          '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'} '
          'ORDER BY $docid DESC LIMIT ?',
          variables: [
            for (final arg in [...args, size + 1]) Variable(arg),
          ],
          readsFrom: {_db.searchDocs, _db.messageFts},
        )
        .get();
    final page = rows.take(size).toList();
    final ids = [for (final row in page) row.read<String>('id')];
    final messages = {
      for (final row in await (_db.select(
        _db.messages,
      )..where((m) => m.id.isIn(ids))).get())
        row.id: decodeMessage(row),
    };
    return MessageSearchPage([
      for (final id in ids)
        if (messages[id] case final message?)
          MessageSearchHit(message, searchHighlights(message, terms)),
    ], next: rows.length > size ? '${page.last.read<int>('docid')}' : null);
  });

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
          return;
        }
        indexed += batch.count;
        await _store.saveSearchBuildCursor(batch.last);
        _emit(SearchIndexState(ready: false, indexed: indexed));
        after = batch.last;
        await Future<void>.delayed(_config.searchIndexDelay);
      }
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    } finally {
      _building = false;
    }
  }

  Future<void> close() async {
    _closed = true;
    await _state.close();
  }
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
