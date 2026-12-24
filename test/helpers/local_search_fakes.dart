import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/local_search/archive_files.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:rc_core/rc_core.dart';

/// Szukanie lokalne w pamięci: słowa zapytania (bez ogonków i wielkości liter) muszą być
/// w treści, nazwie autora albo nazwie pliku; wyniki od najnowszej, strony po `limit`.
class FakeLocalSearch implements LocalMessageSearch {
  FakeLocalSearch([List<Message> messages = const []])
    : messages = [...messages];

  final List<Message> messages;
  final queries = <MessageSearchQuery>[];
  List<UserRef> authorList = const [];
  final index = StreamController<SearchIndexState>.broadcast();
  SearchIndexState indexState = const SearchIndexState(ready: true);

  /// Błąd kolejnych wywołań [search].
  RcException? error;

  /// Gdy ustawione, [search] czeka na nie.
  Completer<void>? gate;

  static List<String> _terms(String text) =>
      searchKey(text).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

  bool _matches(Message m, MessageSearchQuery q) {
    final rids = q.rids;
    if (rids != null && !rids.contains(m.rid)) return false;
    if (q.authorId != null && m.author.id != q.authorId) return false;
    if (q.from != null && m.ts.isBefore(q.from!)) return false;
    if (q.to != null && !m.ts.isBefore(q.to!)) return false;
    if (q.hasFile && m.files.isEmpty) return false;
    final body = searchKey(
      [
        m.text,
        m.author.username ?? '',
        m.author.name ?? '',
        for (final f in m.files) f.name,
      ].join(' '),
    );
    if (q.pinnedOnly && !m.pinned) return false;
    if (q.hasLink && m.urls.isEmpty && !m.text.contains('://')) return false;
    if (q.exclude.any((e) => body.contains(searchKey(e.trim())))) return false;
    return _terms(q.text).every(body.contains);
  }

  @override
  Future<MessageSearchPage> search(
    MessageSearchQuery query, {
    String? next,
    int limit = 30,
  }) async {
    queries.add(query);
    await gate?.future;
    if (error case final error?) throw error;
    final all = [
      for (final m in messages)
        if (_matches(m, query)) m,
    ]..sort((a, b) => b.ts.compareTo(a.ts));
    final start = next == null ? 0 : int.parse(next);
    final page = all.skip(start).take(limit).toList();
    return MessageSearchPage([
      for (final m in page) MessageSearchHit(m, highlight(m, query.text)),
    ], next: start + limit < all.length ? '${start + limit}' : null);
  }

  final changes = StreamController<Set<String>?>.broadcast();

  /// Zmiana w „bazie”: wiadomość [id] znika albo dostaje nową wersję [message].
  void change(String id, {Message? message}) {
    final i = messages.indexWhere((m) => m.id == id);
    final rid = messages[i].rid;
    if (message == null) {
      messages.removeAt(i);
    } else {
      messages[i] = message;
    }
    changes.add({rid});
  }

  @override
  Stream<Set<String>?> watchChanges() => changes.stream;

  @override
  Future<List<MessageSearchHit>> recheck(
    MessageSearchQuery query,
    List<MessageSearchHit> hits,
  ) async {
    final current = {for (final m in messages) m.id: m};
    return [
      for (final hit in hits)
        if (current[hit.message.id] case final m? when _matches(m, query))
          MessageSearchHit(m, highlight(m, query.text)),
    ];
  }

  @override
  List<SearchHighlight> highlight(Message message, String text) {
    List<SearchHighlight> find(SearchField field, String value, [int i = 0]) {
      final folded = searchKey(value);
      return [
        for (final term in _terms(text))
          for (
            var at = folded.indexOf(term);
            at >= 0;
            at = folded.indexOf(term, at + term.length)
          )
            SearchHighlight(field, at, at + term.length, index: i),
      ];
    }

    return [
      ...find(SearchField.text, message.text),
      ...find(SearchField.author, message.author.username ?? ''),
      ...find(SearchField.author, message.author.name ?? '', 1),
      for (final (i, f) in message.files.indexed)
        ...find(SearchField.fileName, f.name, i),
    ];
  }

  @override
  Stream<SearchIndexState> watchIndex() async* {
    yield indexState;
    yield* index.stream;
  }

  @override
  Future<DateTime?> oldest({Set<String>? rids}) async {
    final times = [
      for (final m in messages)
        if (rids == null || rids.contains(m.rid)) m.ts,
    ]..sort();
    return times.firstOrNull;
  }

  @override
  Future<List<UserRef>> authors({String text = '', int limit = 20}) async => [
    for (final user in authorList)
      if (searchKey('${user.username ?? ''} ${user.name ?? ''}')
          .contains(searchKey(text)))
        user,
  ].take(limit).toList();
}

/// Archiwum w pamięci: zapisuje wywołania, postęp i ustawienie podaje test.
class FakeArchive implements MessageArchive {
  final calls = <String>[];
  final _enabled = StreamController<bool>.broadcast();
  final _progress = StreamController<ArchiveDownloadProgress>.broadcast();
  bool enabled = false;
  ArchiveDownloadProgress progress = const ArchiveDownloadProgress();
  LocalStorageUsage usageValue = const LocalStorageUsage(
    messages: 0,
    archived: 0,
    bytes: 0,
  );

  void emitProgress(ArchiveDownloadProgress value) {
    progress = value;
    _progress.add(value);
  }

  @override
  Stream<bool> watchEnabled() async* {
    yield enabled;
    yield* _enabled.stream;
  }

  /// Błąd następnej zmiany ustawienia (potem znika).
  RcException? error;

  @override
  Future<void> setEnabled({required bool enabled}) async {
    calls.add('enabled $enabled');
    if (error case final e?) {
      error = null;
      throw e;
    }
    this.enabled = enabled;
    _enabled.add(enabled);
  }

  @override
  Future<void> clearArchived() async {
    calls.add('clear');
    usageValue = LocalStorageUsage(
      messages: usageValue.messages - usageValue.archived,
      archived: 0,
      bytes: usageValue.bytes,
    );
  }

  @override
  Future<void> download({Set<String>? rids}) async =>
      calls.add('download ${rids ?? 'all'}');

  @override
  Future<void> cancelDownload({Set<String>? rids}) async =>
      calls.add('cancel ${rids ?? 'all'}');

  @override
  Future<void> setDownloadPaused({required bool paused}) async =>
      calls.add('paused $paused');

  @override
  Stream<ArchiveDownloadProgress> watchDownload() async* {
    yield progress;
    yield* _progress.stream;
  }

  @override
  Future<LocalStorageUsage> usage() async => usageValue;

  final _excludedChanges = StreamController<Set<String>>.broadcast();
  Set<String> excluded = {};

  @override
  Stream<Set<String>> watchExcluded() async* {
    yield excluded;
    yield* _excludedChanges.stream;
  }

  @override
  Future<void> setRoomExcluded(String rid, {required bool excluded}) async {
    calls.add('excluded $rid $excluded');
    this.excluded = {
      for (final r in this.excluded)
        if (r != rid) r,
      if (excluded) rid,
    };
    _excludedChanges.add(this.excluded);
  }

  final _files = StreamController<KeptFilesSettings>.broadcast();
  KeptFilesSettings files = const KeptFilesSettings();

  @override
  Stream<KeptFilesSettings> watchFileSettings() async* {
    yield files;
    yield* _files.stream;
  }

  @override
  Future<void> setFileSettings(KeptFilesSettings settings) async {
    calls.add(
      'files ${settings.mode.name} ${settings.maxBytes} '
      '${settings.maxFileBytes}',
    );
    if (error case final e?) {
      error = null;
      throw e;
    }
    files = settings;
    _files.add(settings);
  }

  /// Wiadomości z plikami od najnowszej i te, których nie ma już w bazie (dla kopii plików).
  List<Message> withFiles = [];
  Set<String> missing = {};

  /// Ile stron wiadomości z plikami odczytano.
  int withFilesPages = 0;

  @override
  Future<MessagesPage> messagesWithFiles({
    String? next,
    int limit = 100,
  }) async {
    withFilesPages++;
    final start = int.tryParse(next ?? '') ?? 0;
    final end = start + limit;
    return MessagesPage(
      withFiles.skip(start).take(limit).toList(),
      next: end < withFiles.length ? '$end' : null,
    );
  }

  @override
  Future<Set<String>> missingMessages(Set<String> ids) async =>
      ids.intersection(missing);

  /// Opuszczone pokoje z historią (ARC-09).
  final _leftChanges = StreamController<List<LeftRoom>>.broadcast();
  List<LeftRoom> left = const [];

  void emitLeft(List<LeftRoom> value) {
    left = value;
    _leftChanges.add(value);
  }

  @override
  Stream<List<LeftRoom>> watchLeftRooms() async* {
    yield left;
    yield* _leftChanges.stream;
  }

  @override
  Future<void> deleteLeftRoom(String rid) async {
    calls.add('forget $rid');
    emitLeft([
      for (final room in left)
        if (room.rid != rid) room,
    ]);
  }

  /// Porcje eksportu i przywrócone porcje (wiadomości po id: ponowne nic nie dodaje).
  List<ArchiveBatch> exported = const [];
  final restored = <ArchiveBatch>[];
  final restoredIds = <String>{};

  @override
  Stream<ArchiveBatch> exportBatches({int size = 500}) =>
      Stream.fromIterable(exported);

  @override
  Future<int> restoreBatch(ArchiveBatch batch) async {
    restored.add(batch);
    var added = 0;
    for (final row in batch.messages) {
      if (restoredIds.add(row['id']! as String)) added++;
    }
    return added;
  }

  /// Chwile zapisu przywracanych plików ([beginRestore]).
  final restoreStarts = <DateTime?>[];

  @override
  void beginRestore({DateTime? exportedAt}) => restoreStarts.add(exportedAt);

  /// Wiadomości szyfrowane z opuszczonych pokoi ([lockedFileMessages]).
  Set<String> locked = const {};

  @override
  Future<Set<String>> lockedFileMessages(Set<String> ids) async =>
      ids.intersection(locked);
}

/// Okna pliku archiwum w pamięci: zapisany plik i plik do wyboru.
class FakeArchiveFiles implements ArchiveFiles {
  final saves = <String>[];
  Uint8List? saved;

  /// Użytkownik zamyka okno zapisu.
  bool cancelSave = false;

  /// Plik zwracany przy wyborze (null: użytkownik zrezygnował).
  ({String name, List<int> bytes})? toPick;

  @override
  Future<bool> save(String fileName, Stream<Uint8List> data) async {
    saves.add(fileName);
    if (cancelSave) return false;
    final out = BytesBuilder(copy: false);
    await data.forEach(out.add);
    saved = out.takeBytes();
    return true;
  }

  /// Ile razy zwolniono kopię wybranego pliku.
  int released = 0;

  @override
  Future<void> release() async => released++;

  @override
  Future<PickedArchive?> pick() async {
    final file = toPick;
    if (file == null) return null;
    return (
      name: file.name,
      length: file.bytes.length,
      open: () => Stream.value(file.bytes),
    );
  }
}
