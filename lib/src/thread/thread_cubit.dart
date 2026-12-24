import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/left_entry.dart';
import 'package:flutchat/src/room/message_host.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum ThreadStatus {
  loading,
  ready,

  /// Brak wiadomości początkowej (usunięta albo bez dostępu). W opuszczonym pokoju wątek
  /// bez niej jest gotowy: odpowiedzi z bazy.
  unavailable,

  /// Odczyt z bazy się nie udał.
  failed,
}

@immutable
final class ThreadState {
  const ThreadState({
    required this.rules,
    this.status = ThreadStatus.loading,
    this.parent,
    this.items = const [],
    this.history = HistoryStatus.idle,
    this.historyFailure,
    this.typing = const [],
    this.busy = const {},
    this.following = false,
    this.unread = false,
    this.mentioned = false,
    this.useRealName = false,
  });

  final ThreadStatus status;

  /// Wiadomość początkowa wątku (z `tcount`, `tlm`, `replies`).
  final Message? parent;

  /// Odpowiedzi do narysowania, od najnowszej, z separatorami dni i grupowaniem
  /// ([buildTimeline] z `inThread`). Wiadomości początkowej tu nie ma.
  final List<TimelineItem> items;

  /// [HistoryStatus.complete], gdy odpowiedzi pobrano do pierwszej.
  final HistoryStatus history;
  final Failure? historyFailure;

  /// Kto pisze w tym wątku (`TypingChanged` z tym `threadId`).
  final List<String> typing;

  /// Wiadomości, na których trwa operacja.
  final Set<String> busy;

  /// Czy obserwuję wątek (jestem w `replies` wiadomości początkowej).
  final bool following;

  /// Wątek na liście `tunread` subskrypcji.
  final bool unread;

  /// Wątek na liście `tunreadUser` albo `tunreadGroup`.
  final bool mentioned;

  final bool useRealName;
  final RoomRules rules;

  WriteBlock? get writeBlock => rules.writeBlock;

  ThreadState copyWith({
    ThreadStatus? status,
    Message? Function()? parent,
    List<TimelineItem>? items,
    HistoryStatus? history,
    Failure? Function()? historyFailure,
    List<String>? typing,
    Set<String>? busy,
    bool? following,
    bool? unread,
    bool? mentioned,
    bool? useRealName,
    RoomRules? rules,
  }) => ThreadState(
    status: status ?? this.status,
    parent: parent != null ? parent() : this.parent,
    items: items ?? this.items,
    history: history ?? this.history,
    historyFailure: historyFailure != null
        ? historyFailure()
        : this.historyFailure,
    typing: typing ?? this.typing,
    busy: busy ?? this.busy,
    following: following ?? this.following,
    unread: unread ?? this.unread,
    mentioned: mentioned ?? this.mentioned,
    useRealName: useRealName ?? this.useRealName,
    rules: rules ?? this.rules,
  );

  @override
  bool operator ==(Object other) =>
      other is ThreadState &&
      other.status == status &&
      other.parent == parent &&
      listEquals(other.items, items) &&
      other.history == history &&
      other.historyFailure == historyFailure &&
      listEquals(other.typing, typing) &&
      setEquals(other.busy, busy) &&
      other.following == following &&
      other.unread == unread &&
      other.mentioned == mentioned &&
      other.useRealName == useRealName &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(
    status,
    parent,
    Object.hashAll(items),
    history,
    historyFailure,
    Object.hashAll(typing),
    Object.hashAllUnordered(busy),
    following,
    unread,
    mentioned,
    useRealName,
    rules,
  );

  @override
  String toString() =>
      'ThreadState($status, ${items.length} elementów, historia: $history, '
      'obserwuję: $following, nieprzeczytany: $unread, pisze: $typing)';
}

/// Widok jednego wątku: wiadomość początkowa, odpowiedzi (z grupowaniem i separatorami jak
/// oś pokoju), starsze strony, oznaczanie jako przeczytany (te same warunki co pokój),
/// „pisze…” w wątku, obserwowanie i operacje na odpowiedziach.
///
/// Otwiera wątek w [ThreadRepository] przy utworzeniu i zamyka przy [close]. Jest
/// [ComposerTarget]: pole wiadomości wątku to zwykły [ComposerCubit] z tym cubitem (osobny
/// szkic na wątek, odpowiedzi z `tmid`, opcja „pokaż też na kanale”).
class ThreadCubit extends Cubit<ThreadState> implements MessageHost {
  ThreadCubit({
    required AccountRepository account,
    required ThreadRepository threads,
    required RcRealtime realtime,
    required Session session,
    required this.rid,
    required String threadId,
    StateStreamable<Permissions>? permissions,
    this._clock = const SystemRoomClock(),
    this._toLocal = deviceLocalTime,
    this.markReadInterval = const Duration(seconds: 2),
    Stream<List<LeftRoom>>? leftRooms,
  }) : _threadId = threadId,
       _account = account,
       _threads = threads,
       _session = session,
       super(
         ThreadState(
           rules: RoomRules(
             me: session.me,
             permissions: permissions?.state ?? Permissions.unknown,
           ),
         ),
       ) {
    _opening = _open();
    _subscriptions.addAll([
      watchRoomOrLeft(
        account.rooms,
        rid,
        leftRooms,
      ).listen(_onEntry, onError: _onReadError),
      threads
          .watchThread(rid, threadId)
          .listen(_onSnapshot, onError: _onReadError),
      account.watchSettings().listen(_onSettings, onError: (Object _) {}),
      realtime.events.listen(_onEvent),
      realtime.statusChanges.listen(_onStatus),
      if (permissions != null) permissions.stream.listen(_onPermissions),
    ]);
  }

  @override
  final String rid;
  final String _threadId;

  @override
  String get threadId => _threadId;

  @override
  RoomRules get rules => state.rules;

  /// Najkrótszy odstęp między kolejnymi oznaczeniami wątku jako przeczytanego.
  final Duration markReadInterval;

  final AccountRepository _account;
  final ThreadRepository _threads;
  final Session _session;
  final RoomClock _clock;
  final LocalTime _toLocal;
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _failures = StreamController<RoomActionFailure>.broadcast();

  /// Czy wątek otworzył się w repozytorium (wtedy [close] go zamyka).
  late final Future<bool> _opening;
  bool _closing = false;

  ThreadSnapshot? _snapshot;
  List<Message> _replies = const [];
  bool _entryLoaded = false;
  bool _failed = false;
  ServerSettings _settings = const ServerSettings({});

  RoomVisibility _visibility = (
    onTop: false,
    appActive: false,
    atBottom: false,
  );
  DateTime? _lastMarkRead;
  Timer? _markReadTimer;
  bool _markingRead = false;
  bool _markReadAgain = false;

  /// Nieudane operacje na wiadomościach, do pokazania jako komunikat.
  Stream<RoomActionFailure> get failures => _failures.stream;

  final _followFailures = StreamController<Failure>.broadcast();

  /// Nieudane [setFollowing].
  Stream<Failure> get followFailures => _followFailures.stream;

  Me get _me => _session.me;

  @override
  WriteBlock? get writeBlock => state.writeBlock;

  @override
  Stream<WriteBlock?> get writeBlockChanges =>
      stream.map((state) => state.writeBlock);

  Future<bool> _open() async {
    try {
      await _threads.openThread(rid, threadId);
      return true;
    } on RcException catch (error) {
      debugPrint('Otwarcie wątku: ${error.runtimeType}');
      return false;
    }
  }

  // --- Dane wejściowe -------------------------------------------------------

  /// Opuszczony pokój (ARC-09): wątek tylko do czytania, bez oznaczania jako przeczytany.
  void _onEntry(RoomOrLeft value) {
    final (:entry, :leftAt, :fromFile) = value;
    final member = leftAt == null ? entry : null;
    _entryLoaded = true;
    emit(
      state.copyWith(
        rules: state.rules.copyWithEntry(
          entry,
          leftAt: leftAt,
          leftFromFile: fromFile,
        ),
        unread: member?.isThreadUnread(threadId) ?? false,
        mentioned: member?.isThreadMentioned(threadId) ?? false,
      ),
    );
    _rebuild();
    _maybeMarkRead();
  }

  void _onSnapshot(ThreadSnapshot snapshot) {
    _snapshot = snapshot;
    _failed = false;
    _replies = snapshot.replies;
    final parent = snapshot.parent;
    emit(
      state.copyWith(
        parent: () => parent,
        following: parent?.threadParticipants.contains(_me.id) ?? false,
        history: snapshot.loaded && !snapshot.hasOlder
            ? HistoryStatus.complete
            : (state.history == HistoryStatus.complete
                  ? HistoryStatus.idle
                  : null),
      ),
    );
    _rebuild();
  }

  void _onReadError(Object error) {
    debugPrint('Wątek z bazy: ${error.runtimeType}');
    _failed = true;
    _rebuild();
  }

  void _onSettings(ServerSettings settings) {
    _settings = settings;
    emit(
      state.copyWith(
        useRealName: settings.useRealName,
        rules: state.rules.copyWithSettings(MessageEditSettings.from(settings)),
      ),
    );
    _rebuild();
  }

  void _onPermissions(Permissions permissions) =>
      emit(state.copyWith(rules: state.rules.copyWithPermissions(permissions)));

  void _onStatus(RealtimeStatus status) {
    if (status != RealtimeStatus.connected) {
      emit(state.copyWith(typing: const []));
    }
  }

  void _onEvent(RealtimeEvent event) {
    if (event
        case TypingChanged(
          rid: final eventRid,
          :final username,
          :final typing,
          threadId: final eventThread,
        )
        when eventRid == rid && eventThread == threadId && !_isMe(username)) {
      if (typing == state.typing.contains(username)) return;
      emit(
        state.copyWith(
          typing: typing
              ? [...state.typing, username]
              : ([...state.typing]..remove(username)),
        ),
      );
    }
  }

  bool _isMe(String username) =>
      username == _me.username || (state.useRealName && username == _me.name);

  void _rebuild() {
    if (_closing) return;
    final snapshot = _snapshot;
    final status = switch (snapshot) {
      _ when _failed => ThreadStatus.failed,
      null => ThreadStatus.loading,
      // Bez rodzica w bazie i bez okna: wątek jeszcze się ładuje.
      ThreadSnapshot(parent: null, loaded: false) => ThreadStatus.loading,
      _ when !_entryLoaded => ThreadStatus.loading,
      // Opuszczony pokój (ARC-09): odpowiedzi z bazy, choć bez wiadomości początkowej.
      ThreadSnapshot(parent: null) when !state.rules.isLeft =>
        ThreadStatus.unavailable,
      _ => ThreadStatus.ready,
    };
    emit(
      state.copyWith(
        status: status,
        items: buildTimeline(
          _replies.reversed.toList(),
          groupingPeriod: _settings.messageGroupingPeriod,
          toLocal: _toLocal,
          inThread: true,
        ),
      ),
    );
  }

  // --- Przeczytane --------------------------------------------------------------

  bool get _reading =>
      _visibility.onTop && _visibility.appActive && _visibility.atBottom;

  /// Jak w pokoju: wątek na wierzchu, aplikacja aktywna, lista przewinięta do najnowszej.
  void setVisibility({
    required bool onTop,
    required bool appActive,
    required bool atBottom,
  }) {
    _visibility = (onTop: onTop, appActive: appActive, atBottom: atBottom);
    _maybeMarkRead();
  }

  /// `chat.readThread`, gdy użytkownik czyta, a wątek jest nieprzeczytany (`tunread*`); najwyżej
  /// raz na [markReadInterval]. Repozytorium od razu usuwa wątek z list subskrypcji.
  void _maybeMarkRead() {
    if (_closing || !_reading || !(state.unread || state.mentioned)) return;
    if (_markingRead) {
      _markReadAgain = true;
      return;
    }
    final now = _clock.now();
    final last = _lastMarkRead;
    if (last != null) {
      final wait = markReadInterval - now.difference(last);
      if (wait > Duration.zero) {
        _markReadTimer ??= _clock.timer(wait, () {
          _markReadTimer = null;
          _maybeMarkRead();
        });
        return;
      }
    }
    _lastMarkRead = now;
    unawaited(_markRead());
  }

  Future<void> _markRead() async {
    _markingRead = true;
    _markReadAgain = false;
    try {
      await _threads.markThreadRead(rid, threadId);
    } on RcException catch (error) {
      debugPrint('Oznaczanie wątku jako przeczytany: ${error.runtimeType}');
    } finally {
      _markingRead = false;
    }
    if (_markReadAgain) _maybeMarkRead();
  }

  // --- Historia i obserwowanie ----------------------------------------------------

  /// Starsza strona odpowiedzi; nic nie robi, gdy trwa albo wątek jest kompletny.
  Future<void> loadOlder() async {
    if (_closing ||
        state.history == HistoryStatus.loading ||
        state.history == HistoryStatus.complete) {
      return;
    }
    emit(
      state.copyWith(
        history: HistoryStatus.loading,
        historyFailure: () => null,
      ),
    );
    await _opening;
    if (_closing) return;
    try {
      final more = await _threads.loadOlderReplies(rid, threadId);
      if (_closing) return;
      emit(
        state.copyWith(
          history: more ? HistoryStatus.idle : HistoryStatus.complete,
        ),
      );
    } on RcException catch (error) {
      if (_closing) return;
      emit(
        state.copyWith(
          history: HistoryStatus.failed,
          historyFailure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Obserwuj albo przestań obserwować (`chat.followMessage` / `chat.unfollowMessage`).
  Future<bool> setFollowing({required bool following}) async {
    if (_closing) return false;
    try {
      await _threads.setFollowing(threadId, following: following);
      return true;
    } on RcException catch (error) {
      if (!_closing) _followFailures.add(Failure.fromRc(error));
      return false;
    }
  }

  // --- Operacje na wiadomościach ------------------------------------------------

  Message? _message(String id) {
    final parent = state.parent;
    if (parent != null && parent.id == id) return parent;
    return _replies.where((message) => message.id == id).firstOrNull;
  }

  /// Operacje dostępne teraz dla [message] (odpowiedzi albo wiadomości początkowej).
  @override
  Set<MessageAction> actionsFor(Message message) {
    // Wiadomości z lokalnego archiwum serwer już nie ma: żadna operacja na niej nie zadziała.
    if (message.archivedAt != null) return const {};
    final rules = state.rules;
    final now = _clock.now();
    return {
      if (rules.canRetry(message)) MessageAction.retry,
      if (rules.canDiscard(message) || _e2eBlockedOwn(message))
        MessageAction.discard,
      // Bez odszyfrowanej treści nowa zgubiłaby oryginał (rc_data i tak odmawia).
      if (rules.canEdit(message, now) && _readable(message)) MessageAction.edit,
      if (rules.canDelete(message, now)) MessageAction.delete,
      if (rules.canReact(message)) MessageAction.react,
    };
  }

  /// Własna odpowiedź zatrzymana przez szyfrowanie (także czekająca) da się odrzucić.
  bool _e2eBlockedOwn(Message message) =>
      message.sendBlock != null &&
      message.delivery != DeliveryStatus.sent &&
      message.author.id == _me.id;

  static bool _readable(Message message) =>
      !message.isUndecryptable && !message.needsDecryption;

  /// Najnowsza własna odpowiedź w wątku, którą wolno edytować.
  @override
  Message? lastEditableOwnMessage() {
    final now = _clock.now();
    for (final message in _replies.reversed) {
      if (message.author.id == _me.id &&
          state.rules.canEdit(message, now) &&
          _readable(message) &&
          message.archivedAt == null) {
        return message;
      }
    }
    return null;
  }

  @override
  Future<bool> retry(String messageId) => _act(
    MessageAction.retry,
    messageId,
    () => _account.messages.retry(messageId),
  );

  @override
  Future<bool> discard(String messageId) => _act(
    MessageAction.discard,
    messageId,
    () => _account.messages.discard(messageId),
  );

  @override
  Future<bool> delete(String messageId) => _act(
    MessageAction.delete,
    messageId,
    () => _account.messages.delete(messageId),
  );

  @override
  Future<bool> toggleReaction(String messageId, String emoji) => _act(
    MessageAction.react,
    messageId,
    () => _account.messages.toggleReaction(messageId, emoji),
  );

  @override
  Future<bool> edit(String messageId, String text) => _act(
    MessageAction.edit,
    messageId,
    () => _account.messages.edit(messageId, text),
  );

  bool _allowed(MessageAction action, Message message) => switch (action) {
    MessageAction.delete =>
      actionsFor(message).contains(MessageAction.delete) ||
          state.rules.canDiscard(message),
    _ => actionsFor(message).contains(action),
  };

  Future<bool> _act(
    MessageAction action,
    String messageId,
    Future<void> Function() run,
  ) async {
    if (_closing || state.busy.contains(messageId)) return false;
    final message = _message(messageId);
    if (message == null || !_allowed(action, message)) {
      _failures.add(
        RoomActionFailure(
          action,
          messageId,
          const Failure(FailureKind.forbidden),
        ),
      );
      return false;
    }
    emit(state.copyWith(busy: {...state.busy, messageId}));
    try {
      await run();
      return true;
    } on RcException catch (error) {
      if (!_closing) {
        _failures.add(
          RoomActionFailure(
            action,
            messageId,
            Failure.fromRc(error),
            e2eBlock: error is RcE2eBlockedException ? error.reason : null,
          ),
        );
      }
      return false;
    } finally {
      if (!isClosed) {
        emit(state.copyWith(busy: {...state.busy}..remove(messageId)));
      }
    }
  }

  @override
  void emit(ThreadState state) {
    if (!isClosed) super.emit(state);
  }

  @override
  Future<void> close() async {
    _closing = true;
    _markReadTimer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    // Bez pary dla nieudanego otwarcia: repozytorium liczy otwarcia, więc zamknięcie zdjęłoby
    // otwarcie innego widoku tego wątku.
    if (await _opening) {
      try {
        await _threads.closeThread(rid, threadId);
      } on RcException catch (error) {
        debugPrint('Zamknięcie wątku: ${error.runtimeType}');
      }
    }
    await _failures.close();
    await _followFailures.close();
    return super.close();
  }
}
