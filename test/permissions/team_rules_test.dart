import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/permissions/team_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

/// Domyślne role uprawnień zespołów w Rocket.Chat 9.1.2
/// (`server/lib/authorization/constant/permissions.ts`).
final teamPermissions = Permissions({
  ...defaultPermissions.roles,
  'create-team': const {'admin', 'user'},
  'delete-team': const {'admin', 'owner'},
  'convert-team': const {'admin', 'owner'},
  'edit-team-member': const {'admin', 'owner', 'moderator'},
  'move-room-to-team': const {'admin', 'owner', 'moderator'},
  'create-team-channel': const {'admin', 'owner', 'moderator'},
  'create-team-group': const {'admin', 'owner', 'moderator'},
  'delete-team-channel': const {'admin', 'owner', 'moderator'},
  'delete-team-group': const {'admin', 'owner', 'moderator'},
  'edit-team-channel': const {'admin', 'owner', 'moderator'},
  'remove-team-channel': const {'admin', 'owner', 'moderator'},
  'view-all-team-channels': const {'admin', 'owner'},
});

const _channel = TeamRoom(id: 'c1', name: 'kanal');
const _group = TeamRoom(id: 'g1', name: 'grupa', type: RoomType.privateGroup);
const _bob = RoomMember(
  user: UserRef(id: 'u2', username: 'bob'),
);

TeamChannelRules _team(
  List<String> roles, {
  List<String> global = const ['user'],
}) => TeamChannelRules(
  me: adminMe.copyWith(roles: global),
  mainRoles: roles,
  permissions: teamPermissions,
);

RoomAdminRules _room({
  List<String> roles = const [],
  RoomType type = RoomType.channel,
  bool teamMain = false,
  String? teamId,
  String? parent,
  bool member = true,
}) {
  final room = Room(
    id: 'r',
    type: type,
    teamMain: teamMain,
    teamId: teamId ?? (teamMain ? 't1' : null),
    parentRoomId: parent,
  );
  return RoomAdminRules(
    me: adminMe.copyWith(roles: const ['user']),
    entry: member ? roomEntry('r', type: type, roles: roles, room: room) : null,
    room: room,
    permissions: teamPermissions,
  );
}

void main() {
  group('panel kanałów zespołu według roli w głównym pokoju', () {
    // Kolumny: dodaj istniejące, utwórz, autoJoin, wyjmij, usuń kanał (będąc jego
    // właścicielem), usuń kanał (nie będąc w nim).
    final cases = <(String, TeamChannelRules, List<bool>)>[
      ('właściciel', _team(['owner']), [true, true, true, true, true, false]),
      (
        'moderator',
        _team(['moderator']),
        [true, true, true, true, true, false],
      ),
      ('członek', _team([]), [false, false, false, false, false, false]),
      (
        'administrator spoza zespołu',
        _team([], global: ['admin']),
        [true, true, true, true, true, true],
      ),
    ];
    for (final (name, rules, expected) in cases) {
      test(name, () {
        expect([
          rules.canAddExisting,
          rules.canCreate,
          rules.canSetAutoJoin,
          rules.canRemove,
          rules.canDelete(_channel, roomRoles: const ['owner']),
          rules.canDelete(_group),
        ], expected);
      });
    }

    test('menu kanału tylko z jakąkolwiek akcją', () {
      expect(_team([]).hasMenu(_channel, roomRoles: const ['owner']), isFalse);
      expect(_team(['moderator']).hasMenu(_channel), isTrue);
    });

    test('usunięcie grupy wymaga delete-team-group i delete-p', () {
      final rules = TeamChannelRules(
        me: adminMe.copyWith(roles: const ['user']),
        mainRoles: const ['owner'],
        permissions: Permissions({
          ...teamPermissions.roles,
          'delete-team-group': const {'admin'},
        }),
      );
      expect(rules.canDelete(_group, roomRoles: const ['owner']), isFalse);
      expect(rules.canDelete(_channel, roomRoles: const ['owner']), isTrue);
    });

    test(
      'tworzenie w zespole: create-team-channel i -group w głównym pokoju',
      () {
        CreateRoomRules create(List<String>? teamRoles) => CreateRoomRules(
          me: adminMe.copyWith(roles: const ['user']),
          permissions: teamPermissions,
          teamRoles: teamRoles,
        );
        expect(create(null).canCreateChannel, isTrue);
        expect(create(const []).canCreateChannel, isFalse);
        expect(create(const []).canCreateGroup, isFalse);
        expect(create(const ['moderator']).canCreateChannel, isTrue);
        expect(create(const ['moderator']).canCreateGroup, isTrue);
        expect(create(const ['moderator']), create(const ['moderator']));
        expect(create(const ['moderator']), isNot(create(const ['owner'])));
      },
    );
  });

  group('akcje zespołu w informacjach o pokoju', () {
    test('zamiana w zespół: właściciel kanału spoza zespołu, nie dyskusja', () {
      expect(_room(roles: ['owner']).canConvertToTeam, isTrue);
      expect(_room(roles: ['moderator']).canConvertToTeam, isTrue);
      expect(_room().canConvertToTeam, isFalse);
      expect(_room(roles: ['owner'], teamId: 't1').canConvertToTeam, isFalse);
      expect(_room(roles: ['owner'], parent: 'p').canConvertToTeam, isFalse);
      expect(_room(roles: ['owner'], teamMain: true).canConvertToTeam, isFalse);
      expect(
        _room(roles: ['owner'], type: RoomType.direct).canConvertToTeam,
        isFalse,
      );
    });

    test('przeniesienie do zespołu: edit-room, pokój spoza zespołu', () {
      expect(_room(roles: ['moderator']).canMoveToTeam, isTrue);
      expect(_room().canMoveToTeam, isFalse);
      expect(_room(roles: ['owner'], teamId: 't1').canMoveToTeam, isFalse);
      expect(_room(roles: ['owner'], parent: 'p').canMoveToTeam, isFalse);
    });

    test('zamiana zespołu w kanał tylko z convert-team (nie moderator)', () {
      expect(
        _room(roles: ['owner'], teamMain: true).canConvertTeamToChannel,
        isTrue,
      );
      expect(
        _room(roles: ['moderator'], teamMain: true).canConvertTeamToChannel,
        isFalse,
      );
      expect(_room(roles: ['owner']).canConvertTeamToChannel, isFalse);
    });

    test('opuszczenie zespołu: każdy członek głównego pokoju', () {
      expect(_room(teamMain: true).canLeaveTeam, isTrue);
      expect(_room(teamMain: true, member: false).canLeaveTeam, isFalse);
      expect(_room().canLeaveTeam, isFalse);
    });

    test('usunięcie członka z zespołu: remove-user i edit-team-member', () {
      expect(
        _room(roles: ['moderator'], teamMain: true).canRemoveFromTeam(_bob),
        isTrue,
      );
      expect(_room(teamMain: true).canRemoveFromTeam(_bob), isFalse);
      expect(_room(roles: ['owner']).canRemoveFromTeam(_bob), isFalse);
      final self = RoomMember(user: UserRef(id: adminMe.id));
      expect(
        _room(roles: ['owner'], teamMain: true).canRemoveFromTeam(self),
        isFalse,
      );
    });
  });
}
