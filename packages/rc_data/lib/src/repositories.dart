import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:rc_data/src/room_operations.dart';
import 'package:rc_data/src/sync_config.dart';
import 'package:rc_data/src/sync_engine.dart';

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
/// [SubscriptionOverlay]); po błędzie serwera lista wraca do stanu z bazy.
class SyncedRoomRepository implements RoomRepository {
  SyncedRoomRepository(this._store, this._engine, this._rest, this._overlay);

  final LocalStore _store;
  final SyncEngine _engine;
  final RcRestApi _rest;
  final SubscriptionOverlay _overlay;

  /// Nic przed pierwszym pobraniem listy z serwera: pusta baza nowego konta to brak danych,
  /// a nie brak pokoi.
  @override
  Stream<List<RoomEntry>> watchRooms() => _store
      .watchRoomListSynced()
      .firstWhere((synced) => synced)
      .asStream()
      .asyncExpand((_) => _rooms());

  /// Ukryte pokoje też, bo nakładka może je właśnie otwierać; filtr po nałożeniu zmian.
  Stream<List<RoomEntry>> _rooms() =>
      overlaidEntries(_store.watchRoomEntries(includeHidden: true), _overlay)
          .map(
            (entries) =>
                entries.where((entry) => entry.subscription.open).toList()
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

  /// Jak serwer (`subscriptions.read` bez wątków): bez alertu, licznika i wzmianek.
  @override
  Future<void> markRead(String rid) => guard(
    () => _overlay.run(
      rid,
      (s) => s.copyWith(
        alert: false,
        unread: 0,
        userMentions: 0,
        groupMentions: 0,
      ),
      () => _rest.markRead(rid),
    ),
  );

  @override
  Future<void> markUnread(String rid) => guard(
    () => _overlay.run(
      rid,
      (s) => s.copyWith(alert: true),
      () => _rest.markUnread(rid),
    ),
  );

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) => guard(
    () => _overlay.run(
      rid,
      (s) => s.copyWith(favorite: favorite),
      () => _rest.setFavorite(rid, favorite: favorite),
    ),
  );

  /// Pokój już ukryty na serwerze (np. z innego urządzenia) to nie błąd.
  @override
  Future<void> hide(String rid) => guard(
    () => _overlay.run(rid, (s) => s.copyWith(open: false), () async {
      try {
        await _rest.hideRoom(rid);
      } on RcApiException catch (error) {
        if (error.code != RoomErrorCodes.alreadyHidden) rethrow;
      }
    }),
  );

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
  }) {
    _engine.onConnected = () => unawaited(_sendWaiting());
  }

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
      if (waiting.any((w) => w.ts < local.ts.millisecondsSinceEpoch)) {
        // Starsza czeka na sieć: ta nie może jej wyprzedzić.
        await _store.changeDelivery(
          id,
          from: DeliveryStatus.pending,
          to: DeliveryStatus.waiting,
        );
        _scheduleRetry();
        return;
      }
      try {
        final sent = await _rest.sendMessage(
          id: id,
          rid: local.rid,
          text: local.text,
          threadId: local.threadId,
          showInChannel: local.showInChannel,
        );
        await _store.upsertMessages([sent]);
      } on RcException catch (error) {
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

  @override
  Future<void> edit(String messageId, String text) => guard(() async {
    await _ready;
    final local = await _sentMessage(messageId);
    final updated = await _rest.updateMessage(
      rid: local.rid,
      id: messageId,
      text: text,
    );
    await _store.upsertMessages([updated]);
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
