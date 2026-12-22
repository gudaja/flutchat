import 'dart:async';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/sync_config.dart';

/// Wywołanie zwrotne na błędy, których nie da się przekazać wywołującemu (np. w tle).
typedef ErrorReporter = void Function(Object error, StackTrace stackTrace);

/// Synchronizacja konta: stan połączenia, bufor zdarzeń, uzupełnianie przez REST i ponowienia.
///
/// Algorytm: `docs/research/02-realtime-ddp.md` §11. Każde wejście w [RealtimeStatus.connected]
/// włącza bufor zdarzeń, uzupełnia listę pokoi i otwarte pokoje przez REST, a potem nakłada bufor.
/// Zapisy są idempotentne, więc duplikaty i zła kolejność zdarzeń nie szkodzą.
class SyncEngine {
  SyncEngine({
    required this.rest,
    required this.realtime,
    required this.store,
    required this.config,
    required this.onSettingChanged,
    required this.onError,
  });

  final RcRestApi rest;
  final RcRealtime realtime;
  final LocalStore store;
  final SyncConfig config;
  final void Function(String id, Object? value) onSettingChanged;
  final ErrorReporter onError;

  bool _running = false;
  RealtimeStatus _status = RealtimeStatus.stopped;

  /// Numer wejścia w stan połączenia. Wyniki ze starszej epoki nie oznaczają danych jako bieżących.
  int _epoch = 0;
  bool _buffering = true;
  final _buffer = <RealtimeEvent>[];
  Future<void> _applyChain = Future.value();

  /// Lista pokoi uzupełniona w bieżącej epoce połączenia.
  bool _listLive = false;

  /// Otwarte pokoje uzupełnione w bieżącej epoce połączenia.
  final _liveRooms = <String>{};
  final _openCounts = <String, int>{};

  /// Progi stronicowania zmian po pobraniu pokoju od nowa (patrz [_pages]). Tylko w pamięci:
  /// po restarcie najwyżej jedno dodatkowe pobranie pokoju.
  final _floors = <String, ({int? updated, int? deleted})>{};

  /// Płoty po pobraniu pokoju od nowa z powodu luki: zdarzenia o wersji nie nowszej niż płot
  /// nie dodają wiadomości, których nie ma lokalnie (patrz [_fenced]). Tylko w pamięci.
  final _fences = <String, int>{};

  /// `openRoom` czeka na [RoomWatchStarted] tego pokoju.
  final _watchWaiters = <String, Completer<void>>{};
  final _locks = <String, Future<void>>{};
  Timer? _retryTimer;
  StreamSubscription<RealtimeStatus>? _statusSubscription;
  StreamSubscription<RealtimeEvent>? _eventSubscription;
  int _busy = 0;

  bool get isConnected => _running && _status == RealtimeStatus.connected;

  /// Pokoje otwarte przez [openRoom] z liczbą wywołań.
  Map<String, int> get openRooms => Map.unmodifiable(_openCounts);

  /// Czy nic nie trwa: synchronizacja, zdarzenia, wysyłki i zaplanowane ponowienia.
  bool get isIdle => _busy == 0 && !(_retryTimer?.isActive ?? false);

  /// Liczy operację jako trwającą (dla [isIdle]).
  Future<T> track<T>(Future<T> Function() action) async {
    _busy++;
    try {
      return await action();
    } finally {
      _busy--;
    }
  }

  void start() {
    if (_running) {
      return;
    }
    _running = true;
    _status = RealtimeStatus.stopped;
    _resetLive();
    _eventSubscription = realtime.events.listen(_onEvent);
    _statusSubscription = realtime.statusChanges.listen(_onStatus);
    for (final rid in _openCounts.keys) {
      realtime.watchRoom(rid);
    }
    realtime.start();
  }

  /// Zwalnia subskrypcje i timery. Otwarte pokoje są pamiętane i wracają po [start].
  Future<void> stop() async {
    if (!_running) {
      return;
    }
    _running = false;
    _resetLive();
    _status = RealtimeStatus.stopped;
    await _eventSubscription?.cancel();
    await _statusSubscription?.cancel();
    _eventSubscription = null;
    _statusSubscription = null;
    for (final rid in _openCounts.keys) {
      realtime.unwatchRoom(rid);
    }
    await realtime.stop();
  }

  /// Zapomina otwarte pokoje (po usunięciu danych konta).
  void forgetRooms() {
    _openCounts.clear();
    _floors.clear();
    _fences.clear();
  }

  /// Nowa epoka: bufor od zera. Zdarzenia z połączenia, którego uzupełnienie się nie skończyło,
  /// są odrzucane; znaczniki od nich nie urosły, więc obejmie je następne uzupełnienie przez REST.
  /// Nałożone później mogłyby przywrócić wiadomość usuniętą w przerwie.
  void _resetLive() {
    _epoch++;
    _buffering = true;
    _buffer.clear();
    _listLive = false;
    _liveRooms.clear();
    _retryTimer?.cancel();
    _retryTimer = null;
    // Czekające `openRoom` kończą od razu: pokój uzupełni następne połączenie.
    for (final waiter in _watchWaiters.values) {
      waiter.complete();
    }
    _watchWaiters.clear();
  }

  void _onStatus(RealtimeStatus status) {
    if (!_running) {
      return;
    }
    final previous = _status;
    _status = status;
    if (status == RealtimeStatus.connected) {
      if (previous != RealtimeStatus.connected) {
        _resetLive();
        final epoch = _epoch;
        unawaited(track(() => _syncAll(epoch)));
      }
    } else if (previous == RealtimeStatus.connected) {
      _resetLive();
    }
  }

  // --- Zdarzenia ---

  void _onEvent(RealtimeEvent event) {
    if (!_running) {
      return;
    }
    switch (event) {
      case ServerSettingChanged(:final id, :final value):
        onSettingChanged(id, value);
      case RoomWatchStarted(:final rid):
        _onRoomWatchStarted(rid);
      case MessageChanged() ||
          MessageDeleted() ||
          MessagesDeleted() ||
          SubscriptionChanged() ||
          SubscriptionRemoved() ||
          RoomChanged() ||
          RoomRemoved():
        if (_buffering) {
          _buffer.add(event);
        } else {
          _enqueue(event);
        }
      default:
        // Obecność, pisanie i powiadomienia obsługuje aplikacja bezpośrednio z [RcRealtime].
        break;
    }
  }

  void _enqueue(RealtimeEvent event) {
    _busy++;
    _applyChain = _applyChain
        .then((_) => _apply(event))
        .catchError(onError)
        .whenComplete(() => _busy--);
  }

  Future<void> _apply(RealtimeEvent event) async {
    switch (event) {
      case MessageChanged(:final message):
        if (!await _fenced(message)) {
          await store.upsertMessages([message]);
        }
      case MessageDeleted(:final rid, :final id):
        await store.tombstone(rid, [id]);
      case MessagesDeleted(:final rid, :final ids) when ids.isNotEmpty:
        await store.tombstone(rid, ids);
      case MessagesDeleted(:final rid):
        // Serwer podał tylko kryteria. Usunięte są w koszu serwera, więc otwarty pokój
        // uzupełniamy zwykłą drogą: dostaje znaczniki usunięcia, które nie pozwolą spóźnionym
        // zdarzeniom przywrócić tych wiadomości. Zbyt wiele zmian o jednym czasie (np.
        // `rooms.cleanHistory` ponad stronę) i tak kończy się pobraniem pokoju od nowa.
        // Nieotwarty pokój jest czyszczony i zostanie pobrany przy otwarciu.
        _liveRooms.remove(rid);
        final epoch = _epoch;
        unawaited(
          track(() async {
            try {
              if (_openCounts.containsKey(rid) && isConnected) {
                await _syncRoom(rid, epoch, force: true);
              } else {
                await _locked(
                  _roomKey(rid),
                  () => store.resetRoomMessages(rid),
                );
              }
            } on Object catch (error, stackTrace) {
              _failed(epoch, error, stackTrace);
            }
          }),
        );
      case SubscriptionChanged(:final subscription):
        await store.upsertSubscription(subscription);
      case SubscriptionRemoved(:final id, :final rid):
        final removed = await store.removeSubscription(id, rid: rid);
        _liveRooms.remove(removed);
      case RoomChanged(:final room):
        await store.upsertRoom(room);
      case RoomRemoved(:final rid):
        await store.removeRoom(rid);
        _liveRooms.remove(rid);
      default:
        break;
    }
  }

  // --- Uzupełnianie przez REST ---

  Future<void> _syncAll(int epoch) async {
    Object? failure;
    StackTrace? failureTrace;
    void fail(Object error, StackTrace stackTrace) {
      failure ??= error;
      failureTrace ??= stackTrace;
    }

    try {
      await _syncList(epoch);
    } on Object catch (error, stackTrace) {
      fail(error, stackTrace);
    }
    await Future.wait([
      for (final rid in _openCounts.keys.toList())
        _syncRoom(rid, epoch).catchError(fail),
    ]);
    if (epoch != _epoch) {
      return;
    }
    if (_buffering) {
      _buffering = false;
      final events = List.of(_buffer);
      _buffer.clear();
      events.forEach(_enqueue);
      await _applyChain;
    }
    if (failure case final Object error) {
      _failed(epoch, error, failureTrace ?? StackTrace.current);
    }
  }

  /// Błąd synchronizacji nie zrywa połączenia: synchronizacja jest ponawiana po [SyncConfig.retryDelay].
  void _failed(int epoch, Object error, StackTrace stackTrace) {
    if (error is! RcException) {
      onError(error, stackTrace);
    }
    if (error is RcUnauthorizedException ||
        epoch != _epoch ||
        !_running ||
        (_retryTimer?.isActive ?? false)) {
      return;
    }
    var delay = config.retryDelay;
    if (error case RcRateLimitedException(:final retryAfter?)
        when retryAfter > delay) {
      delay = retryAfter;
    }
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (epoch == _epoch && _running) {
        unawaited(track(() => _syncAll(epoch)));
      }
    });
  }

  Future<void> _locked(String key, Future<void> Function() action) {
    final previous = _locks[key] ?? Future<void>.value();
    final result = previous.then((_) => action());
    final done = result.then<void>((_) {}, onError: (Object _) {});
    _locks[key] = done;
    unawaited(
      done.whenComplete(() {
        if (identical(_locks[key], done)) {
          _locks.remove(key);
        }
      }),
    );
    return result;
  }

  static String _roomKey(String rid) => 'room:$rid';

  DateTime? _since(int? mark) => mark == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          mark - config.overlap.inMilliseconds,
          isUtc: true,
        );

  Future<void> _syncList(int epoch, {bool force = false}) =>
      _locked('list', () async {
        if (!force && _listLive && epoch == _epoch) {
          return;
        }
        final subscriptionsMark = await store.mark(MarkKeys.subscriptions);
        final roomsMark = await store.mark(MarkKeys.rooms);
        final subscriptions = await rest.subscriptions(
          updatedSince: _since(subscriptionsMark),
        );
        final rooms = await rest.rooms(updatedSince: _since(roomsMark));
        final removed = await store.applyRoomList(
          subscriptions: subscriptions,
          rooms: rooms,
          fullSubscriptions: subscriptionsMark == null,
          fullRooms: roomsMark == null,
        );
        _liveRooms.removeAll(removed);
        if (epoch == _epoch && isConnected) {
          _listLive = true;
        }
      });

  /// Uzupełnia listę pokoi poza zwykłym rytmem, np. po utworzeniu rozmowy.
  Future<void> refreshRoomList() => track(() => _syncList(_epoch, force: true));

  /// [force]: także pokój już uzupełniony w tej epoce (subskrypcje pokoju ruszyły dopiero teraz).
  Future<void> _syncRoom(String rid, int epoch, {bool force = false}) =>
      _locked(_roomKey(rid), () async {
        if (!force && _liveRooms.contains(rid) && epoch == _epoch) {
          return;
        }
        // Po synchronizacji listy pokój bez subskrypcji nie jest już nasz: serwer i tak by odmówił.
        if (await store.mark(MarkKeys.subscriptions) != null &&
            !await store.hasSubscription(rid)) {
          return;
        }
        await _syncRoomMessages(rid);
        if (epoch == _epoch && isConnected && _openCounts.containsKey(rid)) {
          _liveRooms.add(rid);
        }
      });

  /// `chat.syncMessages` od znaczników pokoju z zakładką. Znaczniki przesuwa dopiero po przejściu
  /// wszystkich stron. Ponad [SyncConfig.maxSyncPages] stron: wiadomości pokoju od nowa.
  Future<void> _syncRoomMessages(String rid) async {
    final state = await store.roomSync(rid);
    final updatedFrom = state?.updatedCursor;
    if (state == null || updatedFrom == null) {
      await _loadLatest(rid);
      return;
    }
    final deletedFrom = state.deletedCursor ?? updatedFrom;

    final floor = _floors[rid];
    var newestUpdate = updatedFrom;
    final updatedStuck = await _pages(
      updatedFrom,
      floor?.updated,
      (cursor, count) =>
          rest.updatedMessages(rid, cursor: cursor, count: count),
      (page) async {
        await store.upsertMessages(page.updated);
        for (final message in page.updated) {
          final time = (message.updatedAt ?? message.ts).millisecondsSinceEpoch;
          if (time > newestUpdate) {
            newestUpdate = time;
          }
        }
      },
    );

    var newestDelete = deletedFrom;
    final deletedStuck = updatedStuck != null
        ? null
        : await _pages(
            deletedFrom,
            floor?.deleted,
            (cursor, count) =>
                rest.deletedMessages(rid, cursor: cursor, count: count),
            (page) async {
              await store.tombstone(
                rid,
                page.deleted.map((d) => d.id),
                deletedAt: {for (final d in page.deleted) d.id: d.deletedAt},
              );
              for (final deleted in page.deleted) {
                final time = deleted.deletedAt.millisecondsSinceEpoch;
                if (time > newestDelete) {
                  newestDelete = time;
                }
              }
            },
          );

    if (updatedStuck != null || deletedStuck != null) {
      // Zbyt duża luka: taniej pobrać pokój od nowa niż przechodzić wszystkie zmiany.
      // Usunięcia z luki nie zostawiają znaczników, więc spóźnione albo czekające w buforze
      // zdarzenia mogłyby przywrócić usunięte wiadomości: odgradza je [_fences].
      _raiseFence(rid, max(updatedStuck ?? 0, deletedStuck ?? 0));
      await store.resetRoomMessages(rid);
      final newest = await _loadLatest(rid);
      if (newest != null) {
        _raiseFence(rid, newest);
      }
      // Najnowsza strona odzwierciedla już zmiany do miejsca, w którym stronicowanie stanęło.
      // Bez progu zakładka trafiałaby na tę samą grupę i każde uzupełnienie zaczynałoby od nowa.
      _floors[rid] = (
        updated: updatedStuck ?? floor?.updated,
        deleted: deletedStuck ?? floor?.deleted,
      );
      return;
    }
    await store.saveRoomSync(rid, (
      updatedCursor: newestUpdate,
      deletedCursor: newestDelete,
      olderCursor: state.olderCursor,
      hasOlder: state.hasOlder,
    ));
  }

  /// Przechodzi strony `chat.syncMessages` od znacznika [from] z zakładką, ale nie wcześniej niż
  /// od progu [floor]. Null, gdy przeszło wszystkie; w przeciwnym razie próg na przyszłość: stron
  /// było więcej niż [SyncConfig.maxSyncPages] albo strona nie zrobiła postępu.
  ///
  /// Kursor `next` już zachodzi na poprzednią stronę (robi to [RcRestApi]), a powtórki znoszą się
  /// przy zapisie po `_id`. `next` równe kursorowi żądania znaczy, że zmian o jednym czasie (kursor
  /// + 1 ms) jest więcej, niż mieści strona: dalej się nie da, więc to samo co zbyt duża luka.
  Future<int?> _pages(
    int from,
    int? floor,
    Future<MessageChangesPage> Function(String cursor, int count) fetch,
    Future<void> Function(MessageChangesPage page) apply,
  ) async {
    var start = from - config.overlap.inMilliseconds;
    if (floor != null && floor > start) {
      start = floor;
    }
    var cursor = '$start';
    for (var pages = 0; pages < config.maxSyncPages; pages++) {
      final page = await fetch(cursor, config.syncPageSize);
      await apply(page);
      final next = page.next;
      if (next == null) {
        return null;
      }
      if (next == cursor) {
        // Cała grupa o czasie kursor + 1 ms będzie w pobranym od nowa pokoju.
        return (int.tryParse(cursor) ?? start) + 1;
      }
      cursor = next;
    }
    return int.tryParse(cursor) ?? start;
  }

  /// Najnowsza strona historii. Znaczniki zmian i usunięć zaczynają się od najnowszego
  /// `_updatedAt` na tej stronie.
  ///
  /// Strona zastępuje oś: wiadomości znane przed żądaniem, których na niej nie ma, zostały
  /// usunięte albo są starsze niż strona (wrócą z [loadOlder]). Takie wiadomości mogły przyjść
  /// zdarzeniem, gdy pokój nie miał jeszcze stanu synchronizacji. Wiadomości, które przyszły
  /// w trakcie żądania, zostają.
  Future<int?> _loadLatest(String rid) async {
    final known = await store.sentTimelineIds(rid);
    final page = await rest.history(rid, count: config.historyPageSize);
    await store.upsertMessages(page.messages, fromHistory: true);
    await store.forgetSent(
      rid,
      known.difference({for (final m in page.messages) m.id}),
    );
    int? newest;
    for (final message in page.messages) {
      final time = (message.updatedAt ?? message.ts).millisecondsSinceEpoch;
      if (newest == null || time > newest) {
        newest = time;
      }
    }
    await store.saveRoomSync(rid, (
      updatedCursor: newest,
      deletedCursor: newest,
      olderCursor: page.older,
      hasOlder: page.older != null && page.messages.isNotEmpty,
    ));
    return newest;
  }

  void _raiseFence(String rid, int time) {
    final current = _fences[rid];
    if (current == null || time > current) {
      _fences[rid] = time;
    }
  }

  /// Wersja ze zdarzenia nie nowsza niż płot pokoju, a wiadomości nie ma lokalnie: po pobraniu
  /// pokoju od nowa to znaczy, że została usunięta albo jest starsza niż pobrana strona.
  /// Odpowiedzi w wątkach (poza osią) płot nie dotyczy.
  Future<bool> _fenced(Message message) async {
    final fence = _fences[message.rid];
    if (fence == null ||
        (message.threadId != null && !message.showInChannel) ||
        (message.updatedAt ?? message.ts).millisecondsSinceEpoch > fence) {
      return false;
    }
    return await store.messageRow(message.id) == null;
  }

  // --- Pokoje otwarte ---

  Future<void> openRoom(String rid) async {
    final count = _openCounts[rid] ?? 0;
    _openCounts[rid] = count + 1;
    if (count > 0) {
      return;
    }
    if (!_running) {
      return;
    }
    if (!isConnected) {
      // Uzupełni go wejście w `connected`.
      realtime.watchRoom(rid);
      return;
    }
    final epoch = _epoch;
    // Przed `watchRoom`: zdarzenie może przyjść od razu.
    final waiter = _watchWaiters[rid] = Completer<void>();
    realtime.watchRoom(rid);
    try {
      await track(() async {
        try {
          await waiter.future.timeout(config.roomWatchWait);
        } on TimeoutException {
          // Subskrypcje jeszcze nie działają (np. limit serwera): uzupełniamy teraz,
          // a [RoomWatchStarted] przyjdzie później i uzupełni pokój jeszcze raz.
        } finally {
          if (identical(_watchWaiters[rid], waiter)) {
            _watchWaiters.remove(rid);
          }
        }
        // Po zmianie epoki pokój uzupełnia synchronizacja nowego połączenia.
        if (epoch == _epoch && isConnected && _openCounts.containsKey(rid)) {
          await _syncRoom(rid, epoch);
        }
      });
    } on Object catch (error, stackTrace) {
      _failed(epoch, error, stackTrace);
    }
  }

  /// Subskrypcje pokoju zaczęły działać w trakcie połączenia. Jeśli czeka na to `openRoom`,
  /// to on uzupełni pokój; w przeciwnym razie zmiany sprzed startu mogły przepaść, więc
  /// pokój jest uzupełniany jeszcze raz.
  void _onRoomWatchStarted(String rid) {
    final waiter = _watchWaiters.remove(rid);
    if (waiter != null) {
      waiter.complete();
      return;
    }
    if (!isConnected || !_openCounts.containsKey(rid)) {
      return;
    }
    final epoch = _epoch;
    _liveRooms.remove(rid);
    unawaited(
      track(() async {
        try {
          await _syncRoom(rid, epoch, force: true);
        } on Object catch (error, stackTrace) {
          _failed(epoch, error, stackTrace);
        }
      }),
    );
  }

  Future<void> closeRoom(String rid) async {
    final count = _openCounts[rid];
    if (count == null) {
      return;
    }
    if (count > 1) {
      _openCounts[rid] = count - 1;
      return;
    }
    _openCounts.remove(rid);
    _liveRooms.remove(rid);
    _watchWaiters.remove(rid)?.complete();
    if (_running) {
      realtime.unwatchRoom(rid);
    }
  }

  Future<bool> loadOlder(String rid) async {
    var more = false;
    await track(
      () => _locked(_roomKey(rid), () async {
        final state = await store.roomSync(rid);
        if (state == null) {
          await _loadLatest(rid);
          more = (await store.roomSync(rid))?.hasOlder ?? false;
          return;
        }
        final older = state.olderCursor;
        if (!state.hasOlder || older == null) {
          return;
        }
        final page = await rest.history(
          rid,
          count: config.historyPageSize,
          older: older,
        );
        await store.upsertMessages(page.messages, fromHistory: true);
        // Kursor, który się nie przesunął, albo pusta strona to początek historii.
        more =
            page.older != null &&
            page.older != older &&
            page.messages.isNotEmpty;
        await store.saveRoomSync(rid, (
          updatedCursor: state.updatedCursor,
          deletedCursor: state.deletedCursor,
          olderCursor: more ? page.older : null,
          hasOlder: more,
        ));
      }),
    );
    return more;
  }
}
