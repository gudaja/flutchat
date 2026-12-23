import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';

import 'fake_realtime.dart';
import 'fake_server.dart';

export 'fake_cipher.dart';
export 'fake_realtime.dart';
export 'fake_server.dart';

const fastConfig = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  backgroundSyncRequests: 1000,
  // Włączone archiwum samo pobiera historię pokoi (ARC-07).
  archiveRequestDelay: Duration.zero,
  archiveRateLimitWait: Duration(milliseconds: 20),
  removedRoomCheckDelay: Duration(milliseconds: 5),
);

/// Konto na bazie w pamięci, serwerze w pamięci i atrapie połączenia.
class Harness {
  Harness({
    SyncConfig config = fastConfig,
    QueryExecutor? executor,
    FakeServer? server,
    FakeRealtime? realtime,
    String Function()? newId,
    MessageCipher Function(FakeServer server)? e2ee,
    bool sharedDatabase = false,
    Map<String, Object?> settings = const {},
  }) {
    this.realtime = realtime ?? FakeRealtime();
    this.server = server ?? FakeServer();
    this.server.realtime = this.realtime;
    this.realtime.ownUserId = testSession().userId;
    account = SyncedAccount(
      session: testSession(),
      rest: this.server,
      realtime: this.realtime,
      settings: ServerSettings({'UI_Use_Real_Name': false, ...settings}),
      executor: executor ?? NativeDatabase.memory(),
      config: config,
      onError: (error, stackTrace) => errors.add(error),
      newId: newId ?? newRcId,
      e2ee: e2ee?.call(this.server),
      sharedDatabase: sharedDatabase,
      // Zegar urządzenia zgodny z zegarem serwera atrapy (polityka przechowywania).
      clock: () => ms(this.server.clock),
    );
  }

  late final FakeRealtime realtime;
  late final FakeServer server;
  late final SyncedAccount account;

  /// Błędy spoza [RcException] zgłoszone w tle. Testy oczekują pustej listy.
  final errors = <Object>[];

  MessageRepository get messages => account.messages;
  RoomRepository get rooms => account.rooms;
  ThreadRepository get threads => account.threads;
  MessageOperations get operations => account.operations;
  RcDatabase get db => account.database;

  Future<void> idle() => account.whenIdle();

  /// Start i połączenie z pełnym uzupełnieniem.
  Future<void> connect() async {
    await account.start();
    realtime.connect();
    await idle();
  }

  Future<List<Message>> timeline(String rid) =>
      messages.watchTimeline(rid).first;

  Future<List<String>> timelineTexts(String rid) async => [
    for (final m in await timeline(rid)) m.text,
  ];

  Future<Message?> local(String id) async {
    final row = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(id))).getSingleOrNull();
    return row == null ? null : decodeMessage(row);
  }

  /// Wszystkie wiadomości pokoju z bazy, łącznie z odpowiedziami w wątkach.
  Future<List<Message>> stored(String rid) async => [
    for (final row in await (db.select(
      db.messages,
    )..where((m) => m.rid.equals(rid))).get())
      decodeMessage(row),
  ];

  Future<ThreadSnapshot> thread(String rid, String threadId) =>
      threads.watchThread(rid, threadId).first;

  Future<List<String>> replyTexts(String rid, String threadId) async => [
    for (final m in (await thread(rid, threadId)).replies) m.text,
  ];

  Future<RoomSyncRow?> roomSync(String rid) => (db.select(
    db.roomSyncStates,
  )..where((s) => s.rid.equals(rid))).getSingleOrNull();

  Future<void> dispose() => account.close();
}

/// Zbiera kolejne wartości strumienia.
class Recorder<T> {
  Recorder(Stream<T> stream) {
    _subscription = stream.listen(values.add);
  }

  final values = <T>[];
  late final StreamSubscription<T> _subscription;

  Future<void> cancel() => _subscription.cancel();
}
