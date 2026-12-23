import 'dart:async';

import 'package:flutchat/src/room_info/room_members_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

RoomMember _member(
  String id, {
  List<String> roles = const [],
  UserPresence status = UserPresence.online,
}) => RoomMember(
  user: UserRef(id: id, username: id),
  roles: roles,
  status: status,
);

void main() {
  late FakeRoomOperations ops;

  setUp(() {
    ops = FakeRoomOperations()
      ..memberLists['r1'] = [
        _member('alice', roles: ['owner']),
        _member('bob', status: UserPresence.offline),
        _member('bolek'),
        _member('carol', status: UserPresence.away),
        _member('dave', status: UserPresence.offline),
      ];
  });

  RoomMembersCubit cubit({int pageSize = 2}) {
    final created = RoomMembersCubit(
      rid: 'r1',
      operations: ops,
      pageSize: pageSize,
      searchDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  List<String> ids(RoomMembersCubit c) => [
    for (final m in c.state.members) m.id,
  ];

  test('strony do łącznej liczby, bez powtórek', () async {
    final members = cubit();
    expect(members.state.status, PagedStatus.idle);
    await members.load();
    expect(members.state.status, PagedStatus.ready);
    expect(ids(members), ['alice', 'bob']);
    expect(members.state.total, 5);
    expect(members.state.hasMore, isTrue);
    // Lista przesunęła się o jedną osobę: bob wraca na drugiej stronie.
    ops.memberLists['r1']!.insert(0, _member('aaron'));
    await members.loadMore();
    expect(ids(members), ['alice', 'bob', 'bolek']);
    expect(members.state.total, 6);
    await members.loadMore();
    await members.loadMore();
    expect(ids(members), ['alice', 'bob', 'bolek', 'carol', 'dave']);
    // Strona bez nowych osób kończy stronicowanie (offset stałby w miejscu).
    await members.loadMore();
    expect(members.state.hasMore, isFalse);
    await members.loadMore();
    expect(ops.calls.where((c) => c.startsWith('members')), hasLength(5));
  });

  test('filtr z opóźnieniem; obecność od razu', () async {
    final members = cubit(pageSize: 10);
    await members.load();
    members
      ..setFilter('b')
      ..setFilter('bo');
    expect(members.state.filter, 'bo');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(ids(members), ['bob', 'bolek']);
    expect(ops.calls.where((c) => c.startsWith('members')).toList(), [
      'members r1 "" all 0',
      'members r1 "bo" all 0',
    ]);
    await members.setStatusFilter(MemberStatusFilter.online);
    expect(ids(members), ['bolek']);
    expect(members.state.total, 1);
  });

  test('wyścig: odpowiedź na stary filtr jest odrzucana', () async {
    final slow = Completer<void>();
    final fast = Completer<void>()..complete();
    ops.queuedGates['members'] = [slow, fast];
    final members = cubit(pageSize: 10);
    final first = members.load();
    await pumpEventQueue();
    members.setFilter('car');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(ids(members), ['carol']);
    slow.complete();
    await first;
    expect(ids(members), ['carol'], reason: 'stara odpowiedź nie nadpisała');
    expect(members.state.filter, 'car');
  });

  test(
    'wyścig: spóźniona kolejna strona po zmianie filtra jest odrzucana',
    () async {
      final members = cubit();
      await members.load();
      final slowPage = Completer<void>();
      ops.queuedGates['members'] = [slowPage];
      final more = members.loadMore();
      await pumpEventQueue();
      await members.setStatusFilter(MemberStatusFilter.online);
      final afterFilter = ids(members);
      slowPage.complete();
      await more;
      expect(ids(members), afterFilter);
      expect(members.state.loadingMore, isFalse);
    },
  );

  test('kolejna strona w trakcie opóźnienia filtra nic nie dopisuje', () async {
    final members = cubit();
    await members.load();
    expect(ids(members), ['alice', 'bob']);
    members.setFilter('o');
    await members.loadMore();
    expect(ids(members), [
      'alice',
      'bob',
    ], reason: 'strona nowego filtra nie trafia do listy starego');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(ids(members), ['bob', 'bolek']);
    expect(ops.calls.where((c) => c.startsWith('members')).toList(), [
      'members r1 "" all 0',
      'members r1 "o" all 0',
    ]);
  });

  test(
    'błąd pierwszej strony i ponowienie; błąd kolejnej zostawia listę',
    () async {
      ops.errors['members'] = const RcNetworkException('x');
      final members = cubit();
      await members.load();
      expect(members.state.status, PagedStatus.failed);
      expect(members.state.failure?.kind.name, 'network');
      await members.load();
      expect(members.state.status, PagedStatus.ready);
      ops.errors['members'] = const RcNetworkException('x');
      await members.loadMore();
      expect(ids(members), ['alice', 'bob']);
      expect(members.state.failure, isNotNull);
      expect(members.state.loadingMore, isFalse);
    },
  );

  test('rola: zmiana na liście po zgodzie serwera, zajętość członka', () async {
    final members = cubit(pageSize: 10);
    await members.load();
    final bob = members.state.members[1];
    final gate = Completer<void>();
    ops.gates['setRole'] = gate;
    final granting = members.setRole(bob, RoomRole.moderator, granted: true);
    await pumpEventQueue();
    expect(members.state.busy, {'bob'});
    expect(members.state.members[1].roles, isEmpty);
    gate.complete();
    expect(await granting, isTrue);
    expect(members.state.busy, isEmpty);
    expect(members.state.members[1].roles, ['moderator']);
    ops.gates.remove('setRole');

    final alice = members.state.members.first;
    expect(
      await members.setRole(alice, RoomRole.owner, granted: false),
      isTrue,
    );
    expect(members.state.members.first.roles, isEmpty);

    ops.errors['setRole'] = const RcApiException(
      'x',
      code: RoomErrorCodes.removeLastOwner,
    );
    expect(await members.setRole(bob, RoomRole.owner, granted: true), isFalse);
    expect(members.state.actionFailure?.code, RoomErrorCodes.removeLastOwner);
    expect(members.state.members[1].roles, ['moderator']);
  });

  test('usunięcie członka i dodanie (lista od nowa)', () async {
    final members = cubit(pageSize: 10);
    await members.load();
    expect(await members.remove(members.state.members[1]), isTrue);
    expect(ids(members), isNot(contains('bob')));
    expect(members.state.total, 4);
    expect(ops.calls, contains('kick r1 bob'));

    ops.memberLists['r1']!.add(_member('erin'));
    expect(await members.invite(['erin']), isTrue);
    expect(ids(members), contains('erin'));
    expect(ops.calls, contains('invite r1 erin'));

    ops.errors['invite'] = const RcForbiddenException('nie');
    expect(await members.invite(['frank']), isFalse);
    expect(members.state.actionFailure?.kind.name, 'forbidden');
    expect(members.state.status, PagedStatus.ready);
  });
}
