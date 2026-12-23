import 'dart:async';

import 'package:flutchat/src/profile/own_user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  const me = Me(id: 'u1', username: 'anna', name: 'Anna Nowak');
  late StreamController<RealtimeEvent> events;
  late StreamController<RealtimeStatus> status;
  late Future<Me> Function() answer;
  late int fetches;
  late OwnUser own;

  setUp(() {
    events = StreamController();
    status = StreamController();
    answer = () async => me;
    fetches = 0;
    own = OwnUser(
      me,
      events: events.stream,
      status: status.stream,
      fetch: () {
        fetches++;
        return answer();
      },
    );
  });

  tearDown(() => own.dispose());

  test('zmiana imienia i awatara z innego urządzenia (userData)', () async {
    events.add(
      const OwnUserChanged({'name': 'Anna Kowal', 'avatarETag': 'e2'}),
    );
    await pumpEventQueue();

    expect(own.value.name, 'Anna Kowal');
    expect(own.value.avatarETag, 'e2');
    expect(own.value.username, 'anna');
  });

  test('nowa nazwa użytkownika', () async {
    events.add(const OwnUserChanged({'username': 'anna2'}));
    await pumpEventQueue();

    expect(own.value.username, 'anna2');
    expect(own.value.name, 'Anna Nowak');
  });

  test('rola globalna nadana i odebrana na serwerze (roles-change)', () async {
    events
      ..add(const UserRoleChanged(userId: 'u1', role: 'bot', added: true))
      ..add(const UserRoleChanged(userId: 'u2', role: 'admin', added: true))
      // Rola w pokoju przychodzi z subskrypcją, nie zmienia ról konta.
      ..add(
        const UserRoleChanged(
          userId: 'u1',
          role: 'moderator',
          added: true,
          scope: 'r1',
        ),
      );
    await pumpEventQueue();
    expect(own.value.roles, ['bot']);

    events.add(const UserRoleChanged(userId: 'u1', role: 'bot', added: false));
    await pumpEventQueue();
    expect(own.value.roles, isEmpty);
  });

  test('awatar: tylko własny', () async {
    events
      ..add(const AvatarChanged(username: 'jan', etag: 'x'))
      ..add(const AvatarChanged(username: 'anna', etag: 'e3'));
    await pumpEventQueue();

    expect(own.value.avatarETag, 'e3');
  });

  test('po połączeniu dane od nowa: zmiany z czasu bez sieci', () async {
    answer = () async => me.copyWith(name: 'Anna Offline');

    status.add(RealtimeStatus.connected);
    await pumpEventQueue();

    expect(fetches, 1);
    expect(own.value.name, 'Anna Offline');
  });

  test('błąd pobrania zostawia dane', () async {
    answer = () async => throw const RcNetworkException('brak sieci');

    status.add(RealtimeStatus.connected);
    await pumpEventQueue();

    expect(own.value, me);
  });
}
