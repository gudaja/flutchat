/// Połączenie przez wolnego pośrednika TCP, z prawdziwym zegarem i domyślnymi limitami
/// tam, gdzie chodzi o zachowanie w wolnej sieci.
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';

import 'support/fake_ddp_server.dart';
import 'support/fakes.dart' show FixedRandom, testSession;
import 'support/slow_proxy.dart';

void main() {
  late FakeDdpServer server;
  late List<String> logs;

  setUp(() async {
    server = await FakeDdpServer.start();
    logs = [];
  });

  tearDown(() => server.close());

  Future<SlowProxy> proxy(Duration rtt, {bool blackHole = false}) async {
    final proxy = await SlowProxy.start(
      server.baseUrl,
      rtt: rtt,
      blackHole: blackHole,
    );
    addTearDown(proxy.close);
    return proxy;
  }

  DdpRealtime client(SlowProxy proxy, [DdpConfig config = const DdpConfig()]) {
    final start = DateTime.now();
    final realtime = DdpRealtime(
      testSession(baseUrl: proxy.baseUrl)
          .copyWith(userId: 'u1', authToken: 'good-token'),
      random: FixedRandom(0.5),
      config: config,
      log: (m) => logs.add('${DateTime.now().difference(start)} $m'),
    );
    addTearDown(realtime.stop);
    return realtime;
  }

  Future<Duration> until(
    DdpRealtime realtime,
    RealtimeStatus wanted,
    Duration limit,
  ) async {
    final start = DateTime.now();
    if (realtime.status != wanted) {
      await realtime.statusChanges
          .firstWhere((s) => s == wanted)
          .timeout(
            limit,
            onTimeout: () => fail('Brak stanu $wanted po $limit. Log: $logs'),
          );
    }
    return DateTime.now().difference(start);
  }

  test('RTT 5 s z domyślnymi limitami: połączenie zestawia się za pierwszym razem, '
      'a reconnectNow czeka na pong zamiast zrywać gniazdo', () async {
    final slow = await proxy(const Duration(seconds: 5));
    final realtime = client(slow);
    final statuses = <RealtimeStatus>[];
    realtime.statusChanges.listen(statuses.add);
    realtime.start();

    // TCP, upgrade WebSocket, connect, login i subskrypcje: pięć okrążeń, ok. 25 s.
    await until(
      realtime,
      RealtimeStatus.connected,
      const Duration(seconds: 50),
    );
    expect(slow.accepted, 1, reason: 'Log: $logs');
    expect(statuses, isNot(contains(RealtimeStatus.waiting)));

    realtime.reconnectNow();
    await Future<void>.delayed(const Duration(seconds: 8));
    expect(slow.accepted, 1, reason: 'Log: $logs');
    expect(realtime.status, RealtimeStatus.connected);
    expect(statuses, isNot(contains(RealtimeStatus.waiting)));
  });

  test(
    'sieć, która nic nie przenosi: waiting po limicie otwarcia gniazda',
    () async {
      final dead = await proxy(Duration.zero, blackHole: true);
      final realtime = client(
        dead,
        const DdpConfig(openTimeout: Duration(seconds: 1)),
      )..start();
      final took = await until(
        realtime,
        RealtimeStatus.waiting,
        const Duration(seconds: 5),
      );
      expect(took, lessThan(const Duration(seconds: 3)));
      expect(dead.accepted, 1);
    },
  );

  test('zestawione połączenie, które przestało przenosić dane: '
      'waiting po ciszy i braku pong', () async {
    final slow = await proxy(const Duration(milliseconds: 200));
    final realtime = client(
      slow,
      const DdpConfig(
        idleTimeout: Duration(seconds: 1),
        pingTimeout: Duration(seconds: 1),
      ),
    )..start();
    await until(
      realtime,
      RealtimeStatus.connected,
      const Duration(seconds: 10),
    );

    slow.freeze();
    final took = await until(
      realtime,
      RealtimeStatus.waiting,
      const Duration(seconds: 10),
    );
    // Cisza 1 s, potem ping i 1 s na pong (dwa okrążenia to tylko 0,4 s).
    expect(took, lessThan(const Duration(seconds: 4)));
    expect(logs.last, contains('brak pong'));
  });
}
