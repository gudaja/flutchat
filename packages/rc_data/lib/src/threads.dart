import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/repositories.dart';
import 'package:rc_data/src/sync_engine.dart';

/// Strumień wyniku zapytania o pokój [rid]: najpierw stan bieżący, potem po każdej zmianie
/// wiadomości tego pokoju (i po [extra]). Wynik równy poprzedniemu nie jest emitowany.
Stream<T> watchRoomQuery<T>(
  LocalStore store,
  Future<void> ready,
  String rid,
  Future<T> Function() query, {
  Stream<void>? extra,
}) {
  late final StreamController<T> controller;
  final subscriptions = <StreamSubscription<Object?>>[];
  T? last;
  var emitted = false;
  var running = false;
  var dirty = false;

  Future<void> run() async {
    if (running) {
      dirty = true;
      return;
    }
    running = true;
    try {
      await ready;
      do {
        dirty = false;
        final value = await query();
        if (controller.isClosed) {
          return;
        }
        if (!emitted || value != last) {
          emitted = true;
          last = value;
          controller.add(value);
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

  controller = StreamController<T>(
    onListen: () {
      subscriptions.add(
        store.messageChanges.listen((rids) {
          if (rids == null || rids.contains(rid)) {
            unawaited(run());
          }
        }),
      );
      if (extra != null) {
        subscriptions.add(extra.listen((_) => unawaited(run())));
      }
      unawaited(run());
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    },
  );
  return controller.stream;
}

class SyncedThreadRepository implements ThreadRepository {
  SyncedThreadRepository({
    required this._store,
    required this._engine,
    required this._rest,
    required this._session,
    required this._ready,
  });

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final Session _session;
  final Future<void> _ready;

  @override
  Stream<ThreadSnapshot> watchThread(String rid, String threadId) =>
      watchRoomQuery(
        _store,
        _ready,
        rid,
        () => _store.threadSnapshot(rid, threadId),
      );

  @override
  Future<void> openThread(String rid, String threadId) => guard(() async {
    await _ready;
    await _engine.openThread(rid, threadId);
  });

  @override
  Future<void> closeThread(String rid, String threadId) =>
      _engine.closeThread(rid, threadId);

  @override
  Future<bool> loadOlderReplies(String rid, String threadId) => guard(() async {
    await _ready;
    return _engine.loadOlderReplies(rid, threadId);
  });

  @override
  Future<void> markThreadRead(String rid, String threadId) => guard(() async {
    await _rest.readThread(threadId);
    await _store.patchSubscription(
      rid,
      (s) => s.copyWith(
        unreadThreads: [...s.unreadThreads]..remove(threadId),
        unreadThreadMentions: [...s.unreadThreadMentions]..remove(threadId),
        unreadThreadGroupMentions: [...s.unreadThreadGroupMentions]
          ..remove(threadId),
      ),
    );
  });

  @override
  Future<void> setFollowing(String threadId, {required bool following}) =>
      guard(() async {
        await _rest.followThread(threadId, follow: following);
        final me = _session.userId;
        await _store.patchMessage(threadId, (message) {
          final participants = [...message.threadParticipants]..remove(me);
          if (following) {
            participants.add(me);
          }
          return message.copyWith(threadParticipants: participants);
        });
      });
}

class SyncedMessageOperations implements MessageOperations {
  SyncedMessageOperations({
    required this._store,
    required this._engine,
    required this._rest,
    required this._session,
    required this._ready,
  });

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final Session _session;
  final Future<void> _ready;

  @override
  Future<void> setPinned(String messageId, {required bool pinned}) =>
      guard(() async {
        await _rest.pinMessage(messageId, pinned: pinned);
        await _store.patchMessage(
          messageId,
          (message) => message.copyWith(pinned: pinned),
        );
      });

  @override
  Future<void> setStarred(String messageId, {required bool starred}) =>
      guard(() async {
        await _rest.starMessage(messageId, starred: starred);
        final me = _session.userId;
        await _store.patchMessage(messageId, (message) {
          final users = [
            for (final user in message.starred)
              if (user.id != me) user,
          ];
          if (starred) {
            users.add(UserRef(id: me, username: _session.me.username));
          }
          return message.copyWith(starred: users);
        });
      });

  @override
  Future<void> markUnreadFrom(String messageId) => guard(() async {
    await _rest.markUnreadFrom(messageId);
    final message = await _store.message(messageId);
    if (message == null) {
      return;
    }
    // Jak serwer: ostatnio przeczytane tuż przed wiadomością. Liczniki przyjdą zdarzeniem.
    await _store.patchSubscription(
      message.rid,
      (s) => s.copyWith(
        alert: true,
        lastSeen: message.ts.subtract(const Duration(milliseconds: 1)),
      ),
    );
  });

  @override
  Future<void> report(String messageId, String description) =>
      guard(() => _rest.reportMessage(messageId, description));

  @override
  Future<String> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) => guard(() async {
    if (reply != null &&
        reply.isNotEmpty &&
        ((await _store.room(parentRid))?.encrypted ?? false)) {
      // Pierwsza wiadomość dyskusji idzie jawnie (`reply`), więc w pokoju szyfrowanym nie
      // wychodzi wcale: klient web wyłącza to pole, a serwer 9.x odrzuca je tym kodem, ale
      // dopiero po otrzymaniu treści (starszy albo zmieniony serwer może ją zapisać).
      throw const RcApiException(
        'Encrypted discussions must not receive an initial reply.',
        code: 'error-invalid-arguments',
      );
    }
    final room = await _rest.createDiscussion(
      parentRid: parentRid,
      name: name,
      parentMessageId: parentMessageId,
      reply: reply,
      users: users,
    );
    await _store.upsertRoom(room);
    try {
      await _engine.refreshRoomList();
    } on RcException {
      // Subskrypcja dyskusji przyjdzie zdarzeniem albo przy następnej synchronizacji.
    }
    return room.id;
  });

  @override
  Future<Message?> findMessage(String messageId, {bool local = false}) =>
      guard(() async {
        await _ready;
        final found = await _store.message(messageId);
        if (found != null || local) return found;
        return _rest.message(messageId);
      });

  @override
  Future<MessageWindow> openWindow(String rid, String messageId) =>
      guard(() async {
        await _ready;
        final state = WindowState(rid, messageId);
        await _engine.openWindow(state);
        return SyncedMessageWindow(_store, _engine, _ready, state);
      });
}

class SyncedMessageWindow implements MessageWindow {
  SyncedMessageWindow(this._store, this._engine, this._ready, this._state);

  final LocalStore _store;
  final SyncEngine _engine;
  final Future<void> _ready;
  final WindowState _state;
  final _changes = StreamController<void>.broadcast();

  @override
  String get rid => _state.rid;

  @override
  String get targetId => _state.targetId;

  Future<MessageWindowSnapshot> _snapshot() async {
    final state = _state;
    final low = state.low;
    final high = state.high;
    if (state.joined || low == null || high == null) {
      return const MessageWindowSnapshot(
        messages: [],
        hasOlder: false,
        hasNewer: false,
        joined: true,
      );
    }
    return MessageWindowSnapshot(
      messages: [
        for (final row in await _store.windowRows(rid, low, high))
          decodeMessage(row),
      ],
      hasOlder: state.hasOlder,
      hasNewer: state.hasNewer,
      joined: false,
    );
  }

  @override
  Stream<MessageWindowSnapshot> watch() =>
      watchRoomQuery(_store, _ready, rid, _snapshot, extra: _changes.stream);

  void _changed() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  @override
  Future<bool> loadOlder() => guard(() async {
    try {
      return await _engine.loadWindowOlder(_state);
    } finally {
      _changed();
    }
  });

  @override
  Future<bool> loadNewer() => guard(() async {
    try {
      return await _engine.loadWindowNewer(_state);
    } finally {
      _changed();
    }
  });

  @override
  Future<void> close() {
    _engine.closeWindow(_state);
    return _changes.close();
  }
}
