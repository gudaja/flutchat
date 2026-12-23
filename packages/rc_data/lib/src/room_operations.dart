import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Zmiany subskrypcji widoczne od razu, zanim serwer je potwierdzi (zadanie f4-pokoje).
///
/// Baza dostaje zmianę dopiero po odpowiedzi serwera; do tego czasu listy pokoi nakładają ją
/// w pamięci ([apply]). Błąd serwera usuwa zmianę z nakładki i nic nie trzeba przywracać w
/// bazie, więc zdarzenie z serwera, które przyszło w trakcie, nie zostaje nadpisane.
///
/// Operacje na jednym pokoju idą po kolei (serwer dostaje je w kolejności kliknięć).
class SubscriptionOverlay {
  SubscriptionOverlay(this._store, this._engine, this._rest);

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final _patches = <String, List<_Patch>>{};
  final _queues = <String, Future<void>>{};
  final _changes = StreamController<void>.broadcast(sync: true);

  /// Każda zmiana nakładki.
  Stream<void> get changes => _changes.stream;

  bool get isEmpty => _patches.isEmpty;

  /// Subskrypcja z nałożonymi zmianami w kolejności ich dodania.
  Subscription apply(Subscription subscription) {
    final patches = _patches[subscription.rid];
    if (patches == null) return subscription;
    var result = subscription;
    for (final patch in patches) {
      result = patch.change(result);
    }
    return result;
  }

  /// Pozycja listy z nałożonymi zmianami.
  RoomEntry applyEntry(RoomEntry entry) {
    final patched = apply(entry.subscription);
    return identical(patched, entry.subscription)
        ? entry
        : entry.copyWith(subscription: patched);
  }

  /// Pokazuje [change] od razu, wykonuje [action] na serwerze (po poprzednich operacjach na
  /// tym pokoju), potem [confirm] w bazie i zdejmuje zmianę z nakładki. Po błędzie zmiana
  /// znika, a błąd leci dalej.
  ///
  /// Domyślne [confirm] pobiera subskrypcję z serwera (`subscriptions.getOne`) i zapisuje ją
  /// jak zdarzenie, czyli tylko gdy nie jest starsza od zapisanej. Zdarzenia tej i
  /// poprzednich operacji mogą być jeszcze w drodze: zapis samej [change] (albo brak zapisu,
  /// gdy w międzyczasie przyszło inne zdarzenie) pokazałby na chwilę stan sprzed operacji,
  /// np. nieprzeczytany wracałby po „przeczytany”. Wersja z serwera ma czas późniejszy niż
  /// te zdarzenia, więc po niej już nic nie mignie, a nowsza zmiana z innego urządzenia i tak
  /// wygrywa. Gdy pobranie się nie uda, [change] trafia do bazy tylko wtedy, gdy od początku
  /// operacji nie przyszła nowsza wersja subskrypcji.
  ///
  /// Z [whenOffline] bez połączenia zmiana czeka widoczna na połączenie i dopiero wtedy idzie
  /// na serwer (zostaje tylko w pamięci, do zamknięcia konta).
  Future<void> run(
    String rid,
    Subscription Function(Subscription) change,
    Future<void> Function() action, {
    Future<void> Function()? confirm,
    bool whenOffline = false,
  }) {
    final patch = _Patch(change);
    (_patches[rid] ??= []).add(patch);
    _notify();
    final previous = _queues[rid] ?? Future<void>.value();
    final result = _engine.track(() async {
      await previous.catchError((Object _) {});
      try {
        if (whenOffline) await _engine.whenConnected();
        final before = await _store.subscriptionFor(rid);
        await action();
        if (confirm != null) {
          await confirm();
        } else if (!await _confirmFromServer(rid) && before != null) {
          await _store.patchSubscription(
            rid,
            change,
            onlyIfUpdatedAt: (updatedAt: before.updatedAt),
          );
        }
        // Bez tego lista na chwilę pokazałaby poprzedni wynik zapytania bez zmiany.
        await _store.settle();
      } finally {
        _remove(rid, patch);
      }
    });
    final done = result.then<void>((_) {}, onError: (Object _) {});
    _queues[rid] = done;
    unawaited(
      done.whenComplete(() {
        if (identical(_queues[rid], done)) _queues.remove(rid);
      }),
    );
    return result;
  }

  /// Zapisuje subskrypcję pobraną z serwera; false, gdy się nie udało.
  Future<bool> _confirmFromServer(String rid) async {
    final Subscription? fresh;
    try {
      fresh = await _rest.subscription(rid);
    } on RcException {
      return false;
    }
    if (fresh == null) return false;
    await _store.upsertSubscription(fresh);
    return true;
  }

  void _remove(String rid, _Patch patch) {
    final patches = _patches[rid];
    if (patches == null || !patches.remove(patch)) return;
    if (patches.isEmpty) _patches.remove(rid);
    _notify();
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// Zapomina zmiany (po usunięciu danych konta).
  void forget() {
    _patches.clear();
    _notify();
  }

  Future<void> close() => _changes.close();
}

final class _Patch {
  _Patch(this.change);

  final Subscription Function(Subscription) change;
}

/// Lista z bazy z nałożonymi zmianami: emituje po każdej zmianie bazy i nakładki.
Stream<List<RoomEntry>> overlaidEntries(
  Stream<List<RoomEntry>> source,
  SubscriptionOverlay overlay,
) {
  late final StreamController<List<RoomEntry>> controller;
  StreamSubscription<List<RoomEntry>>? entries;
  StreamSubscription<void>? changes;
  List<RoomEntry>? last;
  void emit() {
    final current = last;
    if (current == null || controller.isClosed) return;
    controller.add([for (final entry in current) overlay.applyEntry(entry)]);
  }

  controller = StreamController<List<RoomEntry>>(
    onListen: () {
      changes = overlay.changes.listen((_) => emit());
      entries = source.listen(
        (value) {
          last = value;
          emit();
        },
        onError: controller.addError,
        onDone: controller.close,
      );
    },
    onPause: () => entries?.pause(),
    onResume: () => entries?.resume(),
    onCancel: () async {
      await changes?.cancel();
      await entries?.cancel();
    },
  );
  return controller.stream;
}

/// [RoomOperations] na REST z lokalną bazą.
class SyncedRoomOperations implements RoomOperations {
  SyncedRoomOperations({
    required this._store,
    required this._engine,
    required this._rest,
    required this._overlay,
    required this._ready,
  });

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final SubscriptionOverlay _overlay;
  final Future<void> _ready;

  /// Ponowienie listy pokoi po zmianie członkostwa; błąd nie przerywa operacji, bo zmiana
  /// i tak przyjdzie zdarzeniem albo przy następnej synchronizacji.
  Future<void> _refreshList() async {
    try {
      await _engine.refreshRoomList();
    } on RcException {
      // Lista uzupełni się później.
    }
  }

  /// Typ pokoju: z bazy, a gdy pokoju tam nie ma, z serwera.
  Future<RoomType> _type(String rid) async {
    final local = await _store.subscriptionFor(rid);
    if (local != null && local.subscription.type != RoomType.unknown) {
      return local.subscription.type;
    }
    final room = await _store.room(rid);
    if (room != null && room.type != RoomType.unknown) return room.type;
    return (await _rest.room(rid)).type;
  }

  @override
  Future<void> reopen(String rid) => guard(() async {
    await _ready;
    await _overlay.run(
      rid,
      (s) => s.copyWith(open: true),
      () => _rest.openRoom(rid),
    );
  });

  @override
  Future<void> leave(String rid, {bool forgetHistory = false}) =>
      guard(() async {
        await _ready;
        await _overlay.run(
          rid,
          (s) => s.copyWith(open: false),
          () => _rest.leaveRoom(rid),
          confirm: () async {
            if (forgetHistory) {
              // Także historia zostawiona już po zdarzeniu z serwera (ARC-09).
              await _store.forgetRoom(rid);
              return;
            }
            final local = await _store.subscriptionFor(rid);
            if (local != null) {
              await _store.removeSubscription(local.subscription.id, rid: rid);
            }
          },
        );
      });

  @override
  Future<void> join(String rid, {String? joinCode}) => guard(() async {
    await _ready;
    await _rest.joinRoom(rid, joinCode: joinCode);
    await _refreshList();
  });

  @override
  Future<String> create(CreateRoomRequest request) => guard(() async {
    await _ready;
    final room = await _rest.createRoom(request);
    await _store.upsertRoom(room);
    await _refreshList();
    return room.id;
  });

  @override
  Future<bool> nameExists(String name) =>
      guard(() => _rest.roomNameExists(name));

  @override
  Future<Room> fetchRoom(String rid) => guard(() async {
    await _ready;
    final room = await _rest.room(rid);
    if (await _store.hasSubscription(rid)) {
      await _store.upsertRoom(room);
    }
    return room;
  });

  @override
  Future<HistoryPage> previewHistory(
    String rid, {
    String? older,
    int count = 50,
  }) => guard(() => _rest.history(rid, older: older, count: count));

  @override
  Future<void> saveSettings(String rid, RoomSettingsChange change) =>
      guard(() async {
        if (change.isEmpty) return;
        await _ready;
        await _rest.saveRoomSettings(rid, change);
        try {
          await fetchRoom(rid);
        } on RcException {
          // Zmiana pokoju przyjdzie zdarzeniem.
        }
      });

  @override
  Future<MemberPage> members(
    String rid, {
    String filter = '',
    MemberStatusFilter status = MemberStatusFilter.all,
    int offset = 0,
    int count = 50,
  }) => guard(() async {
    await _ready;
    return _rest.roomMembers(
      rid,
      await _type(rid),
      filter: filter,
      statuses: status.statuses,
      offset: offset,
      count: count,
    );
  });

  /// Kody oznaczające, że użytkownik już jest w stanie docelowym.
  static const _alreadyDone = {
    RoomErrorCodes.alreadyOwner,
    RoomErrorCodes.alreadyModerator,
    RoomErrorCodes.alreadyLeader,
    RoomErrorCodes.notOwner,
    RoomErrorCodes.notModerator,
    RoomErrorCodes.notLeader,
  };

  @override
  Future<void> setRole(
    String rid,
    String userId,
    RoomRole role, {
    required bool granted,
  }) => guard(() async {
    await _ready;
    try {
      await _rest.setRoomRole(
        rid,
        await _type(rid),
        userId,
        role,
        granted: granted,
      );
    } on RcApiException catch (error) {
      if (!_alreadyDone.contains(error.code)) rethrow;
    }
  });

  @override
  Future<void> invite(String rid, List<String> userIds) => guard(() async {
    await _ready;
    final type = await _type(rid);
    for (final userId in userIds) {
      await _rest.inviteToRoom(rid, type, userId);
    }
  });

  @override
  Future<void> kick(String rid, String userId) => guard(() async {
    await _ready;
    await _rest.kickFromRoom(rid, await _type(rid), userId);
  });

  @override
  Future<FilePage> files(
    String rid, {
    RoomFileType type = RoomFileType.all,
    String? name,
    int offset = 0,
    int count = 50,
  }) => guard(() async {
    await _ready;
    return _rest.roomFiles(
      rid,
      await _type(rid),
      typeGroup: type.typeGroup,
      name: name,
      offset: offset,
      count: count,
    );
  });

  @override
  Future<RoomNotificationSettings> notificationSettings(String rid) =>
      guard(() async {
        await _ready;
        final local = await _store.subscriptionFor(rid);
        return local == null
            ? const RoomNotificationSettings()
            : RoomNotificationSettings.of(_overlay.apply(local.subscription));
      });

  @override
  Future<void> saveNotifications(
    String rid,
    RoomNotificationSettings settings,
  ) => guard(() async {
    await _ready;
    await _overlay.run(
      rid,
      settings.applyTo,
      () => _rest.saveRoomNotifications(rid, settings),
    );
  });
}
