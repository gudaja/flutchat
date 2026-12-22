import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';

/// Klucze znaczników listy pokoi w tabeli `SyncMarks`.
abstract final class MarkKeys {
  static const subscriptions = 'subscriptions';
  static const rooms = 'rooms';
}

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

String _encode(Object value) => jsonEncode(value);

Json _decode(String json) => jsonDecode(json) as Json;

Message decodeMessage(MessageRow row) =>
    Message.fromJson(_decode(row.json))
        .copyWith(delivery: DeliveryStatus.values[row.delivery]);

Subscription _decodeSubscription(String json) =>
    Subscription.fromJson(_decode(json));

Room _decodeRoom(String json) => Room.fromJson(_decode(json));

/// Czy wersja [incoming] może zastąpić zapisaną: zapis tylko, gdy `_updatedAt` nie jest starszy.
bool _notOlder(int? incoming, int? stored) =>
    incoming == null || stored == null || incoming >= stored;

/// Zapis i odczyt lokalnej bazy z regułami scalania danych serwera.
///
/// Każda zmiana wiadomości ogłasza w [messageChanges] zbiór pokoi, których dotyczyła.
/// Wartość `null` oznacza zmianę wszystkich pokoi.
class LocalStore {
  LocalStore(this.db);

  final RcDatabase db;
  final _messageChanges = StreamController<Set<String>?>.broadcast();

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
  }

  // --- Wiadomości ---

  Future<MessageRow?> messageRow(String id) =>
      (db.select(db.messages)..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<Message?> message(String id) async {
    final row = await messageRow(id);
    return row == null ? null : decodeMessage(row);
  }

  /// Główna oś pokoju od najnowszej; przy równym czasie decyduje `_id`.
  Future<List<MessageRow>> timelineRows(String rid) =>
      (db.select(db.messages)
            ..where(
              (m) =>
                  m.rid.equals(rid) &
                  (m.threadId.isNull() | m.showInChannel.equals(true)),
            )
            ..orderBy([
              (m) => OrderingTerm.desc(m.ts),
              (m) => OrderingTerm.desc(m.id),
            ]))
          .get();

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

  /// Najstarsza wiadomość z serwera w pokoju (bez wysyłanych): `ts` i `_id`.
  Future<(int, String)?> _oldestSent(String rid) async {
    final row =
        await (db.select(db.messages)
              ..where(
                (m) =>
                    m.rid.equals(rid) &
                    m.delivery.equals(DeliveryStatus.sent.index),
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
  /// Bez [fromHistory] nowa wiadomość starsza niż pobrany fragment historii pokoju jest pomijana,
  /// żeby nie powstała dziura na osi; dociągnie ją [MessageRepository.loadOlder].
  Future<void> upsertMessages(
    Iterable<Message> messages, {
    bool fromHistory = false,
  }) => _write((touched) async {
    final boundaries = <String, (int, String)?>{};
    for (final message in messages) {
      final tombstone = await (db.select(
        db.tombstones,
      )..where((t) => t.id.equals(message.id))).getSingleOrNull();
      if (tombstone != null) {
        continue;
      }
      final stored = await messageRow(message.id);
      final updatedAt = _ms(message.updatedAt);
      if (stored != null &&
          stored.delivery == DeliveryStatus.sent.index &&
          !_notOlder(updatedAt, stored.updatedAt)) {
        continue;
      }
      if (stored == null && !fromHistory) {
        final boundary = boundaries.containsKey(message.rid)
            ? boundaries[message.rid]
            : boundaries[message.rid] = await _historyBoundary(message.rid);
        if (boundary != null && _isOlder(message, boundary)) {
          continue;
        }
      }
      final json = _encode(message.copyWith(delivery: DeliveryStatus.sent));
      if (stored != null &&
          stored.json == json &&
          stored.delivery == DeliveryStatus.sent.index &&
          stored.rid == message.rid) {
        continue;
      }
      if (stored != null && stored.rid != message.rid) {
        touched.add(stored.rid);
      }
      await db
          .into(db.messages)
          .insertOnConflictUpdate(
            MessagesCompanion.insert(
              id: message.id,
              rid: message.rid,
              ts: message.ts.millisecondsSinceEpoch,
              updatedAt: Value(updatedAt),
              threadId: Value(message.threadId),
              showInChannel: message.showInChannel,
              delivery: DeliveryStatus.sent.index,
              json: json,
            ),
          );
      touched.add(message.rid);
    }
  });

  /// Granica pobranej historii: najstarsza wiadomość, gdy są jeszcze starsze strony.
  Future<(int, String)?> _historyBoundary(String rid) async {
    final state = await roomSync(rid);
    if (state == null || !state.hasOlder) {
      return null;
    }
    return _oldestSent(rid);
  }

  /// Porządek osi: czas, a przy równym `_id`.
  static bool _isOlder(Message message, (int, String) boundary) {
    final ts = message.ts.millisecondsSinceEpoch;
    return ts < boundary.$1 ||
        (ts == boundary.$1 && message.id.compareTo(boundary.$2) < 0);
  }

  /// Id wiadomości z serwera na głównej osi pokoju.
  Future<Set<String>> sentTimelineIds(String rid) async {
    final query = db.selectOnly(db.messages)
      ..addColumns([db.messages.id])
      ..where(
        db.messages.rid.equals(rid) &
            db.messages.delivery.equals(DeliveryStatus.sent.index) &
            (db.messages.threadId.isNull() |
                db.messages.showInChannel.equals(true)),
      );
    return {for (final row in await query.get()) row.read(db.messages.id)!};
  }

  /// Usuwa wiadomości z serwera bez znacznika usunięcia: nie wiadomo, czy je usunięto,
  /// czy tylko wypadły poza pobrany fragment historii.
  Future<void> forgetSent(String rid, Iterable<String> ids) =>
      _write((touched) async {
        final list = ids.toList();
        if (list.isEmpty) {
          return;
        }
        final removed =
            await (db.delete(db.messages)..where(
                  (m) =>
                      m.rid.equals(rid) &
                      m.id.isIn(list) &
                      m.delivery.equals(DeliveryStatus.sent.index),
                ))
                .go();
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
          ),
        );
    touched.add(message.rid);
  });

  /// Zmienia stan wysyłki tylko wiadomości, która ma teraz stan [from].
  Future<bool> changeDelivery(
    String id, {
    required DeliveryStatus from,
    required DeliveryStatus to,
  }) async {
    var changed = false;
    await _write((touched) async {
      final row = await messageRow(id);
      if (row == null || row.delivery != from.index) {
        return;
      }
      await (db.update(db.messages)..where((m) => m.id.equals(id))).write(
        MessagesCompanion(delivery: Value(to.index)),
      );
      touched.add(row.rid);
      changed = true;
    });
    return changed;
  }

  /// Po starcie aplikacji żadna wysyłka już nie trwa.
  Future<void> failPending() => _write((touched) async {
    final rows = await (db.select(
      db.messages,
    )..where((m) => m.delivery.equals(DeliveryStatus.pending.index))).get();
    if (rows.isEmpty) {
      return;
    }
    await (db.update(db.messages)
          ..where((m) => m.delivery.equals(DeliveryStatus.pending.index)))
        .write(MessagesCompanion(delivery: Value(DeliveryStatus.failed.index)));
    touched.addAll(rows.map((row) => row.rid));
  });

  /// Zmienia zapisaną wiadomość bez zmiany `_updatedAt`, np. po potwierdzonej reakcji.
  Future<void> patchMessage(String id, Message Function(Message) patch) =>
      _write((touched) async {
        final row = await messageRow(id);
        if (row == null) {
          return;
        }
        final patched = patch(decodeMessage(row));
        await (db.update(db.messages)..where((m) => m.id.equals(id))).write(
          MessagesCompanion(
            json: Value(
              _encode(patched.copyWith(delivery: DeliveryStatus.sent)),
            ),
          ),
        );
        touched.add(row.rid);
      });

  /// Usuwa wiadomość i zostawia znacznik, żeby nie wróciła.
  Future<void> tombstone(
    String rid,
    Iterable<String> ids, {
    Map<String, DateTime>? deletedAt,
  }) => _write((touched) async {
    for (final id in ids) {
      final row = await messageRow(id);
      if (row != null) {
        await (db.delete(db.messages)..where((m) => m.id.equals(id))).go();
        touched.add(row.rid);
      }
      final time = _ms(deletedAt?[id]);
      final old = await (db.select(
        db.tombstones,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      final keep = old?.deletedAt;
      await db
          .into(db.tombstones)
          .insertOnConflictUpdate(
            TombstonesCompanion.insert(
              id: id,
              rid: row?.rid ?? rid,
              deletedAt: Value(
                keep == null || (time != null && time > keep) ? time : keep,
              ),
            ),
          );
    }
  });

  /// Usuwa z urządzenia wiadomość, która nie dotarła na serwer.
  Future<bool> discardUnsent(String id) async {
    var removed = false;
    await _write((touched) async {
      final row = await messageRow(id);
      if (row == null || row.delivery != DeliveryStatus.failed.index) {
        return;
      }
      await (db.delete(db.messages)..where((m) => m.id.equals(id))).go();
      touched.add(row.rid);
      removed = true;
    });
    return removed;
  }

  /// Za duża luka: zapomina wiadomości z serwera i stan synchronizacji pokoju.
  /// Wiadomości niewysłane zostają. Znaczniki usunięcia też, bo chronią przed spóźnionymi zdarzeniami.
  Future<void> resetRoomMessages(String rid) => _write((touched) async {
    await (db.delete(db.messages)..where(
          (m) =>
              m.rid.equals(rid) & m.delivery.equals(DeliveryStatus.sent.index),
        ))
        .go();
    await (db.delete(db.roomSyncStates)..where((s) => s.rid.equals(rid))).go();
    touched.add(rid);
  });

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
  }

  Future<void> _upsertRoom(Room room) async {
    final stored = await (db.select(
      db.rooms,
    )..where((r) => r.id.equals(room.id))).getSingleOrNull();
    final updatedAt = _ms(room.updatedAt);
    if (stored != null && !_notOlder(updatedAt, stored.updatedAt)) {
      return;
    }
    await db
        .into(db.rooms)
        .insertOnConflictUpdate(
          RoomsCompanion.insert(
            id: room.id,
            updatedAt: Value(updatedAt),
            lastMessageAt: Value(_ms(room.lastMessageAt)),
            json: _encode(room),
          ),
        );
  }

  /// Usuwa pokój ze wszystkimi danymi: subskrypcją, wiadomościami i stanem synchronizacji.
  Future<void> _deleteRoomData(String rid, Set<String> touched) async {
    await (db.delete(db.subscriptions)..where((s) => s.rid.equals(rid))).go();
    await (db.delete(db.rooms)..where((r) => r.id.equals(rid))).go();
    final removed = await (db.delete(
      db.messages,
    )..where((m) => m.rid.equals(rid))).go();
    await (db.delete(db.tombstones)..where((t) => t.rid.equals(rid))).go();
    await (db.delete(db.roomSyncStates)..where((s) => s.rid.equals(rid))).go();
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
      await _deleteRoomData(rid, touched);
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
    await _write((touched) async {
      for (final room in rooms.updated) {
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
    });
    return removed;
  }

  Future<void> upsertSubscription(Subscription sub) =>
      _write((_) => _upsertSubscription(sub));

  Future<void> upsertRoom(Room room) => _write((_) => _upsertRoom(room));

  /// Zdarzenie usunięcia subskrypcji: [id] to id subskrypcji. Zwraca usunięty `rid`.
  Future<String?> removeSubscription(String id, {String? rid}) async {
    String? result;
    await _write((touched) async {
      final rids = await _removeSubscriptions([id], touched);
      if (rids.isEmpty && rid != null) {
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

  Future<void> removeRoom(String rid) =>
      _write((touched) => _deleteRoomData(rid, touched));

  /// Zmienia subskrypcję po potwierdzonej operacji, bez zmiany `_updatedAt`.
  Future<void> patchSubscription(
    String rid,
    Subscription Function(Subscription) patch,
  ) => _write((_) async {
    final row = await (db.select(
      db.subscriptions,
    )..where((s) => s.rid.equals(rid))).getSingleOrNull();
    if (row == null) {
      return;
    }
    await _upsertSubscription(
      patch(_decodeSubscription(row.json)),
      force: true,
    );
  });

  Stream<List<RoomEntry>> watchRoomEntries({String? rid}) {
    final query = db.select(db.subscriptions).join([
      leftOuterJoin(db.rooms, db.rooms.id.equalsExp(db.subscriptions.rid)),
    ]);
    if (rid != null) {
      query.where(db.subscriptions.rid.equals(rid));
    } else {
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
              final RoomRow room => _decodeRoom(room.json),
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
    await db.deleteEverything();
    if (!_messageChanges.isClosed) {
      _messageChanges.add(null);
    }
  }

  Future<void> close() async {
    await _messageChanges.close();
    await db.close();
  }
}
