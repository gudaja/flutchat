import 'dart:async';

import 'package:flutchat/src/notifications/missed_messages.dart';
import 'package:flutchat/src/notifications/notification_center.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/notification_fakes.dart';

const _account = 'konto@serwer';
const _me = 'me';
final _t0 = DateTime.utc(2026, 12, 1, 12);

Message _message(
  String rid,
  String id, {
  int minute = 0,
  String sender = 'alice',
  String text = 'cześć',
  String? threadId,
  List<UserRef> mentions = const [],
}) => Message(
  id: id,
  rid: rid,
  text: text,
  ts: _t0.add(Duration(minutes: minute)),
  author: UserRef(id: sender, username: sender),
  threadId: threadId,
  mentions: mentions,
);

RoomEntry _room(
  String rid, {
  Message? last,
  RoomType type = RoomType.channel,
  int unread = 0,
  int userMentions = 0,
  String? desktop,
}) => RoomEntry(
  subscription: Subscription(
    id: 's-$rid',
    rid: rid,
    type: type,
    name: rid,
    alert: unread > 0,
    unread: unread,
    userMentions: userMentions,
    desktopNotifications: desktop,
  ),
  room: Room(id: rid, type: type, lastMessage: last),
);

final class _Mark implements MissedMessagesMark {
  DateTime? value;

  @override
  DateTime? read() => value;

  @override
  void write(DateTime upTo) => value = upTo;
}

final class _Harness {
  _Harness({this.mark, AppActivity activity = AppActivity.hidden})
    : activity = ValueNotifier(activity) {
    hub = NotificationHub(platform);
    center = NotificationCenter(
      hub: hub,
      accountKey: _account,
      ownUserId: _me,
      events: const Stream.empty(),
      rooms: rooms.stream,
      preferences: const Stream.empty(),
      status: const Stream.empty(),
      sendReply: (rid, text, {threadId}) async {},
      activity: this.activity,
      sound: RecordingSound(),
      connection: connection.stream,
      missedMark: mark,
    );
  }

  final _Mark? mark;
  final ValueNotifier<AppActivity> activity;
  final platform = FakeNotificationPlatform();
  late final NotificationHub hub;
  late final NotificationCenter center;
  final rooms = StreamController<List<RoomEntry>>(sync: true);
  final connection = StreamController<RealtimeStatus>(sync: true);

  Future<void> settle() async {
    await pumpEventQueue();
    await center.idle;
    await pumpEventQueue();
  }

  Future<void> status(RealtimeStatus status) async {
    connection.add(status);
    await settle();
  }

  Future<void> list(List<RoomEntry> value) async {
    rooms.add(value);
    await settle();
  }

  List<String> get titles => [for (final n in platform.shown) n.title];

  Future<void> close() async {
    await center.close();
    await hub.close();
  }
}

void main() {
  test('przerwa w połączeniu w tle: po połączeniu jedno powiadomienie na pokój '
      'z ostatnią wiadomością z przerwy', () async {
    final h = _Harness(mark: _Mark());
    await h.hub.initialize();
    await h.status(RealtimeStatus.stopped);
    await h.list([_room('r1', last: _message('r1', 'm0'))]);
    await h.status(RealtimeStatus.connected);
    expect(h.platform.shown, isEmpty, reason: 'nic nowego od startu');

    await h.status(RealtimeStatus.waiting);
    await h.status(RealtimeStatus.connected);
    // Uzupełnienie po połączeniu: dwie wiadomości w r1 i rozmowa bezpośrednia.
    await h.list([
      _room('r1', last: _message('r1', 'm2', minute: 2), unread: 2),
      _room(
        'd1',
        type: RoomType.direct,
        last: _message('d1', 'm3', minute: 3, sender: 'bob', text: 'hej'),
        unread: 1,
      ),
    ]);
    expect(h.titles, ['d1', '#r1']);
    expect(h.platform.shown.first.body, 'hej');
    expect(h.platform.shown.last.body, 'alice: cześć');
    expect(
      NotificationPayload.decode(h.platform.shown.last.payload)?.messageId,
      'm2',
    );
    // Kolejna zmiana listy w oknie uzupełniania nie powtarza.
    await h.list([
      _room('r1', last: _message('r1', 'm2', minute: 2), unread: 2),
    ]);
    expect(h.platform.shown, hasLength(2));
    expect(h.mark!.value, _t0.add(const Duration(minutes: 3)));
    await h.close();
  });

  test('na wierzchu nic (jak w oryginale: tylko zdarzenia na żywo)', () async {
    final h = _Harness(activity: AppActivity.active);
    await h.hub.initialize();
    await h.list([_room('r1', last: _message('r1', 'm0'))]);
    await h.status(RealtimeStatus.connected);
    await h.status(RealtimeStatus.waiting);
    await h.status(RealtimeStatus.connected);
    await h.list([
      _room('r1', last: _message('r1', 'm1', minute: 1), unread: 1),
    ]);
    expect(h.platform.shown, isEmpty);
    await h.close();
  });

  test(
    'po długiej przerwie najwyżej trzy powiadomienia, od najnowszych',
    () async {
      final h = _Harness();
      await h.hub.initialize();
      final rids = [for (var i = 0; i < 6; i++) 'r$i'];
      await h.list([for (final rid in rids) _room(rid)]);
      await h.status(RealtimeStatus.connected);
      await h.status(RealtimeStatus.waiting);
      await h.status(RealtimeStatus.connected);
      await h.list([
        for (final (i, rid) in rids.indexed)
          _room(rid, last: _message(rid, 'm$i', minute: i), unread: 1),
      ]);
      expect(h.titles, ['#r5', '#r4', '#r3']);
      await h.close();
    },
  );

  test('bez powtórek po restarcie: znacznik w ustawieniach', () async {
    final mark = _Mark();
    final before = [_room('r1', last: _message('r1', 'm0'))];
    final after = [
      _room('r1', last: _message('r1', 'm1', minute: 1), unread: 1),
    ];
    // Start w tle (np. z zasobnika) z listą z bazy, potem uzupełnienie z serwera.
    var h = _Harness(mark: mark);
    await h.hub.initialize();
    await h.status(RealtimeStatus.stopped);
    await h.list(before);
    await h.status(RealtimeStatus.connected);
    await h.list(after);
    expect(h.titles, ['#r1']);
    await h.close();

    // Restart: baza ma już tę wiadomość, ale też gdyby jej nie miała, znacznik nie pozwala.
    h = _Harness(mark: mark);
    await h.hub.initialize();
    await h.status(RealtimeStatus.stopped);
    await h.list(before);
    await h.status(RealtimeStatus.connected);
    await h.list(after);
    expect(h.platform.shown, isEmpty);
    await h.close();
  });

  test('wybór jak serwer: własne, przeczytane, „nic”, „wzmianki”, wątki', () {
    final baseline = {
      for (final rid in ['own', 'read', 'nothing', 'mentions', 'thread', 'ok'])
        rid: _t0,
    };
    Message last(String rid, {String sender = 'alice', String? threadId}) =>
        _message(rid, 'm-$rid', minute: 1, sender: sender, threadId: threadId);
    final picked = missedMessages(
      rooms: [
        _room('own', last: last('own', sender: _me), unread: 1),
        _room('read', last: last('read')),
        _room('nothing', last: last('nothing'), unread: 1, desktop: 'nothing'),
        _room(
          'mentions',
          last: last('mentions'),
          unread: 1,
          desktop: 'mentions',
        ),
        _room('thread', last: last('thread', threadId: 't1'), unread: 1),
        _room('ok', last: last('ok'), unread: 1),
        // Nowy pokój z czasu przerwy.
        _room('new', last: last('new'), unread: 1),
      ],
      baseline: baseline,
      ownUserId: _me,
      preferences: UserPreferences.empty,
      limit: 10,
    );
    expect([for (final (room, _) in picked) room.rid]..sort(), ['new', 'ok']);

    final mentioned = missedMessages(
      rooms: [
        _room(
          'mentions',
          last: last('mentions'),
          unread: 1,
          userMentions: 1,
          desktop: 'mentions',
        ),
      ],
      baseline: baseline,
      ownUserId: _me,
      preferences: UserPreferences.empty,
    );
    expect(mentioned, hasLength(1));
    // Pierwsza synchronizacja nowego konta (pusty stan przed) to nie przerwa.
    expect(
      missedMessages(
        rooms: [_room('ok', last: last('ok'), unread: 1)],
        baseline: const {},
        ownUserId: _me,
        preferences: UserPreferences.empty,
      ),
      isEmpty,
    );
  });

  test('tytuł jak od serwera: # tylko przy kanale i grupie', () {
    String title(RoomType type) => missedNotification(
      _room('r1', type: type),
      _message('r1', 'm1'),
      ownUserId: _me,
    ).title;
    expect(title(RoomType.channel), '#r1');
    expect(title(RoomType.privateGroup), '#r1');
    expect(title(RoomType.direct), 'r1');
    expect(title(RoomType.omnichannel), 'r1');
  });
}
