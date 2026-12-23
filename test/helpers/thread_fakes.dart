import 'dart:async';

import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

/// Repozytorium wątków w pamięci: migawkę ustawia test, wywołania są zapisywane.
class FakeThreadRepository implements ThreadRepository {
  final _changes = StreamController<void>.broadcast(sync: true);
  ThreadSnapshot snapshot = const ThreadSnapshot(
    parent: null,
    replies: [],
    hasOlder: false,
    loaded: false,
  );
  final calls = <String>[];
  RcException? error;
  bool hasOlder = true;

  /// Migawka po starszej stronie odpowiedzi; null: bez zmian.
  ThreadSnapshot? older;

  void setSnapshot(ThreadSnapshot value) {
    snapshot = value;
    _changes.add(null);
  }

  Future<void> _call(String call) async {
    calls.add(call);
    if (error case final RcException error) throw error;
  }

  @override
  Stream<ThreadSnapshot> watchThread(String rid, String threadId) async* {
    yield snapshot;
    yield* _changes.stream.map((_) => snapshot);
  }

  @override
  Future<void> openThread(String rid, String threadId) =>
      _call('open $rid $threadId');

  @override
  Future<void> closeThread(String rid, String threadId) =>
      _call('close $rid $threadId');

  @override
  Future<bool> loadOlderReplies(String rid, String threadId) async {
    await _call('older $threadId');
    if (older case final next?) setSnapshot(next);
    return hasOlder;
  }

  @override
  Future<void> markThreadRead(String rid, String threadId) =>
      _call('read $threadId');

  @override
  Future<void> setFollowing(String threadId, {required bool following}) =>
      _call('follow $threadId $following');
}

/// Wiadomości pokoju, które zapisują też `threadId` i `showInChannel` wysyłki.
class ThreadMessageRepository extends FakeMessageRepository {
  final sent = <({String rid, String text, String? threadId, bool tshow})>[];

  @override
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) async {
    sent.add((rid: rid, text: text, threadId: threadId, tshow: showInChannel));
    return super.send(rid, text, threadId: threadId);
  }
}

/// Połączenie, które zapisuje `threadId` sygnałów „pisze…”.
class ThreadRealtime extends FakeRoomRealtime {
  final typingIn = <({bool typing, String? threadId})>[];

  @override
  void setTyping(String rid, {required bool typing, String? threadId}) {
    typingIn.add((typing: typing, threadId: threadId));
    super.setTyping(rid, typing: typing, threadId: threadId);
  }
}
