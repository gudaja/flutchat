import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// Okno historii w pamięci: migawkę ustawia test, strony dają [older] i [newer].
class FakeMessageWindow implements MessageWindow {
  FakeMessageWindow({
    required this.rid,
    required this.targetId,
    required this._snapshot,
  });

  @override
  final String rid;

  @override
  final String targetId;

  MessageWindowSnapshot _snapshot;
  final _changes = StreamController<MessageWindowSnapshot>.broadcast(
    sync: true,
  );
  final calls = <String>[];

  /// Stan po starszej i nowszej stronie; null: strony nie ma.
  MessageWindowSnapshot? older;
  MessageWindowSnapshot? newer;

  /// Strona kończy się dopiero po nim, choć jej wiadomości są już w migawce (jak w bazie,
  /// która zapisuje stronę przed resztą pracy).
  Future<void>? pageDone;

  void set(MessageWindowSnapshot snapshot) {
    _snapshot = snapshot;
    _changes.add(snapshot);
  }

  @override
  Stream<MessageWindowSnapshot> watch() async* {
    yield _snapshot;
    yield* _changes.stream;
  }

  @override
  Future<bool> loadOlder() async {
    calls.add('older');
    final next = older;
    if (next != null) set(next);
    return next != null;
  }

  @override
  Future<bool> loadNewer() async {
    calls.add('newer');
    final next = newer;
    if (next != null) set(next);
    await pageDone;
    return next != null;
  }

  @override
  Future<void> close() async => calls.add('close');
}

/// Okno z [messages] (od najnowszej), poza osią pokoju.
MessageWindowSnapshot windowOf(
  List<Message> messages, {
  bool hasOlder = true,
  bool hasNewer = true,
}) => MessageWindowSnapshot(
  messages: messages,
  hasOlder: hasOlder,
  hasNewer: hasNewer,
  joined: false,
);

/// Okno połączone z osią pokoju.
const joinedWindow = MessageWindowSnapshot(
  messages: [],
  hasOlder: false,
  hasNewer: false,
  joined: true,
);
