@Timeout(Duration(seconds: 30))
library;

import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';

import 'support/fake_ddp_server.dart';
import 'support/fakes.dart' show FakeClock, FixedRandom, testSession;

const _rid = 'room1';

void main() {
  late FakeDdpServer server;
  late FakeClock clock;
  late List<String> logs;

  setUp(() async {
    server = await FakeDdpServer.start();
    clock = FakeClock();
    logs = [];
  });

  tearDown(() => server.close());

  DdpRealtime client({String token = 'good-token'}) {
    final realtime = DdpRealtime(
      testSession(baseUrl: server.baseUrl)
          .copyWith(userId: 'u1', authToken: token),
      clock: clock,
      random: FixedRandom(0.5),
      log: logs.add,
    );
    addTearDown(realtime.stop);
    return realtime;
  }

  /// Czeka na prawdziwe wejście-wyjście, nie ruszając fałszywego zegara.
  Future<void> until(bool Function() condition) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('Nie doczekano się warunku. Log: $logs');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  test('pełne połączenie; ping przed connected nie łamie protokołu', () async {
    final realtime = client()..watchRoom(_rid);
    final statuses = <RealtimeStatus>[];
    realtime.statusChanges.listen(statuses.add);
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.connected);

    final connection = server.connections.single;
    expect(connection.protocolError, isNull);
    expect(connection.received.first['msg'], 'connect');
    expect(connection.received[1]['method'], 'login');
    expect(
      connection.received.skip(2).map((f) => f['msg']),
      everyElement('sub'),
    );
    expect(connection.subKeys, contains('stream-room-messages|$_rid'));
    expect(statuses, [
      RealtimeStatus.stopped,
      RealtimeStatus.connecting,
      RealtimeStatus.connected,
    ]);

    // Ping serwera po connected dostaje pong z tym samym id.
    connection.send({'msg': 'ping', 'id': 'srv'});
    await until(
      () => connection.received.any(
        (f) => f['msg'] == 'pong' && f['id'] == 'srv',
      ),
    );
  });

  test('zdarzenia z serwera trafiają do strumienia', () async {
    final realtime = client()..watchRoom(_rid);
    final events = <RealtimeEvent>[];
    realtime.events.listen(events.add);
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.connected);
    server.connections.single
      ..send({'msg': 'nieznana'})
      ..send({
        'msg': 'changed',
        'collection': 'stream-room-messages',
        'id': 'id',
        'fields': {
          'eventName': _rid,
          'args': [
            {
              '_id': 'm1',
              'rid': _rid,
              'msg': 'cześć',
              'ts': {r'$date': 1797972666947},
              'u': {'_id': 'u2', 'username': 'bob'},
              '_updatedAt': {r'$date': 1797972666951},
            },
          ],
        },
      });
    await until(() => events.isNotEmpty);
    final message = (events.single as MessageChanged).message;
    expect(
      (message.id, message.text, message.author.username),
      ('m1', 'cześć', 'bob'),
    );
  });

  test(
    'zerwanie: waiting, potem nowe gniazdo z tymi samymi subskrypcjami',
    () async {
      final realtime = client()
        ..watchRoom(_rid)
        ..watchPresence({'u2'});
      realtime.start();
      await until(() => realtime.status == RealtimeStatus.connected);
      final first = server.connections.single;

      await first.kill();
      await until(() => realtime.status == RealtimeStatus.waiting);
      await clock.elapse(const Duration(seconds: 1));
      await until(() => realtime.status == RealtimeStatus.connected);

      final second = server.connections.last;
      expect(server.connections, hasLength(2));
      expect(second.subKeys, first.subKeys);
      expect(second.protocolError, isNull);
    },
  );

  test('limit subskrypcji: connected, ponowienie po timeToReset', () async {
    server.rateLimitOnce['stream-notify-room|$_rid/user-activity'] = 3000;
    final realtime = client()..watchRoom(_rid);
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.connected);
    final connection = server.connections.single;
    int activitySubs() => connection.subs
        .where(
          (f) => (f['params']! as List<Object?>).first == '$_rid/user-activity',
        )
        .length;
    expect(activitySubs(), 1);

    await clock.elapse(const Duration(milliseconds: 3000));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(activitySubs(), 1);
    await clock.elapse(const Duration(milliseconds: 250));
    await until(() => activitySubs() == 2);
  });

  test('zły token: unauthorized i żadnej kolejnej próby', () async {
    final realtime = client(token: 'bad');
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.unauthorized);
    final connection = server.connections.single;
    expect(await connection.closed.future, isNotNull);
    await clock.elapse(const Duration(minutes: 5));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.connections, hasLength(1));
    expect(connection.subs, isEmpty);
  });

  test('stop zamyka gniazdo i nie zostawia timerów', () async {
    final realtime = client()..watchRoom(_rid);
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.connected);
    realtime.setTyping(_rid, typing: true);
    await realtime.stop();
    expect(clock.activeTimers, isEmpty);
    expect(await server.connections.single.closed.future, 1000);
  });

  test('serwer niedostępny: waiting i ponawianie', () async {
    final realtime = client();
    final statuses = <RealtimeStatus>[];
    realtime.statusChanges.listen(statuses.add);
    await server.close();
    realtime.start();
    await until(() => realtime.status == RealtimeStatus.waiting);
    await clock.elapse(const Duration(seconds: 1));
    await until(() => statuses.length == 5);
    expect(statuses, [
      RealtimeStatus.stopped,
      RealtimeStatus.connecting,
      RealtimeStatus.waiting,
      RealtimeStatus.connecting,
      RealtimeStatus.waiting,
    ]);
    // Tylko ponowne zakończenie zakończonego serwera w tearDown.
    server = await FakeDdpServer.start();
  });
}
