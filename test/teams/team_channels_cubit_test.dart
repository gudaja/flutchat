import 'dart:async';

import 'package:flutchat/src/teams/team_channels_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/team_fakes.dart';

List<TeamRoom> _rooms(int n, {bool autoJoinEven = false}) => [
  for (var i = 0; i < n; i++)
    TeamRoom(
      id: 'c$i',
      name: 'kanal-$i',
      teamId: 't1',
      autoJoin: autoJoinEven && i.isEven,
    ),
];

void main() {
  late FakeTeamsApi api;
  late StreamController<void> changes;
  late List<String> deleted;

  TeamChannelsCubit cubit({int pageSize = 3}) => TeamChannelsCubit(
    teamId: 't1',
    api: api,
    deleteRoom: (rid) async => deleted.add(rid),
    changes: changes.stream,
    pageSize: pageSize,
    searchDelay: const Duration(milliseconds: 10),
    refreshDelay: const Duration(milliseconds: 10),
  );

  setUp(() {
    api = FakeTeamsApi()..rooms['t1'] = _rooms(5, autoJoinEven: true);
    changes = StreamController<void>.broadcast();
    deleted = [];
  });

  tearDown(() => changes.close());

  test('strony, szukanie po opóźnieniu i filtr autoJoin', () async {
    final c = cubit();
    addTearDown(c.close);
    await c.load();
    expect(c.state.rooms.map((r) => r.id), ['c0', 'c1', 'c2']);
    expect(c.state.total, 5);
    expect(c.state.hasMore, isTrue);
    await c.loadMore();
    expect(c.state.rooms, hasLength(5));
    expect(c.state.hasMore, isFalse);

    c.setFilter('kanal-4');
    // W trakcie opóźnienia kolejna strona się nie pobiera (byłaby dla nowego filtra).
    await c.loadMore();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(c.state.rooms.single.id, 'c4');
    expect(api.calls.last, 'teamRooms t1 "kanal-4" all 0');

    c.setFilter('');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await c.setType(TeamRoomFilter.autoJoin);
    expect(c.state.rooms.map((r) => r.id), ['c0', 'c2', 'c4']);
    expect(api.calls.last, 'teamRooms t1 "" autoJoin 0');
  });

  test('błąd pierwszej strony i ponowienie', () async {
    api.errors['teamRooms'] = const RcApiException(
      'nie',
      code: TeamErrorCodes.notOnPrivateTeam,
    );
    final c = cubit();
    addTearDown(c.close);
    await c.load();
    expect(c.state.status, PagedStatus.failed);
    expect(c.state.failure?.code, TeamErrorCodes.notOnPrivateTeam);
    await c.refresh();
    expect(c.state.status, PagedStatus.ready);
  });

  test(
    'autoJoin zmienia wiersz; przy filtrze autoJoin wyłączony znika',
    () async {
      final c = cubit(pageSize: 10);
      addTearDown(c.close);
      await c.load();
      final room = c.state.rooms[1];
      expect(await c.setAutoJoin(room, autoJoin: true), isTrue);
      expect(c.state.rooms[1].autoJoin, isTrue);
      expect(c.state.notice, TeamChannelsNotice.autoJoinOn);
      expect(c.state.noticeRoom, 'kanal-1');
      expect(c.state.busy, isEmpty);

      await c.setType(TeamRoomFilter.autoJoin);
      final total = c.state.total;
      expect(await c.setAutoJoin(c.state.rooms.first, autoJoin: false), isTrue);
      expect(c.state.total, total - 1);
      expect(c.state.notice, TeamChannelsNotice.autoJoinOff);
    },
  );

  test('wyjęcie i usunięcie kanału; błąd zostawia listę', () async {
    final c = cubit(pageSize: 10);
    addTearDown(c.close);
    await c.load();
    expect(await c.remove(c.state.rooms.first), isTrue);
    expect(c.state.rooms.map((r) => r.id), isNot(contains('c0')));
    expect(c.state.total, 4);
    expect(c.state.notice, TeamChannelsNotice.removed);

    expect(await c.delete(c.state.rooms.first), isTrue);
    expect(deleted, ['c1']);
    expect(c.state.total, 3);

    api.errors['removeTeamRoom'] = const RcForbiddenException('nie wolno');
    expect(await c.remove(c.state.rooms.first), isFalse);
    expect(c.state.total, 3);
    expect(c.state.actionFailure, isNotNull);
    c.clearActionFailure();
    expect(c.state.actionFailure, isNull);
  });

  test('podwójne kliknięcie nie wysyła drugiej akcji', () async {
    final c = cubit(pageSize: 10);
    addTearDown(c.close);
    await c.load();
    final gate = api.gates['removeTeamRoom'] = Completer<void>();
    final room = c.state.rooms.first;
    final first = c.remove(room);
    expect(await c.remove(room), isFalse);
    gate.complete();
    expect(await first, isTrue);
    expect(
      api.calls.where((call) => call.startsWith('removeTeamRoom')),
      hasLength(1),
    );
  });

  test('dodanie istniejących pobiera listę od nowa', () async {
    final c = cubit(pageSize: 10);
    addTearDown(c.close);
    await c.load();
    expect(await c.addRooms(['x1', 'x2']), isTrue);
    expect(c.state.total, 7);
    expect(c.state.notice, TeamChannelsNotice.added);
    api.errors['addTeamRooms'] = const RcApiException(
      'już',
      code: TeamErrorCodes.roomAlreadyInTeam,
    );
    expect(await c.addRooms(['x1']), isFalse);
    expect(c.state.actionFailure?.code, TeamErrorCodes.roomAlreadyInTeam);
  });

  test(
    'zmiana z zewnątrz pobiera tyle, ile widać, bez czyszczenia listy',
    () async {
      final c = cubit();
      addTearDown(c.close);
      await c.load();
      await c.loadMore();
      final states = <TeamChannelsState>[];
      final sub = c.stream.listen(states.add);
      addTearDown(sub.cancel);
      api.rooms['t1'] = [
        ..._rooms(5),
        const TeamRoom(id: 'n1', name: 'nowy', teamId: 't1'),
      ];
      changes
        ..add(null)
        ..add(null);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(c.state.total, 6);
      expect(c.state.rooms, hasLength(5));
      expect(
        api.calls.where((call) => call == 'teamRooms t1 "" all 0'),
        hasLength(2),
        reason: 'load i jedno odświeżenie po dwóch zdarzeniach',
      );
      expect(states.every((s) => s.status == PagedStatus.ready), isTrue);
    },
  );
}
