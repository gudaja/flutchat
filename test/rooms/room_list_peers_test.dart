import 'dart:async';

import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

const me = 'me';

RoomEntry direct(String rid, {List<String> uids = const []}) => RoomEntry(
  subscription: Subscription(
    id: 's-$rid',
    rid: rid,
    type: RoomType.direct,
    name: rid,
  ),
  room: Room(id: rid, type: RoomType.direct, uids: uids),
);

void main() {
  late MockRestApi rest;
  late MockRealtime realtime;
  late StreamController<RealtimeStatus> status;
  late StreamController<RealtimeEvent> events;
  late PresenceRegistry registry;
  late RoomListPeersCubit cubit;

  setUpAll(() => registerFallbackValue(<String>{}));

  setUp(() {
    rest = MockRestApi();
    realtime = MockRealtime();
    status = StreamController.broadcast(sync: true);
    events = StreamController.broadcast();
    // Jak prawdziwe połączenie: nowy słuchacz dostaje najpierw stan bieżący.
    RealtimeStatus? last;
    status.stream.listen((value) => last = value);
    when(() => realtime.statusChanges).thenAnswer((_) async* {
      if (last case final current?) yield current;
      yield* status.stream;
    });
    when(() => realtime.events).thenAnswer((_) => events.stream);
    when(() => rest.presence(any())).thenAnswer(
      (invocation) async => {
        for (final id in invocation.positionalArguments.single as Set<String>)
          id: UserPresence.away,
      },
    );
    registry = PresenceRegistry(realtime, rest: rest);
    cubit = RoomListPeersCubit(
      realtime: realtime,
      registry: registry,
      myId: me,
    );
  });

  tearDown(() => cubit.close());

  /// Połączenie gotowe, jak przy zwykłej pracy.
  Future<void> connect() async {
    status.add(RealtimeStatus.connected);
    await pumpEventQueue();
  }

  group('directPeerId', () {
    test('z uczestników pokoju', () {
      expect(directPeerId(direct('x', uids: [me, 'p1']), me), 'p1');
    });

    test('rozmowa grupowa i kanał nie mają rozmówcy', () {
      expect(directPeerId(direct('x', uids: [me, 'p1', 'p2']), me), isNull);
      expect(directPeerId(testRoom('c', 'general'), me), isNull);
    });

    test('bez uczestników z identyfikatora pokoju', () {
      expect(directPeerId(direct('p1$me'), me), 'p1');
      expect(directPeerId(direct('obcy'), me), isNull);
    });
  });

  test('śledzi rozmówców i siebie, pobiera ich obecność', () async {
    await connect();
    cubit.track([
      direct('d1', uids: [me, 'p1']),
      testRoom('c', 'general'),
    ]);
    await pumpEventQueue();

    expect(registry.watched, {me, 'p1'});
    expect(cubit.state.presence, {
      me: UserPresence.away,
      'p1': UserPresence.away,
    });
  });

  test(
    'ta sama lista nie pyta serwera drugi raz, nowa pyta tylko o nowych',
    () async {
      await connect();
      final first = [
        direct('d1', uids: [me, 'p1']),
      ];
      cubit
        ..track(first)
        ..track(first);
      await pumpEventQueue();
      cubit.track([
        ...first,
        direct('d2', uids: [me, 'p2']),
      ]);
      await pumpEventQueue();

      verify(() => rest.presence({me, 'p1'})).called(1);
      verify(() => rest.presence({'p2'})).called(1);
      expect(registry.watched, {me, 'p1', 'p2'});
    },
  );

  test('zdarzenia obecności i awatara', () async {
    cubit.track([
      direct('d1', uids: [me, 'p1']),
    ]);
    await pumpEventQueue();

    events
      ..add(const PresenceChanged('p1', UserPresence.busy))
      ..add(const PresenceChanged('obcy', UserPresence.online))
      ..add(const AvatarChanged(username: 'anna', etag: 'e2'));
    await pumpEventQueue();

    expect(cubit.state.presence['p1'], UserPresence.busy);
    expect(cubit.state.presence, isNot(contains('obcy')));
    expect(cubit.state.avatarEtags, {'anna': 'e2'});

    events.add(const AvatarChanged(username: 'anna'));
    await pumpEventQueue();

    expect(cubit.state.avatarEtags, {'anna': defaultAvatarEtag});
  });

  test('po ponownym połączeniu pobiera obecność od nowa', () async {
    await connect();
    cubit.track([
      direct('d1', uids: [me, 'p1']),
    ]);
    await pumpEventQueue();

    status
      ..add(RealtimeStatus.waiting)
      ..add(RealtimeStatus.connected);
    await pumpEventQueue();

    verify(() => rest.presence({me, 'p1'})).called(2);
  });

  test('przy starcie pyta o obecność raz', () async {
    // Połączenie podaje nowemu słuchaczowi stan bieżący dopiero po wpisaniu listy.
    cubit.track([
      direct('d1', uids: [me, 'p1']),
    ]);
    await connect();

    verify(() => rest.presence({me, 'p1'})).called(1);
    expect(cubit.state.presence['p1'], UserPresence.away);
  });

  test('przed połączeniem nie pyta, po połączeniu pyta o wszystkich', () async {
    status.add(RealtimeStatus.connecting);
    await pumpEventQueue();
    cubit.track([
      direct('d1', uids: [me, 'p1']),
    ]);
    await pumpEventQueue();
    verifyNever(() => rest.presence(any()));

    await connect();
    verify(() => rest.presence({me, 'p1'})).called(1);
  });

  test('zamknięcie zwalnia śledzonych', () async {
    cubit.track([
      direct('d1', uids: [me, 'p1']),
    ]);
    await cubit.close();

    expect(registry.watched, isEmpty);
  });
}
