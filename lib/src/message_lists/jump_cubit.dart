import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum JumpStatus {
  /// Bez skoku: oś pokoju od najnowszej.
  idle,
  loading,

  /// Cel jest na osi pokoju.
  inRoom,

  /// Cel jest w oknie historii poza osią ([JumpState.items]).
  inWindow,

  /// Cel to odpowiedź w wątku spoza kanału: pokazuje ją wątek [JumpState.threadId].
  inThread,

  /// Wiadomości nie ma w tym pokoju albo nie mam do niej dostępu.
  notFound,
  failed,
}

@immutable
final class JumpState {
  const JumpState({
    this.status = JumpStatus.idle,
    this.target,
    this.threadId,
    this.items = const [],
    this.hasOlder = false,
    this.hasNewer = false,
    this.loadingOlder = false,
    this.loadingNewer = false,
    this.highlighted,
    this.serial = 0,
  });

  final JumpStatus status;

  /// Id wiadomości, do której przechodzimy.
  final String? target;

  /// Wątek celu ([JumpStatus.inThread]).
  final String? threadId;

  /// Oś okna od najnowszej ([JumpStatus.inWindow]).
  final List<TimelineItem> items;
  final bool hasOlder;
  final bool hasNewer;
  final bool loadingOlder;
  final bool loadingNewer;

  /// Wyróżniona wiadomość; po chwili znika.
  final String? highlighted;

  /// Numer skoku: ponowne przejście do tej samej wiadomości też przewija oś.
  final int serial;

  JumpState copyWith({
    JumpStatus? status,
    List<TimelineItem>? items,
    bool? hasOlder,
    bool? hasNewer,
    bool? loadingOlder,
    bool? loadingNewer,
    String? Function()? highlighted,
  }) => JumpState(
    status: status ?? this.status,
    target: target,
    threadId: threadId,
    items: items ?? this.items,
    hasOlder: hasOlder ?? this.hasOlder,
    hasNewer: hasNewer ?? this.hasNewer,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    loadingNewer: loadingNewer ?? this.loadingNewer,
    highlighted: highlighted != null ? highlighted() : this.highlighted,
    serial: serial,
  );

  @override
  bool operator ==(Object other) =>
      other is JumpState &&
      other.status == status &&
      other.target == target &&
      other.threadId == threadId &&
      listEquals(other.items, items) &&
      other.hasOlder == hasOlder &&
      other.hasNewer == hasNewer &&
      other.loadingOlder == loadingOlder &&
      other.loadingNewer == loadingNewer &&
      other.highlighted == highlighted &&
      other.serial == serial;

  @override
  int get hashCode => Object.hash(
    status,
    target,
    threadId,
    Object.hashAll(items),
    hasOlder,
    hasNewer,
    loadingOlder,
    loadingNewer,
    highlighted,
    serial,
  );

  @override
  String toString() =>
      'JumpState($status, $target, wątek: $threadId, ${items.length} elementów, '
      'starsze: $hasOlder, nowsze: $hasNewer, wyróżniona: $highlighted, #$serial)';
}

/// Przejście do wiadomości pokoju [rid] (z listy, linku albo adresu `?msg=`).
///
/// Wiadomość z osi pokoju zostaje na niej ([JumpStatus.inRoom]); starsza niż pobrana
/// historia otwiera okno `MessageWindow` ([JumpStatus.inWindow]), które rośnie w obie strony
/// i po dojściu do osi przechodzi w [JumpStatus.inRoom]. Odpowiedź w wątku spoza kanału
/// pokazuje wątek. Cel jest wyróżniony przez [highlightFor], jak w oryginale.
class JumpCubit extends Cubit<JumpState> {
  JumpCubit({
    required this._operations,
    required this.rid,
    required this._build,
    this._clock = const SystemRoomClock(),
    this._onWindow,
    this.highlightFor = const Duration(seconds: 2),
  }) : super(const JumpState());

  final String rid;
  final Duration highlightFor;
  final MessageOperations _operations;
  final RoomClock _clock;

  /// Oś do narysowania z wiadomości okna (od najnowszej).
  final List<TimelineItem> Function(List<Message> messages) _build;

  /// Wiadomości okna dla operacji pokoju (menu i reakcje na nich).
  final void Function(List<Message> messages)? _onWindow;

  MessageWindow? _window;
  StreamSubscription<MessageWindowSnapshot>? _snapshots;
  List<Message> _messages = const [];
  Timer? _highlight;

  /// Przechodzi do [messageId]; poprzednie okno się zamyka.
  Future<void> jump(String messageId) async {
    await _closeWindow();
    final serial = state.serial + 1;
    emit(
      JumpState(status: JumpStatus.loading, target: messageId, serial: serial),
    );
    bool current() => !isClosed && state.serial == serial;
    try {
      final message = await _operations.findMessage(messageId);
      if (!current()) return;
      if (message == null || message.rid != rid) {
        emit(state.copyWith(status: JumpStatus.notFound));
        return;
      }
      if (message.threadId case final thread? when !message.showInChannel) {
        emit(
          JumpState(
            status: JumpStatus.inThread,
            target: messageId,
            threadId: thread,
            highlighted: messageId,
            serial: serial,
          ),
        );
        _fadeHighlight();
        return;
      }
      final window = await _operations.openWindow(rid, messageId);
      if (!current()) {
        unawaited(window.close());
        return;
      }
      _window = window;
      emit(state.copyWith(highlighted: () => messageId));
      _fadeHighlight();
      _snapshots = window.watch().listen(
        _onSnapshot,
        onError: (Object _) => _fail(),
      );
    } on RcException catch (error) {
      debugPrint('Przejście do wiadomości: ${error.runtimeType}');
      if (current()) _fail();
    }
  }

  void _fail() => emit(state.copyWith(status: JumpStatus.failed));

  void _onSnapshot(MessageWindowSnapshot snapshot) {
    if (isClosed) return;
    if (snapshot.joined) {
      _setMessages(const []);
      emit(
        state.copyWith(
          status: JumpStatus.inRoom,
          items: const [],
          hasOlder: false,
          hasNewer: false,
          loadingOlder: false,
          loadingNewer: false,
        ),
      );
      unawaited(_closeWindow());
      return;
    }
    _setMessages(snapshot.messages);
    emit(
      state.copyWith(
        status: JumpStatus.inWindow,
        items: _build(snapshot.messages),
        hasOlder: snapshot.hasOlder,
        hasNewer: snapshot.hasNewer,
      ),
    );
  }

  void _setMessages(List<Message> messages) {
    _messages = messages;
    _onWindow?.call(messages);
  }

  /// Oś okna od nowa, np. po zmianie ustawień grupowania.
  void rebuild() {
    if (!isClosed && state.status == JumpStatus.inWindow) {
      emit(state.copyWith(items: _build(_messages)));
    }
  }

  void _fadeHighlight() {
    _highlight?.cancel();
    _highlight = _clock.timer(highlightFor, () {
      if (!isClosed) emit(state.copyWith(highlighted: () => null));
    });
  }

  /// Starsza strona okna.
  Future<void> loadOlder() => _page(older: true);

  /// Nowsza strona okna; po dojściu do osi okno łączy się z nią.
  Future<void> loadNewer() => _page(older: false);

  Future<void> _page({required bool older}) async {
    final window = _window;
    if (window == null ||
        state.status != JumpStatus.inWindow ||
        (older ? state.loadingOlder : state.loadingNewer) ||
        !(older ? state.hasOlder : state.hasNewer)) {
      return;
    }
    emit(
      older
          ? state.copyWith(loadingOlder: true)
          : state.copyWith(loadingNewer: true),
    );
    try {
      await (older ? window.loadOlder() : window.loadNewer());
    } on RcException catch (error) {
      debugPrint('Strona okna wiadomości: ${error.runtimeType}');
    } finally {
      if (!isClosed && identical(window, _window)) {
        emit(
          older
              ? state.copyWith(loadingOlder: false)
              : state.copyWith(loadingNewer: false),
        );
      }
    }
  }

  /// Koniec skoku: oś pokoju od najnowszej.
  Future<void> leave() async {
    await _closeWindow();
    _highlight?.cancel();
    if (!isClosed) emit(JumpState(serial: state.serial + 1));
  }

  Future<void> _closeWindow() async {
    final window = _window;
    _window = null;
    if (_messages.isNotEmpty) _setMessages(const []);
    // Bez czekania na koniec subskrypcji: anulowanie strumienia z `async*` potrafi czekać
    // bez końca, a okno trzeba zamknąć od razu.
    unawaited(_snapshots?.cancel());
    _snapshots = null;
    try {
      await window?.close();
    } on RcException catch (error) {
      debugPrint('Zamknięcie okna wiadomości: ${error.runtimeType}');
    }
  }

  @override
  Future<void> close() async {
    _highlight?.cancel();
    await _closeWindow();
    return super.close();
  }
}
