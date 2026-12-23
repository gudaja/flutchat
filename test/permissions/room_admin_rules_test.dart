import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

const _member = RoomMember(
  user: UserRef(id: 'u2', username: 'bob'),
);
const _self = RoomMember(
  user: UserRef(id: 'me', username: 'ja'),
);

RoomAdminRules _rules({
  RoomType type = RoomType.channel,
  List<String> roomRoles = const [],
  List<String> userRoles = const ['user'],
  bool member = true,
  bool broadcast = false,
  bool archived = false,
  bool joinCode = false,
  bool teamMain = false,
  String? teamId,
  Permissions permissions = defaultPermissions,
  RoomAdminSettings settings = const RoomAdminSettings(),
}) {
  final room = Room(
    id: 'r',
    type: type,
    broadcast: broadcast,
    archived: archived,
    joinCodeRequired: joinCode,
    teamMain: teamMain,
    teamId: teamId ?? (teamMain ? 't1' : null),
  );
  return RoomAdminRules(
    me: adminMe.copyWith(roles: userRoles),
    entry: member
        ? roomEntry('r', type: type, roles: roomRoles, room: room)
        : null,
    room: room,
    permissions: permissions,
    settings: settings,
  );
}

void main() {
  group('tabela uprawnień według roli w pokoju', () {
    // Kolumny: edycja, tylko do odczytu, zmiana typu, archiwum, usunięcie pokoju, role,
    // dodanie członka, usunięcie członka, opuszczenie.
    final cases = <({String name, RoomAdminRules rules, List<bool> expected})>[
      (
        name: 'zwykły członek kanału',
        rules: _rules(),
        expected: [
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          true,
        ],
      ),
      (
        name: 'moderator',
        rules: _rules(roomRoles: ['moderator']),
        expected: [true, false, true, false, false, false, true, true, true],
      ),
      (
        name: 'właściciel',
        rules: _rules(roomRoles: ['owner']),
        expected: [true, true, true, true, true, true, true, true, true],
      ),
      (
        name: 'lider: bez dodatkowych praw',
        rules: _rules(roomRoles: ['leader']),
        expected: [
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          true,
        ],
      ),
      (
        name: 'administrator spoza pokoju',
        rules: _rules(userRoles: ['admin'], member: false),
        expected: [true, true, true, true, true, true, true, true, false],
      ),
      (
        name: 'właściciel rozmowy bezpośredniej: nic poza listą',
        rules: _rules(type: RoomType.direct, roomRoles: ['owner']),
        expected: [
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
        ],
      ),
      (
        name: 'właściciel grupy prywatnej',
        rules: _rules(type: RoomType.privateGroup, roomRoles: ['owner']),
        expected: [true, true, true, true, true, true, true, true, true],
      ),
      (
        name: 'właściciel pokoju broadcast: bez tylko do odczytu',
        rules: _rules(roomRoles: ['owner'], broadcast: true),
        expected: [true, false, true, true, true, true, true, true, true],
      ),
      (
        // Serwer zmienia typ zespołu razem z pokojem; rooms.delete odmawia
        // (error-cannot-delete-team-channel), usuwa się przez teams.delete
        // z uprawnieniem delete-team, którego tu nie ma.
        name: 'właściciel głównego pokoju zespołu: zmiana typu, bez usunięcia',
        rules: _rules(roomRoles: ['owner'], teamMain: true),
        expected: [true, true, true, true, false, true, true, true, true],
      ),
      (
        name: 'właściciel głównego pokoju zespołu z delete-team: usunięcie',
        rules: _rules(
          roomRoles: ['owner'],
          teamMain: true,
          permissions: Permissions(
            Map.of(defaultPermissions.roles)
              ..['delete-team'] = const {'admin', 'owner'},
          ),
        ),
        expected: [true, true, true, true, true, true, true, true, true],
      ),
      (
        // create-team-group i delete-team-channel w zakresie głównego pokoju zespołu,
        // którego ról klient tu nie zna: tylko role globalne.
        name: 'właściciel kanału w zespole: bez zmiany typu i usunięcia',
        rules: _rules(roomRoles: ['owner'], teamId: 't1'),
        expected: [true, true, false, true, false, true, true, true, true],
      ),
      (
        name: 'administrator w kanale zespołu',
        rules: _rules(
          userRoles: ['admin'],
          teamId: 't1',
          permissions: Permissions({
            ...defaultPermissions.roles,
            'create-team-group': const {'admin', 'owner'},
            'delete-team-channel': const {'admin', 'owner'},
          }),
        ),
        expected: [true, true, true, true, true, true, true, true, true],
      ),
      (
        name: 'przed pobraniem uprawnień: nic, także opuszczenia',
        rules: _rules(roomRoles: ['owner'], permissions: Permissions.unknown),
        expected: [
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
        ],
      ),
    ];
    for (final c in cases) {
      test(c.name, () {
        final r = c.rules;
        expect([
          r.canEdit,
          r.canSetReadOnly,
          r.canChangeType,
          r.canArchive,
          r.canDelete,
          r.canSetRole(_member, RoomRole.moderator),
          r.canAddMembers,
          r.canRemove(_member),
          r.canLeave,
        ], c.expected);
      });
    }
  });

  test('nie można usunąć siebie; ustawienie hasła tylko w kanale', () {
    final owner = _rules(roomRoles: ['owner']);
    expect(owner.canRemove(_self), isFalse);
    expect(owner.canSetJoinCode, isTrue);
    expect(
      _rules(type: RoomType.privateGroup, roomRoles: ['owner']).canSetJoinCode,
      isFalse,
    );
  });

  test(
    'członkowie: nie w omnichannel (serwer: error-room-type-not-supported)',
    () {
      expect(_rules(type: RoomType.direct).canViewMembers, isTrue);
      expect(_rules(type: RoomType.omnichannel).canViewMembers, isFalse);
    },
  );

  test('archiwum: odarchiwizowanie zależy od unarchive-room', () {
    final rules = _rules(
      roomRoles: ['owner'],
      archived: true,
      permissions: const Permissions({
        'archive-room': {'owner'},
      }),
    );
    expect(rules.canArchive, isFalse);
  });

  group('lista: ulubione, ukrycie, powiadomienia', () {
    test('członek', () {
      final rules = _rules();
      expect(rules.canFavorite, isTrue);
      expect(rules.canHide, isTrue);
      expect(rules.canMarkRead, isTrue);
      expect(rules.canEditNotifications, isTrue);
    });

    test('Favorite_Rooms wyłączone', () {
      expect(
        _rules(settings: const RoomAdminSettings(favoritesEnabled: false))
            .canFavorite,
        isFalse,
      );
    });

    test('poza pokojem nic z listy', () {
      final rules = _rules(member: false);
      expect(rules.canFavorite, isFalse);
      expect(rules.canHide, isFalse);
      expect(rules.canEditNotifications, isFalse);
    });
  });

  group('podgląd i dołączenie', () {
    final cases =
        <
          ({
            String name,
            RoomAdminRules rules,
            bool preview,
            bool join,
            bool code,
            bool members,
          })
        >[
          (
            name: 'kanał bez członkostwa',
            rules: _rules(member: false),
            preview: true,
            join: true,
            code: false,
            members: true,
          ),
          (
            name: 'kanał z hasłem',
            rules: _rules(member: false, joinCode: true),
            preview: true,
            join: true,
            code: true,
            members: true,
          ),
          (
            name: 'administrator nie podaje hasła',
            rules: _rules(member: false, joinCode: true, userRoles: ['admin']),
            preview: true,
            join: true,
            code: false,
            members: true,
          ),
          (
            name: 'grupa prywatna: ani podglądu, ani dołączenia',
            rules: _rules(type: RoomType.privateGroup, member: false),
            preview: false,
            join: false,
            code: false,
            members: false,
          ),
          (
            name: 'już członek',
            rules: _rules(),
            preview: false,
            join: false,
            code: false,
            members: true,
          ),
          (
            name: 'gość bez preview-c-room',
            rules: _rules(member: false, userRoles: ['guest']),
            preview: false,
            join: true,
            code: false,
            members: false,
          ),
          (
            name: 'broadcast: członkowie tylko dla moderacji',
            rules: _rules(broadcast: true),
            preview: false,
            join: false,
            code: false,
            members: false,
          ),
          (
            name: 'broadcast, moderator',
            rules: _rules(broadcast: true, roomRoles: ['moderator']),
            preview: false,
            join: false,
            code: false,
            members: true,
          ),
        ];
    for (final c in cases) {
      test(c.name, () {
        expect(
          [
            c.rules.canPreview,
            c.rules.canJoin,
            c.rules.needsJoinCode,
            c.rules.canViewMembers,
          ],
          [c.preview, c.join, c.code, c.members],
        );
      });
    }
  });

  group('tworzenie', () {
    test('zwykły użytkownik: kanał i grupa; szyfrowanie tylko grupy z E2E', () {
      const rules = CreateRoomRules(
        me: adminMe,
        permissions: defaultPermissions,
        settings: RoomAdminSettings(e2eEnabled: true),
      );
      expect(rules.canCreateChannel, isTrue);
      expect(rules.canCreateGroup, isTrue);
      expect(rules.canEncrypt(private: true), isTrue);
      expect(rules.canEncrypt(private: false), isFalse);
    });

    test('gość: nic; same grupy, gdy create-c zabrane', () {
      final guest = CreateRoomRules(
        me: adminMe.copyWith(roles: ['guest']),
        permissions: defaultPermissions,
      );
      expect(guest.canCreateAny, isFalse);
      const onlyGroups = CreateRoomRules(
        me: adminMe,
        permissions: Permissions({
          'create-p': {'user'},
        }),
      );
      expect(onlyGroups.canCreate(private: true), isTrue);
      expect(onlyGroups.canCreate(private: false), isFalse);
      expect(
        const CreateRoomRules(me: adminMe).canEncrypt(private: true),
        isFalse,
        reason: 'E2E wyłączone domyślnie',
      );
    });
  });

  test('RoomAdminSettings z ustawień serwera', () {
    expect(
      RoomAdminSettings.from(
        const ServerSettings({
          'Favorite_Rooms': false,
          'E2E_Enable': true,
          'Accounts_AllowUserStatusMessageChange': false,
        }),
      ),
      const RoomAdminSettings(
        favoritesEnabled: false,
        e2eEnabled: true,
        statusMessageChange: false,
      ),
    );
    expect(
      RoomAdminSettings.from(const ServerSettings({})),
      const RoomAdminSettings(),
    );
  });
}
