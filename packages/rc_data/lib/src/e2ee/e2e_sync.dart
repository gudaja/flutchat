import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/e2ee/e2e_messages.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/sync_engine.dart';

/// E2EE w synchronizacji konta: pola E2EE zapisanych pokoi i subskrypcji dla klienta E2EE po
/// starcie, prośby o klucz z połączenia na żywo i ponowne odszyfrowanie zapisanych wiadomości,
/// gdy przyjdą klucze.
///
/// Ponowienie zmienia tylko treść i stan E2EE wiersza (warunkowo: wiersz zmieniony w
/// międzyczasie zostaje), więc wiadomość nie zmienia miejsca na osi.
class E2eSync {
  E2eSync({
    required this.store,
    required this.messages,
    required this.track,
    required this.onError,
    this.onKeysChanged,
  });

  final LocalStore store;
  final E2eMessages messages;

  /// Liczy pracę jako trwającą (dla `isIdle` konta).
  final Future<void> Function(Future<void> Function() action) track;
  final ErrorReporter onError;

  /// Klucze pokoju (null: wszystkich) się zmieniły, po ponowieniu odszyfrowania. Konto wysyła
  /// wtedy wiadomości zablokowane do czasu otrzymania klucza.
  final void Function(String? rid)? onKeysChanged;

  StreamSubscription<String?>? _changes;
  StreamSubscription<String>? _roomChanges;
  StreamSubscription<RealtimeEvent>? _events;
  Future<void> _chain = Future.value();
  bool _closed = false;

  /// Pokoje czekające na ponowienie (null w zbiorze: wszystkie).
  final _pending = <String?>{};

  /// Przekazuje klientowi E2EE pola zapisanych pokoi i subskrypcji, potem słucha zmian kluczy.
  Future<void> start() async {
    final snapshot = await store.e2eSnapshot();
    for (final room in snapshot.rooms) {
      messages.roomStored(room);
    }
    for (final sub in snapshot.subscriptions) {
      messages.subscriptionStored(sub);
    }
    if (_closed) return;
    _changes = messages.cipher.changes.listen(schedule);
    _roomChanges = messages.encryptionChanges.listen(schedule);
    // Wiadomości nieodszyfrowane w poprzednim uruchomieniu: klient mógł już mieć klucze.
    schedule(null);
  }

  /// Prośby innych członków o klucz z połączenia na żywo.
  void listen(RcRealtime realtime) {
    _events ??= realtime.events.listen((event) {
      if (event case E2eKeyRequested(:final rid, :final keyId)) {
        messages.cipher.keyRequested(rid, keyId);
      }
    });
  }

  Future<void> unlisten() async {
    await _events?.cancel();
    _events = null;
  }

  /// Zaplanuj ponowienie odszyfrowania pokoju [rid] (null: wszystkich).
  void schedule(String? rid) {
    if (_closed) return;
    final first = _pending.isEmpty;
    _pending.add(rid);
    if (!first) return;
    _chain = _chain.then(
      (_) => track(() async {
        // Zdarzenia z jednej chwili (np. klucze wielu pokoi) idą razem.
        await Future<void>.delayed(Duration.zero);
        final rooms = Set.of(_pending);
        _pending.clear();
        try {
          if (rooms.contains(null)) {
            await _retry(null);
          } else {
            for (final rid in rooms) {
              await _retry(rid);
            }
          }
        } on Object catch (error, stackTrace) {
          onError(error, stackTrace);
        }
        if (_closed) return;
        final changed = rooms.contains(null) ? const <String?>{null} : rooms;
        for (final rid in changed) {
          onKeysChanged?.call(rid);
        }
      }),
    );
  }

  /// Wierszy na porcję ponowienia. Między porcjami pętla zdarzeń dostaje czas (ekran nie
  /// zamiera przy tysiącach nieodszyfrowanych wiadomości), a pamięć trzyma tylko jedną porcję.
  static const retryChunk = 250;

  Future<void> _retry(String? rid) async {
    String? after;
    while (!store.isWiped && !_closed) {
      final rows = await store.retryableRows(
        rid: rid,
        after: after,
        limit: retryChunk,
      );
      if (rows.isEmpty) break;
      after = rows.last.id;
      final pairs = <(MessageRow, Message)>[];
      final results = await Future.wait([
        for (final row in rows) messages.reprocess(decodeMessage(row)),
      ]);
      for (final (i, row) in rows.indexed) {
        final result = results[i];
        if (result.e2e?.index != row.e2e) pairs.add((row, result));
      }
      await store.replaceProcessed(pairs);
      if (rows.length < retryChunk) break;
      await Future<void>.delayed(Duration.zero);
    }
    if (store.isWiped || _closed) return;
    await _restoreFileKeys(rid);
    if (store.isWiped || _closed) return;
    final roomRows = await store.retryableRoomRows(rid: rid);
    if (roomRows.isNotEmpty) {
      final rooms = await Future.wait([
        for (final row in roomRows) messages.reprocessRoom(decodeRoom(row)),
      ]);
      await store.replaceRoomPreviews([
        for (final (i, row) in roomRows.indexed)
          if (rooms[i].lastMessage?.e2e?.index != row.lastMessageE2e)
            (row, rooms[i]),
      ]);
    }
  }

  /// Wiadomości przywrócone z pliku archiwum (ARC-04) mają treść, ale ich pliki nie mają
  /// kluczy (puste `encryption`: eksport ich nie zapisuje). Klucze są w zachowanym szyfrogramie
  /// (`content`): gdy urządzenie ma klucz pokoju, odszyfrowanie daje je z powrotem. Bez klucza
  /// wiersz zostaje, jak był (z treścią).
  Future<void> _restoreFileKeys(String? rid) async {
    final db = store.db;
    String? after;
    while (!store.isWiped && !_closed) {
      final query = db.select(db.messages)
        ..where(
          (m) =>
              m.e2e.equals(E2eMessageState.encrypted.index) &
              m.delivery.equals(DeliveryStatus.sent.index) &
              m.json.like('%"encryption":{}%') &
              (rid == null ? const Constant(true) : m.rid.equals(rid)) &
              (after == null
                  ? const Constant(true)
                  : m.id.isBiggerThanValue(after)),
        )
        ..orderBy([(m) => OrderingTerm(expression: m.id)])
        ..limit(retryChunk);
      final rows = await query.get();
      if (rows.isEmpty) break;
      after = rows.last.id;
      final results = await Future.wait([
        for (final row in rows) messages.reprocess(decodeMessage(row)),
      ]);
      await store.replaceProcessed([
        for (final (i, row) in rows.indexed)
          if (results[i].e2e == E2eMessageState.encrypted &&
              _hasFileKeys(results[i]))
            (row, results[i]),
      ]);
      if (rows.length < retryChunk) break;
      await Future<void>.delayed(Duration.zero);
    }
  }

  static bool _hasFileKeys(Message message) => message.attachments.any(
    (a) => a.encryption != null && a.encryption!.isNotEmpty,
  );

  /// Czeka na zaplanowane ponowienia.
  Future<void> idle() => _chain;

  Future<void> close() async {
    _closed = true;
    await _changes?.cancel();
    await _roomChanges?.cancel();
    await messages.close();
    await unlisten();
    await _chain;
  }
}
