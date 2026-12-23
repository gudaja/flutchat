import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/local_store.dart';

/// Automat lokalnego archiwum (ARC-07): które pokoje obejmuje, w jakiej kolejności je
/// pobiera i które pokoje runda uzgadniania może pominąć.

/// Pokoje konta w bazie: wszystkie `rid` subskrypcji i te z nich, które są zaproszeniami
/// bez odpowiedzi (`isInvite`). Treść subskrypcji czyta tylko dla
/// kandydatów `candidate` (pozostałe są już objęte albo wyłączone), więc przy wielu pokojach
/// sprawdzenie po każdej zmianie subskrypcji kosztuje jedno lekkie zapytanie.
Future<({Set<String> rooms, Set<String> invites})> accountRooms(
  LocalStore store, {
  required bool Function(String rid) candidate,
}) async {
  final db = store.db;
  final ridColumn = db.subscriptions.rid;
  final rooms = {
    for (final row in await (db.selectOnly(
      db.subscriptions,
    )..addColumns([ridColumn])).get())
      ?row.read(ridColumn),
  };
  final candidates = rooms.where(candidate).toList();
  final invites = <String>{};
  for (final chunk in _chunks(candidates)) {
    final rows = await (db.select(
      db.subscriptions,
    )..where((s) => s.rid.isIn(chunk))).get();
    for (final row in rows) {
      // Tańsze niż dekodowanie każdej subskrypcji: zaproszenie ma status `INVITED`.
      if (row.json.contains('"INVITED"') &&
          Subscription.fromJson(jsonDecode(row.json) as Json).isInvite) {
        invites.add(row.rid);
      }
    }
  }
  return (rooms: rooms, invites: invites);
}

/// Odcisk stanu pokoju z subskrypcji i pokoju (`_updatedAt` obu, `lm`, ostatnia wiadomość).
/// Serwer 9.1 zmienia `_updatedAt` pokoju przy każdej nowej wiadomości (także odpowiedzi
/// w wątku), usunięciu i przypięciu, ale nie przy edycji ani reakcji starszej wiadomości.
/// Null, gdy pokoju nie ma w bazie.
Future<String?> roomFingerprint(LocalStore store, String rid) async {
  final db = store.db;
  final sub = await (db.select(
    db.subscriptions,
  )..where((s) => s.rid.equals(rid))).getSingleOrNull();
  if (sub == null) return null;
  final room = await (db.select(
    db.rooms,
  )..where((r) => r.id.equals(rid))).getSingleOrNull();
  final subJson = jsonDecode(sub.json) as Json;
  final roomJson = room == null
      ? const <String, Object?>{}
      : _decode(room.json);
  final last = roomJson['lastMessage'];
  return jsonEncode([
    subJson['_updatedAt'],
    roomJson['_updatedAt'],
    roomJson['lm'],
    if (last is Map<String, Object?>) ...[last['_id'], last['_updatedAt']],
  ]);
}

Json _decode(String json) => jsonDecode(json) as Json;

/// Najpóźniejsza chwila, w której serwer usunie najstarszą niepobraną wiadomość pokoju.
/// Niepobrane są starsze niż najstarsza wiadomość pokoju w bazie [oldest] (bez niej: ostatnia
/// aktywność), więc serwer usunie je najpóźniej po terminie przechowywania od niej. Chwila
/// już miniona to [now]: serwer usuwa je właśnie teraz. Null: wiadomości pokoju nie znikają
/// po terminie (brak polityki albo polityka tylko dla plików) albo pokój nie ma wiadomości.
DateTime? lossDeadline(
  RetentionPolicy? policy,
  DateTime? oldest,
  DateTime now,
) {
  if (policy == null || policy.filesOnly || oldest == null) return null;
  final at = oldest.add(policy.maxAge);
  return at.isBefore(now) ? now : at;
}

/// Dane pokoju do kolejki pobierania.
typedef ArchiveRoomRank = ({
  String rid,
  DateTime? deadline,
  DateTime? activity,
});

/// Kolejność pobierania: najpierw pokoje, którym najbliżej do utraty historii
/// ([lossDeadline], z dokładnością do doby), potem według ostatniej aktywności (najnowsza
/// pierwsza); pokoje bez terminu na końcu, też według aktywności.
List<String> downloadOrder(Iterable<ArchiveRoomRank> rooms) {
  const day = Duration.millisecondsPerDay;
  int? bucket(ArchiveRoomRank r) => switch (r.deadline) {
    final at? => at.millisecondsSinceEpoch ~/ day,
    null => null,
  };
  final sorted = rooms.toList()
    ..sort((a, b) {
      final (da, db) = (bucket(a), bucket(b));
      if (da != db) {
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      }
      final (aa, ab) = (a.activity, b.activity);
      if (aa != ab) {
        if (aa == null) return 1;
        if (ab == null) return -1;
        return ab.compareTo(aa);
      }
      return a.rid.compareTo(b.rid);
    });
  return [for (final r in sorted) r.rid];
}

/// Kolejność pobierania pokoi [rids] według danych z bazy ([downloadOrder]).
Future<List<String>> planDownloads(
  LocalStore store,
  Iterable<String> rids,
) async {
  final db = store.db;
  final now = store.now();
  final retention = store.retention;
  final ranks = <ArchiveRoomRank>[];
  for (final chunk in _chunks(rids)) {
    final rooms = {
      for (final row in await (db.select(
        db.rooms,
      )..where((r) => r.id.isIn(chunk))).get())
        row.id: decodeRoom(row),
    };
    for (final rid in chunk) {
      final room = rooms[rid];
      final activity =
          room?.lastMessageAt ?? room?.lastMessage?.ts ?? room?.updatedAt;
      final policy = room == null || retention == null ? null : retention(room);
      final oldest = policy == null ? null : await _oldest(store, rid);
      ranks.add((
        rid: rid,
        deadline: lossDeadline(policy, oldest ?? activity, now),
        activity: activity,
      ));
    }
  }
  return downloadOrder(ranks);
}

/// Czas najstarszej wiadomości pokoju w bazie, którą serwer jeszcze ma (indeks osi).
Future<DateTime?> _oldest(LocalStore store, String rid) async {
  final db = store.db;
  final row = await db
      .customSelect(
        'SELECT MIN(ts) AS low FROM messages '
        'WHERE rid = ? AND archived_at IS NULL',
        variables: [Variable.withString(rid)],
        readsFrom: {db.messages},
      )
      .getSingle();
  final low = row.read<int?>('low');
  return low == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(low, isUtc: true);
}

Iterable<List<String>> _chunks(Iterable<String> ids, [int size = 500]) sync* {
  final list = ids.toList();
  for (var i = 0; i < list.length; i += size) {
    yield list.sublist(i, i + size > list.length ? list.length : i + size);
  }
}
