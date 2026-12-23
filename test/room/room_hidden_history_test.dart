import 'package:drift/native.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';

import '../helpers/fakes.dart';
import 'fake_server.dart';
import 'fakes.dart';

/// Doczytywanie historii na prawdziwym [SyncedAccount] z bazą w pamięci: strona z samymi
/// ukrytymi wiadomościami systemowymi nie zmienia osi.
void main() {
  test('strona samych ukrytych systemowych: cubit doczytuje następną', () async {
    final session = testSession();
    final realtime = FakeRoomRealtime()..status = RealtimeStatus.connecting;
    final server = FakeRestServer(session, realtime)
      ..addRoom(
        const Room(id: 'r1', type: RoomType.channel, name: 'ogolny'),
        const Subscription(
          id: 'sub-r1',
          rid: 'r1',
          type: RoomType.channel,
          name: 'ogolny',
          roles: ['user'],
        ),
      );
    // Najstarsze 50 zwykłych, potem 50 ukrytych, potem 50 najnowszych zwykłych.
    for (var i = 0; i < 150; i++) {
      final ts = t0.add(Duration(minutes: i));
      final id = 'm${i.toString().padLeft(3, '0')}';
      final hidden = i >= 50 && i < 100;
      server.messages[id] = Message(
        id: id,
        rid: 'r1',
        text: 'wiadomość $i',
        ts: ts,
        updatedAt: ts,
        author: bob,
        systemType: hidden ? 'uj' : null,
      );
    }
    final account = SyncedAccount(
      session: session,
      rest: server,
      realtime: realtime,
      settings: const ServerSettings({
        'Hide_System_Messages': ['uj'],
      }),
      executor: NativeDatabase.memory(),
    );
    await account.start();
    realtime.setStatus(RealtimeStatus.connected);
    await account.whenIdle();
    final room = RoomCubit(
      account: account,
      realtime: realtime,
      session: session,
      rid: 'r1',
      clock: FakeClock(server.clock),
      toLocal: (instant) => instant.toUtc(),
    );
    addTearDown(() async {
      await room.close();
      await account.close();
    });
    await account.whenIdle();
    await settle();
    List<String> shown() => [
      for (final item in room.state.items)
        if (item case MessageItem(:final message)) message.id,
    ];
    expect(shown(), hasLength(50));

    await room.loadOlder();
    for (var i = 0; i < 20; i++) {
      await account.whenIdle();
      await settle();
    }
    expect(shown(), contains('m049'));
  });
}
