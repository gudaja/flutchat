import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/left_entry.dart';
import 'package:flutchat/src/room/message_host.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RoomStatus {
  /// Czekamy na pierwsze dane z bazy.
  loading,
  ready,

  /// Pokój usunięty albo użytkownik do niego nie należy (brak subskrypcji).
  unavailable,

  /// Nie da się odczytać wiadomości z bazy.
  failed,
}

/// Stan doczytywania starszych wiadomości.
enum HistoryStatus {
  /// Mogą być starsze wiadomości; [RoomCubit.loadOlder] je pobierze.
  idle,
  loading,

  /// Ostatnia próba się nie udała; kolejne [RoomCubit.loadOlder] ponawia.
  failed,

  /// Początek historii: starszych wiadomości nie ma.
  complete,
}

/// Operacja na wiadomości dostępna z menu.
enum MessageAction {
  /// Ponowienie nieudanej wysyłki.
  retry,

  /// Usunięcie nieudanej wysyłki z urządzenia.
  discard,
  edit,
  delete,
  react,
}

/// Jednorazowe zdarzenie dla ekranu: operacja na wiadomości się nie udała. Lista się nie zmienia.
@immutable
final class RoomActionFailure {
  const RoomActionFailure(
    this.action,
    this.messageId,
    this.failure, {
    this.e2eBlock,
  });

  final MessageAction action;
  final String messageId;
  final Failure failure;

  /// Operację zatrzymało szyfrowanie end-to-end (`RcE2eBlockedException`), z tego powodu.
  final E2eSendBlockReason? e2eBlock;

  @override
  bool operator ==(Object other) =>
      other is RoomActionFailure &&
      other.action == action &&
      other.messageId == messageId &&
      other.failure == failure &&
      other.e2eBlock == e2eBlock;

  @override
  int get hashCode => Object.hash(action, messageId, failure, e2eBlock);

  @override
  String toString() =>
      'RoomActionFailure($action, $messageId, $failure, e2e: $e2eBlock)';
}

@immutable
final class RoomState {
  const RoomState({
    required this.rules,
    this.status = RoomStatus.loading,
    this.items = const [],
    this.history = HistoryStatus.idle,
    this.historyFailure,
    this.typing = const [],
    this.peerPresence,
    this.busy = const {},
    this.connection = RealtimeStatus.stopped,
    this.useRealName = false,
  });

  final RoomStatus status;

  /// Oś do narysowania, od najnowszego elementu.
  final List<TimelineItem> items;
  final HistoryStatus history;

  /// Powód ostatniego nieudanego [RoomCubit.loadOlder].
  final Failure? historyFailure;

  /// Kto teraz pisze w pokoju (poza wątkami), w kolejności rozpoczęcia. Nazwy jak w
  /// [TypingChanged.username].
  final List<String> typing;

  /// Obecność rozmówcy w rozmowie bezpośredniej jeden na jeden; null, gdy nieznana.
  final UserPresence? peerPresence;

  /// Wiadomości, na których trwa operacja.
  final Set<String> busy;

  /// Stan połączenia na żywo, np. do paska „łączenie…”.
  final RealtimeStatus connection;

  /// Ustawienie serwera `UI_Use_Real_Name`.
  final bool useRealName;

  /// Co wolno w pokoju; także pokój i subskrypcja ([RoomRules.entry]).
  final RoomRules rules;

  RoomEntry? get entry => rules.entry;

  /// Powód, dla którego nie można pisać, albo null.
  WriteBlock? get writeBlock => rules.writeBlock;

  RoomState copyWith({
    RoomStatus? status,
    List<TimelineItem>? items,
    HistoryStatus? history,
    Failure? Function()? historyFailure,
    List<String>? typing,
    UserPresence? Function()? peerPresence,
    Set<String>? busy,
    RealtimeStatus? connection,
    bool? useRealName,
    RoomRules? rules,
  }) => RoomState(
    status: status ?? this.status,
    items: items ?? this.items,
    history: history ?? this.history,
    historyFailure: historyFailure != null
        ? historyFailure()
        : this.historyFailure,
    typing: typing ?? this.typing,
    peerPresence: peerPresence != null ? peerPresence() : this.peerPresence,
    busy: busy ?? this.busy,
    connection: connection ?? this.connection,
    useRealName: useRealName ?? this.useRealName,
    rules: rules ?? this.rules,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomState &&
      other.status == status &&
      listEquals(other.items, items) &&
      other.history == history &&
      other.historyFailure == historyFailure &&
      listEquals(other.typing, typing) &&
      other.peerPresence == peerPresence &&
      setEquals(other.busy, busy) &&
      other.connection == connection &&
      other.useRealName == useRealName &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(items),
    history,
    historyFailure,
    Object.hashAll(typing),
    peerPresence,
    Object.hashAllUnordered(busy),
    connection,
    useRealName,
    rules,
  );

  @override
  String toString() =>
      'RoomState($status, ${items.length} elementów, historia: $history, '
      'pisze: $typing, obecność: $peerPresence, zajęte: $busy, $connection)';
}

/// Co ekran wie o widoczności pokoju. Pokój oznaczamy jako przeczytany tylko wtedy, gdy
/// wszystkie trzy są prawdziwe.
typedef RoomVisibility = ({bool onTop, bool appActive, bool atBottom});

/// Oś rozmowy jednego pokoju: wiadomości z bazy, separatory, „pisze…”, obecność rozmówcy,
/// doczytywanie historii, oznaczanie jako przeczytany i operacje na wiadomościach.
///
/// Otwiera pokój w repozytorium przy utworzeniu i zamyka przy [close]. Z listą opuszczonych
/// pokoi (`leftRooms`) pokój bez subskrypcji może być historią opuszczonego pokoju (ARC-09): tylko do czytania, bez
/// oznaczania jako przeczytany, obecności i innych żądań do serwera.
class RoomCubit extends Cubit<RoomState> implements MessageHost {
  RoomCubit({
    required AccountRepository account,
    required RcRealtime realtime,
    required Session session,
    required this.rid,
    StateStreamable<Permissions>? permissions,
    this._rest,
    this._presence,
    this._operations,
    this._clock = const SystemRoomClock(),
    this._toLocal = deviceLocalTime,
    this.markReadInterval = const Duration(seconds: 2),
    Stream<List<LeftRoom>>? leftRooms,
  }) : _account = account,
       _session = session,
       super(
         RoomState(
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
      ).listen(_onEntry, onError: _onEntryError),
      account.messages
          .watchTimeline(rid)
          .listen(_onMessages, onError: _onMessagesError),
      account.watchSettings().listen(
        _onSettings,
        // Bez ustawień zostają domyślne.
        onError: (Object _) {},
      ),
      realtime.events.listen(_onEvent),
      realtime.statusChanges.listen(_onStatus),
      if (permissions != null) permissions.stream.listen(_onPermissions),
    ]);
  }

  @override
  final String rid;

  @override
  String? get threadId => null;

  @override
  RoomRules get rules => state.rules;

  @override
  WriteBlock? get writeBlock => state.writeBlock;

  @override
  Stream<WriteBlock?> get writeBlockChanges =>
      stream.map((state) => state.writeBlock);

  /// Najkrótszy odstęp między kolejnymi oznaczeniami pokoju jako przeczytanego.
  final Duration markReadInterval;

  final AccountRepository _account;
  final Session _session;
  final RcRestApi? _rest;
  final PresenceRegistry? _presence;
  final RoomOperations? _operations;
  final RoomClock _clock;
  final LocalTime _toLocal;
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _failures = StreamController<RoomActionFailure>.broadcast();
  late final Future<void> _opening;
  bool _closing = false;

  List<Message> _messages = const [];
  bool _messagesLoaded = false;
  bool _entryLoaded = false;
  bool _hiddenChecked = false;

  // Błędy odczytu z bazy; każdy mija, gdy ten sam odczyt da znów dane.
  bool _entryFailed = false;
  bool _messagesFailed = false;
  ServerSettings _settings = const ServerSettings({});

  /// Granica nieprzeczytanych: `ls` subskrypcji z chwili, gdy pokój miał nieprzeczytane,
  /// a użytkownik ich nie czytał. Raz ustalona nie zmienia się do zamknięcia pokoju.
  DateTime? _unreadBoundary;
  bool _boundaryFixed = false;

  /// Czas najnowszej własnej wiadomości nowszej niż granica: wysłanie zdejmuje separator
  /// (`readStateManager.clearUnreadMark()` przy wysyłce w oryginale), a wszystko do niej
  /// liczy się jako przeczytane także przy nowej granicy.
  DateTime? _readUpTo;

  /// Własne wiadomości z pierwszego odczytu osi: wysłane przed otwarciem pokoju (np.
  /// nieudane z poprzedniej sesji) nie zdejmują separatora.
  Set<String>? _ownBeforeOpen;

  RoomVisibility _visibility = (
    onTop: false,
    appActive: false,
    atBottom: false,
  );
  DateTime? _lastMarkRead;
  Timer? _markReadTimer;
  bool _markingRead = false;
  bool _markReadAgain = false;

  String? _peer;
  void Function()? _releasePresence;

  /// Nieudane operacje na wiadomościach, do pokazania jako komunikat.
  Stream<RoomActionFailure> get failures => _failures.stream;

  Me get _me => _session.me;

  Future<void> _open() async {
    try {
      await _account.messages.openRoom(rid);
    } on RcException catch (error) {
      // Repozytorium samo ponawia synchronizację; oś pokazuje dane z bazy.
      debugPrint('Otwarcie pokoju: ${error.runtimeType}');
    }
  }

  Future<void> _reopenHidden() async {
    try {
      await _operations?.reopen(rid);
    } on RcException catch (error) {
      debugPrint('Przywrócenie ukrytego pokoju: ${error.runtimeType}');
    }
  }

  // --- Dane wejściowe -------------------------------------------------------

  void _onEntry(RoomOrLeft value) {
    final (:entry, :leftAt, :fromFile) = value;
    _entryLoaded = true;
    _entryFailed = false;
    final member = leftAt == null ? entry : null;
    // Jak w kliencie web: otwarty ukryty pokój wraca na listę. Tylko przy otwarciu, żeby
    // ukrycie pokoju, który jest właśnie otwarty, nie cofało się od razu.
    if (member != null && !_hiddenChecked) {
      _hiddenChecked = true;
      if (!member.subscription.open) unawaited(_reopenHidden());
    }
    if (member != null && !_boundaryFixed) _fixBoundary(member.subscription);
    _setPeer(member);
    _emitRules(
      state.rules.copyWithEntry(entry, leftAt: leftAt, leftFromFile: fromFile),
    );
    _maybeMarkRead();
  }

  void _onEntryError(Object error) {
    debugPrint('Pokój z bazy: ${error.runtimeType}');
    _entryFailed = true;
    _rebuild();
  }

  void _onMessages(List<Message> messages) {
    _messages = messages;
    _clearUnreadAfterOwn();
    _messagesLoaded = true;
    _messagesFailed = false;
    _rebuild();
    _maybeMarkRead();
    _checkHiddenPage();
  }

  void _onMessagesError(Object error) {
    debugPrint('Wiadomości z bazy: ${error.runtimeType}');
    _messagesFailed = true;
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
      _emitRules(state.rules.copyWithPermissions(permissions));

  void _emitRules(RoomRules rules) {
    emit(state.copyWith(rules: rules));
    _rebuild();
  }

  void _onStatus(RealtimeStatus status) {
    emit(
      state.copyWith(
        connection: status,
        // Bez połączenia nie przyjdzie koniec pisania; wskaźniki byłyby nieaktualne.
        typing: status == RealtimeStatus.connected ? null : const [],
      ),
    );
    if (status == RealtimeStatus.connected) unawaited(_loadPeerPresence());
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case TypingChanged(
            rid: final eventRid,
            :final username,
            :final typing,
            threadId: null,
          )
          when eventRid == rid && !_isMe(username):
        if (typing == state.typing.contains(username)) return;
        emit(
          state.copyWith(
            typing: typing
                ? [...state.typing, username]
                : ([...state.typing]..remove(username)),
          ),
        );
      case PresenceChanged(:final userId, :final presence) when userId == _peer:
        emit(state.copyWith(peerPresence: () => presence));
      default:
        break;
    }
  }

  bool _isMe(String username) =>
      username == _me.username || (state.useRealName && username == _me.name);

  // --- Oś ---------------------------------------------------------------------

  void _rebuild() {
    if (_closing) return;
    final status = switch ((_entryLoaded, state.entry, _messagesLoaded)) {
      _ when _entryFailed || _messagesFailed => RoomStatus.failed,
      (true, null, _) => RoomStatus.unavailable,
      (true, _, true) => RoomStatus.ready,
      _ => RoomStatus.loading,
    };
    emit(
      state.copyWith(
        status: status,
        items: buildTimeline(
          _messages,
          groupingPeriod: _settings.messageGroupingPeriod,
          unreadId: firstUnreadId(
            _messages,
            ownUserId: _me.id,
            lastSeen: _unreadBoundary,
          ),
          toLocal: _toLocal,
          hiddenSystemTypes: hiddenSystemTypes(_settings),
        ),
      ),
    );
  }

  /// Ustala granicę nieprzeczytanych, gdy pokój ma nieprzeczytane, a użytkownik akurat nie
  /// czyta. Wiadomości, które przychodzą, gdy jest na dole osi, nie dostają separatora.
  void _fixBoundary(Subscription subscription) {
    if (_reading || !_hasUnread(subscription)) return;
    _boundaryFixed = true;
    final seen = subscription.lastSeen ?? subscription.joinedAt;
    final readUpTo = _readUpTo;
    _unreadBoundary =
        readUpTo != null && (seen == null || seen.isBefore(readUpTo))
        ? readUpTo
        : seen;
  }

  /// Własna wiadomość nowsza niż granica, wysłana, gdy pokój jest otwarty, zdejmuje
  /// separator; nowa granica może powstać przy kolejnych nieprzeczytanych.
  void _clearUnreadAfterOwn() {
    final before = _ownBeforeOpen ??= {
      for (final message in _messages)
        if (message.author.id == _me.id) message.id,
    };
    final boundary = _unreadBoundary;
    if (boundary == null) return;
    for (final message in _messages) {
      if (!message.ts.isAfter(boundary)) return;
      if (message.author.id == _me.id &&
          !message.isSystem &&
          !before.contains(message.id)) {
        _readUpTo = message.ts;
        _unreadBoundary = null;
        _boundaryFixed = false;
        return;
      }
    }
  }

  static bool _hasUnread(Subscription subscription) =>
      subscription.alert ||
      subscription.unread > 0 ||
      subscription.userMentions > 0 ||
      subscription.groupMentions > 0;

  // --- Obecność rozmówcy ------------------------------------------------------

  /// Rozmówca w rozmowie bezpośredniej jeden na jeden: z `uids` pokoju, a bez nich z `rid`,
  /// który w takiej rozmowie jest złączeniem id obu uczestników.
  String? _peerOf(RoomEntry? entry) {
    if (entry == null || entry.type != RoomType.direct) return null;
    final uids = entry.room?.uids ?? const [];
    if (uids.isNotEmpty) {
      final others = {...uids}..remove(_me.id);
      return others.length == 1 ? others.single : null;
    }
    if (!rid.contains(_me.id)) return null;
    final other = rid.replaceFirst(_me.id, '');
    return other.isEmpty || other == _me.id ? null : other;
  }

  void _setPeer(RoomEntry? entry) {
    final peer = _peerOf(entry);
    if (peer == _peer) return;
    _peer = peer;
    _releasePresence?.call();
    _releasePresence = peer == null ? null : _presence?.watch({peer});
    emit(state.copyWith(peerPresence: () => null));
    unawaited(_loadPeerPresence());
  }

  Future<void> _loadPeerPresence() async {
    final peer = _peer;
    final rest = _rest;
    if (peer == null || rest == null) return;
    try {
      final presence = (await rest.presence({peer}))[peer];
      if (_closing || peer != _peer || presence == null) return;
      emit(state.copyWith(peerPresence: () => presence));
    } on RcException catch (error) {
      debugPrint('Obecność rozmówcy: ${error.runtimeType}');
    }
  }

  // --- Przeczytane -------------------------------------------------------------

  bool _readingHeld = false;

  bool get _reading =>
      !_readingHeld &&
      _visibility.onTop &&
      _visibility.appActive &&
      _visibility.atBottom;

  /// Wstrzymuje oznaczanie jako przeczytany przy „nieprzeczytane od tej”: zdarzenie
  /// subskrypcji z serwera przychodzi, zanim pokój się zamknie.
  void holdReading({required bool hold}) {
    _readingHeld = hold;
    _maybeMarkRead();
  }

  /// Ekran zgłasza, czy pokój jest na wierzchu, aplikacja aktywna i oś przewinięta na dół.
  void setVisibility({
    required bool onTop,
    required bool appActive,
    required bool atBottom,
  }) {
    _visibility = (onTop: onTop, appActive: appActive, atBottom: atBottom);
    _maybeMarkRead();
  }

  /// Oznacza pokój jako przeczytany, gdy użytkownik czyta, a pokój ma nieprzeczytane; najwyżej
  /// raz na [markReadInterval]. Po oznaczeniu repozytorium zeruje liczniki subskrypcji, więc
  /// zdarzenie po naszym oznaczeniu nie wywołuje kolejnego.
  void _maybeMarkRead() {
    if (_closing || !_reading || state.rules.isLeft) return;
    final subscription = state.entry?.subscription;
    if (subscription == null || !_hasUnread(subscription)) return;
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
      await _account.rooms.markRead(rid);
    } on RcException catch (error) {
      // Bez ponawiania w pętli: kolejna próba przy następnej zmianie danych lub widoczności.
      debugPrint('Oznaczanie jako przeczytany: ${error.runtimeType}');
    } finally {
      _markingRead = false;
    }
    if (_markReadAgain) _maybeMarkRead();
  }

  // --- Historia ---------------------------------------------------------------

  /// Doczytuje starszą stronę. Nic nie robi, gdy doczytywanie trwa albo historia się skończyła;
  /// po błędzie ponawia.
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
    final messages = _messages;
    final items = state.items;
    _pageBefore = null;
    try {
      final more = await _account.messages.loadOlder(rid);
      if (_closing) return;
      emit(
        state.copyWith(
          history: more ? HistoryStatus.idle : HistoryStatus.complete,
        ),
      );
      if (more) {
        _pageBefore = (messages, items);
        _checkHiddenPage();
      }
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

  // Strona bez widocznych wiadomości (np. same ukryte systemowe) nie zmienia osi, więc oś
  // nie poprosi o następną, choć jej góra nadal jest widoczna. Baza może oddać stronę dopiero
  // po zakończeniu pobierania, stąd sprawdzenie także przy każdej nowej liście wiadomości.
  (List<Message>, List<TimelineItem>)? _pageBefore;

  void _checkHiddenPage() {
    final before = _pageBefore;
    if (before == null || listEquals(_messages, before.$1)) return;
    _pageBefore = null;
    if (state.history == HistoryStatus.idle &&
        listEquals(state.items, before.$2)) {
      unawaited(loadOlder());
    }
  }

  // --- Operacje na wiadomościach ------------------------------------------------

  /// Wiadomości okna skoku poza osią: menu i reakcje działają też na nich.
  List<Message> _window = const [];

  /// Wiadomości pokazane w oknie skoku do wiadomości (`MessageWindow`), poza osią.
  void showWindow(List<Message> messages) => _window = messages;

  Message? _message(String id) =>
      _messages.where((message) => message.id == id).firstOrNull ??
      _window.where((message) => message.id == id).firstOrNull;

  /// Operacje dostępne teraz dla [message] (czas z zegara cubitu).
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

  /// Własna wiadomość zatrzymana przez szyfrowanie (także czekająca) da się odrzucić.
  bool _e2eBlockedOwn(Message message) =>
      message.sendBlock != null &&
      message.delivery != DeliveryStatus.sent &&
      message.author.id == _me.id;

  static bool _readable(Message message) =>
      !message.isUndecryptable && !message.needsDecryption;

  /// Najnowsza własna wiadomość, którą wolno edytować (strzałka w górę w pustym polu).
  @override
  Message? lastEditableOwnMessage() {
    final now = _clock.now();
    for (final message in _messages) {
      if (message.author.id == _me.id && !message.isThreadReply) {
        if (state.rules.canEdit(message, now) &&
            _readable(message) &&
            message.archivedAt == null) {
          return message;
        }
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

  /// Usuwa wiadomość z serwera (nieudaną wysyłkę: z urządzenia).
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

  /// Zapisuje nową treść. [text] powinien być już przycięty i sprawdzony (robi to pole
  /// wiadomości, `ComposerCubit`).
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

  /// Wykonuje operację, chyba że na tej wiadomości już jakaś trwa. Błąd trafia do [failures].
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
  void emit(RoomState state) {
    if (!isClosed) super.emit(state);
  }

  @override
  Future<void> close() async {
    _closing = true;
    _markReadTimer?.cancel();
    _releasePresence?.call();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    // Para dla openRoom, nawet nieudanego: repozytorium liczy otwarcia.
    await _opening;
    try {
      await _account.messages.closeRoom(rid);
    } on RcException catch (error) {
      debugPrint('Zamknięcie pokoju: ${error.runtimeType}');
    }
    await _failures.close();
    return super.close();
  }
}
