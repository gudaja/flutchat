import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/e2ee/cipher.dart' show sendBlockReason;
import 'package:rc_data/src/e2ee/e2e_messages.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/room_operations.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Zamienia błędy spoza [RcException] (np. bazy) na [RcApiException]: metody repozytoriów
/// rzucają wyłącznie [RcException].
Future<T> guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on RcException {
    rethrow;
  } on Object catch (error, stackTrace) {
    Error.throwWithStackTrace(
      RcApiException('Błąd lokalnej bazy: $error', code: 'local-database'),
      stackTrace,
    );
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

/// Lista pokoi z bazy. Ulubiony, ukrycie i przeczytanie widać od razu (nakładka
/// [SubscriptionOverlay]); po błędzie serwera lista wraca do stanu z bazy. Bez połączenia
/// nieprzeczytany, ulubiony i ukrycie czekają na nie i idą na serwer po jego powrocie;
/// przeczytanie zawodzi od razu (otwarty pokój ponowi je sam).
class SyncedRoomRepository implements RoomRepository {
  SyncedRoomRepository(
    this._store,
    this._engine,
    this._rest,
    this._overlay, {
    this._now = DateTime.now,
  }) {
    unawaited(_restorePending());
  }

  final DateTime Function() _now;

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final SubscriptionOverlay _overlay;

  /// Nic przed pierwszym pobraniem listy z serwera: pusta baza nowego konta to brak danych,
  /// a nie brak pokoi.
  @override
  Stream<List<RoomEntry>> watchRooms({bool includeHidden = false}) => _store
      .watchRoomListSynced()
      .firstWhere((synced) => synced)
      .asStream()
      .asyncExpand((_) => _rooms(includeHidden: includeHidden));

  /// Ukryte pokoje też, bo nakładka może je właśnie otwierać; filtr po nałożeniu zmian.
  Stream<List<RoomEntry>> _rooms({required bool includeHidden}) =>
      overlaidEntries(_store.watchRoomEntries(includeHidden: true), _overlay)
          .map(
            (entries) =>
                entries
                    .where((entry) => includeHidden || entry.subscription.open)
                    .toList()
                  ..sort((a, b) {
                    final byActivity = b.activityAt.compareTo(a.activityAt);
                    return byActivity != 0
                        ? byActivity
                        : a.rid.compareTo(b.rid);
                  }),
          )
          .distinct(_listEquals);

  @override
  Stream<RoomEntry?> watchRoom(String rid) => overlaidEntries(
    _store.watchRoomEntries(rid: rid),
    _overlay,
  ).map((entries) => entries.firstOrNull).distinct();

  /// Jak serwer (`subscriptions.read`): bez alertu, licznika i wzmianek, z
  /// [includeThreads] także bez nieprzeczytanych wątków.
  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) => guard(
    () => _overlay.run(
      rid,
      (s) => s.copyWith(
        alert: false,
        unread: 0,
        userMentions: 0,
        groupMentions: 0,
        unreadThreads: includeThreads ? const [] : s.unreadThreads,
        unreadThreadMentions: includeThreads
            ? const []
            : s.unreadThreadMentions,
        unreadThreadGroupMentions: includeThreads
            ? const []
            : s.unreadThreadGroupMentions,
      ),
      () => _rest.markRead(rid, includeThreads: includeThreads),
    ),
  );

  @override
  Future<void> markUnread(String rid) =>
      guard(() => _pending(rid, _RoomChange.unread, value: true));

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) =>
      guard(() => _pending(rid, _RoomChange.favorite, value: favorite));

  /// Pokój już ukryty na serwerze (np. z innego urządzenia) to nie błąd.
  @override
  Future<void> hide(String rid) =>
      guard(() => _pending(rid, _RoomChange.hide, value: true));

  // --- Zmiany pokoju czekające na połączenie (NAP-33) ---
  //
  // Nieprzeczytany, ulubiony i ukryj bez połączenia czekają w nakładce na połączenie; do
  // tego czasu leżą też w `server_cache` (`kind` = `room-pending`, klucz `rid|zmiana`,
  // wartość JSON `{v, at, base}`: nowa wartość, czas urządzenia i wartość sprzed zmiany),
  // więc zamknięcie aplikacji ich nie gubi: przy starcie wracają do nakładki i kolejki.
  // Wpis znika po wykonaniu (także po błędzie serwera); zostaje tylko, gdy konto zamknięto,
  // zanim zmiana poszła. Ostatnia zmiana tego samego rodzaju zastępuje poprzednią.

  static const _pendingKind = 'room-pending';

  Future<void> _pending(
    String rid,
    _RoomChange change, {
    required bool value,
    _PendingRecord? restored,
  }) {
    final saved = restored != null
        ? Future.value(restored)
        : _savePending(rid, change, value);
    return _overlay.run(rid, (s) => change.apply(s, value), () async {
      final record = await saved;
      try {
        if (await _alreadyDone(rid, change, record)) return;
        await change.send(_rest, rid, value);
      } finally {
        await _forgetPending(rid, change, record);
      }
    }, whenOffline: true);
  }

  /// Serwer ma już tę wartość albo (dla nieprzeczytanego) zmienił subskrypcję po naszej
  /// zmianie, np. pokój przeczytano na innym urządzeniu: nowszy stan serwera zostaje.
  /// Ulubiony i ukrycie idą zawsze: serwer nie podaje, kiedy zmieniło się samo pole, a
  /// `_updatedAt` przesuwa też każda nowa wiadomość.
  Future<bool> _alreadyDone(
    String rid,
    _RoomChange change,
    _PendingRecord record,
  ) async {
    final Subscription? fresh;
    try {
      fresh = await _rest.subscription(rid);
    } on RcApiException {
      return false;
    }
    if (fresh == null) return false;
    if (change.read(fresh) == record.value) return true;
    final updatedAt = fresh.updatedAt;
    return change == _RoomChange.unread &&
        updatedAt != null &&
        updatedAt.isAfter(record.at);
  }

  Future<_PendingRecord> _savePending(
    String rid,
    _RoomChange change,
    bool value,
  ) async {
    final stored = await _store.subscriptionFor(rid);
    final record = _PendingRecord(
      value: value,
      at: _now().toUtc(),
      base: stored == null ? null : change.read(stored.subscription),
    );
    if (_store.isWiped) return record;
    try {
      await _store.db
          .into(_store.db.serverCache)
          .insertOnConflictUpdate(
            ServerCacheCompanion.insert(
              kind: _pendingKind,
              id: '$rid|${change.name}',
              value: record.encode(),
            ),
          );
    } on Object catch (error) {
      // Bez zapisu zmiana i tak idzie po połączeniu, tylko nie przetrwa zamknięcia.
      if (error is RcException) rethrow;
    }
    return record;
  }

  /// Usuwa wpis, o ile to nadal ten sam (późniejsza zmiana tego rodzaju go zastąpiła).
  Future<void> _forgetPending(
    String rid,
    _RoomChange change,
    _PendingRecord record,
  ) async {
    if (_store.isWiped) return;
    final cache = _store.db.serverCache;
    await (_store.db.delete(cache)..where(
          (r) =>
              r.kind.equals(_pendingKind) &
              r.id.equals('$rid|${change.name}') &
              r.value.equals(record.encode()),
        ))
        .go();
  }

  Future<void> _restorePending() async {
    final List<ServerCacheRow> rows;
    try {
      rows = await (_store.db.select(
        _store.db.serverCache,
      )..where((r) => r.kind.equals(_pendingKind))).get();
    } on Object {
      // Baza zamknięta albo usunięta, zanim doszło do odczytu.
      return;
    }
    for (final row in rows) {
      final separator = row.id.lastIndexOf('|');
      if (separator <= 0) continue;
      final rid = row.id.substring(0, separator);
      final change = _RoomChange.values
          .where((c) => c.name == row.id.substring(separator + 1))
          .firstOrNull;
      final record = _PendingRecord.decode(row.value);
      if (change == null || record == null) continue;
      unawaited(
        _pending(
          rid,
          change,
          value: record.value,
          restored: record,
        ).then((_) {}, onError: (Object _) {}),
      );
    }
  }

  @override
  Future<String> openDirectMessage(List<String> usernames) => guard(() async {
    final room = await _rest.createDirectMessage(usernames);
    await _store.upsertRoom(room);
    // Subskrypcja nowej rozmowy przychodzi zdarzeniem albo w tej delcie.
    try {
      await _engine.refreshRoomList();
    } on RcException {
      // Lista uzupełni się przy następnej synchronizacji.
    }
    return room.id;
  });
}

/// Zmiana pokoju, która może czekać na połączenie.
enum _RoomChange {
  unread,
  favorite,
  hide;

  Subscription apply(Subscription s, bool value) => switch (this) {
    unread => s.copyWith(alert: value),
    favorite => s.copyWith(favorite: value),
    hide => s.copyWith(open: !value),
  };

  bool read(Subscription s) => switch (this) {
    unread => s.alert,
    favorite => s.favorite,
    hide => !s.open,
  };

  Future<void> send(RcRestApi rest, String rid, bool value) async {
    switch (this) {
      case unread:
        await rest.markUnread(rid);
      case favorite:
        await rest.setFavorite(rid, favorite: value);
      case hide:
        try {
          await rest.hideRoom(rid);
        } on RcApiException catch (error) {
          if (error.code != RoomErrorCodes.alreadyHidden) rethrow;
        }
    }
  }
}

/// Zapamiętana zmiana: nowa wartość, czas urządzenia i wartość sprzed zmiany.
final class _PendingRecord {
  const _PendingRecord({required this.value, required this.at, this.base});

  final bool value;
  final DateTime at;
  final bool? base;

  String encode() =>
      jsonEncode({'v': value, 'at': at.millisecondsSinceEpoch, 'base': base});

  static _PendingRecord? decode(String json) {
    try {
      final value = jsonDecode(json);
      if (value case {'v': final bool v, 'at': final int at}) {
        final base = value['base'];
        return _PendingRecord(
          value: v,
          at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
          base: base is bool ? base : null,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

class SyncedMessageRepository implements MessageRepository {
  SyncedMessageRepository({
    required this._store,
    required this._engine,
    required this._rest,
    required this._session,
    required this._ready,
    required this._onError,
    required this._newId,
    required this._config,
    required this._e2e,
  }) {
    _engine.onConnected = () => unawaited(_sendWaiting());
  }

  final E2eMessages _e2e;

  /// Pokoje, w których użytkownik zgodził się pisać jawnie po wyłączeniu szyfrowania.
  final _plaintextAllowed = <String>{};

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final Session _session;
  final Future<void> _ready;
  final ErrorReporter _onError;
  final String Function() _newId;
  final SyncConfig _config;
  final _sendQueues = <String, Future<void>>{};

  /// Ponowienie kolejki, gdy REST zawiódł przy działającym połączeniu na żywo (wtedy nie
  /// przyjdzie nowe wejście w `connected`).
  Timer? _retryTimer;

  /// Czy zaplanowano ponowienie kolejki.
  bool get retryScheduled => _retryTimer?.isActive ?? false;

  /// Zatrzymuje zaplanowane ponowienie kolejki (zatrzymanie konta).
  void cancelRetry() => _retryTimer?.cancel();

  @override
  Stream<List<Message>> watchTimeline(String rid) =>
      _watch(rid, () => _store.timelineRows(rid));

  @override
  Stream<List<Message>> watchThread(String rid, String threadId) =>
      _watch(rid, () => _store.threadRows(rid, threadId));

  /// Zapytanie powtarzane tylko po zmianie wiadomości tego pokoju; wynik bez zmian nie jest
  /// emitowany. Rozkodowane wiadomości są pamiętane, dopóki ich wiersz się nie zmieni.
  Stream<List<Message>> _watch(
    String rid,
    Future<List<MessageRow>> Function() query,
  ) {
    late final StreamController<List<Message>> controller;
    StreamSubscription<Set<String>?>? changes;
    final cache = <String, (MessageRow, Message)>{};
    List<Message>? last;
    var running = false;
    var dirty = false;

    Future<void> run() async {
      if (running) {
        dirty = true;
        return;
      }
      running = true;
      try {
        await _ready;
        do {
          dirty = false;
          final rows = await query();
          final seen = <String>{};
          final messages = [
            for (final row in rows)
              () {
                seen.add(row.id);
                final cached = cache[row.id];
                if (cached != null && cached.$1 == row) {
                  return cached.$2;
                }
                final message = decodeMessage(row);
                cache[row.id] = (row, message);
                return message;
              }(),
          ];
          cache.removeWhere((id, _) => !seen.contains(id));
          if (controller.isClosed) {
            return;
          }
          if (last == null || !_listEquals(last!, messages)) {
            last = messages;
            controller.add(messages);
          }
        } while (dirty);
      } on Object catch (error, stackTrace) {
        if (!controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      } finally {
        running = false;
      }
    }

    controller = StreamController<List<Message>>(
      onListen: () {
        changes = _store.messageChanges.listen((rids) {
          if (rids == null || rids.contains(rid)) {
            unawaited(run());
          }
        });
        unawaited(run());
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> openRoom(String rid) => guard(() async {
    await _ready;
    await _engine.openRoom(rid);
  });

  @override
  Future<void> closeRoom(String rid) => _engine.closeRoom(rid);

  @override
  Future<bool> loadOlder(String rid) => guard(() async {
    await _ready;
    return _engine.loadOlder(rid);
  });

  @override
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) => guard(() async {
    await _ready;
    final id = _newId();
    // Czas tylko do pokazania na osi: wiadomość wysyłana trafia na koniec pokoju.
    // Nie wpływa na znaczniki synchronizacji, które biorą wyłącznie wiadomości z serwera.
    var ts = DateTime.now().toUtc();
    final latest = await _store.latestTs(rid);
    if (latest != null && ts.millisecondsSinceEpoch <= latest) {
      ts = DateTime.fromMillisecondsSinceEpoch(latest + 1, isUtc: true);
    }
    // Starsze czekają na sieć: nowa staje za nimi, żeby nie wyprzedzić ich na serwerze.
    final queued =
        !_engine.isConnected &&
        (await _store.waitingMessages(rid: rid)).isNotEmpty;
    final me = _session.me;
    // Napisana w pokoju szyfrowanym pójdzie tylko zaszyfrowana, także po restarcie i gdy
    // pokój w międzyczasie straci szyfrowanie (wtedy czeka na zgodę użytkownika).
    final encrypted = (await _store.room(rid))?.encrypted ?? false;
    await _store.insertLocal(
      Message(
        id: id,
        rid: rid,
        text: text,
        ts: ts,
        author: UserRef(id: me.id, username: me.username, name: me.name),
        threadId: threadId,
        showInChannel: threadId != null && showInChannel,
        delivery: queued ? DeliveryStatus.waiting : DeliveryStatus.pending,
        e2e: encrypted ? E2eMessageState.encrypted : null,
      ),
    );
    if (!queued) {
      await _sendWaiting(rid: rid);
      _enqueueSend(rid, id);
    }
    return id;
  });

  /// Wysyła czekające na sieć (całe konto albo pokój [rid]) po kolei; za stare stają się
  /// nieudane.
  Future<void> _sendWaiting({String? rid}) async {
    try {
      await _ready;
      final notBefore =
          DateTime.now().millisecondsSinceEpoch -
          _config.sendQueueMaxAge.inMilliseconds;
      for (final waiting in await _store.waitingMessages(rid: rid)) {
        final to = waiting.ts < notBefore
            ? DeliveryStatus.failed
            : DeliveryStatus.pending;
        if (await _store.changeDelivery(
              waiting.id,
              from: DeliveryStatus.waiting,
              to: to,
            ) &&
            to == DeliveryStatus.pending) {
          _enqueueSend(waiting.rid, waiting.id);
        }
      }
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    }
  }

  /// Wysyłki w jednym pokoju idą po kolei, żeby zachować kolejność wiadomości.
  void _enqueueSend(String rid, String id) {
    final previous = _sendQueues[rid] ?? Future<void>.value();
    final next = _engine.track(() async {
      await previous;
      await _deliver(id);
    });
    _sendQueues[rid] = next;
    unawaited(
      next.whenComplete(() {
        if (identical(_sendQueues[rid], next)) {
          _sendQueues.remove(rid);
        }
      }),
    );
  }

  /// Błąd, po którym warto spróbować później: sieć, limit żądań albo awaria serwera.
  static bool _transient(RcException error) => switch (error) {
    RcCancelledException() => false,
    RcNetworkException() || RcRateLimitedException() => true,
    RcApiException(:final statusCode?) => statusCode >= 500,
    _ => false,
  };

  /// Nigdy nie rzuca: błąd sieci odkłada wiadomość do kolejki ([DeliveryStatus.waiting]),
  /// odmowa serwera daje [DeliveryStatus.failed].
  Future<void> _deliver(String id) async {
    try {
      final local = await _store.message(id);
      if (local == null || local.delivery != DeliveryStatus.pending) {
        return;
      }
      final waiting = await _store.waitingMessages(rid: local.rid);
      final older = [
        for (final w in waiting)
          if (w.ts < local.ts.millisecondsSinceEpoch) w,
      ];
      if (older.isNotEmpty) {
        // Starsza czeka na sieć albo na klucz pokoju: ta nie może jej wyprzedzić.
        final blocks = older.map((w) => w.block).toSet();
        await _store.changeDelivery(
          id,
          from: DeliveryStatus.pending,
          to: DeliveryStatus.waiting,
          sendBlock: blocks.length == 1 ? blocks.single : null,
        );
        // Blokada E2EE nie mija z czasem: wysyłkę wznowi zmiana kluczy ([keysChanged]).
        if (blocks.contains(null)) _scheduleRetry();
        return;
      }
      final decision = await _e2e.cipher.prepareText(local.rid, local.text);
      final E2eSendEncrypted? encrypted;
      switch (decision) {
        case E2eSendBlocked(:final reason):
          await _block(local, sendBlockReason(reason));
          return;
        case E2eSendPlain()
            when local.e2e == E2eMessageState.encrypted &&
                !_plaintextAllowed.contains(local.rid):
          // Napisana w pokoju szyfrowanym, a pokój (albo serwer) nie szyfruje: jawnie dopiero
          // po zgodzie użytkownika.
          await _block(local, E2eSendBlockReason.encryptionDisabled);
          return;
        case E2eSendPlain():
          encrypted = null;
        case final E2eSendEncrypted send:
          encrypted = send;
      }
      // Serwer milczy albo go nie ma: `reconnectNow` sprawdza gniazdo pingiem.
      final probe = Timer(_config.sendProbeDelay, _engine.checkConnection);
      try {
        final Message sent;
        if (encrypted == null) {
          sent = await _rest.sendMessage(
            id: id,
            rid: local.rid,
            text: local.text,
            threadId: local.threadId,
            showInChannel: local.showInChannel,
          );
        } else {
          sent = Message.fromJson(
            await _e2e.cipher.sendEncrypted(
              id: id,
              rid: local.rid,
              content: encrypted.content,
              mentions: encrypted.mentions,
              threadId: local.threadId,
              showInChannel: local.showInChannel,
            ),
          );
        }
        await _store.upsertMessages([sent]);
      } on RcException catch (error) {
        probe.cancel();
        if (error is RcNetworkException) _engine.checkConnection();
        // Nie wiadomo, czy serwer zapisał wiadomość (zerwane połączenie albo powtórzone id):
        // najpierw sprawdzenie, dopiero potem stan nieudanej.
        Message? existing;
        if (error is RcNetworkException || error is RcApiException) {
          try {
            existing = await _rest.message(id);
          } on RcException {
            existing = null;
          }
        }
        if (existing != null && existing.author.id == _session.userId) {
          await _store.upsertMessages([existing]);
        } else if (_transient(error)) {
          // Ponowna wysyłka pójdzie pod tym samym id, więc serwer jej nie zdubluje.
          await _store.changeDelivery(
            id,
            from: DeliveryStatus.pending,
            to: DeliveryStatus.waiting,
          );
          _scheduleRetry();
        } else {
          await _store.changeDelivery(
            id,
            from: DeliveryStatus.pending,
            to: DeliveryStatus.failed,
          );
        }
      } finally {
        probe.cancel();
      }
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
      try {
        await _store.changeDelivery(
          id,
          from: DeliveryStatus.pending,
          to: DeliveryStatus.failed,
        );
      } on Object catch (error, stackTrace) {
        _onError(error, stackTrace);
      }
    }
  }

  /// Wiadomości nie da się zaszyfrować: przejściowa blokada czeka ([DeliveryStatus.waiting]) na
  /// klucze, pozostałe są nieudane z powodem. Serwer nic nie dostał.
  Future<void> _block(Message local, E2eSendBlockReason reason) async {
    await _store.changeDelivery(
      local.id,
      from: DeliveryStatus.pending,
      to: reason.transient ? DeliveryStatus.waiting : DeliveryStatus.failed,
      sendBlock: reason,
    );
    if (!reason.transient) return;
    // Klucz mógł przyjść między decyzją a zapisem blokady (zmiana kluczy już minęła).
    final again = await _e2e.cipher.prepareText(local.rid, local.text);
    if (again is! E2eSendBlocked && _engine.isConnected) {
      unawaited(_sendWaiting(rid: local.rid));
    }
  }

  /// Klucze pokoju [rid] (null: wszystkich) się zmieniły: wiadomości czekające na nie idą.
  void keysChanged(String? rid) {
    if (_engine.isConnected) unawaited(_sendWaiting(rid: rid));
  }

  /// Zgoda użytkownika na jawne wiadomości w pokoju, który przestał być szyfrowany.
  Future<void> allowPlaintext(String rid) async {
    await _ready;
    _plaintextAllowed.add(rid);
    _e2e.cipher.allowPlaintext(rid);
    for (final blocked in await _store.blockedMessages(rid: rid)) {
      if (blocked.reason == E2eSendBlockReason.encryptionDisabled &&
          await _store.changeDelivery(
            blocked.id,
            from: DeliveryStatus.failed,
            to: DeliveryStatus.pending,
          )) {
        _enqueueSend(rid, blocked.id);
      }
    }
  }

  /// Przy działającym połączeniu na żywo kolejka idzie znów po [SyncConfig.retryDelay]; bez
  /// niego pójdzie po wejściu w `connected`.
  void _scheduleRetry() {
    if (!_engine.isConnected || (_retryTimer?.isActive ?? false)) {
      return;
    }
    _retryTimer = Timer(_config.retryDelay, () {
      if (_engine.isConnected) {
        unawaited(_sendWaiting());
      }
    });
  }

  @override
  Future<void> retry(String messageId) => guard(() async {
    await _ready;
    final local = await _store.message(messageId);
    if (local == null) {
      return;
    }
    if (await _store.changeDelivery(
      messageId,
      from: DeliveryStatus.failed,
      to: DeliveryStatus.pending,
    )) {
      _enqueueSend(local.rid, messageId);
    }
  });

  @override
  Future<void> discard(String messageId) => guard(() async {
    await _ready;
    await _store.discardUnsent(messageId);
  });

  Future<Message> _sentMessage(String id) async {
    final local = await _store.message(id);
    if (local == null) {
      throw RcApiException(
        'Wiadomości $id nie ma na urządzeniu',
        code: 'error-message-not-found',
      );
    }
    if (local.delivery != DeliveryStatus.sent) {
      throw RcApiException(
        'Wiadomość $id nie została jeszcze wysłana',
        code: 'error-message-not-sent',
      );
    }
    return local;
  }

  /// W pokoju szyfrowanym edycja idzie zaszyfrowana, razem z plikami z oryginału. Gdy się nie
  /// da: [RcE2eBlockedException] (serwer nic nie dostaje).
  @override
  Future<void> edit(String messageId, String text) => guard(() async {
    await _ready;
    final local = await _sentMessage(messageId);
    if (local.isUndecryptable) {
      // Bez treści oryginału nowa treść zgubiłaby jego pliki.
      throw RcE2eBlockedException(
        local.e2e == E2eMessageState.notReady
            ? E2eSendBlockReason.notReady
            : E2eSendBlockReason.waitingForKey,
      );
    }
    final decision = await _e2e.cipher.prepareText(
      local.rid,
      text,
      attachments: local.e2e == E2eMessageState.encrypted
          ? [
              for (final attachment in local.attachments)
                // Cytaty dokleja czytający, nie należą do treści.
                if (!attachment.isQuote) attachment.toJson(),
            ]
          : null,
    );
    switch (decision) {
      case E2eSendBlocked(:final reason):
        throw RcE2eBlockedException(sendBlockReason(reason));
      case E2eSendPlain()
          when local.e2e == E2eMessageState.encrypted &&
              !_plaintextAllowed.contains(local.rid):
        throw const RcE2eBlockedException(
          E2eSendBlockReason.encryptionDisabled,
        );
      case E2eSendPlain():
        final updated = await _rest.updateMessage(
          rid: local.rid,
          id: messageId,
          text: text,
        );
        await _store.upsertMessages([updated]);
      case E2eSendEncrypted(:final content, :final mentions):
        await _e2e.cipher.updateEncrypted(
          rid: local.rid,
          id: messageId,
          content: content,
          mentions: mentions,
        );
        // Nowa wersja przyjdzie też zdarzeniem; to tylko szybsze odświeżenie.
        try {
          final fresh = await _rest.message(messageId);
          if (fresh != null && fresh.rid == local.rid) {
            await _store.upsertMessages([fresh]);
          }
        } on RcException {
          // Zdarzenie albo synchronizacja.
        }
    }
  });

  @override
  Future<void> delete(String messageId) => guard(() async {
    await _ready;
    final local = await _store.message(messageId);
    if (local?.delivery == DeliveryStatus.failed ||
        local?.delivery == DeliveryStatus.waiting) {
      await _store.discardUnsent(messageId);
      return;
    }
    final sent = await _sentMessage(messageId);
    await _rest.deleteMessage(rid: sent.rid, id: messageId);
    // Rodzica wątku z odpowiedziami (i każdą wiadomość przy `Message_ShowDeletedStatus`)
    // serwer zostawia jako `t: rm` bez treści. Nagrobek zablokowałby tę wersję na zawsze.
    Message? kept;
    try {
      kept = await _rest.message(messageId);
    } on RcException {
      // Nie wiadomo, czy została: usunięcie albo wersja `rm` przyjdzie zdarzeniem lub przy
      // synchronizacji.
      return;
    }
    if (kept != null && kept.rid == sent.rid) {
      await _store.upsertMessages([kept]);
    } else {
      await _store.tombstone(sent.rid, [messageId]);
    }
  });

  @override
  Future<void> toggleReaction(String messageId, String emoji) =>
      guard(() async {
        await _ready;
        final local = await _sentMessage(messageId);
        final key = normalizeEmoji(emoji);
        final username = _session.me.username;
        final reacted =
            local.reactions[key]?.usernames.contains(username) ?? false;
        await _rest.react(id: messageId, emoji: key, add: !reacted);
        // Serwer potwierdził; nowa wersja wiadomości przyjdzie zdarzeniem z nowszym `_updatedAt`.
        await _store.patchMessage(messageId, (message) {
          final reactions = {...message.reactions};
          final usernames = [...?reactions[key]?.usernames]..remove(username);
          if (!reacted) {
            usernames.add(username);
          }
          if (usernames.isEmpty) {
            reactions.remove(key);
          } else {
            reactions[key] = Reaction(usernames: usernames);
          }
          return message.copyWith(reactions: reactions);
        });
      });
}

/// Klucz reakcji jak na serwerze: z dwukropkami, np. `:thumbsup:`.
String normalizeEmoji(String emoji) {
  final trimmed = emoji.trim();
  final bare = trimmed.replaceAll(RegExp(r'^:+|:+$'), '');
  return ':$bare:';
}
