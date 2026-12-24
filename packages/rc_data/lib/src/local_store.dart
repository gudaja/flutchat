import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/e2ee/e2e_messages.dart';
import 'package:rc_data/src/search/search_text.dart';

/// Wpisy lokalnego archiwum w `server_cache` (`kind` = [kind]): ustawienie (jest, gdy
/// archiwum jest włączone) i zlecenia pobierania pokoi. Decyzje o usuwaniu wiadomości czytają
/// je z bazy, bo zmienia je też inna karta przeglądarki (wspólna baza).
abstract final class ArchiveKeys {
  static const kind = 'archive';
  static const enabled = 'enabled';

  /// Pobieranie wstrzymane (jest, gdy wstrzymane).
  static const paused = 'paused';

  /// Ustawienia kopii plików (JSON `KeptFilesSettings`).
  static const files = 'files';
  static String job(String rid) => 'job:$rid';

  /// Pokój wyłączony przez użytkownika z pobierania (ARC-07); zostaje po opuszczeniu pokoju.
  static String skip(String rid) => 'skip:$rid';

  /// Koniec ostatniej pełnej rundy uzgadniania (ms).
  static const checked = 'checked';

  /// Pokój opuszczony z historią zostawioną na urządzeniu (ARC-09): JSON z chwilą
  /// opuszczenia, subskrypcją i pokojem do pokazania oraz zleceniem i znacznikami
  /// uzgadniania z chwili opuszczenia (do scalenia historii po powrocie).
  static String left(String rid) => 'left:$rid';
}

/// Klucze znaczników listy pokoi w tabeli `SyncMarks`.
abstract final class MarkKeys {
  static const subscriptions = 'subscriptions';
  static const rooms = 'rooms';

  /// Lista pokoi pobrana z serwera co najmniej raz. Wcześniej pusta baza nie znaczy, że
  /// konto nie ma pokoi.
  static const roomListSynced = 'roomListSynced';

  /// Chwila (zegar urządzenia, ms) ostatniego uzgodnienia listy pokoi z serwerem.
  static const roomListAt = 'roomListAt';

  /// Dolna granica głównej osi pokoju: najstarsza wiadomość pobranej historii. Klucz ma
  /// postać `low:<rid>|<_id>`, a wartość to jej `ts` (patrz [LocalStore.mainLow]).
  static String roomLow(String rid) => 'low:$rid';

  /// Dolna granica okna odpowiedzi wątku (`thread:<rid>:<tmid>|<_id>`, wartość `ts`);
  /// [firstBound] oznacza, że okno sięga pierwszej odpowiedzi.
  static String threadLow(String rid, String threadId) =>
      'thread:$rid:$threadId';

  /// Znacznik zmian wątku (`chat.syncThreadMessages`): najnowszy znany czas serwera.
  static String threadCursor(String rid, String threadId) =>
      'tsync:$rid:$threadId';

  /// Dolna granica osi w lokalnym archiwum, gdy historia z serwera się skończyła
  /// (`alow:<rid>|<_id>`, wartość `ts`; patrz [LocalStore.timelineLow]).
  static String archiveLow(String rid) => 'alow:$rid';

  /// Przedrostki kluczy wszystkich znaczników wiadomości pokoju.
  static List<String> roomPrefixes(String rid) => [
    '${roomLow(rid)}|',
    '${archiveLow(rid)}|',
    'thread:$rid:',
    'tsync:$rid:',
  ];
}

/// Położenie na osi: czas, a przy równym `_id` (jak porządek osi i rozstrzyganie remisów
/// na serwerze).
typedef Bound = ({int ts, String id});

/// Granica przed wszystkimi wiadomościami: okno sięga początku.
const Bound firstBound = (ts: 0, id: '');

Bound boundOf(Message message) =>
    (ts: message.ts.millisecondsSinceEpoch, id: message.id);

int compareBounds(Bound a, Bound b) =>
    a.ts != b.ts ? a.ts.compareTo(b.ts) : a.id.compareTo(b.id);

/// Stan okna odpowiedzi wątku. `low` null: okna jeszcze nie pobrano; [firstBound]: sięga
/// początku. `cursor` to znacznik zmian (`chat.syncThreadMessages`) w ms.
typedef ThreadWindowState = ({Bound? low, int? cursor});

/// Zawartość pamięci danych serwera.
typedef ServerCacheContent = ({
  Map<String, Object?> settings,
  Map<String, Set<String>>? permissions,
});

/// Stan synchronizacji wiadomości pokoju.
typedef RoomSyncState = ({
  int? updatedCursor,
  int? deletedCursor,
  String? olderCursor,
  bool hasOlder,
});

int? _ms(DateTime? date) => date?.millisecondsSinceEpoch;

/// Paczki id do `IN (…)`, w granicy liczby parametrów zapytania SQLite.
Iterable<List<String>> _chunks(Iterable<String> ids, [int size = 500]) sync* {
  final list = ids.toList();
  for (var i = 0; i < list.length; i += size) {
    yield list.sublist(i, i + size > list.length ? list.length : i + size);
  }
}

String _encode(Object value) => jsonEncode(value);

const _prunedKey = '"_prunedAttachments"';

Json _decode(String json) => jsonDecode(json) as Json;

Message decodeMessage(MessageRow row) =>
    Message.fromJson(_decode(row.json)).copyWith(
      delivery: DeliveryStatus.values[row.delivery],
      e2e: _enumAt(E2eMessageState.values, row.e2e),
      sendBlock: _enumAt(E2eSendBlockReason.values, row.sendBlock),
      archivedAt: switch (row.archivedAt) {
        final int at => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
        null => null,
      },
    );

/// Wartość wyliczenia zapisana indeksem; nieznany indeks (np. z nowszej wersji) to null.
T? _enumAt<T>(List<T> values, int? index) =>
    index == null || index < 0 || index >= values.length ? null : values[index];

Subscription _decodeSubscription(String json) =>
    Subscription.fromJson(_decode(json));

Room decodeRoom(RoomRow row) {
  final room = Room.fromJson(_decode(row.json));
  final last = room.lastMessage;
  final e2e = _enumAt(E2eMessageState.values, row.lastMessageE2e);
  return last == null || e2e == null
      ? room
      : room.copyWith(lastMessage: last.copyWith(e2e: e2e));
}

/// Indeksy stanów E2EE, które odszyfrują się po otrzymaniu kluczy.
final _retryableStates = [
  for (final state in E2eMessageState.values)
    if (state.retryable) state.index,
];

/// Ta sama zaszyfrowana treść (szyfrogram wiadomości albo przypięcia).
bool _sameCiphertext(Message a, Message b) {
  Json? content(Message m) => m.systemType == 'message_pinned_e2e'
      ? (m.attachments.isEmpty ? null : m.attachments.first.e2eContent)
      : m.e2eContent;
  final ca = content(a);
  final cb = content(b);
  return ca != null &&
      cb != null &&
      ca['ciphertext'] == cb['ciphertext'] &&
      ca['iv'] == cb['iv'] &&
      ca['kid'] == cb['kid'];
}

/// Nowa wersja z serwera, której chwilowo nie da się odszyfrować (np. reakcja przed startem
/// E2EE), a treść ma tę samą co zapisana odszyfrowana: treść zostaje, zmienia się reszta.
Message _keepDecrypted(Message incoming, Message? stored) {
  if (!(incoming.e2e?.retryable ?? false) ||
      stored == null ||
      stored.e2e != E2eMessageState.encrypted ||
      !_sameCiphertext(incoming, stored)) {
    return incoming;
  }
  return incoming.copyWith(
    text: stored.text,
    attachments: stored.attachments,
    files: stored.files,
    e2e: E2eMessageState.encrypted,
  );
}

/// Czy wersja [incoming] może zastąpić zapisaną: zapis tylko, gdy `_updatedAt` nie jest starszy.
bool _notOlder(int? incoming, int? stored) =>
    incoming == null || stored == null || incoming >= stored;

/// Zapis i odczyt lokalnej bazy z regułami scalania danych serwera.
///
/// Każda zmiana wiadomości ogłasza w [messageChanges] zbiór pokoi, których dotyczyła.
/// Wartość `null` oznacza zmianę wszystkich pokoi.
///
/// [sharedDatabase]: z bazy korzystają też inne połączenia (karty przeglądarki). Ich zapis
/// tej samej wiadomości sprawia, że zapis tutaj niczego nie zmienia i niczego nie ogłasza,
/// więc każdy zapis wiadomości przez drift ogłasza zmianę wszystkich pokoi.
class LocalStore {
  LocalStore(this.db, {bool sharedDatabase = false}) {
    if (sharedDatabase) {
      _sharedWrites = db
          .tableUpdates(TableUpdateQuery.onTable(db.messages))
          .listen((_) {
            if (!_messageChanges.isClosed) _messageChanges.add(null);
          });
    }
  }

  final RcDatabase db;
  final _messageChanges = StreamController<Set<String>?>.broadcast();
  StreamSubscription<Object?>? _sharedWrites;

  /// Odszyfrowanie E2EE przed zapisem i przekazywanie pól E2EE pokoi i subskrypcji klientowi
  /// E2EE. Null: wiadomości zapisywane tak, jak przyszły.
  E2eMessages? e2e;

  /// Polityka przechowywania pokoju (ARC-01). Gdy lokalne archiwum jest włączone
  /// ([ArchiveKeys.enabled]), wiadomości usunięte przez serwer po terminie (patrz
  /// [RetentionPolicy.expiredAt]) zostają w bazie z [MessageRow.archivedAt].
  RetentionPolicy? Function(Room room)? retention;

  /// Zegar urządzenia (testy podają czas serwera atrapy).
  DateTime Function() now = DateTime.now;

  /// Zapas przy rozpoznawaniu czyszczenia przez zadanie serwera w zdarzeniu na żywo: zegar
  /// urządzenia i czas trwania zadania, które czyści pokoje po kolei.
  Duration pruneSlack = const Duration(hours: 6);

  /// Ile wiadomości archiwum odsłania jedna starsza strona osi.
  int archivePageSize = 50;

  /// Po [wipe] zapisy są ignorowane, żeby spóźnione odpowiedzi nie przywróciły danych.
  bool _wiped = false;

  Stream<Set<String>?> get messageChanges => _messageChanges.stream;

  /// Czy dane usunięto ([wipe]); wtedy zapisy trzeba pominąć.
  bool get isWiped => _wiped;

  void _notify(Set<String> rids) {
    if (rids.isNotEmpty && !_messageChanges.isClosed) {
      _messageChanges.add(rids);
    }
  }

  Future<void> _write(Future<void> Function(Set<String> touched) action) async {
    if (_wiped) {
      return;
    }
    final touched = <String>{};
    await db.transaction(() => action(touched));
    _notify(touched);
    if (_unindexedMany) {
      _unindexedMany = false;
      onUnindexedMany?.call();
    }
  }

  /// Usunięcie dokumentów szukania pojedynczo z opcją `secure-delete` FTS5 przepisuje strony
  /// indeksu każdego słowa (pomiar na 200 000 wiadomości: ok. 2,5 ms na dokument, 30 s na
  /// pokój z 10 000), a scalenie całego indeksu trwa ok. 1 s. Od tylu dokumentów naraz
  /// indeks dostaje zwykłe znaczniki usunięcia, a stare wpisy usuwa potem scalenie w tle
  /// ([searchMergeMark], [onUnindexedMany]).
  static const unindexManyFrom = 200;

  /// Wywoływane po zapisie, który usunął wiele dokumentów szukania: indeks trzeba scalić.
  void Function()? onUnindexedMany;
  bool _unindexedMany = false;

  /// Usuwa ([delete], w transakcji) około [docs] dokumentów szukania.
  Future<void> _unindex(int docs, Future<void> Function() delete) async {
    if (docs < unindexManyFrom) return delete();
    Future<void> secure(int value) => db.customStatement(
      "INSERT INTO message_fts (message_fts, rank) VALUES ('secure-delete', ?)",
      [value],
    );
    await secure(0);
    await delete();
    await secure(1);
    await db.customStatement(
      'INSERT OR REPLACE INTO server_cache (kind, id, value) VALUES (?, ?, ?)',
      [
        searchMergeMark.kind,
        searchMergeMark.id,
        '${DateTime.now().microsecondsSinceEpoch}',
      ],
    );
    _unindexedMany = true;
  }

  Future<int> _roomDocs(String rid) async =>
      (await db
              .customSelect(
                'SELECT count(*) AS n FROM search_docs WHERE rid = ?',
                variables: [Variable(rid)],
              )
              .getSingle())
          .read<int>('n');

  // --- Wiadomości ---

  Future<MessageRow?> messageRow(String id) =>
      (db.select(db.messages)..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<Message?> message(String id) async {
    final row = await messageRow(id);
    return row == null ? null : decodeMessage(row);
  }

  static Expression<bool> _onTimeline($MessagesTable m) =>
      m.threadId.isNull() | m.showInChannel.equals(true);

  /// Główna oś pokoju od najnowszej; przy równym czasie decyduje `_id`. Wiadomości z serwera
  /// tylko od dolnej granicy pobranej historii ([timelineLow]), więc oś nie ma luk.
  Future<List<MessageRow>> timelineRows(String rid) async {
    final low = await timelineLow(rid);
    return (db.select(db.messages)
          ..where(
            (m) =>
                m.rid.equals(rid) &
                _onTimeline(m) &
                (low == null
                    ? const Constant(true)
                    : _notBefore(m, low) |
                          m.delivery.equals(DeliveryStatus.sent.index).not()),
          )
          ..orderBy([
            (m) => OrderingTerm.desc(m.ts),
            (m) => OrderingTerm.desc(m.id),
          ]))
        .get();
  }

  /// `(ts, _id)` wiadomości nie wcześniej niż [bound].
  static Expression<bool> _notBefore($MessagesTable m, Bound bound) =>
      m.ts.isBiggerThanValue(bound.ts) |
      (m.ts.equals(bound.ts) & m.id.isBiggerOrEqualValue(bound.id));

  /// `(ts, _id)` wiadomości nie później niż [bound].
  static Expression<bool> _notAfter($MessagesTable m, Bound bound) =>
      m.ts.isSmallerThanValue(bound.ts) |
      (m.ts.equals(bound.ts) & m.id.isSmallerOrEqualValue(bound.id));

  /// Wiadomości osi z serwera w przedziale `[low, high]` od najnowszej (okno skoku).
  Future<List<MessageRow>> windowRows(String rid, Bound low, Bound high) =>
      (db.select(db.messages)
            ..where(
              (m) =>
                  m.rid.equals(rid) &
                  _onTimeline(m) &
                  m.delivery.equals(DeliveryStatus.sent.index) &
                  _notBefore(m, low) &
                  _notAfter(m, high),
            )
            ..orderBy([
              (m) => OrderingTerm.desc(m.ts),
              (m) => OrderingTerm.desc(m.id),
            ]))
          .get();

  /// Wątek do pokazania: wiadomość początkowa i odpowiedzi od najstarszej. Odpowiedzi
  /// z serwera tylko z pobranego okna (od jego dolnej granicy), wysyłane i nieudane zawsze.
  Future<ThreadSnapshot> threadSnapshot(String rid, String threadId) async {
    final state = await threadWindow(rid, threadId);
    // Opuszczony pokój: cały wątek z urządzenia, bez pobierania.
    final low = state.low ?? (await isLeftRoom(rid) ? firstBound : null);
    final rows = await threadRows(rid, threadId);
    Message? parent;
    final replies = <Message>[];
    for (final row in rows) {
      if (row.id == threadId) {
        parent = decodeMessage(row);
      } else if (row.delivery != DeliveryStatus.sent.index ||
          (low != null && compareBounds((ts: row.ts, id: row.id), low) >= 0)) {
        replies.add(decodeMessage(row));
      }
    }
    return ThreadSnapshot(
      parent: parent,
      replies: replies,
      hasOlder: low != null && low != firstBound,
      loaded: low != null,
    );
  }

  /// Wątek od najstarszej, razem z wiadomością początkową.
  Future<List<MessageRow>> threadRows(String rid, String threadId) =>
      (db.select(db.messages)
            ..where(
              (m) =>
                  m.rid.equals(rid) &
                  (m.id.equals(threadId) | m.threadId.equals(threadId)),
            )
            ..orderBy([
              (m) => OrderingTerm.asc(m.ts),
              (m) => OrderingTerm.asc(m.id),
            ]))
          .get();

  /// Najpóźniejszy `ts` w pokoju, łącznie z wiadomościami wysyłanymi.
  Future<int?> latestTs(String rid) async {
    final maxTs = db.messages.ts.max();
    final row =
        await (db.selectOnly(db.messages)
              ..addColumns([maxTs])
              ..where(db.messages.rid.equals(rid)))
            .getSingle();
    return row.read(maxTs);
  }

  /// Najpóźniejszy `ts` wiadomości z serwera w pokoju (także odpowiedzi w wątkach).
  Future<int?> latestSentTs(String rid) async {
    final maxTs = db.messages.ts.max();
    final row =
        await (db.selectOnly(db.messages)
              ..addColumns([maxTs])
              ..where(
                db.messages.rid.equals(rid) &
                    db.messages.delivery.equals(DeliveryStatus.sent.index),
              ))
            .getSingle();
    return row.read(maxTs);
  }

  /// Najstarsza wiadomość osi z serwera w pokoju (bez wysyłanych i odpowiedzi poza kanałem).
  Future<(int, String)?> _oldestSent(String rid) async {
    final row =
        await (db.select(db.messages)
              ..where(
                (m) =>
                    m.rid.equals(rid) &
                    _onTimeline(m) &
                    m.delivery.equals(DeliveryStatus.sent.index) &
                    m.archivedAt.isNull(),
              )
              ..orderBy([
                (m) => OrderingTerm.asc(m.ts),
                (m) => OrderingTerm.asc(m.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : (row.ts, row.id);
  }

  /// Zapisuje wersje z serwera.
  ///
  /// Wiadomość usunięta (znacznik usunięcia) nie wraca. Zapis tylko, gdy `_updatedAt` nie jest
  /// starszy od zapisanego; wersja z serwera zawsze zastępuje lokalną wysyłaną lub nieudaną.
  /// Bez [fromHistory] nowa wiadomość starsza niż pobrany fragment (historii pokoju albo, dla
  /// odpowiedzi poza kanałem, okna wątku) jest pomijana; dociągnie ją pobieranie starszych.
  ///
  /// Wiadomości szyfrowane są najpierw odszyfrowywane ([e2e]), poza transakcją. Wersja,
  /// której chwilowo nie da się odszyfrować, nie zastępuje treści zapisanej odszyfrowanej, jeśli
  /// szyfrogram jest ten sam.
  Future<void> upsertMessages(
    Iterable<Message> messages, {
    bool fromHistory = false,
  }) async {
    var list = messages.toList();
    if (list.isEmpty || _wiped) {
      return;
    }
    final e2e = this.e2e;
    if (e2e != null) {
      list = await e2e.process(list);
    }
    await _upsertProcessed(list, fromHistory: fromHistory);
  }

  Future<void> _upsertProcessed(
    List<Message> list, {
    required bool fromHistory,
  }) => _write((touched) async {
    // Odczyty i zapis całej paczki naraz: w przeglądarce każde zapytanie to osobna wymiana
    // komunikatów z procesem bazy, więc zapytania na wiadomość opóźniały stronę historii o sekundy.
    final ids = {for (final m in list) m.id};
    bool? keepFiles;
    final tombstoned = <String>{};
    final stored = <String, MessageRow>{};
    for (final chunk in _chunks(ids)) {
      tombstoned.addAll(
        await (db.selectOnly(db.tombstones)
              ..addColumns([db.tombstones.id])
              ..where(db.tombstones.id.isIn(chunk)))
            .map((row) => row.read(db.tombstones.id)!)
            .get(),
      );
      for (final row in await (db.select(
        db.messages,
      )..where((m) => m.id.isIn(chunk))).get()) {
        stored[row.id] = row;
      }
    }
    final boundaries = <String, Bound?>{};
    final rows = <String, MessageRow>{};
    final written = <String, (Message, String)>{};
    // Opuszczony pokój (ARC-09) ma tylko historię z chwili opuszczenia.
    final left = {
      for (final rid in {for (final m in list) m.rid})
        if (await isLeftRoom(rid)) rid,
    };
    for (final message in list) {
      if (tombstoned.contains(message.id) || left.contains(message.rid)) {
        continue;
      }
      final current = rows[message.id] ?? stored[message.id];
      final updatedAt = _ms(message.updatedAt);
      if (current != null &&
          current.delivery == DeliveryStatus.sent.index &&
          !_notOlder(updatedAt, current.updatedAt)) {
        continue;
      }
      if (current == null && !fromHistory) {
        final threadId = message.threadId;
        final key = threadId == null || message.showInChannel
            ? message.rid
            : '${message.rid}/$threadId';
        final boundary = boundaries.containsKey(key)
            ? boundaries[key]
            : boundaries[key] = threadId == null || message.showInChannel
                  ? await mainLow(message.rid)
                  : (await threadWindow(message.rid, threadId)).low;
        if (boundary != null && compareBounds(boundOf(message), boundary) < 0) {
          continue;
        }
      }
      var incoming =
          current != null &&
              current.delivery == DeliveryStatus.sent.index &&
              current.e2e == E2eMessageState.encrypted.index
          ? _keepDecrypted(message, decodeMessage(current))
          : message;
      // Załączniki sprzed usunięcia plików zna tylko to urządzenie: zostają, a z serwera
      // nie są przyjmowane.
      var pruned = current != null && current.json.contains(_prunedKey)
          ? decodeMessage(current).prunedAttachments
          : null;
      // Serwer usunął same pliki, gdy pokoju nikt nie obserwował (bez zdarzenia): nowa
      // wersja ma „plik usunięty” w miejscu pliku, który zna zapisana.
      if (pruned == null &&
          current != null &&
          incoming.attachments.any((a) => a.type == 'removed-file') &&
          !incoming.attachments.any((a) => a.type == 'file')) {
        final before = decodeMessage(current).attachments;
        if (before.any((a) => a.type == 'file') &&
            (keepFiles ??= await _archiveEntry(ArchiveKeys.enabled))) {
          pruned = before;
        }
      }
      if (pruned != null || incoming.prunedAttachments != null) {
        incoming = incoming.copyWith(prunedAttachments: pruned);
      }
      final json = _encode(incoming.copyWith(delivery: DeliveryStatus.sent));
      final e2e = incoming.e2e?.index;
      if (current != null &&
          current.json == json &&
          current.delivery == DeliveryStatus.sent.index &&
          current.rid == message.rid &&
          current.e2e == e2e &&
          current.sendBlock == null &&
          current.archivedAt == null) {
        continue;
      }
      if (current != null && current.rid != message.rid) {
        touched.add(current.rid);
      }
      rows[message.id] = MessageRow(
        id: message.id,
        rid: message.rid,
        ts: message.ts.millisecondsSinceEpoch,
        updatedAt: updatedAt,
        threadId: message.threadId,
        showInChannel: message.showInChannel,
        delivery: DeliveryStatus.sent.index,
        json: json,
        e2e: e2e,
      );
      written[message.id] = (incoming, json);
      touched.add(message.rid);
    }
    if (rows.isNotEmpty) {
      await db.batch((batch) {
        batch.insertAllOnConflictUpdate(db.messages, rows.values);
        _index(batch, written.values);
      });
    }
  });

  // --- Indeks szukania (SRCH-06) ---

  static const _indexSql =
      'INSERT OR IGNORE INTO search_docs '
      '(docid, message_id, rid, author_id, flags, body) SELECT '
      // Kolejne wolne miejsce w przedziale ms wiadomości: indeks zwraca trafienia od
      // najnowszych bez sortowania. Przy 1024 wiadomościach z jednego ms kolejna trafia
      // na zajęte miejsce i jest pomijana (OR IGNORE).
      '(SELECT coalesce(max(docid) + 1, ?1) FROM search_docs '
      'WHERE docid >= ?1 AND docid < ?1 + 1024), ?2, ?3, ?4, ?5, ?6 '
      // Tylko gdy wiersz ma tę wersję: zapis warunkowy mógł przegrać z nowszą.
      'WHERE EXISTS (SELECT 1 FROM messages WHERE id = ?2 AND json = ?7) '
      'ON CONFLICT (message_id) DO UPDATE SET rid = excluded.rid, '
      'author_id = excluded.author_id, flags = excluded.flags, '
      'body = excluded.body';

  /// Dokument szukania w miejscu `docid` (czas wiadomości razy 1024).
  static const docidsPerMs = 1024;

  /// Aktualizuje dokumenty szukania wiadomości zapisanych z JSON-em (w tej samej
  /// transakcji). Wiadomość, której nie da się szukać (np. systemowa), znika z indeksu.
  static void _index(Batch batch, Iterable<(Message, String)> messages) {
    final gone = <String>[];
    for (final (message, json) in messages) {
      if (!searchable(message)) {
        gone.add(message.id);
        continue;
      }
      batch.customStatement(_indexSql, [
        message.ts.millisecondsSinceEpoch * docidsPerMs,
        message.id,
        message.rid,
        message.author.id,
        searchFlags(message),
        searchBody(message),
        json,
      ]);
    }
    for (final chunk in _chunks(gone)) {
      batch.customStatement(
        'DELETE FROM search_docs WHERE message_id IN '
        '(${List.filled(chunk.length, '?').join(', ')})',
        chunk,
      );
    }
  }

  /// Indeksuje wiadomości zapisane przed powstaniem indeksu (budowa w tle): porcja
  /// najwyżej [limit] wiadomości z serwera o `_id` większym niż [after]. Zwraca ostatnie
  /// `_id` porcji i jej wielkość albo null, gdy nic nie zostało.
  Future<({String last, int count})?> indexBatch(
    String after,
    int limit,
  ) async {
    ({String last, int count})? result;
    await _write((_) async {
      final rows =
          await (db.select(db.messages)
                ..where(
                  (m) =>
                      m.id.isBiggerThanValue(after) &
                      m.delivery.equals(DeliveryStatus.sent.index),
                )
                ..orderBy([(m) => OrderingTerm.asc(m.id)])
                ..limit(limit))
              .get();
      if (rows.isEmpty) return;
      result = (last: rows.last.id, count: rows.length);
      await db.batch(
        (batch) => _index(batch, [
          for (final row in rows) (decodeMessage(row), row.json),
        ]),
      );
    });
    return result;
  }

  /// Dolna granica głównej osi: `ts` najstarszej pobranej wiadomości, gdy na serwerze są
  /// starsze. Null: cała historia pobrana albo pokój bez stanu synchronizacji.
  ///
  /// Baza sprzed tej granicy (bez znacznika) bierze najstarszą wiadomość osi.
  Future<Bound?> mainLow(String rid) async {
    final state = await roomSync(rid);
    if (state == null || !state.hasOlder) {
      return null;
    }
    final stored = await _readBound(MarkKeys.roomLow(rid));
    if (stored != null) {
      return stored;
    }
    final oldest = await _oldestSent(rid);
    return oldest == null ? null : (ts: oldest.$1, id: oldest.$2);
  }

  /// Ustawia albo (null) usuwa dolną granicę osi pokoju.
  Future<void> setMainLow(String rid, Bound? low) => _write(
    (touched) => _writeBound(MarkKeys.roomLow(rid), low, rid, touched),
  );

  // --- Archiwum na osi ---

  /// Dolna granica osi: [mainLow], a gdy historia z serwera się skończyła, granica w lokalnym
  /// archiwum. Archiwum odsłania się stronami ([loadOlderArchived]); bez zapisanej granicy oś
  /// pokazuje [archivePageSize] najnowszych wiadomości archiwum starszych niż historia
  /// z serwera. Null: oś bez granicy.
  Future<Bound?> timelineLow(String rid) async =>
      await mainLow(rid) ??
      await _readBound(MarkKeys.archiveLow(rid)) ??
      await _archivePageLow(rid, null);

  /// Granica strony archiwum pod [start] (null: pod najstarszą wiadomością z serwera na osi),
  /// [firstBound], gdy strona sięga początku archiwum, albo null, gdy pod granicą nie ma
  /// archiwum.
  Future<Bound?> _archivePageLow(String rid, Bound? start) async {
    var below = start;
    if (below == null) {
      final oldest =
          await (db.select(db.messages)
                ..where(
                  (m) =>
                      m.rid.equals(rid) &
                      _onTimeline(m) &
                      m.delivery.equals(DeliveryStatus.sent.index) &
                      m.archivedAt.isNull(),
                )
                ..orderBy([
                  (m) => OrderingTerm.asc(m.ts),
                  (m) => OrderingTerm.asc(m.id),
                ])
                ..limit(1))
              .getSingleOrNull();
      below = oldest == null ? null : (ts: oldest.ts, id: oldest.id);
    }
    final page =
        await (db.select(db.messages)
              ..where(
                (m) =>
                    m.rid.equals(rid) &
                    _onTimeline(m) &
                    m.archivedAt.isNotNull() &
                    (below == null
                        ? const Constant(true)
                        : _notAfter(m, below) &
                              (m.ts.equals(below.ts) & m.id.equals(below.id))
                                  .not()),
              )
              ..orderBy([
                (m) => OrderingTerm.desc(m.ts),
                (m) => OrderingTerm.desc(m.id),
              ])
              ..limit(archivePageSize + 1))
            .get();
    if (page.isEmpty) return below;
    if (page.length <= archivePageSize) return firstBound;
    final last = page[archivePageSize - 1];
    return (ts: last.ts, id: last.id);
  }

  /// Odsłania na osi starszą stronę archiwum, gdy historia z serwera się skończyła. Zwraca,
  /// czy pod nową granicą jest jeszcze archiwum.
  Future<bool> loadOlderArchived(String rid) async {
    final low = await timelineLow(rid);
    if (low == null || low == firstBound) return false;
    final next = await _archivePageLow(rid, low);
    if (next == null || next == low) return false;
    await _write(
      (touched) => _writeBound(MarkKeys.archiveLow(rid), next, rid, touched),
    );
    return next != firstBound;
  }

  /// Czy pod dolną granicą osi jest archiwum do odsłonięcia (historia z serwera skończona).
  Future<bool> hasOlderArchived(String rid) async {
    if (await mainLow(rid) != null) return false;
    final low = await timelineLow(rid);
    return low != null &&
        low != firstBound &&
        await _archivePageLow(rid, low) != low;
  }

  /// Położenia najwyżej [count] wiadomości osi z serwera (także archiwalnych) za [from]:
  /// starszych ([older]) albo nowszych, ale wcześniejszych niż [before]; po kolei od [from].
  /// [more]: za nimi są kolejne.
  Future<({List<Bound> bounds, bool more})> localTimelineBounds(
    String rid, {
    required Bound from,
    required bool older,
    required int count,
    Bound? before,
  }) async {
    final rows =
        await (db.selectOnly(db.messages)
              ..addColumns([db.messages.ts, db.messages.id])
              ..where(
                db.messages.rid.equals(rid) &
                    _onTimeline(db.messages) &
                    db.messages.delivery.equals(DeliveryStatus.sent.index) &
                    (older
                        ? _notAfter(db.messages, from)
                        : _notBefore(db.messages, from)) &
                    (db.messages.ts.equals(from.ts) &
                            db.messages.id.equals(from.id))
                        .not() &
                    (before == null
                        ? const Constant(true)
                        : _notAfter(db.messages, before) &
                              (db.messages.ts.equals(before.ts) &
                                      db.messages.id.equals(before.id))
                                  .not()),
              )
              ..orderBy([
                OrderingTerm(
                  expression: db.messages.ts,
                  mode: older ? OrderingMode.desc : OrderingMode.asc,
                ),
                OrderingTerm(
                  expression: db.messages.id,
                  mode: older ? OrderingMode.desc : OrderingMode.asc,
                ),
              ])
              ..limit(count + 1))
            .get();
    final bounds = [
      for (final row in rows.take(count))
        (ts: row.read(db.messages.ts)!, id: row.read(db.messages.id)!),
    ];
    return (bounds: bounds, more: rows.length > count);
  }

  /// Odsłania archiwum na osi co najmniej do [bound] (skok do wiadomości archiwalnej).
  Future<void> revealArchived(String rid, Bound bound) async {
    final low = await timelineLow(rid);
    if (low == null || compareBounds(bound, low) >= 0) return;
    await _write(
      (touched) => _writeBound(MarkKeys.archiveLow(rid), bound, rid, touched),
    );
  }

  /// Klucze zaczynające się od [prefix] (kończy się znakiem ASCII): zakres klucza głównego.
  /// `LIKE` przeglądałby całą tabelę przy każdym odczycie osi i wątku, a do tego nie
  /// rozróżnia wielkości liter i traktuje `_` w id jako dowolny znak.
  static Expression<bool> _keyPrefix($SyncMarksTable m, String prefix) {
    final last = prefix.length - 1;
    final after =
        prefix.substring(0, last) +
        String.fromCharCode(prefix.codeUnitAt(last) + 1);
    return m.key.isBiggerOrEqualValue(prefix) & m.key.isSmallerThanValue(after);
  }

  /// Granica zapisana pod kluczem `<prefix>|<_id>` z wartością `ts`.
  Future<Bound?> _readBound(String prefix) async {
    final row =
        await (db.select(db.syncMarks)
              ..where((m) => _keyPrefix(m, '$prefix|'))
              ..limit(1))
            .getSingleOrNull();
    return row == null
        ? null
        : (ts: row.value, id: row.key.substring(prefix.length + 1));
  }

  Future<void> _writeBound(
    String prefix,
    Bound? bound,
    String rid,
    Set<String> touched,
  ) async {
    if (await _readBound(prefix) == bound) {
      return;
    }
    await (db.delete(
      db.syncMarks,
    )..where((m) => _keyPrefix(m, '$prefix|'))).go();
    if (bound != null) {
      await db
          .into(db.syncMarks)
          .insert(
            SyncMarksCompanion.insert(
              key: '$prefix|${bound.id}',
              value: bound.ts,
            ),
          );
    }
    touched.add(rid);
  }

  Future<void> _setMark(
    String key,
    int? value,
    String rid,
    Set<String> touched,
  ) async {
    final old = await mark(key);
    if (old == value) {
      return;
    }
    if (value == null) {
      await (db.delete(db.syncMarks)..where((m) => m.key.equals(key))).go();
    } else {
      await db
          .into(db.syncMarks)
          .insertOnConflictUpdate(
            SyncMarksCompanion.insert(key: key, value: value),
          );
    }
    touched.add(rid);
  }

  Future<void> _deleteRoomMarks(String rid) async {
    for (final prefix in MarkKeys.roomPrefixes(rid)) {
      await (db.delete(db.syncMarks)..where((m) => _keyPrefix(m, prefix))).go();
    }
  }

  /// Okno odpowiedzi wątku.
  Future<ThreadWindowState> threadWindow(String rid, String threadId) async => (
    low: await _readBound(MarkKeys.threadLow(rid, threadId)),
    cursor: await mark(MarkKeys.threadCursor(rid, threadId)),
  );

  Future<void> saveThreadWindow(
    String rid,
    String threadId,
    ThreadWindowState state,
  ) => _write((touched) async {
    await _writeBound(
      MarkKeys.threadLow(rid, threadId),
      state.low,
      rid,
      touched,
    );
    await _setMark(
      MarkKeys.threadCursor(rid, threadId),
      state.cursor,
      rid,
      touched,
    );
  });

  /// Wiadomości z serwera na głównej osi pokoju: id i `ts`. Z [notAfter] tylko nie późniejsze
  /// (zakres indeksu zamiast całego pokoju, np. dla starszej strony pod granicą osi).
  Future<Map<String, int>> sentTimelineTimes(String rid, {Bound? notAfter}) =>
      _sentTimes(
        db.messages.rid.equals(rid) &
            (notAfter == null
                ? const Constant(true)
                : db.messages.ts.isSmallerOrEqualValue(notAfter.ts)) &
            (db.messages.threadId.isNull() |
                db.messages.showInChannel.equals(true)),
      );

  /// Odpowiedzi z serwera w wątku (także pokazane na kanale): id i `ts`.
  Future<Map<String, int>> sentReplyTimes(String rid, String threadId) =>
      _sentTimes(
        db.messages.rid.equals(rid) & db.messages.threadId.equals(threadId),
      );

  /// Czy wątek ma odpowiedzi zachowane przez archiwum (usunięte z serwera).
  Future<bool> hasArchivedReplies(String rid, String threadId) async {
    final query = db.selectOnly(db.messages)
      ..addColumns([db.messages.id])
      ..where(
        db.messages.rid.equals(rid) &
            db.messages.threadId.equals(threadId) &
            db.messages.archivedAt.isNotNull(),
      )
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

  Future<Map<String, int>> _sentTimes(Expression<bool> filter) async {
    final query = db.selectOnly(db.messages)
      ..addColumns([db.messages.id, db.messages.ts])
      ..where(
        filter &
            db.messages.delivery.equals(DeliveryStatus.sent.index) &
            // Wiadomości archiwum nie ma na serwerze, więc strony ich nie zastępują.
            db.messages.archivedAt.isNull(),
      );
    return {
      for (final row in await query.get())
        row.read(db.messages.id)!: row.read(db.messages.ts)!,
    };
  }

  /// Wiadomości pokoju, których wysyłka się nie udała.
  Future<List<Message>> failedMessages(String rid) async => [
    for (final row
        in await (db.select(db.messages)..where(
              (m) =>
                  m.rid.equals(rid) &
                  m.delivery.equals(DeliveryStatus.failed.index),
            ))
            .get())
      decodeMessage(row),
  ];

  /// Usuwa wiadomości z serwera bez znacznika usunięcia: nie wiadomo, czy je usunięto,
  /// czy tylko wypadły poza pobrany fragment historii. Z archiwum starsze niż limit polityki
  /// pokoju zostają jako archiwalne (serwer ich już nie ma albo zaraz usunie); wraca do
  /// zwykłych ta, którą serwer jeszcze przyśle. [deletedAt]: czasy usunięcia z kosza
  /// serwera rozstrzygają zamiast wieku ([ageArchiveCandidates]).
  Future<void> forgetSent(
    String rid,
    Iterable<String> ids, {
    Map<String, DateTime> deletedAt = const {},
  }) async {
    final list = ids.toList();
    if (list.isEmpty) {
      return;
    }
    final policy = await _policy(rid);
    await _write((touched) async {
      if (policy != null) {
        await _archiveExpired(
          rid,
          policy,
          (m) => m.id.isIn(list),
          touched,
          deletedAt: deletedAt,
        );
      }
      var removed = 0;
      await _unindex(list.length, () async {
        removed =
            await (db.delete(db.messages)..where(
                  (m) =>
                      m.rid.equals(rid) &
                      m.id.isIn(list) &
                      m.delivery.equals(DeliveryStatus.sent.index) &
                      m.archivedAt.isNull(),
                ))
                .go();
      });
      if (removed > 0) {
        touched.add(rid);
      }
    });
  }

  // --- Archiwum (ARC-01) ---

  /// Polityka pokoju, gdy archiwum jest włączone i limit da się ustalić.
  Future<RetentionPolicy?> _policy(String rid) async {
    final retention = this.retention;
    if (retention == null || !await _archiveEntry(ArchiveKeys.enabled)) {
      return null;
    }
    final room = await this.room(rid);
    return room == null ? null : retention(room);
  }

  /// Czy pokój pobiera archiwum (ARC-02): jego wiadomości uzgadnia pobieranie, więc pobranie
  /// pokoju od nowa ich nie zapomina. Jedna reguła dla wszystkich miejsc, które zapominają
  /// wiadomości bez znacznika usunięcia. Zachowane przy opuszczeniu pokoju chroni `archivedAt`,
  /// a po powrocie zlecenie zapisane razem z jego zdjęciem ([takeRejoined]).
  Future<bool> _kept(String rid) => _archiveEntry(ArchiveKeys.job(rid));

  Future<bool> _archiveEntry(String id) async =>
      await (db.select(db.serverCache)
            ..where((r) => r.kind.equals(ArchiveKeys.kind) & r.id.equals(id)))
          .getSingleOrNull() !=
      null;

  /// Wiadomości pokoju z [filter] objęte [policy] i starsze niż jej limit (teraz).
  Future<List<MessageRow>> _expiredRows(
    String rid,
    RetentionPolicy policy,
    Expression<bool> Function($MessagesTable m) filter,
  ) async {
    final cutoff = now().subtract(policy.maxAge).millisecondsSinceEpoch;
    return [
      for (final row
          in await (db.select(db.messages)..where(
                (m) =>
                    m.rid.equals(rid) &
                    filter(m) &
                    m.delivery.equals(DeliveryStatus.sent.index) &
                    m.archivedAt.isNull() &
                    m.ts.isSmallerOrEqualValue(cutoff),
              ))
              .get())
        if (policy.covers(decodeMessage(row))) row,
    ];
  }

  /// Wiadomości, które [forgetSent] z [ids] albo [resetRoomMessages] (bez [ids]) zachowałyby
  /// w archiwum tylko z powodu wieku: id i czas wysłania. Wiadomość usuniętą ręcznie
  /// w przerwie połączenia rozpozna kosz serwera (czas usunięcia).
  Future<Map<String, int>> ageArchiveCandidates(
    String rid, {
    List<String>? ids,
  }) async {
    final policy = await _policy(rid);
    if (policy == null || (ids == null && await _kept(rid))) return const {};
    return {
      for (final row in await _expiredRows(
        rid,
        policy,
        (m) => ids == null ? const Constant(true) : m.id.isIn(ids),
      ))
        row.id: row.ts,
    };
  }

  /// Oznacza jako archiwalne wiadomości pokoju z [filter] starsze niż limit [policy] (teraz).
  /// Wiadomość z czasem usunięcia w [deletedAt] (kosz serwera) tylko wtedy, gdy była starsza
  /// niż limit w chwili usunięcia, jak w [tombstone].
  Future<void> _archiveExpired(
    String rid,
    RetentionPolicy policy,
    Expression<bool> Function($MessagesTable m) filter,
    Set<String> touched, {
    Map<String, DateTime> deletedAt = const {},
  }) async {
    // Usunięta, zanim minął jej termin: ręcznie, nie przez serwer po terminie.
    bool early(MessageRow row) => switch (deletedAt[row.id]) {
      final at? => row.ts > at.subtract(policy.maxAge).millisecondsSinceEpoch,
      null => false,
    };
    final expired = [
      for (final row in await _expiredRows(rid, policy, filter))
        if (!early(row)) row.id,
    ];
    await _setArchived(expired, now().millisecondsSinceEpoch);
    if (expired.isNotEmpty) touched.add(rid);
  }

  Future<void> _setArchived(List<String> ids, int at) async {
    for (final chunk in _chunks(ids)) {
      await (db.update(db.messages)..where((m) => m.id.isIn(chunk))).write(
        MessagesCompanion(archivedAt: Value(at)),
      );
    }
  }

  /// Czy `before` z kryteriów czyszczenia na żywo to granica zadania serwera: chwila sprzed
  /// limitu pokoju (z zapasem [pruneSlack]).
  bool _pruneCutoff(DateTime before, RetentionPolicy policy) =>
      before.difference(now().subtract(policy.maxAge)).abs() <= pruneSlack;

  /// Wiadomości pokoju z serwera na urządzeniu (także zachowane i odpowiedzi w wątkach).
  ///
  /// Wszystkie wiadomości pokoju z samego indeksu osi minus nieliczne niewysłane (wysłana ma
  /// najniższy indeks stanu): warunek `delivery = ?` wybierał indeks stanu wysyłki
  /// i czytał wiersze wszystkich pokoi, a licznik pobranych liczy pokój po każdej zmianie.
  Future<int> roomMessageCount(String rid) async =>
      (await db
              .customSelect(
                'SELECT (SELECT count(*) FROM messages WHERE rid = ?) - '
                '(SELECT count(*) FROM messages WHERE delivery > ? AND +rid = ?) '
                'AS n',
                variables: [
                  Variable(rid),
                  Variable(DeliveryStatus.sent.index),
                  Variable(rid),
                ],
                readsFrom: {db.messages},
              )
              .getSingle())
          .read<int>('n');

  /// Wiadomości początkowe wątków pokoju z odpowiedziami, które są na serwerze.
  Future<List<String>> threadParents(String rid) async => [
    for (final row
        in await db
            .customSelect(
              'SELECT id FROM messages WHERE rid = ? AND delivery = ? '
              'AND archived_at IS NULL '
              "AND coalesce(json_extract(json, '\$.tcount'), 0) > 0 ORDER BY ts",
              variables: [Variable(rid), Variable(DeliveryStatus.sent.index)],
              readsFrom: {db.messages},
            )
            .get())
      row.read<String>('id'),
  ];

  /// Usuwa z urządzenia wiadomości zachowane przez archiwum, razem z historią opuszczonych
  /// pokoi.
  Future<void> clearArchived() => _write((touched) async {
    for (final entry in await exportLeft()) {
      final rid = entry['rid']! as String;
      if (await hasSubscription(rid)) {
        await _deleteLeftEntry(rid);
      } else {
        await _deleteRoomData(rid, touched);
      }
    }
    final rids =
        await (db.selectOnly(db.messages, distinct: true)
              ..addColumns([db.messages.rid])
              ..where(db.messages.archivedAt.isNotNull()))
            .map((row) => row.read(db.messages.rid)!)
            .get();
    final archived = await db
        .customSelect(
          'SELECT count(*) AS n FROM messages WHERE archived_at IS NOT NULL',
        )
        .getSingle();
    await _unindex(
      archived.read<int>('n'),
      () =>
          (db.delete(db.messages)..where((m) => m.archivedAt.isNotNull())).go(),
    );
    touched.addAll(rids);
  });

  /// Serwer usunął pliki wiadomości (`deleteMessageBulk` z `filesOnly`): wiadomości zostają,
  /// pliki znikają, a załączniki plikowe zastępuje [replaceWith] (bez niego znikają), jak
  /// `removeFileAttachmentsByMessageIds` serwera i `modifyMessageOnFilesDelete` klienta web.
  ///
  /// Przy włączonym archiwum dawne załączniki zostają w [Message.prunedAttachments]:
  /// aplikacja pokaże plik, jeśli ma jego kopię (ARC-03).
  Future<void> removeFiles(
    Iterable<String> ids,
    Attachment? replaceWith,
  ) async {
    final keep = await _archiveEntry(ArchiveKeys.enabled);
    for (final id in ids) {
      await patchMessage(id, (message) {
        final hadFiles = message.attachments.any((a) => a.type == 'file');
        return message.copyWith(
          files: const [],
          attachments: [
            for (final attachment in message.attachments)
              if (attachment.type != 'file') attachment else ?replaceWith,
          ],
          prunedAttachments: keep && hadFiles
              ? message.prunedAttachments ?? message.attachments
              : message.prunedAttachments,
        );
      });
    }
  }

  /// Wiadomości z plikami od najnowszej według indeksu szukania (jego `docid` rośnie
  /// z czasem), więc strona nie przegląda całej bazy. Wiadomości jeszcze niezaindeksowane
  /// dojdą po zbudowaniu indeksu.
  Future<MessagesPage> messagesWithFiles({
    String? next,
    int limit = 100,
  }) async {
    final before = int.tryParse(next ?? '');
    final rows = await db
        .customSelect(
          'SELECT m.*, d.docid AS doc FROM search_docs d '
          'JOIN messages m ON m.id = d.message_id '
          'WHERE d.flags & ? != 0 AND d.docid < ? '
          // Pliki pokoi opuszczonych pobierałyby się z serwera, który ich już nie da.
          'AND EXISTS (SELECT 1 FROM subscriptions s WHERE s.rid = d.rid) '
          'ORDER BY d.docid DESC LIMIT ?',
          variables: [
            const Variable(SearchFlags.file),
            Variable(before ?? 1 << 62),
            Variable(limit),
          ],
          readsFrom: {db.messages, db.searchDocs, db.subscriptions},
        )
        .get();
    return MessagesPage([
      for (final row in rows) decodeMessage(db.messages.map(row.data)),
    ], next: rows.length < limit ? null : '${rows.last.read<int>('doc')}');
  }

  // --- Przeniesienie archiwum (ARC-04) ---

  /// Wiadomości z serwera po `_id` większym niż [after] (eksport porcjami).
  Future<List<MessageRow>> exportMessages(String? after, int limit) =>
      (db.select(db.messages)
            ..where(
              (m) =>
                  m.delivery.equals(DeliveryStatus.sent.index) &
                  (after == null
                      ? const Constant(true)
                      : m.id.isBiggerThanValue(after)),
            )
            ..orderBy([(m) => OrderingTerm.asc(m.id)])
            ..limit(limit))
          .get();

  /// Pokoje, w których są wiadomości z serwera.
  Future<List<RoomRow>> exportRooms() => db
      .customSelect(
        'SELECT * FROM rooms WHERE id IN '
        '(SELECT DISTINCT rid FROM messages WHERE delivery = ?)',
        variables: [Variable(DeliveryStatus.sent.index)],
        readsFrom: {db.rooms, db.messages},
      )
      .map((row) => db.rooms.map(row.data))
      .get();

  /// Dopisuje pokoje i wiadomości z eksportu innego urządzenia; zwraca liczbę dodanych
  /// wiadomości. Pokoju, który już jest, nie zmienia. Wiadomości, która już jest, też nie,
  /// chyba że to urządzenie jej nie odszyfrowało, a eksport ma ją odszyfrowaną. Wiadomość ze
  /// znacznikiem usunięcia wraca tylko jako zachowana przez archiwum, gdy serwer usunął ją po
  /// terminie (była starsza niż limit pokoju w chwili usunięcia); bez czasu usunięcia albo
  /// polityki pokoju nie wraca.
  ///
  /// [archivedAt]: zamiana `archivedAt` wiadomości pokoju z pliku `(z, na)`, gdy pokój jest
  /// tu w innym stanie niż w pliku ([restoreLeft], [leaveRestored]): opuszczony w pliku,
  /// a tu dołączony (zachowane przy opuszczeniu wracają jako zwykłe), albo opuszczony tu
  /// (wiadomości dochodzą do jego zachowanej historii). Takie pokoje nie dostają wiersza
  /// w `rooms`.
  Future<int> restoreRows(
    List<RoomRow> rooms,
    List<MessageRow> messages, {
    Map<String, (int?, int?)> archivedAt = const {},
  }) async {
    var added = 0;
    await _write((touched) async {
      for (final room in rooms) {
        if (archivedAt.containsKey(room.id)) continue;
        await db.into(db.rooms).insert(room, mode: InsertMode.insertOrIgnore);
      }
      final ids = {for (final m in messages) m.id};
      final stored = <String, MessageRow>{};
      final deletedAt = <String, int?>{};
      for (final chunk in _chunks(ids)) {
        for (final row in await (db.select(
          db.messages,
        )..where((m) => m.id.isIn(chunk))).get()) {
          stored[row.id] = row;
        }
        for (final row in await (db.select(
          db.tombstones,
        )..where((t) => t.id.isIn(chunk))).get()) {
          deletedAt[row.id] = row.deletedAt;
        }
      }
      final policies = <String, RetentionPolicy?>{};
      Future<RetentionPolicy?> policy(String rid) async {
        if (policies.containsKey(rid)) return policies[rid];
        final room = await this.room(rid);
        final retention = this.retention;
        return policies[rid] = room == null || retention == null
            ? null
            : retention(room);
      }

      final rows = <MessageRow>[];
      final written = <(Message, String)>[];
      for (final row in messages) {
        final current = stored[row.id];
        if (current != null) {
          final undecrypted =
              current.e2e != null &&
              current.e2e != E2eMessageState.encrypted.index;
          if (!undecrypted ||
              row.e2e != E2eMessageState.encrypted.index ||
              !_notOlder(row.updatedAt, current.updatedAt)) {
            continue;
          }
        } else if (deletedAt.containsKey(row.id)) {
          final at = deletedAt[row.id];
          final limit = await policy(row.rid);
          if (row.archivedAt == null ||
              at == null ||
              limit == null ||
              row.ts > at - limit.maxAge.inMilliseconds) {
            continue;
          }
        }
        final restored = row.copyWith(
          delivery: DeliveryStatus.sent.index,
          sendBlock: const Value(null),
          archivedAt: switch (archivedAt[row.rid]) {
            (final from, final to) when from == row.archivedAt => Value(to),
            _ => Value(row.archivedAt),
          },
        );
        rows.add(restored);
        written.add((decodeMessage(restored), restored.json));
        touched.add(row.rid);
      }
      if (rows.isEmpty) return;
      await db.batch((batch) {
        batch.insertAllOnConflictUpdate(db.messages, rows);
        _index(batch, written);
      });
      added = rows.length;
    });
    return added;
  }

  /// Których z [ids] nie ma w bazie (usunięte, także bez znacznika usunięcia, np. razem
  /// z pokojem).
  Future<Set<String>> missingMessages(Set<String> ids) async {
    final missing = {...ids};
    for (final chunk in _chunks(ids)) {
      final query = db.selectOnly(db.messages)
        ..addColumns([db.messages.id])
        ..where(db.messages.id.isIn(chunk));
      for (final row in await query.get()) {
        missing.remove(row.read(db.messages.id));
      }
    }
    return missing;
  }

  /// Które z [ids] to wiadomości szyfrowane z opuszczonych pokoi (ARC-09): klucz pokoju
  /// znikł przy wyjściu, więc innemu urządzeniu nic nie odtworzy kluczy ich plików, a pokój
  /// przywrócony z pliku do opuszczonych nie ma go tutaj wcale. Bez listy pokoi z serwera
  /// pokój bez subskrypcji może się jeszcze okazać dołączony: wtedy żadna. Znacznik
  /// subskrypcji nie wystarcza: konto bez pokoi go nie dostaje.
  Future<Set<String>> lockedFileMessages(Set<String> ids) async {
    final locked = <String>{};
    if (!await watchRoomListSynced().first) return locked;
    for (final chunk in _chunks(ids)) {
      final query = db.selectOnly(db.messages)
        ..addColumns([db.messages.id, db.messages.rid])
        ..where(db.messages.id.isIn(chunk) & db.messages.e2e.isNotNull());
      for (final row in await query.get()) {
        if (await isLeftRoom(row.read(db.messages.rid)!)) {
          locked.add(row.read(db.messages.id)!);
        }
      }
    }
    return locked;
  }

  /// Zapomina odpowiedzi z serwera w wątkach bez okna (poza pokazanymi na kanale): nie są
  /// nigdzie widoczne, a otwarcie wątku pobiera je od nowa. Bez okna nic ich nie uzgadnia
  /// z serwerem, np. gdy rodzica usunięto zbiorczo, a pokój nie ma znacznika zmian.
  ///
  /// Wołane po pobraniu najnowszej strony pokoju, gdy znaczniki zmian pokoju zaczynają się od
  /// nowa: zmiany sprzed nich nie dotrą. Okna wątków spoza [openThreads] też są więc
  /// zapominane razem z odpowiedziami (zamknięty wątek nic nie uzgadnia, a jego rodzica
  /// mogło już nie być, więc nikt by go nie otworzył).
  ///
  /// Archiwum: wiadomości archiwalne zostają, starsze niż limit polityki stają się
  /// archiwalne, a w pokoju pobieranym przez archiwum odpowiedzi zostają (bez
  /// okien), bo uzgadnia je pobieranie.
  Future<void> forgetWindowlessReplies(
    String rid, {
    Set<String> openThreads = const {},
  }) => _write((touched) async {
    // Zlecenie sprawdzone w tej samej transakcji co usunięcie: powrót do pokoju
    // ([takeRejoined]) nie wejdzie między nie.
    final policy = await _policy(rid);
    final kept = await _kept(rid);
    Expression<bool> replies($MessagesTable m) =>
        m.rid.equals(rid) &
        m.delivery.equals(DeliveryStatus.sent.index) &
        m.threadId.isNotNull() &
        m.showInChannel.equals(false) &
        m.archivedAt.isNull();
    final query = db.selectOnly(db.messages, distinct: true)
      ..addColumns([db.messages.threadId])
      ..where(replies(db.messages));
    final windowless = <String>[];
    for (final row in await query.get()) {
      final threadId = row.read(db.messages.threadId);
      if (threadId == null || openThreads.contains(threadId)) {
        continue;
      }
      windowless.add(threadId);
      if (await _readBound(MarkKeys.threadLow(rid, threadId)) != null) {
        await _writeBound(
          MarkKeys.threadLow(rid, threadId),
          null,
          rid,
          touched,
        );
        await (db.delete(
              db.syncMarks,
            )..where((m) => m.key.equals(MarkKeys.threadCursor(rid, threadId))))
            .go();
      }
    }
    if (windowless.isEmpty || kept) {
      return;
    }
    if (policy != null) {
      await _archiveExpired(
        rid,
        policy,
        (m) => replies(m) & m.threadId.isIn(windowless),
        touched,
      );
    }
    final removed = await (db.delete(
      db.messages,
    )..where((m) => replies(m) & m.threadId.isIn(windowless))).go();
    if (removed > 0) {
      touched.add(rid);
    }
  });

  /// Dodaje wiadomość tworzoną na urządzeniu (stan wysyłki z [message]).
  Future<void> insertLocal(Message message) => _write((touched) async {
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: message.id,
            rid: message.rid,
            ts: message.ts.millisecondsSinceEpoch,
            threadId: Value(message.threadId),
            showInChannel: message.showInChannel,
            delivery: message.delivery.index,
            json: _encode(message),
            e2e: Value(message.e2e?.index),
            sendBlock: Value(message.sendBlock?.index),
          ),
        );
    touched.add(message.rid);
  });

  /// Zmienia stan wysyłki tylko wiadomości, która ma teraz stan [from]. Ustawia też powód
  /// blokady E2EE ([sendBlock]; null ją zdejmuje). [clearIntent] zdejmuje zamiar szyfrowania
  /// (użytkownik zgodził się wysłać jawnie).
  Future<bool> changeDelivery(
    String id, {
    required DeliveryStatus from,
    required DeliveryStatus to,
    E2eSendBlockReason? sendBlock,
    bool clearIntent = false,
  }) async {
    var changed = false;
    await _write((touched) async {
      final row = await messageRow(id);
      if (row == null || row.delivery != from.index) {
        return;
      }
      await (db.update(db.messages)..where((m) => m.id.equals(id))).write(
        MessagesCompanion(
          delivery: Value(to.index),
          sendBlock: Value(sendBlock?.index),
          e2e: clearIntent ? const Value(null) : const Value.absent(),
        ),
      );
      touched.add(row.rid);
      changed = true;
    });
    return changed;
  }

  /// Po starcie aplikacji żadna wysyłka już nie trwa: wiadomości wysyłane i czekające wracają
  /// do kolejki ([DeliveryStatus.waiting]), a te sprzed [notBefore] (ms) stają się nieudane.
  Future<void> requeueUnsent(int notBefore) => _write((touched) async {
    final unsent = db.messages.delivery.isIn([
      DeliveryStatus.pending.index,
      DeliveryStatus.waiting.index,
    ]);
    final rows = await (db.select(db.messages)..where((_) => unsent)).get();
    if (rows.isEmpty) {
      return;
    }
    await (db.update(db.messages)
          ..where((m) => unsent & m.ts.isSmallerThanValue(notBefore)))
        .write(MessagesCompanion(delivery: Value(DeliveryStatus.failed.index)));
    await (db.update(db.messages)..where((_) => unsent)).write(
      MessagesCompanion(delivery: Value(DeliveryStatus.waiting.index)),
    );
    touched.addAll(rows.map((row) => row.rid));
  });

  /// Wiadomości czekające na sieć (całe konto albo pokój [rid]) w kolejności wysłania.
  Future<List<({String id, String rid, int ts, E2eSendBlockReason? block})>>
  waitingMessages({String? rid}) async => [
    for (final row
        in await (db.select(db.messages)
              ..where(
                (m) =>
                    m.delivery.equals(DeliveryStatus.waiting.index) &
                    (rid == null ? const Constant(true) : m.rid.equals(rid)),
              )
              ..orderBy([(m) => OrderingTerm(expression: m.ts)]))
            .get())
      (
        id: row.id,
        rid: row.rid,
        ts: row.ts,
        block: _enumAt(E2eSendBlockReason.values, row.sendBlock),
      ),
  ];

  /// Wiadomości niewysłane z blokadą E2EE (całe konto albo pokój [rid]).
  Future<List<({String id, String rid, E2eSendBlockReason? reason})>>
  blockedMessages({String? rid}) async => [
    for (final row
        in await (db.select(db.messages)
              ..where(
                (m) =>
                    m.sendBlock.isNotNull() &
                    m.delivery.isIn([
                      DeliveryStatus.waiting.index,
                      DeliveryStatus.failed.index,
                    ]) &
                    (rid == null ? const Constant(true) : m.rid.equals(rid)),
              )
              ..orderBy([(m) => OrderingTerm(expression: m.ts)]))
            .get())
      (
        id: row.id,
        rid: row.rid,
        reason: _enumAt(E2eSendBlockReason.values, row.sendBlock),
      ),
  ];

  // --- Ponowienie odszyfrowania ---

  /// Wiadomości z serwera, które odszyfrują się po otrzymaniu kluczy (pokój [rid] albo
  /// wszystkie), porcjami: po `_id` większym niż [after], najwyżej [limit].
  Future<List<MessageRow>> retryableRows({
    String? rid,
    String? after,
    int? limit,
  }) =>
      (db.select(db.messages)
            ..where(
              (m) =>
                  m.e2e.isIn(_retryableStates) &
                  m.delivery.equals(DeliveryStatus.sent.index) &
                  (rid == null ? const Constant(true) : m.rid.equals(rid)) &
                  (after == null
                      ? const Constant(true)
                      : m.id.isBiggerThanValue(after)),
            )
            ..orderBy([(m) => OrderingTerm(expression: m.id)])
            ..limit(limit ?? -1))
          .get();

  /// Zastępuje wiadomości nową wersją tylko wtedy, gdy wiersz się w międzyczasie nie zmienił
  /// (nowsza wersja z serwera ma pierwszeństwo). Czas i położenie na osi zostają. Jedna
  /// paczka poleceń: w przeglądarce każde polecenie to osobna wymiana z procesem bazy.
  Future<void> replaceProcessed(List<(MessageRow, Message)> pairs) => _write((
    touched,
  ) async {
    if (pairs.isEmpty) return;
    await db.batch((batch) {
      final indexed = <(Message, String)>[];
      for (final (row, message) in pairs) {
        final json = _encode(message);
        batch.update(
          db.messages,
          MessagesCompanion(json: Value(json), e2e: Value(message.e2e?.index)),
          where: (m) =>
              m.id.equals(row.id) &
              m.json.equals(row.json) &
              m.delivery.equals(row.delivery),
        );
        if (row.delivery == DeliveryStatus.sent.index) {
          indexed.add((message.copyWith(delivery: DeliveryStatus.sent), json));
        }
      }
      _index(batch, indexed);
    });
    touched.addAll(pairs.map((pair) => pair.$1.rid));
  });

  /// Pokoje, których ostatniej wiadomości nie dało się jeszcze odszyfrować.
  Future<List<RoomRow>> retryableRoomRows({String? rid}) =>
      (db.select(db.rooms)..where(
            (r) =>
                r.lastMessageE2e.isIn(_retryableStates) &
                (rid == null ? const Constant(true) : r.id.equals(rid)),
          ))
          .get();

  /// Ostatnia wiadomość pokoju po ponownym odszyfrowaniu, jak [replaceProcessed].
  Future<void> replaceRoomPreviews(List<(RoomRow, Room)> pairs) =>
      _write((_) async {
        for (final (row, room) in pairs) {
          await (db.update(
            db.rooms,
          )..where((r) => r.id.equals(row.id) & r.json.equals(row.json))).write(
            RoomsCompanion(
              json: Value(_encode(room)),
              lastMessageE2e: Value(room.lastMessage?.e2e?.index),
            ),
          );
        }
      });

  /// Wszystkie zapisane pokoje i subskrypcje (pola E2EE dla klienta E2EE po starcie).
  Future<({List<Room> rooms, List<Subscription> subscriptions})>
  e2eSnapshot() async => (
    rooms: [for (final row in await db.select(db.rooms).get()) decodeRoom(row)],
    subscriptions: [
      for (final row in await db.select(db.subscriptions).get())
        _decodeSubscription(row.json),
    ],
  );

  /// Zmienia zapisaną wiadomość bez zmiany `_updatedAt`, np. po potwierdzonej reakcji.
  Future<void> patchMessage(String id, Message Function(Message) patch) =>
      _write((touched) async {
        final row = await messageRow(id);
        if (row == null) {
          return;
        }
        final patched = patch(decodeMessage(row));
        final json = _encode(patched.copyWith(delivery: DeliveryStatus.sent));
        await (db.update(db.messages)..where((m) => m.id.equals(id))).write(
          MessagesCompanion(json: Value(json)),
        );
        if (row.delivery == DeliveryStatus.sent.index) {
          await db.batch((batch) => _index(batch, [(patched, json)]));
        }
        touched.add(row.rid);
      });

  /// Usuwa wiadomość i zostawia znacznik, żeby nie wróciła.
  ///
  /// Archiwum (ARC-01): wiadomość usuniętą przez serwer po terminie zachowuje jako archiwalną.
  /// Po terminie to: objęta polityką pokoju i starsza niż limit w chwili usunięcia
  /// ([deletedAt], z kosza serwera) albo nie późniejsza niż [prunedBefore] (granica
  /// czyszczenia na żywo, jeśli to granica zadania serwera). Wiadomości archiwalne zostają
  /// przy kolejnych usunięciach; [manual] (usunięcie jednej wiadomości przez autora albo
  /// moderatora) usuwa każdą.
  Future<void> tombstone(
    String rid,
    Iterable<String> ids, {
    Map<String, DateTime>? deletedAt,
    DateTime? prunedBefore,
    bool manual = false,
  }) async {
    final policy = manual ? null : await _policy(rid);
    final pruned =
        prunedBefore != null &&
            policy != null &&
            _pruneCutoff(prunedBefore, policy)
        ? prunedBefore
        : null;
    final list = ids.toList();
    await _write(
      (touched) => _unindex(list.length, () async {
        for (final id in list) {
          await _tombstoneOne(rid, id, deletedAt?[id], touched, (row) {
            if (row.archivedAt != null) return !manual;
            if (policy == null) return false;
            final at = deletedAt?[id];
            final cutoff = pruned ?? at?.subtract(policy.maxAge);
            return cutoff != null &&
                row.ts <= cutoff.millisecondsSinceEpoch &&
                policy.covers(decodeMessage(row));
          });
        }
      }),
    );
  }

  Future<void> _tombstoneOne(
    String rid,
    String id,
    DateTime? deletedAt,
    Set<String> touched,
    bool Function(MessageRow row) keep,
  ) async {
    final row = await messageRow(id);
    if (row != null && keep(row)) {
      if (row.archivedAt == null) {
        await _setArchived([id], (deletedAt ?? now()).millisecondsSinceEpoch);
        touched.add(row.rid);
      }
    } else if (row != null) {
      await (db.delete(db.messages)..where((m) => m.id.equals(id))).go();
      touched.add(row.rid);
    }
    final time = _ms(deletedAt);
    final old = await (db.select(
      db.tombstones,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final kept = old?.deletedAt;
    await db
        .into(db.tombstones)
        .insertOnConflictUpdate(
          TombstonesCompanion.insert(
            id: id,
            rid: row?.rid ?? rid,
            deletedAt: Value(
              kept == null || (time != null && time > kept) ? time : kept,
            ),
          ),
        );
  }

  /// Usuwa z urządzenia wiadomość, która nie dotarła na serwer (nieudaną albo czekającą).
  Future<bool> discardUnsent(String id) async {
    var removed = false;
    await _write((touched) async {
      final row = await messageRow(id);
      if (row == null ||
          (row.delivery != DeliveryStatus.failed.index &&
              row.delivery != DeliveryStatus.waiting.index)) {
        return;
      }
      await (db.delete(db.messages)..where((m) => m.id.equals(id))).go();
      touched.add(row.rid);
      removed = true;
    });
    return removed;
  }

  /// Za duża luka: zapomina wiadomości z serwera i stan synchronizacji pokoju, także okna
  /// wątków. Wiadomości niewysłane zostają. Znaczniki usunięcia też, bo chronią przed
  /// spóźnionymi zdarzeniami.
  ///
  /// Archiwum: wiadomości archiwalne zostają, starsze niż limit polityki stają się
  /// archiwalne (luki nie da się sprawdzić, a serwer i tak je usuwa), chyba że kosz serwera
  /// ([deletedAt]) pokazuje usunięcie przed terminem, a w pokoju pobieranym przez archiwum
  /// zostają wszystkie, bo uzgadnia je pobieranie.
  Future<void> resetRoomMessages(
    String rid, {
    List<({Bound low, Bound high})> keep = const [],
    Map<String, DateTime> deletedAt = const {},
  }) async {
    await _write((touched) async {
      // W transakcji, jak w [forgetWindowlessReplies].
      final kept = await _kept(rid);
      final policy = kept ? null : await _policy(rid);
      if (policy != null) {
        await _archiveExpired(
          rid,
          policy,
          (_) => const Constant(true),
          touched,
          deletedAt: deletedAt,
        );
      }
      if (!kept) {
        await _unindex(await _roomDocs(rid), () async {
          await (db.delete(db.messages)..where((m) {
                var condition =
                    m.rid.equals(rid) &
                    m.delivery.equals(DeliveryStatus.sent.index) &
                    m.archivedAt.isNull();
                for (final range in keep) {
                  condition =
                      condition &
                      (_onTimeline(m) &
                              _notBefore(m, range.low) &
                              _notAfter(m, range.high))
                          .not();
                }
                return condition;
              }))
              .go();
        });
      }
      await (db.delete(
        db.roomSyncStates,
      )..where((s) => s.rid.equals(rid))).go();
      await _deleteRoomMarks(rid);
      touched.add(rid);
    });
  }

  // --- Stan synchronizacji pokoju ---

  Future<RoomSyncState?> roomSync(String rid) async {
    final row = await (db.select(
      db.roomSyncStates,
    )..where((s) => s.rid.equals(rid))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return (
      updatedCursor: row.updatedCursor,
      deletedCursor: row.deletedCursor,
      olderCursor: row.olderCursor,
      hasOlder: row.hasOlder,
    );
  }

  Future<void> saveRoomSync(String rid, RoomSyncState state) async {
    if (_wiped) {
      return;
    }
    await db
        .into(db.roomSyncStates)
        .insertOnConflictUpdate(
          RoomSyncStatesCompanion.insert(
            rid: rid,
            updatedCursor: Value(state.updatedCursor),
            deletedCursor: Value(state.deletedCursor),
            olderCursor: Value(state.olderCursor),
            hasOlder: state.hasOlder,
          ),
        );
  }

  // --- Lista pokoi ---

  Future<void> saveMark(String key, int value) async {
    if (_wiped) return;
    await db
        .into(db.syncMarks)
        .insertOnConflictUpdate(
          SyncMarksCompanion.insert(key: key, value: value),
        );
  }

  Future<int?> mark(String key) async => (await (db.select(
    db.syncMarks,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _advanceMark(String key, Iterable<DateTime?> times) async {
    final values = times.map(_ms).whereType<int>();
    if (values.isEmpty) {
      return;
    }
    final newest = values.reduce((a, b) => a > b ? a : b);
    final old = await mark(key);
    if (old == null || newest > old) {
      await db
          .into(db.syncMarks)
          .insertOnConflictUpdate(
            SyncMarksCompanion.insert(key: key, value: newest),
          );
    }
  }

  Future<void> _upsertSubscription(
    Subscription sub, {
    bool force = false,
  }) async {
    final stored = await (db.select(
      db.subscriptions,
    )..where((s) => s.id.equals(sub.id))).getSingleOrNull();
    final updatedAt = _ms(sub.updatedAt);
    if (!force && stored != null && !_notOlder(updatedAt, stored.updatedAt)) {
      return;
    }
    // Po ponownym dołączeniu pokój dostaje nową subskrypcję; stara jest nieaktualna.
    await (db.delete(
      db.subscriptions,
    )..where((s) => s.rid.equals(sub.rid) & s.id.equals(sub.id).not())).go();
    await db
        .into(db.subscriptions)
        .insertOnConflictUpdate(
          SubscriptionsCompanion.insert(
            id: sub.id,
            rid: sub.rid,
            open: sub.open,
            favorite: sub.favorite,
            updatedAt: Value(force ? stored?.updatedAt : updatedAt),
            json: _encode(sub),
          ),
        );
    e2e?.subscriptionStored(sub);
  }

  /// [room] już po [E2eMessages.processRoom].
  Future<void> _upsertRoom(Room room) async {
    final stored = await (db.select(
      db.rooms,
    )..where((r) => r.id.equals(room.id))).getSingleOrNull();
    final updatedAt = _ms(room.updatedAt);
    if (stored != null && !_notOlder(updatedAt, stored.updatedAt)) {
      return;
    }
    var incoming = room;
    final last = room.lastMessage;
    if (last != null &&
        (last.e2e?.retryable ?? false) &&
        stored?.lastMessageE2e == E2eMessageState.encrypted.index) {
      incoming = room.copyWith(
        lastMessage: _keepDecrypted(last, decodeRoom(stored!).lastMessage),
      );
    }
    await db
        .into(db.rooms)
        .insertOnConflictUpdate(
          RoomsCompanion.insert(
            id: incoming.id,
            updatedAt: Value(updatedAt),
            lastMessageAt: Value(_ms(incoming.lastMessageAt)),
            json: _encode(incoming),
            lastMessageE2e: Value(incoming.lastMessage?.e2e?.index),
          ),
        );
    e2e?.roomStored(incoming);
  }

  /// Odszyfrowuje ostatnie wiadomości pokoi przed zapisem (poza transakcją).
  Future<List<Room>> _processRooms(List<Room> rooms) async {
    final e2e = this.e2e;
    if (e2e == null ||
        !rooms.any((r) => r.lastMessage?.needsDecryption ?? false)) {
      return rooms;
    }
    return Future.wait(rooms.map(e2e.processRoom));
  }

  /// Usuwa pokój ze wszystkimi danymi: subskrypcją, wiadomościami, stanem synchronizacji
  /// i historią zostawioną po opuszczeniu.
  Future<void> _deleteRoomData(String rid, Set<String> touched) async {
    await (db.delete(db.subscriptions)..where((s) => s.rid.equals(rid))).go();
    await _deleteLeftEntry(rid);
    await (db.delete(db.rooms)..where((r) => r.id.equals(rid))).go();
    var removed = 0;
    await _unindex(await _roomDocs(rid), () async {
      removed = await (db.delete(
        db.messages,
      )..where((m) => m.rid.equals(rid))).go();
    });
    await (db.delete(db.tombstones)..where((t) => t.rid.equals(rid))).go();
    await (db.delete(db.roomSyncStates)..where((s) => s.rid.equals(rid))).go();
    await _deleteRoomMarks(rid);
    e2e?.roomRemoved(rid);
    if (removed > 0) {
      touched.add(rid);
    }
  }

  /// Usuwa subskrypcje o podanych id (nie id pokoi) razem z ich pokojami. Zwraca usunięte `rid`.
  Future<Set<String>> _removeSubscriptions(
    Iterable<String> subscriptionIds,
    Set<String> touched,
  ) async {
    final ids = subscriptionIds.toList();
    if (ids.isEmpty) {
      return {};
    }
    final rows = await (db.select(
      db.subscriptions,
    )..where((s) => s.id.isIn(ids))).get();
    final rids = {for (final row in rows) row.rid};
    for (final rid in rids) {
      await _subscriptionGone(rid, touched);
    }
    return rids;
  }

  /// Nakłada wynik `subscriptions.get` i `rooms.get` i przesuwa znaczniki.
  ///
  /// [fullSubscriptions] i [fullRooms] oznaczają pełne listy (bez `updatedSince`): czego w nich
  /// nie ma, to już nie istnieje.
  Future<Set<String>> applyRoomList({
    required Delta<Subscription> subscriptions,
    required Delta<Room> rooms,
    required bool fullSubscriptions,
    required bool fullRooms,
  }) async {
    final removed = <String>{};
    final updatedRooms = await _processRooms(rooms.updated);
    await _write((touched) async {
      for (final room in updatedRooms) {
        await _upsertRoom(room);
      }
      if (fullRooms) {
        final keep = {for (final room in rooms.updated) room.id};
        await (db.delete(db.rooms)..where((r) => r.id.isNotIn(keep))).go();
      }
      for (final sub in subscriptions.updated) {
        await _upsertSubscription(sub);
      }
      removed.addAll(
        await _removeSubscriptions(subscriptions.removedIds, touched),
      );
      if (fullSubscriptions) {
        final keep = {for (final sub in subscriptions.updated) sub.id};
        final stale = await (db.select(
          db.subscriptions,
        )..where((s) => s.id.isNotIn(keep))).get();
        removed.addAll(
          await _removeSubscriptions(stale.map((s) => s.id), touched),
        );
      }
      for (final rid in rooms.removedIds) {
        await _deleteRoomData(rid, touched);
        removed.add(rid);
      }
      await _advanceMark(
        MarkKeys.subscriptions,
        subscriptions.updated.map((s) => s.updatedAt),
      );
      await _advanceMark(MarkKeys.rooms, rooms.updated.map((r) => r.updatedAt));
      await db
          .into(db.syncMarks)
          .insertOnConflictUpdate(
            SyncMarksCompanion.insert(key: MarkKeys.roomListSynced, value: 1),
          );
    });
    return removed;
  }

  /// Czy lista pokoi przyszła już z serwera. Znacznik subskrypcji też to znaczy: baza
  /// sprzed [MarkKeys.roomListSynced] pokazuje zapamiętane pokoje także bez sieci.
  Stream<bool> watchRoomListSynced() =>
      (db.select(db.syncMarks)..where(
            (m) =>
                m.key.isIn([MarkKeys.roomListSynced, MarkKeys.subscriptions]),
          ))
          .watch()
          .map((rows) => rows.isNotEmpty);

  Future<void> upsertSubscription(Subscription sub) =>
      _write((_) => _upsertSubscription(sub));

  Future<void> upsertRoom(Room room) async {
    final processed = (await _processRooms([room])).single;
    await _write((_) async {
      // Zmiana pokoju po wyjściu (serwer ją wysyła): pokój opuszczony zostaje z chwili wyjścia.
      if (!await isLeftRoom(room.id)) await _upsertRoom(processed);
    });
  }

  /// Zdarzenie usunięcia subskrypcji: [id] to id subskrypcji. Zwraca usunięty `rid`.
  Future<String?> removeSubscription(String id, {String? rid}) async {
    String? result;
    await _write((touched) async {
      final rids = await _removeSubscriptions([id], touched);
      if (rids.isEmpty && rid != null && await _leftValue(rid) == null) {
        await _deleteRoomData(rid, touched);
        result = rid;
      } else {
        result = rids.firstOrNull;
      }
    });
    return result;
  }

  Future<bool> hasSubscription(String rid) async =>
      await (db.select(
        db.subscriptions,
      )..where((s) => s.rid.equals(rid))).getSingleOrNull() !=
      null;

  /// Subskrypcja pokoju [rid] to zaproszenie czekające na odpowiedź
  /// ([SubscriptionInvite.isInvite]).
  Future<bool> isInvited(String rid) async {
    final row = await (db.select(
      db.subscriptions,
    )..where((s) => s.rid.equals(rid))).getSingleOrNull();
    return row != null && _decodeSubscription(row.json).isInvite;
  }

  /// Pokój usunięty z serwera: jego dane znikają, także historia zostawiona po opuszczeniu.
  Future<void> removeRoom(String rid) =>
      _write((touched) => _deleteRoomData(rid, touched));

  // --- Opuszczone pokoje (ARC-09) ---

  Future<String?> _archiveValue(String id) async =>
      (await (db.select(db.serverCache)..where(
                (r) => r.kind.equals(ArchiveKeys.kind) & r.id.equals(id),
              ))
              .getSingleOrNull())
          ?.value;

  Future<String?> _leftValue(String rid) =>
      _archiveValue(ArchiveKeys.left(rid));

  Future<void> _deleteLeftEntry(String rid) {
    _leftChanged();
    return (db.delete(db.serverCache)..where(
          (r) =>
              r.kind.equals(ArchiveKeys.kind) &
              r.id.equals(ArchiveKeys.left(rid)),
        ))
        .go();
  }

  /// Pokoje z wpisem opuszczenia, w pamięci: sprawdzane przy każdym zapisie wiadomości.
  /// Każdy zapis do `server_cache` (także z innej karty przeglądarki) je unieważnia.
  Set<String>? _left;
  int _leftVersion = 0;
  StreamSubscription<Object?>? _cacheWrites;

  void _leftChanged() {
    _left = null;
    _leftVersion++;
  }

  Future<Set<String>> _leftRooms() async {
    if (_left case final left?) return left;
    _cacheWrites ??= db
        .tableUpdates(TableUpdateQuery.onTable(db.serverCache))
        .listen((_) => _leftChanged());
    final version = _leftVersion;
    final prefix = ArchiveKeys.left('');
    final ids =
        await (db.selectOnly(db.serverCache)
              ..addColumns([db.serverCache.id])
              ..where(
                db.serverCache.kind.equals(ArchiveKeys.kind) &
                    db.serverCache.id.isBiggerOrEqualValue(prefix) &
                    db.serverCache.id.isSmallerThanValue(_after(prefix)),
              ))
            .map((row) => row.read(db.serverCache.id)!.substring(prefix.length))
            .get();
    final left = ids.toSet();
    if (version == _leftVersion) _left = left;
    return left;
  }

  /// Subskrypcja pokoju zniknęła: użytkownik wyszedł, ktoś go usunął albo wyszedł na innym
  /// urządzeniu (zdarzenie albo lista pokoi po starcie). Przy włączonym archiwum historia
  /// zostaje ([_leaveRoom]); zaproszenie i pokój bez wiadomości znikają jak dotąd.
  Future<void> _subscriptionGone(String rid, Set<String> touched) async {
    final sub = await (db.select(
      db.subscriptions,
    )..where((s) => s.rid.equals(rid))).getSingleOrNull();
    final keep =
        await _leftValue(rid) != null ||
        (sub != null &&
            !_decodeSubscription(sub.json).isInvite &&
            await _archiveEntry(ArchiveKeys.enabled) &&
            await _hasSent(rid));
    if (keep) {
      await _leaveRoom(rid, sub, touched);
    } else {
      await _deleteRoomData(rid, touched);
    }
  }

  Future<bool> _hasSent(String rid) async =>
      await (db.selectOnly(db.messages)
            ..addColumns([db.messages.id])
            ..where(
              db.messages.rid.equals(rid) &
                  db.messages.delivery.equals(DeliveryStatus.sent.index),
            )
            ..limit(1))
          .getSingleOrNull() !=
      null;

  /// Zostawia historię opuszczonego pokoju. Wiadomości z serwera stają się zachowanymi
  /// (`archivedAt` = chwila opuszczenia): oś pokazuje je stronami z bazy, a uzgadnianie ich
  /// nie zapomina. Znikają te, których bez członkostwa nie da się już odszyfrować ani wysłać,
  /// klucze pokoju, stan synchronizacji i znaczniki osi. Przy ponownym wywołaniu (wpis już
  /// jest) tylko porządkuje dane z chwili opuszczenia.
  Future<void> _leaveRoom(
    String rid,
    SubscriptionRow? sub,
    Set<String> touched,
  ) async {
    final existing = await _leftValue(rid);
    var at = now().millisecondsSinceEpoch;
    if (existing != null) {
      at = (_decode(existing)['at']! as num).toInt();
    } else if (sub != null) {
      _leftChanged();
      final room = await (db.select(
        db.rooms,
      )..where((r) => r.id.equals(rid))).getSingleOrNull();
      final sync = await roomSync(rid);
      await db
          .into(db.serverCache)
          .insertOnConflictUpdate(
            ServerCacheCompanion.insert(
              kind: ArchiveKeys.kind,
              id: ArchiveKeys.left(rid),
              value: _encode({
                'at': at,
                // Bez kluczy pokoju (klucze opuszczonego pokoju znikają) i szkiców (treść).
                'sub': _decode(sub.json)
                  ..remove('E2EKey')
                  ..remove('E2ESuggestedKey')
                  ..remove('oldRoomKeys')
                  ..remove('suggestedOldRoomKeys')
                  ..remove('draft')
                  ..remove('threadDrafts'),
                // Bez ostatniej wiadomości: niepotrzebna, a w pokoju szyfrowanym to treść.
                'room': room == null
                    ? null
                    : (_decode(room.json)..remove('lastMessage')),
                'job': await _archiveValue(ArchiveKeys.job(rid)),
                'updated': sync?.updatedCursor,
                'deleted': sync?.deletedCursor ?? sync?.updatedCursor,
              }),
            ),
          );
    }
    await (db.delete(db.subscriptions)..where((s) => s.rid.equals(rid))).go();
    await (db.delete(db.rooms)..where((r) => r.id.equals(rid))).go();
    Expression<bool> unusable($MessagesTable m) =>
        m.rid.equals(rid) &
        (m.delivery.equals(DeliveryStatus.sent.index).not() |
            m.e2e.isIn(_retryableStates));
    final count =
        await (db.selectOnly(db.messages)
              ..addColumns([countAll()])
              ..where(unusable(db.messages)))
            .map((row) => row.read(countAll())!)
            .getSingle();
    if (count > 0) {
      await _unindex(
        count,
        () => (db.delete(db.messages)..where(unusable)).go(),
      );
    }
    await (db.update(db.messages)..where(
          (m) =>
              m.rid.equals(rid) &
              m.delivery.equals(DeliveryStatus.sent.index) &
              m.archivedAt.isNull(),
        ))
        .write(MessagesCompanion(archivedAt: Value(at)));
    await (db.delete(db.roomSyncStates)..where((s) => s.rid.equals(rid))).go();
    await _deleteRoomMarks(rid);
    e2e?.roomRemoved(rid);
    touched.add(rid);
  }

  /// Opuszczone pokoje z historią na urządzeniu (bez subskrypcji).
  Future<List<String>> leftRoomIds() async => [
    for (final rid in await _leftRooms())
      if (!await hasSubscription(rid)) rid,
  ];

  /// Czy [rid] to opuszczony pokój z historią na urządzeniu (bez subskrypcji).
  Future<bool> isLeftRoom(String rid) async =>
      (await _leftRooms()).contains(rid) && !await hasSubscription(rid);

  /// Opuszczone pokoje z historią na urządzeniu, od ostatnio opuszczonego.
  Stream<List<LeftRoom>> watchLeftRooms() => db
      .customSelect(
        'SELECT c.id AS id, c.value AS value, '
        '(SELECT count(*) FROM messages m WHERE m.rid = substr(c.id, 6)) AS n '
        'FROM server_cache c WHERE c.kind = ? AND c.id >= ? AND c.id < ? '
        'AND NOT EXISTS (SELECT 1 FROM subscriptions s '
        'WHERE s.rid = substr(c.id, 6))',
        variables: [
          const Variable(ArchiveKeys.kind),
          Variable(ArchiveKeys.left('')),
          Variable(_after(ArchiveKeys.left(''))),
        ],
        readsFrom: {db.serverCache, db.subscriptions},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            ?_leftRoom(row.read<String>('value'), row.read<int>('n')),
        ]..sort((a, b) => b.leftAt.compareTo(a.leftAt)),
      );

  /// Napis tuż za wszystkimi kluczami z przedrostkiem [prefix] (kończy się znakiem ASCII).
  static String _after(String prefix) =>
      prefix.substring(0, prefix.length - 1) +
      String.fromCharCode(prefix.codeUnitAt(prefix.length - 1) + 1);

  static LeftRoom? _leftRoom(String value, int messages) {
    try {
      final json = _decode(value);
      return LeftRoom(
        entry: RoomEntry(
          subscription: Subscription.fromJson(json['sub']! as Json),
          room: switch (json['room']) {
            final Json room => Room.fromJson(room),
            _ => null,
          },
        ),
        leftAt: DateTime.fromMillisecondsSinceEpoch(
          (json['at']! as num).toInt(),
          isUtc: true,
        ),
        messages: messages,
        fromFile: json['restored'] == true,
      );
    } on Object {
      return null;
    }
  }

  /// Usuwa z urządzenia całą historię pokoju (także zostawioną po opuszczeniu): wiadomości,
  /// dokumenty szukania, kosz, stan synchronizacji, subskrypcję i pokój.
  Future<void> forgetRoom(String rid) =>
      _write((touched) => _deleteRoomData(rid, touched));

  /// Opuszczone pokoje, do których użytkownik wrócił (subskrypcja bez zaproszenia).
  Future<List<String>> rejoinedRooms() async {
    final rows = await db
        .customSelect(
          'SELECT s.rid AS rid, s.json AS json FROM server_cache c '
          'JOIN subscriptions s ON s.rid = substr(c.id, 6) '
          'WHERE c.kind = ? AND c.id >= ? AND c.id < ?',
          variables: [
            const Variable(ArchiveKeys.kind),
            Variable(ArchiveKeys.left('')),
            Variable(_after(ArchiveKeys.left(''))),
          ],
          readsFrom: {db.serverCache, db.subscriptions},
        )
        .get();
    return [
      for (final row in rows)
        if (!_decodeSubscription(row.read<String>('json')).isInvite)
          row.read<String>('rid'),
    ];
  }

  /// Powrót do opuszczonego pokoju: wiadomości zachowane przy opuszczeniu znów są zwykłe
  /// (uzgodni je synchronizacja), a wpis znika. Zwraca wpis (zlecenie i znaczniki
  /// uzgadniania z chwili opuszczenia) albo null, gdy to nie powrót.
  ///
  /// [job] dostaje wpis i zwraca zlecenie archiwum do zapisu w tej samej transakcji: od
  /// chwili, w której wiadomości przestają być zachowane, chroni je zlecenie ([_kept]), więc
  /// żadna kolejność zdarzeń ich nie zapomni.
  Future<Json?> takeRejoined(
    String rid, {
    String? Function(Json info)? job,
  }) async {
    Json? info;
    await _write((touched) async {
      final value = await _leftValue(rid);
      final sub = await subscriptionFor(rid);
      if (value == null || sub == null || sub.subscription.isInvite) return;
      final json = _decode(value);
      await (db.update(db.messages)..where(
            (m) =>
                m.rid.equals(rid) &
                m.archivedAt.equals((json['at']! as num).toInt()),
          ))
          .write(const MessagesCompanion(archivedAt: Value(null)));
      await _deleteLeftEntry(rid);
      if (job?.call(json) case final job?) {
        await db
            .into(db.serverCache)
            .insertOnConflictUpdate(
              ServerCacheCompanion.insert(
                kind: ArchiveKeys.kind,
                id: ArchiveKeys.job(rid),
                value: job,
              ),
            );
      }
      touched.add(rid);
      info = json;
    });
    return info;
  }

  /// Wpisy opuszczonych pokoi do eksportu (ARC-04): `rid` i wartość wpisu.
  Future<List<Json>> exportLeft() async => [
    for (final row
        in await (db.select(db.serverCache)..where(
              (r) =>
                  r.kind.equals(ArchiveKeys.kind) &
                  r.id.isBiggerOrEqualValue(ArchiveKeys.left('')) &
                  r.id.isSmallerThanValue(_after(ArchiveKeys.left(''))),
            ))
            .get())
      {
        'rid': row.id.substring(ArchiveKeys.left('').length),
        'value': row.value,
      },
  ];

  /// Dopisuje wpisy opuszczonych pokoi z eksportu, których tu nie ma. Zwraca zamianę
  /// `archivedAt` wiadomości (dla [restoreRows]) pokoi, które są tu w innym stanie: tu
  /// dołączony (wiadomości są tu zwykłe) albo opuszczony w innej chwili (wiadomości
  /// dochodzą do tutejszej historii, z jej datą).
  Future<Map<String, (int?, int?)>> restoreLeft(List<Json> entries) async {
    final rewrite = <String, (int?, int?)>{};
    await _write((_) async {
      for (final entry in entries) {
        final rid = entry['rid'];
        final value = entry['value'];
        if (rid is! String || value is! String) continue;
        final left = _leftRoom(value, 0);
        if (left == null || left.rid != rid) continue;
        final at = left.leftAt.millisecondsSinceEpoch;
        if (await hasSubscription(rid)) {
          rewrite[rid] = (at, null);
          continue;
        }
        if (await _leftValue(rid) case final here?) {
          rewrite[rid] = (at, (_decode(here)['at']! as num).toInt());
          continue;
        }
        _leftChanged();
        await db
            .into(db.serverCache)
            .insert(
              ServerCacheCompanion.insert(
                kind: ArchiveKeys.kind,
                id: ArchiveKeys.left(rid),
                value: value,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    });
    return rewrite;
  }

  /// Pokoje z pliku archiwum, które były tam dołączone, a to urządzenie do nich nie należy
  /// (opuszczone tu albo nieznane): historia z pliku trafia do opuszczonych pokoi. Nieznany
  /// pokój dostaje wpis z chwilą [at] (eksport: wtedy konto jeszcze w nim było) i znakiem
  /// `restored`. Zwraca zamianę `archivedAt` jego wiadomości dla [restoreRows]. Pokój,
  /// którego subskrypcja przyjdzie później (np. lista pokoi jeszcze nieznana albo sprzed
  /// dołączenia), wraca jak po powrocie ([takeRejoined]) ze zleceniem z [jobs]: uzgodnienie
  /// od znaczników z pliku.
  Future<Map<String, (int?, int?)>> leaveRestored(
    List<RoomRow> rooms, {
    required int at,
    String? username,
    Map<String, String> jobs = const {},
  }) async {
    final rewrite = <String, (int?, int?)>{};
    await _write((_) async {
      for (final row in rooms) {
        final rid = row.id;
        if (await hasSubscription(rid)) continue;
        if (await _leftValue(rid) case final here?) {
          rewrite[rid] = (null, (_decode(here)['at']! as num).toInt());
          continue;
        }
        final room = _decode(row.json)..remove('lastMessage');
        final usernames = [
          for (final name in (room['usernames'] as List<Object?>?) ?? const [])
            if (name is String && name != username) name,
        ];
        _leftChanged();
        await db
            .into(db.serverCache)
            .insert(
              ServerCacheCompanion.insert(
                kind: ArchiveKeys.kind,
                id: ArchiveKeys.left(rid),
                value: _encode({
                  'at': at,
                  'restored': true,
                  'sub': {
                    '_id': rid,
                    'rid': rid,
                    't': room['t'],
                    'name': room['name'] ?? usernames.join(', '),
                    'fname': ?room['fname'],
                  },
                  'room': room,
                  'job': jobs[rid],
                }),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        rewrite[rid] = (null, at);
      }
    });
    return rewrite;
  }

  /// Zmienia subskrypcję po potwierdzonej operacji, bez zmiany `_updatedAt`.
  ///
  /// Z [onlyIfUpdatedAt] (ms albo null dla subskrypcji bez czasu) tylko wtedy, gdy zapisana
  /// wersja jest nadal tą sprzed operacji: nowsza przyszła już z serwera i ma pierwszeństwo.
  /// Zwraca, czy zmieniono.
  Future<bool> patchSubscription(
    String rid,
    Subscription Function(Subscription) patch, {
    ({int? updatedAt})? onlyIfUpdatedAt,
  }) async {
    var patched = false;
    await _write((_) async {
      final row = await (db.select(
        db.subscriptions,
      )..where((s) => s.rid.equals(rid))).getSingleOrNull();
      if (row == null ||
          (onlyIfUpdatedAt != null &&
              row.updatedAt != onlyIfUpdatedAt.updatedAt)) {
        return;
      }
      await _upsertSubscription(
        patch(_decodeSubscription(row.json)),
        force: true,
      );
      patched = true;
    });
    return patched;
  }

  /// Czeka, aż obserwowane zapytania (np. [watchRoomEntries]) odczytają i wyemitują
  /// dotychczasowe zapisy: drift odświeża je asynchronicznie po zatwierdzeniu transakcji.
  Future<void> settle() async {
    // Powiadomienie o zmianie tabel dociera w mikrozadaniu i dopiero wtedy kolejkuje odczyt.
    await Future<void>.delayed(Duration.zero);
    // Zapytania idą po kolei, więc to kończy się po odczytach obserwowanych zapytań.
    await db.customSelect('SELECT 1').get();
    await Future<void>.delayed(Duration.zero);
  }

  /// Subskrypcja pokoju z czasem zapisanej wersji (ms) albo null, gdy jej nie ma.
  Future<({Subscription subscription, int? updatedAt})?> subscriptionFor(
    String rid,
  ) async {
    final row = await (db.select(
      db.subscriptions,
    )..where((s) => s.rid.equals(rid))).getSingleOrNull();
    return row == null
        ? null
        : (
            subscription: _decodeSubscription(row.json),
            updatedAt: row.updatedAt,
          );
  }

  /// Zapisany pokój albo null.
  Future<Room?> room(String rid) async {
    final row = await (db.select(
      db.rooms,
    )..where((r) => r.id.equals(rid))).getSingleOrNull();
    return row == null ? null : decodeRoom(row);
  }

  /// Pozycje listy: pokój [rid] (także ukryty) albo wszystkie otwarte, z [includeHidden]
  /// także ukryte.
  Stream<List<RoomEntry>> watchRoomEntries({
    String? rid,
    bool includeHidden = false,
  }) {
    final query = db.select(db.subscriptions).join([
      leftOuterJoin(db.rooms, db.rooms.id.equalsExp(db.subscriptions.rid)),
    ]);
    if (rid != null) {
      query.where(db.subscriptions.rid.equals(rid));
    } else if (!includeHidden) {
      query.where(db.subscriptions.open.equals(true));
    }
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          RoomEntry(
            subscription: _decodeSubscription(
              row.readTable(db.subscriptions).json,
            ),
            room: switch (row.readTableOrNull(db.rooms)) {
              final RoomRow room => decodeRoom(room),
              null => null,
            },
          ),
      ],
    );
  }

  // --- Pamięć danych serwera ---

  static const _setting = 'setting';
  static const _permission = 'permission';

  /// Zapamiętane ustawienia publiczne (puste, gdy ich nie było) i role uprawnień (null, gdy
  /// ich nie było). Wartości, których nie da się odczytać, są pomijane.
  Future<ServerCacheContent> readServerCache() async {
    final rows = await db.select(db.serverCache).get();
    final settings = <String, Object?>{};
    Map<String, Set<String>>? permissions;
    for (final row in rows) {
      final Object? value;
      try {
        value = jsonDecode(row.value);
      } on FormatException {
        continue;
      }
      switch (row.kind) {
        case _setting:
          settings[row.id] = value;
        case _permission when value is List<Object?>:
          (permissions ??= {})[row.id] = value.whereType<String>().toSet();
      }
    }
    return (settings: settings, permissions: permissions);
  }

  /// Zastępuje zapamiętane ustawienia publiczne.
  Future<void> saveSettings(Map<String, Object?> values) =>
      _replaceCache(_setting, {
        for (final MapEntry(:key, :value) in values.entries)
          key: _encodeSetting(value),
      });

  /// Zapamiętuje zmianę jednego ustawienia.
  Future<void> saveSetting(String id, Object? value) async {
    if (_wiped) {
      return;
    }
    await db
        .into(db.serverCache)
        .insertOnConflictUpdate(
          ServerCacheCompanion.insert(
            kind: _setting,
            id: id,
            value: _encodeSetting(value),
          ),
        );
  }

  /// Zastępuje zapamiętane role uprawnień.
  Future<void> savePermissions(Map<String, Set<String>> roles) =>
      _replaceCache(_permission, {
        for (final MapEntry(:key, :value) in roles.entries)
          key: jsonEncode(value.toList()..sort()),
      });

  Future<void> _replaceCache(String kind, Map<String, String> values) async {
    if (_wiped) {
      return;
    }
    await db.transaction(() async {
      await (db.delete(db.serverCache)..where((r) => r.kind.equals(kind))).go();
      await db.batch(
        (batch) => batch.insertAll(db.serverCache, [
          for (final MapEntry(:key, :value) in values.entries)
            ServerCacheCompanion.insert(kind: kind, id: key, value: value),
        ]),
      );
    });
  }

  /// Wartość ustawienia jako JSON. Zdarzenia na żywo mogą nieść daty (EJSON), które zapisujemy
  /// jak REST: napisem ISO-8601.
  static String _encodeSetting(Object? value) => jsonEncode(
    value,
    toEncodable: (item) => switch (item) {
      final DateTime date => date.toUtc().toIso8601String(),
      _ => null,
    },
  );

  /// Usuwa wszystkie dane konta. Kolejne zapisy są ignorowane.
  Future<void> wipe() async {
    _wiped = true;
    _leftChanged();
    await db.deleteEverything();
    if (!_messageChanges.isClosed) {
      _messageChanges.add(null);
    }
  }

  Future<void> close() async {
    await _sharedWrites?.cancel();
    await _cacheWrites?.cancel();
    await _messageChanges.close();
    await db.close();
  }
}
