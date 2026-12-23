import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

/// Własny użytkownik testów (zgodny z [testSession]).
const meId = 'uAbC123';
const me = UserRef(id: meId, username: 'anna', name: 'Anna Nowak');
const bob = UserRef(id: 'uBob456', username: 'bob', name: 'Bob Kowal');
const ewa = UserRef(id: 'uEwa789', username: 'ewa', name: 'Ewa Lis');

/// Chwila w UTC, od której liczą testy.
final t0 = DateTime.utc(2026, 12, 22, 10);

Message message(
  String id, {
  UserRef author = bob,
  DateTime? ts,
  Duration after = Duration.zero,
  String rid = 'r1',
  String? text,
  String? systemType,
  String? threadId,
  bool groupable = true,
  String? alias,
  DeliveryStatus delivery = DeliveryStatus.sent,
  Map<String, Reaction> reactions = const {},
}) => Message(
  id: id,
  rid: rid,
  text: text ?? 'treść $id',
  ts: ts ?? t0.add(after),
  updatedAt: ts ?? t0.add(after),
  author: author,
  systemType: systemType,
  threadId: threadId,
  groupable: groupable,
  alias: alias,
  delivery: delivery,
  reactions: reactions,
);

RoomEntry roomEntry({
  String rid = 'r1',
  RoomType type = RoomType.channel,
  int unread = 0,
  bool alert = false,
  int userMentions = 0,
  DateTime? lastSeen,
  List<String> roles = const [],
  bool archived = false,
  bool blocked = false,
  bool blocker = false,
  bool readOnly = false,
  bool reactWhenReadOnly = false,
  List<String> muted = const [],
  List<String> unmuted = const [],
  bool broadcast = false,
  List<String> uids = const [],
  bool withRoom = true,
  bool encrypted = false,
}) => RoomEntry(
  subscription: Subscription(
    id: 'sub-$rid',
    rid: rid,
    type: type,
    name: rid,
    unread: unread,
    alert: alert,
    userMentions: userMentions,
    lastSeen: lastSeen,
    roles: roles,
    archived: archived,
    blocked: blocked,
    blocker: blocker,
  ),
  room: withRoom
      ? Room(
          id: rid,
          type: type,
          name: rid,
          readOnly: readOnly,
          reactWhenReadOnly: reactWhenReadOnly,
          archived: archived,
          muted: muted,
          unmuted: unmuted,
          broadcast: broadcast,
          uids: uids,
          encrypted: encrypted,
        )
      : null,
);

/// Zegar sterowany z testu: czas stoi, dopóki test go nie przesunie.
class FakeClock implements RoomClock {
  FakeClock([DateTime? start]) : _now = start ?? t0;

  DateTime _now;
  final _timers = <_FakeTimer>[];

  @override
  DateTime now() => _now;

  @override
  Timer timer(Duration duration, void Function() callback) {
    final timer = _FakeTimer(_now.add(duration), callback);
    _timers.add(timer);
    return timer;
  }

  int get pendingTimers => _timers.where((t) => t.isActive).length;

  /// Przesuwa czas i uruchamia liczniki, które w tym czasie minęły.
  void advance(Duration duration) {
    final target = _now.add(duration);
    while (true) {
      final due =
          _timers.where((t) => t.isActive && !t.due.isAfter(target)).toList()
            ..sort((a, b) => a.due.compareTo(b.due));
      if (due.isEmpty) break;
      final timer = due.first;
      _now = timer.due;
      timer.fire();
    }
    _now = target;
    _timers.removeWhere((t) => !t.isActive);
  }

  /// Uśpienie komputera: zegar ścienny idzie naprzód, a liczniki (czas monotoniczny)
  /// stoją, więc wszystkie spóźniają się o [duration].
  void sleep(Duration duration) {
    _now = _now.add(duration);
    for (final timer in _timers) {
      timer.due = timer.due.add(duration);
    }
  }
}

class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._callback);

  DateTime due;
  final void Function() _callback;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _active ? 0 : 1;
}

/// Połączenie na żywo sterowane z testu; zapisuje wywołania aplikacji.
class FakeRoomRealtime implements RcRealtime {
  final _status = StreamController<RealtimeStatus>.broadcast(sync: true);
  final _events = StreamController<RealtimeEvent>.broadcast(sync: true);

  @override
  RealtimeStatus status = RealtimeStatus.connected;

  /// Wywołania `setTyping`: `true` start, `false` koniec.
  final typing = <bool>[];
  final presenceSets = <Set<String>>[];
  final watched = <String, int>{};

  @override
  Stream<RealtimeStatus> get statusChanges {
    late final StreamController<RealtimeStatus> controller;
    StreamSubscription<RealtimeStatus>? subscription;
    controller = StreamController<RealtimeStatus>(
      sync: true,
      onListen: () {
        controller.add(status);
        subscription = _status.stream.listen(controller.add);
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  @override
  Stream<RealtimeEvent> get events => _events.stream;

  bool get hasListeners => _status.hasListener || _events.hasListener;

  void setStatus(RealtimeStatus value) {
    status = value;
    _status.add(value);
  }

  void emit(RealtimeEvent event) => _events.add(event);

  @override
  void start() {}

  @override
  Future<void> stop() async => setStatus(RealtimeStatus.stopped);

  @override
  void reconnectNow() {}

  @override
  void watchRoom(String rid) => watched[rid] = (watched[rid] ?? 0) + 1;

  @override
  void unwatchRoom(String rid) {
    final count = watched[rid] ?? 0;
    if (count <= 1) {
      watched.remove(rid);
    } else {
      watched[rid] = count - 1;
    }
  }

  @override
  void watchPresence(Set<String> userIds) => presenceSets.add(userIds);

  @override
  void setTyping(String rid, {required bool typing, String? threadId}) =>
      this.typing.add(typing);

  @override
  void setActive({required bool active}) {}
}

/// Repozytorium pokoi, które liczy oznaczenia jako przeczytane i może je oblać. Udane
/// oznaczenie zeruje liczniki pokoju jak prawdziwe repozytorium.
class CountingRoomRepository extends FakeRoomRepository {
  int markReadCalls = 0;
  Exception? markReadError;

  @override
  Future<void> markRead(String rid, {bool includeThreads = false}) async {
    markReadCalls++;
    if (markReadError case final Exception error) throw error;
    emit([
      for (final entry in current)
        if (entry.rid == rid)
          entry.copyWith(
            subscription: entry.subscription.copyWith(
              alert: false,
              unread: 0,
              userMentions: 0,
              groupMentions: 0,
            ),
          )
        else
          entry,
    ]);
  }
}

/// Wiadomości w pamięci; operacje zapisują wywołania i mogą rzucać ustawiony błąd.
class FakeMessageRepository implements MessageRepository {
  final _changes = StreamController<void>.broadcast(sync: true);
  List<Message> timeline = [];
  final calls = <String>[];
  RcException? error;

  /// Gdy ustawione, `loadOlder` czeka na zakończenie.
  Completer<bool>? older;
  bool hasOlder = true;

  /// Gdy ustawione, `edit` czeka na zakończenie.
  Completer<void>? editing;

  void setTimeline(List<Message> messages) {
    timeline = messages;
    _changes.add(null);
  }

  void fail(Object error) => _changes.addError(error);

  @override
  Stream<List<Message>> watchTimeline(String rid) async* {
    yield timeline;
    yield* _changes.stream.map((_) => timeline);
  }

  @override
  Stream<List<Message>> watchThread(String rid, String threadId) =>
      const Stream.empty();

  Future<void> _call(String call) async {
    calls.add(call);
    if (error case final RcException error) throw error;
  }

  @override
  Future<void> openRoom(String rid) => _call('open $rid');

  @override
  Future<void> closeRoom(String rid) => _call('close $rid');

  @override
  Future<bool> loadOlder(String rid) async {
    await _call('older $rid');
    if (older case final Completer<bool> wait) return wait.future;
    return hasOlder;
  }

  @override
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) async {
    await _call('send $rid $text');
    return 'nowa';
  }

  @override
  Future<void> retry(String messageId) => _call('retry $messageId');

  @override
  Future<void> discard(String messageId) => _call('discard $messageId');

  @override
  Future<void> edit(String messageId, String text) async {
    await _call('edit $messageId $text');
    await editing?.future;
  }

  @override
  Future<void> delete(String messageId) => _call('delete $messageId');

  @override
  Future<void> toggleReaction(String messageId, String emoji) =>
      _call('react $messageId $emoji');
}

/// Konto złożone z atrap pokoi i wiadomości, z ustawieniami sterowanymi z testu.
class RoomTestAccount implements AccountRepository {
  RoomTestAccount({
    CountingRoomRepository? rooms,
    FakeMessageRepository? messages,
    this._settings = const ServerSettings({}),
  }) : rooms = rooms ?? CountingRoomRepository(),
       messages = messages ?? FakeMessageRepository();

  @override
  final CountingRoomRepository rooms;

  @override
  final FakeMessageRepository messages;

  ServerSettings _settings;
  final _settingsChanges = StreamController<ServerSettings>.broadcast(
    sync: true,
  );

  void setSettings(ServerSettings settings) {
    _settings = settings;
    _settingsChanges.add(settings);
  }

  @override
  Stream<ServerSettings> watchSettings() async* {
    yield _settings;
    yield* _settingsChanges.stream;
  }

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> wipe() async {}
}

/// Pozwala dojść do końca mikrozadań i zdarzeń strumieni.
Future<void> settle() => Future<void>.delayed(Duration.zero);
