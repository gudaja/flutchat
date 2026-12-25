import 'dart:async';
import 'dart:collection';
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

  /// Początek zakresu czyszczenia przez zadanie polityki przechowywania serwera.
  static final _retentionOldest = DateTime.utc(1).millisecondsSinceEpoch;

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

  /// Zdarzenia czekające na nałożenie. Kolejka, a nie łańcuch `then`: długi łańcuch
  /// czekających Future spowalnia każde polecenie bazy proporcjonalnie do swojej długości
  /// (maszyna Darta przechodzi go, zbierając ślad stosu), więc seria zdarzeń kosztowałaby
  /// kwadrat swojej długości.
  final _toApply = Queue<RealtimeEvent>();

  /// Trwające opróżnianie [_toApply] albo null.
  Future<void>? _applying;

  /// Lista pokoi uzupełniona w bieżącej epoce połączenia.
  bool _listLive = false;

  /// Otwarte pokoje uzupełnione w bieżącej epoce połączenia.
  final _liveRooms = <String>{};
  final _openCounts = <String, int>{};

  /// Otwarte okna skoku ([openWindow] do [closeWindow]): pobranie pokoju od nowa je odświeża.
  final _windows = <WindowState>{};

  /// Progi stronicowania zmian po pobraniu pokoju od nowa (patrz [_pages]). Tylko w pamięci:
  /// po restarcie najwyżej jedno dodatkowe pobranie pokoju.
  final _floors = <String, ({int? updated, int? deleted})>{};

  /// Płoty po pobraniu pokoju od nowa z powodu luki: zdarzenia o wersji nie nowszej niż płot
  /// nie dodają wiadomości, których nie ma lokalnie (patrz [_fenced]). Tylko w pamięci.
  final _fences = <String, int>{};

  /// Najpóźniejszy `ts` wiadomości (także odpowiedzi w wątkach) znanej przed ostatnią najnowszą
  /// stroną pokoju albo wątku albo na niej (patrz [_fenced]). Tylko w pamięci.
  final _seen = <String, int>{};

  /// `openRoom` czeka na [RoomWatchStarted] tego pokoju.
  final _watchWaiters = <String, Completer<void>>{};

  /// Wątki otwarte przez [openThread] (klucz: id wątku) z pokojem i liczbą wywołań.
  final _openThreads = <String, ({String rid, int count})>{};

  /// Otwarte wątki uzupełnione w bieżącej epoce połączenia.
  final _liveThreads = <String>{};
  final _locks = <String, Future<void>>{};
  Timer? _retryTimer;
  StreamSubscription<RealtimeStatus>? _statusSubscription;
  StreamSubscription<RealtimeEvent>? _eventSubscription;
  int _busy = 0;

  bool get isConnected => _running && _status == RealtimeStatus.connected;

  /// Lista pokoi w bazie jest uzgodniona z serwerem w bieżącym połączeniu.
  bool get roomListLive => isConnected && _listLive;

  /// Wywoływane przy każdym wejściu w [RealtimeStatus.connected] (np. wysyłka kolejki).
  void Function()? onConnected;

  final _connectWaiters = <Completer<void>>[];

  /// Kończy się od razu przy połączeniu, a bez niego przy najbliższym wejściu w
  /// [RealtimeStatus.connected]. Zatrzymanie silnika kończy czekanie błędem sieci.
  Future<void> whenConnected() {
    if (isConnected) return Future.value();
    final waiter = Completer<void>();
    _connectWaiters.add(waiter);
    return waiter.future;
  }

  /// Pokoje otwarte przez [openRoom] z liczbą wywołań.
  Map<String, int> get openRooms => Map.unmodifiable(_openCounts);

  /// Czy nic nie trwa: synchronizacja, zdarzenia, wysyłki i zaplanowane ponowienia.
  bool get isIdle =>
      _busy == 0 &&
      !(_retryTimer?.isActive ?? false) &&
      !(_removedRoomCheck?.isActive ?? false);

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

  /// Sprawdza połączenie na żywo, gdy żądanie zostało bez odpowiedzi.
  void checkConnection() {
    if (_running) realtime.reconnectNow();
  }

  /// Zwalnia subskrypcje i timery. Otwarte pokoje są pamiętane i wracają po [start].
  Future<void> stop() async {
    if (!_running) {
      return;
    }
    _running = false;
    _removedRoomCheck?.cancel();
    _resetLive();
    _status = RealtimeStatus.stopped;
    for (final waiter in _connectWaiters) {
      waiter.completeError(
        const RcNetworkException('Synchronizacja zatrzymana'),
      );
    }
    _connectWaiters.clear();
    await _eventSubscription?.cancel();
    await _statusSubscription?.cancel();
    _eventSubscription = null;
    _statusSubscription = null;
    for (final rid in _openCounts.keys) {
      realtime.unwatchRoom(rid);
    }
    await realtime.stop();
  }

  /// Zapomina otwarte pokoje i wątki (po usunięciu danych konta).
  void forgetRooms() {
    _windows.clear();
    _openCounts.clear();
    _openThreads.clear();
    _floors.clear();
    _fences.clear();
    _seen.clear();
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
    _liveThreads.clear();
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
        onConnected?.call();
        for (final waiter in _connectWaiters) {
          waiter.complete();
        }
        _connectWaiters.clear();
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
    _toApply.add(event);
    _applying ??= _applyAll();
  }

  /// Nakłada zdarzenia po kolei; błąd jednego nie zatrzymuje następnych.
  Future<void> _applyAll() async {
    // Pierwsze zdarzenie też po zakończeniu bieżącego kodu, nie w środku jego wywołania.
    await null;
    try {
      while (_toApply.isNotEmpty) {
        final event = _toApply.removeFirst();
        try {
          await _apply(event);
        } on Object catch (error, stackTrace) {
          onError(error, stackTrace);
        } finally {
          _busy--;
        }
      }
    } finally {
      _applying = null;
    }
  }

  Future<void> _apply(RealtimeEvent event) async {
    switch (event) {
      case MessageChanged(:final message):
        final fenced = await _fenced(message);
        switch (fenced) {
          case _Fenced.no:
            await store.upsertMessages([message]);
          case _Fenced.yes:
            break;
          case _Fenced.tie || _Fenced.check:
            // Ten sam ms co płot: równie dobrze nowa wiadomość wysłana tuż po pobranej
            // stronie, jak usunięta w luce. Rozstrzyga serwer; bez odpowiedzi lepiej
            // pokazać wiadomość niż ją zgubić. Wiadomość sprzed najnowszej strony bez
            // odpowiedzi serwera raczej usunięto: nowa wersja przyjdzie zdarzeniem albo
            // przy synchronizacji.
            Message? current = message;
            try {
              current = await rest.message(message.id);
            } on RcException {
              if (fenced == _Fenced.check) {
                current = null;
              }
            }
            if (current != null && current.rid == message.rid) {
              await store.upsertMessages([current]);
            }
        }
        switch (message.systemType) {
          case 'message_pinned':
            _resyncOpenRoom(message.rid);
          case 'user-converted-to-channel':
            _resyncRoomList();
        }
      case MessageDeleted(:final rid, :final id):
        // Usunięcie jednej wiadomości jest zawsze ręczne (autor albo moderator).
        await store.tombstone(rid, [id], manual: true);
      case MessagesDeleted(
        :final ids,
        :final replaceFilesWith,
        filesOnly: true,
      ):
        await store.removeFiles(ids, replaceFilesWith);
      case MessagesDeleted(
            :final rid,
            :final ids,
            :final after,
            :final before,
            :final inclusive,
          )
          when ids.isNotEmpty:
        // Zadanie polityki przechowywania czyści od 0001-01-01T00:00Z włącznie. Formularz
        // czyszczenia historii zaczyna domyślnie od tej daty w strefie przeglądarki i bez
        // „włącznie”, a moderacja (`deleteReportedMessages`) podaje tylko `$gt`.
        await store.tombstone(
          rid,
          ids,
          prunedBefore:
              inclusive && after?.millisecondsSinceEpoch == _retentionOldest
              ? before
              : null,
        );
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
                  () async => store.resetRoomMessages(
                    rid,
                    deletedAt: await _trashTimes(rid),
                  ),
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
        if (removed != null && await store.isLeftRoom(removed)) {
          _checkRemovedRoomLater();
        }
      case RoomChanged(:final room):
        await store.upsertRoom(room);
      case RoomRemoved(:final rid):
        await store.removeRoom(rid);
        _liveRooms.remove(rid);
      default:
        break;
    }
  }

  /// Przypięcie z innej sesji: serwer zmienia przypiętą wiadomość bez zdarzenia, a wiadomość
  /// systemowa jej nie wskazuje, więc otwarty pokój pobiera zmiany od znacznika.
  void _resyncOpenRoom(String rid) {
    if (!_openCounts.containsKey(rid) || !isConnected) {
      return;
    }
    final epoch = _epoch;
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

  /// Skasowanie pokoju przychodzi jak opuszczenie (samo usunięcie subskrypcji), a skasowany
  /// pokój pokazuje dopiero lista pokoi (`rooms.get`, `remove`): jego historia znika wtedy
  /// z urządzenia (ARC-09).
  void _checkRemovedRoomLater() {
    _removedRoomCheck?.cancel();
    _removedRoomCheck = Timer(config.removedRoomCheckDelay, () {
      _removedRoomCheck = null;
      _resyncRoomList();
    });
  }

  Timer? _removedRoomCheck;

  /// Zamiana zespołu w kanał z innej sesji: serwer zdejmuje `teamId` i `teamMain` z pokoi
  /// (`Rooms.unsetTeamId`) bez zdarzenia zmiany pokoju, więc lista pobiera zmiany od znacznika.
  void _resyncRoomList() {
    if (!isConnected) {
      return;
    }
    final epoch = _epoch;
    unawaited(
      track(() async {
        try {
          await _syncList(epoch, force: true);
        } on Object catch (error, stackTrace) {
          _failed(epoch, error, stackTrace);
        }
      }),
    );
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
      await _applying;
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
        final listedAt = await store.mark(MarkKeys.roomListAt);
        final now = store.now().millisecondsSinceEpoch;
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
        if (listedAt != null &&
            now - listedAt > config.roomTrashKeep.inMilliseconds) {
          await _checkLeftRoomsGone();
        }
        await store.saveMark(MarkKeys.roomListAt, now);
        if (epoch == _epoch && isConnected) {
          _listLive = true;
        }
      });

  /// Po przerwie dłuższej niż kosz serwera lista pokoi nie poda pokoi skasowanych w tym
  /// czasie: opuszczony pokój (ARC-09), o którym `rooms.info` mówi, że go nie ma
  /// (`error-room-not-found`, inaczej niż brak dostępu), traci historię jak skasowany.
  /// Każda inna odpowiedź albo błąd zostawia historię.
  Future<void> _checkLeftRoomsGone() async {
    for (final rid in await store.leftRoomIds()) {
      try {
        await rest.room(rid);
      } on RcApiException catch (error) {
        if (error.code == RoomErrorCodes.notFound) await store.removeRoom(rid);
      } on RcException {
        // Bez pewności historia zostaje.
      }
    }
  }

  /// Uzupełnia listę pokoi poza zwykłym rytmem, np. po utworzeniu rozmowy.
  Future<void> refreshRoomList() => track(() => _syncList(_epoch, force: true));

  /// [force]: także pokój już uzupełniony w tej epoce (subskrypcje pokoju ruszyły dopiero teraz).
  /// Potem otwarte wątki pokoju, które nie są uzupełnione w tej epoce (z [force] wszystkie).
  Future<void> _syncRoom(String rid, int epoch, {bool force = false}) =>
      _locked(_roomKey(rid), () async {
        if (force || !_liveRooms.contains(rid) || epoch != _epoch) {
          // Po synchronizacji listy pokój bez subskrypcji nie jest już nasz: serwer i tak by odmówił.
          if ((await store.mark(MarkKeys.subscriptions) != null &&
                  !await store.hasSubscription(rid)) ||
              await store.isLeftRoom(rid)) {
            return;
          }
          // Zaproszenie bez odpowiedzi: historii nie pobieramy przed przyjęciem (RL-15);
          // po przyjęciu zmiana subskrypcji otwiera pokój od nowa.
          if (await store.isInvited(rid)) return;
          await _syncRoomMessages(rid);
          await _refreshStaleWindows(rid);
          if (epoch == _epoch && isConnected && _openCounts.containsKey(rid)) {
            _liveRooms.add(rid);
          }
        }
        for (final MapEntry(key: threadId, value: thread)
            in _openThreads.entries.toList()) {
          if (thread.rid == rid) {
            await _syncThread(rid, threadId, epoch, force: force);
          }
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
      _raiseSeen(rid, await store.latestSentTs(rid));
      // Wiadomości otwartych okien zostają do ich odświeżenia, żeby okno nie opustoszało.
      final windows = [
        for (final window in _windows)
          if (window.rid == rid && !window.joined) window..stale = true,
      ];
      await store.resetRoomMessages(
        rid,
        deletedAt: await _trashTimes(rid),
        keep: [
          for (final window in windows)
            if (window.low case final low?) (low: low, high: window.high!),
        ],
      );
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

  /// [LocalStore.forgetSent] z czasami usunięcia z kosza serwera ([_trashTimes]).
  Future<void> _forgetSent(String rid, Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    await store.forgetSent(
      rid,
      list,
      deletedAt: await _trashTimes(rid, ids: list),
    );
  }

  /// Czasy usunięcia (kosz serwera, `chat.syncMessages`) wiadomości, które archiwum
  /// zachowałoby po długiej przerwie tylko z powodu wieku
  /// ([LocalStore.ageArchiveCandidates]): usunięta ręcznie przed terminem nie trafia do
  /// archiwum. Kosz przegląda od najstarszej z nich, ale nie sprzed znacznika usunięć
  /// pokoju (wcześniejsze usunięcia urządzenie już zna), najwyżej [SyncConfig.maxSyncPages]
  /// stron; czego nie znajdzie (albo bez sieci), rozstrzyga wiek.
  Future<Map<String, DateTime>> _trashTimes(
    String rid, {
    List<String>? ids,
  }) async {
    final candidates = await store.ageArchiveCandidates(rid, ids: ids);
    if (candidates.isEmpty) return const {};
    final found = <String, DateTime>{};
    final state = await store.roomSync(rid);
    final known = state?.deletedCursor ?? state?.updatedCursor;
    final from = candidates.values.reduce(min) - 1;
    var cursor = known == null
        ? '$from'
        : '${max(from, known - config.overlap.inMilliseconds)}';
    try {
      for (var pages = 0; pages < config.maxSyncPages; pages++) {
        final page = await rest.deletedMessages(
          rid,
          cursor: cursor,
          count: config.syncPageSize,
        );
        for (final deleted in page.deleted) {
          if (candidates.containsKey(deleted.id)) {
            found[deleted.id] = deleted.deletedAt;
          }
        }
        final next = page.next;
        if (found.length == candidates.length ||
            next == null ||
            next == cursor) {
          break;
        }
        cursor = next;
      }
    } on RcException {
      // Bez kosza zostaje rozstrzygnięcie po wieku.
    }
    return found;
  }

  /// Nieudane wysyłki pokoju, które mogły jednak dojść (zerwana odpowiedź i nieudane
  /// sprawdzenie). Zwykle wersję z serwera przynosi zdarzenie albo `chat.syncMessages`, ale
  /// najnowsza strona (pokój bez stanu albo pobrany od nowa) pomija starsze wiadomości i
  /// odpowiedzi w wątkach, a znaczniki zaczynają się za nią. Błąd sprawdzenia zostawia
  /// stan nieudanej.
  Future<void> _recheckFailed(String rid) async {
    for (final local in await store.failedMessages(rid)) {
      final Message? existing;
      try {
        existing = await rest.message(local.id);
      } on RcException {
        continue;
      }
      if (existing != null &&
          existing.rid == rid &&
          existing.author.id == local.author.id) {
        await store.upsertMessages([existing], fromHistory: true);
      }
    }
  }

  /// Przechodzi strony `chat.syncMessages` od znacznika [from] z zakładką, ale nie wcześniej niż
  /// od progu [floor]. Null, gdy przeszło wszystkie; w przeciwnym razie próg na przyszłość: stron
  /// było więcej niż [SyncConfig.maxSyncPages] albo strona nie zrobiła postępu.
  ///
  /// Kursor `next` już zachodzi na poprzednią stronę (robi to [RcRestApi]), a powtórki znoszą się
  /// przy zapisie po `_id`. Grupę o jednym czasie większą niż strona [RcRestApi] oddaje w całości.
  /// Gdyby jednak `next` wrócił równy kursorowi żądania, dalej się nie da: to samo co zbyt duża
  /// luka, więc pętla nie stoi w miejscu.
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
  /// `_updatedAt` na tej stronie, a dolna granica osi to najstarsza wiadomość strony.
  /// Odpowiedzi w wątkach bez okna są zapominane: strona ich nie zawiera, a znaczniki zaczną
  /// się za nimi, więc ich zmiany mogłyby przepaść.
  ///
  /// Strona zastępuje swój zakres osi: wiadomości znane przed żądaniem, których na niej nie
  /// ma, a są nowsze niż jej najstarsza, zostały usunięte. Takie wiadomości mogły przyjść
  /// zdarzeniem, gdy pokój nie miał jeszcze stanu synchronizacji. Starsze niż strona zostają
  /// w bazie poza osią; ich zakres sprawdzi [loadOlder]. Wiadomości, które przyszły w trakcie
  /// żądania, zostają.
  Future<int?> _loadLatest(String rid) async {
    final known = await store.sentTimelineTimes(rid);
    final page = await rest.history(rid, count: config.historyPageSize);
    await store.upsertMessages(page.messages, fromHistory: true);
    _raiseSeen(rid, _latest(known.values, page.messages));
    final hasOlder = page.older != null && page.messages.isNotEmpty;
    final low = hasOlder ? _oldest(page.messages) : null;
    await _forgetSent(rid, _missing(known, page.messages, above: low));
    await store.forgetWindowlessReplies(
      rid,
      openThreads: {
        for (final MapEntry(key: threadId, value: thread)
            in _openThreads.entries)
          if (thread.rid == rid) threadId,
      },
    );
    int? newest;
    for (final message in page.messages) {
      final time = (message.updatedAt ?? message.ts).millisecondsSinceEpoch;
      if (newest == null || time > newest) {
        newest = time;
      }
    }
    await store.setMainLow(rid, low);
    await store.saveRoomSync(rid, (
      updatedCursor: newest,
      deletedCursor: newest,
      olderCursor: page.older,
      hasOlder: hasOlder,
    ));
    await _recheckFailed(rid);
    return newest;
  }

  static Bound _oldest(List<Message> messages) =>
      messages.map(boundOf).reduce((a, b) => compareBounds(a, b) <= 0 ? a : b);

  static Bound _newest(List<Message> messages) =>
      messages.map(boundOf).reduce((a, b) => compareBounds(a, b) >= 0 ? a : b);

  /// Znane wiadomości z zakresu strony, których na niej nie ma: położenie (`ts`, `_id`) ostro
  /// między [above] a [below] (null: bez ograniczenia z tej strony). Na samych granicach leżą
  /// wiadomości z sąsiednich stron, więc granice nie należą do zakresu.
  static List<String> _missing(
    Map<String, int> known,
    List<Message> page, {
    Bound? above,
    Bound? below,
  }) {
    final onPage = {for (final m in page) m.id};
    return [
      for (final MapEntry(key: id, value: ts) in known.entries)
        if (!onPage.contains(id) &&
            (above == null || compareBounds((ts: ts, id: id), above) > 0) &&
            (below == null || compareBounds((ts: ts, id: id), below) < 0))
          id,
    ];
  }

  /// Najpóźniejszy z czasów [known] i `ts` wiadomości [page].
  static int? _latest(Iterable<int> known, List<Message> page) {
    int? latest;
    for (final ts in [
      ...known,
      for (final m in page) m.ts.millisecondsSinceEpoch,
    ]) {
      if (latest == null || ts > latest) {
        latest = ts;
      }
    }
    return latest;
  }

  void _raiseSeen(String rid, int? ts) {
    final current = _seen[rid];
    if (ts != null && (current == null || ts > current)) {
      _seen[rid] = ts;
    }
  }

  void _raiseFence(String rid, int time) {
    final current = _fences[rid];
    if (current == null || time > current) {
      _fences[rid] = time;
    }
  }

  /// Wersja ze zdarzenia nie nowsza niż płot pokoju, a wiadomości nie ma lokalnie: po pobraniu
  /// pokoju od nowa to znaczy, że została usunięta albo jest starsza niż pobrana strona.
  /// Dotyczy też odpowiedzi w wątkach: pobranie od nowa czyści okna wątków, a otwarte wątki
  /// ładują się ponownie ze strony nowszej niż płot.
  ///
  /// Wersja z tego samego ms co płot jest niejednoznaczna ([_Fenced.tie]).
  ///
  /// Płot po wersji stoi tam, gdzie stanęło stronicowanie zmian, więc nie obejmuje usunięć
  /// z dalszej części luki, które też nie zostawiły znaczników. Dlatego wiadomość, której nie
  /// ma lokalnie, choć powstała nie później niż najpóźniejsza znana przed najnowszą stroną albo
  /// na niej ([_seen]), jest podejrzana: wiadomość osi byłaby na tej stronie, a odpowiedź
  /// w oknie wątku w tym oknie. Rozstrzyga serwer ([_Fenced.check]). Odpowiedź w wątku bez
  /// okna i tak nie jest widoczna, a otwarcie wątku pobierze ją od nowa, więc starsza od [_seen]
  /// jest pomijana. Starsza niż dolna granica osi albo okna nie kosztuje zapytania, bo pominie
  /// ją zapis. Nowe wiadomości mają późniejszy `ts`, więc też nie kosztują zapytania. Tak samo
  /// po najnowszej stronie pokoju bez stanu albo wątku bez okna: ta zapomina wiadomości
  /// usunięte bez znacznika.
  Future<_Fenced> _fenced(Message message) async {
    final rid = message.rid;
    final fence = _fences[rid];
    final time = (message.updatedAt ?? message.ts).millisecondsSinceEpoch;
    final byVersion = fence != null && time <= fence;
    final seen = _seen[rid];
    final ts = message.ts.millisecondsSinceEpoch;
    final bySeen = seen != null && ts <= seen;
    if ((!byVersion && !bySeen) || await store.messageRow(message.id) != null) {
      return _Fenced.no;
    }
    if (byVersion) {
      return time < fence ? _Fenced.yes : _Fenced.tie;
    }
    final threadId = message.threadId;
    final Bound? low;
    if (threadId == null || message.showInChannel) {
      low = await store.mainLow(rid);
    } else {
      low = (await store.threadWindow(rid, threadId)).low;
      if (low == null) {
        // Ten sam ms: równie dobrze nowa odpowiedź (np. w trakcie otwierania wątku).
        return seen != null && ts < seen ? _Fenced.yes : _Fenced.check;
      }
    }
    if (low != null && compareBounds(boundOf(message), low) < 0) {
      return _Fenced.no;
    }
    return _Fenced.check;
  }

  // --- Pokoje otwarte ---

  Future<void> openRoom(String rid) async {
    // Opuszczony pokój (ARC-09) jest tylko w bazie: bez zdarzeń i żądań do serwera.
    if (!_openCounts.containsKey(rid) && await store.isLeftRoom(rid)) return;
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

  /// Starsza strona osi. Strona zastępuje swój zakres: znane wiadomości między jej najstarszą
  /// a dotychczasową granicą osi, których na niej nie ma, zostały usunięte. Po końcu historii
  /// z serwera kolejne strony odsłaniają lokalne archiwum.
  Future<bool> loadOlder(String rid) async {
    var more = false;
    await track(
      () => _locked(_roomKey(rid), () async {
        final state = await store.roomSync(rid);
        if (state == null && await store.isLeftRoom(rid)) {
          more = await store.loadOlderArchived(rid);
          return;
        }
        if (state == null) {
          await _loadLatest(rid);
          more =
              ((await store.roomSync(rid))?.hasOlder ?? false) ||
              await store.hasOlderArchived(rid);
          return;
        }
        final older = state.olderCursor;
        if (!state.hasOlder || older == null) {
          more = await store.loadOlderArchived(rid);
          return;
        }
        final low = await store.mainLow(rid);
        // Strona zastępuje tylko zakres pod granicą osi.
        final known = await store.sentTimelineTimes(rid, notAfter: low);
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
        final pageLow = page.messages.isEmpty ? null : _oldest(page.messages);
        await _forgetSent(
          rid,
          _missing(
            known,
            page.messages,
            above: more ? pageLow : null,
            below: low,
          ),
        );
        await store.setMainLow(rid, more ? pageLow : null);
        await store.saveRoomSync(rid, (
          updatedCursor: state.updatedCursor,
          deletedCursor: state.deletedCursor,
          olderCursor: more ? page.older : null,
          hasOlder: more,
        ));
        more = more || await store.hasOlderArchived(rid);
      }),
    );
    return more;
  }

  /// Pobiera najnowszą stronę pokoju, gdy nie ma on jeszcze stanu synchronizacji (jak
  /// pierwsze otwarcie; niczego nie oznacza jako przeczytane). Archiwum zaczyna od niej
  /// pobieranie starszej historii.
  Future<void> ensureRoomState(String rid) => track(
    () => _locked(_roomKey(rid), () async {
      if (await store.roomSync(rid) == null && !await store.isLeftRoom(rid)) {
        await _loadLatest(rid);
      }
    }),
  );

  /// Czy pokój dostaje zdarzenia na żywo (otwarty i uzupełniony w tym połączeniu).
  bool isLive(String rid) => _liveRooms.contains(rid);

  /// Jedna strona usunięć pokoju (`chat.syncMessages`) od jego znacznika usunięć albo od
  /// [cursor] poprzedniej strony, bez obserwowania pokoju: zdarzenie `deleteMessage`
  /// dociera tylko z pokoi obserwowanych. Przesuwa znacznik usunięć pokoju. Zwraca kursor
  /// następnej strony albo null, gdy to ostatnia (albo pokój nie ma stanu synchronizacji).
  Future<String?> checkDeleted(String rid, {String? cursor}) => track(() async {
    String? next;
    await _locked(_roomKey(rid), () async {
      final state = await store.roomSync(rid);
      final from = state?.deletedCursor ?? state?.updatedCursor;
      if (state == null || from == null) return;
      final start = cursor ?? '${from - config.overlap.inMilliseconds}';
      final page = await rest.deletedMessages(
        rid,
        cursor: start,
        count: config.syncPageSize,
      );
      await store.tombstone(
        rid,
        page.deleted.map((d) => d.id),
        deletedAt: {for (final d in page.deleted) d.id: d.deletedAt},
      );
      var newest = from;
      for (final deleted in page.deleted) {
        newest = max(newest, deleted.deletedAt.millisecondsSinceEpoch);
      }
      if (newest > from) {
        await store.saveRoomSync(rid, (
          updatedCursor: state.updatedCursor,
          deletedCursor: newest,
          olderCursor: state.olderCursor,
          hasOlder: state.hasOlder,
        ));
      }
      if (page.next case final more? when more != start) next = more;
    });
    return next;
  });

  // --- Okna skoku do wiadomości ---

  /// Otwiera okno wokół wiadomości ([MessageWindow]). Pokój bez stanu synchronizacji najpierw
  /// dostaje najnowszą stronę, żeby oś miała granicę, z którą okno może się połączyć.
  Future<void> openWindow(WindowState window) => track(
    () => _locked(_roomKey(window.rid), () async {
      final rid = window.rid;
      final left = await store.isLeftRoom(rid);
      if (await store.roomSync(rid) == null && !left) {
        await _loadLatest(rid);
      }
      final local = await store.message(window.targetId);
      final low = await store.mainLow(rid);
      final onTimeline =
          local != null &&
          local.rid == rid &&
          (local.threadId == null || local.showInChannel);
      if (onTimeline &&
          (local.delivery != DeliveryStatus.sent ||
              low == null ||
              compareBounds(boundOf(local), low) >= 0)) {
        // Wiadomość archiwum pod granicą osi: oś odsłania archiwum do niej.
        if (low == null) await store.revealArchived(rid, boundOf(local));
        window.joined = true;
        return;
      }
      if (onTimeline && local.archivedAt != null) {
        // Serwer jej nie ma, a oś jeszcze nie sięga archiwum: okno z lokalnej bazy.
        window.local = true;
        await _fillLocalWindow(window, boundOf(local), boundOf(local));
        return;
      }
      if (left) {
        throw RcApiException(
          'Wiadomości ${window.targetId} nie ma w opuszczonym pokoju',
          code: 'error-message-not-found',
        );
      }
      await _fillWindow(window);
      _windows.add(window);
    }),
  );

  /// Okno z lokalnej bazy wokół wiadomości archiwum: po pół strony od [low] w dół i od
  /// [high] w górę. Wołać pod blokadą pokoju.
  Future<void> _fillLocalWindow(
    WindowState window,
    Bound low,
    Bound high,
  ) async {
    final half = max<int>(1, config.historyPageSize ~/ 2);
    final older = await store.localTimelineBounds(
      window.rid,
      from: low,
      older: true,
      count: half,
    );
    final newer = await store.localTimelineBounds(
      window.rid,
      from: high,
      older: false,
      count: half,
      before: await store.mainLow(window.rid),
    );
    window
      ..low = older.bounds.isEmpty ? low : older.bounds.last
      ..high = newer.bounds.isEmpty ? high : newer.bounds.last
      ..hasOlder = older.more
      ..hasNewer = newer.more;
  }

  /// Zamknięte okno nie jest już odświeżane.
  void closeWindow(WindowState window) => _windows.remove(window);

  /// Okna pokoju oznaczone po pobraniu pokoju od nowa: pobiera ich zakres jeszcze raz (zmiany
  /// i usunięcia z luki). Wiadomość, wokół której otwarto okno, zniknęła: okno łączy się z
  /// osią. Wołać pod blokadą pokoju.
  Future<void> _refreshStaleWindows(String rid) async {
    for (final window in _windows.toList()) {
      if (window.rid != rid || !window.stale) continue;
      if (window.joined) {
        window.stale = false;
        continue;
      }
      try {
        await _fillWindow(window);
      } on RcApiException catch (error) {
        // `rooms.history` z `aroundId` usuniętej wiadomości: 404.
        if (error.statusCode != 404 &&
            error.code != 'error-message-not-found') {
          rethrow;
        }
        window.joined = true;
      }
      window.stale = false;
    }
  }

  /// Strona wokół wiadomości okna; zastępuje swój zakres. Wołać pod blokadą pokoju.
  Future<void> _fillWindow(WindowState window) async {
    final rid = window.rid;
    final known = await store.sentTimelineTimes(rid);
    final page = await rest.history(
      rid,
      count: config.historyPageSize,
      aroundId: window.targetId,
    );
    if (page.messages.isEmpty) {
      throw RcApiException(
        'Wiadomości ${window.targetId} nie ma w pokoju',
        code: 'error-message-not-found',
      );
    }
    await store.upsertMessages(page.messages, fromHistory: true);
    window
      ..low = _oldest(page.messages)
      ..high = _newest(page.messages)
      ..older = page.older
      ..newer = page.newer
      ..hasOlder = page.older != null
      ..hasNewer = page.newer != null;
    await _forgetSent(
      rid,
      _missing(known, page.messages, above: window.low, below: window.high),
    );
    await _joinWindow(window);
  }

  /// Łączy okno z osią, gdy jego nowszy koniec do niej sięga: oś dostaje granicę i kursor
  /// starszego końca okna. Wołać pod blokadą pokoju.
  Future<void> _joinWindow(WindowState window) async {
    if (window.joined) {
      return;
    }
    final rid = window.rid;
    final state = await store.roomSync(rid);
    final mainLow = await store.mainLow(rid);
    final low = window.low!;
    if (state != null &&
        mainLow != null &&
        window.hasNewer &&
        compareBounds(window.high!, mainLow) < 0) {
      return;
    }
    if (state != null && mainLow != null && compareBounds(low, mainLow) < 0) {
      await store.setMainLow(rid, window.hasOlder ? low : null);
      await store.saveRoomSync(rid, (
        updatedCursor: state.updatedCursor,
        deletedCursor: state.deletedCursor,
        olderCursor: window.hasOlder ? window.older : null,
        hasOlder: window.hasOlder,
      ));
    }
    window.joined = true;
  }

  /// Starsza strona okna; zastępuje swój zakres jak [loadOlder].
  Future<bool> loadWindowOlder(WindowState window) async {
    var more = false;
    await track(
      () => _locked(_roomKey(window.rid), () async {
        if (window.local) {
          if (window.hasOlder) {
            await _fillLocalWindow(window, window.low!, window.high!);
          }
          more = window.hasOlder;
          return;
        }
        final older = window.older;
        if (window.joined || !window.hasOlder || older == null) {
          return;
        }
        final known = await store.sentTimelineTimes(
          window.rid,
          notAfter: window.low,
        );
        final page = await rest.history(
          window.rid,
          count: config.historyPageSize,
          older: older,
        );
        await store.upsertMessages(page.messages, fromHistory: true);
        more =
            page.older != null &&
            page.older != older &&
            page.messages.isNotEmpty;
        final low = window.low!;
        final pageLow = page.messages.isEmpty ? low : _oldest(page.messages);
        await _forgetSent(
          window.rid,
          _missing(
            known,
            page.messages,
            above: more ? pageLow : null,
            below: low,
          ),
        );
        if (compareBounds(pageLow, low) < 0) {
          window.low = pageLow;
        }
        window
          ..older = more ? page.older : null
          ..hasOlder = more;
        await _joinWindow(window);
      }),
    );
    return more && !window.joined;
  }

  /// Nowsza strona okna. Gdy dojdzie do osi pokoju (albo do najnowszej wiadomości), okno
  /// łączy się z osią.
  Future<bool> loadWindowNewer(WindowState window) async {
    await track(
      () => _locked(_roomKey(window.rid), () async {
        if (window.local) {
          if (window.hasNewer) {
            await _fillLocalWindow(window, window.low!, window.high!);
          }
          return;
        }
        final newer = window.newer;
        if (window.joined || !window.hasNewer || newer == null) {
          return;
        }
        final known = await store.sentTimelineTimes(window.rid);
        final page = await rest.history(
          window.rid,
          count: config.historyPageSize,
          newer: newer,
        );
        await store.upsertMessages(page.messages, fromHistory: true);
        final more =
            page.newer != null &&
            page.newer != newer &&
            page.messages.isNotEmpty;
        final high = window.high!;
        final pageHigh = page.messages.isEmpty ? high : _newest(page.messages);
        await _forgetSent(
          window.rid,
          _missing(
            known,
            page.messages,
            above: high,
            below: more ? pageHigh : null,
          ),
        );
        if (compareBounds(pageHigh, high) > 0) {
          window.high = pageHigh;
        }
        window
          ..newer = more ? page.newer : null
          ..hasNewer = more;
        await _joinWindow(window);
      }),
    );
    return window.hasNewer && !window.joined;
  }

  // --- Wątki ---

  /// Otwiera pokój wątku i uzupełnia wątek (w trakcie połączenia od razu, inaczej przy
  /// wejściu w `connected`).
  Future<void> openThread(String rid, String threadId) async {
    final open = _openThreads[threadId];
    _openThreads[threadId] = (rid: rid, count: (open?.count ?? 0) + 1);
    if (open != null) {
      return;
    }
    await openRoom(rid);
    if (!isConnected || !_openThreads.containsKey(threadId)) {
      return;
    }
    final epoch = _epoch;
    try {
      await track(
        () => _locked(_roomKey(rid), () => _syncThread(rid, threadId, epoch)),
      );
    } on Object catch (error, stackTrace) {
      _failed(epoch, error, stackTrace);
    }
  }

  Future<void> closeThread(String rid, String threadId) async {
    final open = _openThreads[threadId];
    if (open == null) {
      return;
    }
    if (open.count > 1) {
      _openThreads[threadId] = (rid: open.rid, count: open.count - 1);
      return;
    }
    _openThreads.remove(threadId);
    _liveThreads.remove(threadId);
    await closeRoom(open.rid);
  }

  /// Uzupełnia wątek; wołać pod blokadą pokoju. Bez okna pobiera najnowsze odpowiedzi,
  /// z oknem zmiany od znacznika (`chat.syncThreadMessages`, bez stron).
  Future<void> _syncThread(
    String rid,
    String threadId,
    int epoch, {
    bool force = false,
  }) async {
    if (!force && _liveThreads.contains(threadId) && epoch == _epoch) {
      return;
    }
    // Opuszczony pokój (ARC-09): wątek tylko z bazy, serwer i tak by odmówił.
    if (await store.isLeftRoom(rid)) return;
    final window = await store.threadWindow(rid, threadId);
    final low = window.low;
    final cursor = window.cursor;
    final parent = await _ensureParent(threadId);
    if (parent == null && await store.hasArchivedReplies(rid, threadId)) {
      // Serwer nie zna wiadomości początkowej, a odpowiedzi zachowało archiwum: serwer
      // odmówiłby ich listy, więc wątek jest tylko lokalny.
      await store.saveThreadWindow(rid, threadId, (low: firstBound, cursor: 0));
    } else if (parent?.archivedAt case final archivedAt?) {
      // Wątek z archiwum: serwer go nie zna, odpowiedzi są tylko lokalnie.
      await store.saveThreadWindow(rid, threadId, (
        low: firstBound,
        cursor: archivedAt.millisecondsSinceEpoch,
      ));
    } else if (low == null || cursor == null) {
      await _loadThreadLatest(rid, threadId);
    } else {
      await _applyThreadChanges(rid, threadId, low, cursor);
    }
    if (epoch == _epoch && isConnected && _openThreads[threadId]?.rid == rid) {
      _liveThreads.add(threadId);
    }
  }

  /// Wiadomość początkowa wątku, gdy nie ma jej w bazie (np. starsza niż pobrana oś pokoju).
  /// Zapis poza osią: oś pokaże ją dopiero, gdy dojdzie do niej historia.
  Future<Message?> _ensureParent(String threadId) async {
    final local = await store.message(threadId);
    if (local != null) {
      return local;
    }
    final parent = await rest.message(threadId);
    if (parent != null) {
      await store.upsertMessages([parent], fromHistory: true);
    }
    return parent;
  }

  /// Najnowsze odpowiedzi. Strona zastępuje swój zakres: znane odpowiedzi nowsze niż jej
  /// najstarsza, których na niej nie ma, zostały usunięte. Odpowiedź, która przyszła na żywo
  /// przed otwarciem wątku, jest na stronie albo nowsza od niej, więc nie robi luki.
  Future<void> _loadThreadLatest(String rid, String threadId) async {
    final parent = await _ensureParent(threadId);
    final known = await store.sentReplyTimes(rid, threadId);
    final count = config.threadPageSize;
    final page = await rest.threadMessages(threadId, count: count);
    final replies = [
      for (final m in page.messages)
        if (m.rid == rid) m,
    ];
    await store.upsertMessages(replies, fromHistory: true);
    _raiseSeen(rid, _latest(known.values, replies));
    final complete =
        page.messages.length < count ||
        (page.total != null && page.messages.length >= page.total!);
    final low = complete || replies.isEmpty ? firstBound : _oldest(replies);
    await _forgetSent(
      rid,
      _missing(known, replies, above: low == firstBound ? null : low),
    );
    var cursor = (parent?.updatedAt ?? parent?.ts)?.millisecondsSinceEpoch;
    for (final reply in replies) {
      final time = (reply.updatedAt ?? reply.ts).millisecondsSinceEpoch;
      if (cursor == null || time > cursor) {
        cursor = time;
      }
    }
    await store.saveThreadWindow(rid, threadId, (
      low: low,
      cursor: cursor ?? 0,
    ));
  }

  Future<void> _applyThreadChanges(
    String rid,
    String threadId,
    Bound low,
    int cursor,
  ) async {
    await _ensureParent(threadId);
    final changes = await rest.threadChanges(
      threadId,
      since: DateTime.fromMillisecondsSinceEpoch(
        cursor - config.overlap.inMilliseconds,
        isUtc: true,
      ),
    );
    final updated = [
      for (final m in changes.updated)
        if (m.rid == rid && m.threadId == threadId) m,
    ];
    await store.upsertMessages(updated);
    await store.tombstone(
      rid,
      changes.removed.map((r) => r.id),
      deletedAt: {
        for (final r in changes.removed)
          if (r.deletedAt case final DateTime at) r.id: at,
      },
    );
    var newest = cursor;
    for (final time in [
      for (final m in updated) (m.updatedAt ?? m.ts).millisecondsSinceEpoch,
      for (final r in changes.removed)
        if (r.deletedAt case final DateTime at) at.millisecondsSinceEpoch,
    ]) {
      if (time > newest) {
        newest = time;
      }
    }
    await store.saveThreadWindow(rid, threadId, (low: low, cursor: newest));
  }

  /// Starsze odpowiedzi. Przesunięcie to liczba znanych odpowiedzi okna minus zakładka.
  /// Strona musi sięgać okna (jej najnowsza nie starsza niż granica okna); jeśli przez
  /// usunięcia na serwerze przesunięcie jest za duże, cofa się o stronę.
  Future<bool> loadOlderReplies(String rid, String threadId) async {
    var more = false;
    await track(
      () => _locked(_roomKey(rid), () async {
        final window = await store.threadWindow(rid, threadId);
        final low = window.low;
        if ((await store.message(threadId))?.archivedAt != null ||
            await store.isLeftRoom(rid)) {
          return;
        }
        if (low == null || window.cursor == null) {
          await _loadThreadLatest(rid, threadId);
          more = (await store.threadWindow(rid, threadId)).low != firstBound;
          return;
        }
        if (low == firstBound) {
          return;
        }
        final known = await store.sentReplyTimes(rid, threadId);
        final inWindow = known.entries
            .where((e) => compareBounds((ts: e.value, id: e.key), low) >= 0)
            .length;
        final count = config.threadPageSize;
        // Przesunięcie liczone z okna jest przybliżone (usunięcia i nowe odpowiedzi na
        // serwerze). Strony idą w jedną stronę krokiem mniejszym od strony, aż strona
        // obejmie granicę okna: kolejne strony zachodzą na siebie, więc nic nie przepada.
        final step = max<int>(1, count - max<int>(1, config.threadPageOverlap));
        var offset = max<int>(0, inWindow - config.threadPageOverlap);
        int? direction;
        MessagePage page;
        while (true) {
          page = await rest.threadMessages(
            threadId,
            count: count,
            offset: offset,
          );
          final messages = page.messages;
          final total = page.total;
          final short =
              messages.length < count ||
              (total != null && offset + messages.length >= total);
          final int move;
          if (messages.isEmpty || compareBounds(_newest(messages), low) < 0) {
            move = offset == 0 ? 0 : -1;
          } else if (!short && compareBounds(_oldest(messages), low) >= 0) {
            move = 1;
          } else {
            move = 0;
          }
          if (move == 0 || (direction != null && move != direction)) {
            break;
          }
          direction = move;
          offset = max<int>(0, offset + move * step);
        }
        final replies = [
          for (final m in page.messages)
            if (m.rid == rid) m,
        ];
        await store.upsertMessages(replies, fromHistory: true);
        final complete =
            page.messages.length < count ||
            (page.total != null &&
                offset + page.messages.length >= page.total!);
        final pageLow = replies.isEmpty ? low : _oldest(replies);
        final newLow = complete
            ? firstBound
            : (compareBounds(pageLow, low) < 0 ? pageLow : low);
        await _forgetSent(
          rid,
          _missing(
            known,
            replies,
            above: complete ? null : newLow,
            // Strona zastępuje cały swój zakres, także część zachodzącą na okno; strona od
            // najnowszej odpowiedzi zastępuje wszystko nad sobą.
            below: offset == 0
                ? null
                : (replies.isNotEmpty &&
                          compareBounds(_newest(replies), low) > 0
                      ? _newest(replies)
                      : low),
          ),
        );
        await store.saveThreadWindow(rid, threadId, (
          low: newLow,
          cursor: window.cursor,
        ));
        more = newLow != firstBound;
      }),
    );
    return more;
  }
}

/// [check]: wiadomość sprzed najnowszej strony pokoju albo wątku, której nie ma lokalnie.
enum _Fenced { no, yes, tie, check }

/// Stan okna skoku do wiadomości (granice `ts` i kursory stron), tylko w pamięci.
class WindowState {
  WindowState(this.rid, this.targetId);

  final String rid;
  final String targetId;
  Bound? low;
  Bound? high;
  String? older;
  String? newer;
  bool hasOlder = false;
  bool hasNewer = false;
  bool joined = false;

  /// Pokój pobrano od nowa: zakres okna trzeba pobrać jeszcze raz.
  bool stale = false;

  /// Okno wokół wiadomości archiwum, której serwer już nie ma: strony pochodzą z lokalnej
  /// bazy, a okno nie łączy się z osią (między archiwum a osią mogą być niepobrane
  /// wiadomości z serwera).
  bool local = false;
}
