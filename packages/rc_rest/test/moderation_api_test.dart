import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: 'me',
  authToken: 'TOKEN-abc123',
  me: const Me(id: 'me', username: 'alice'),
);

final _ok = FakeResponse.json({'success': true});

/// Moderacja pokoju, karta użytkownika i zespoły (`RcRoomModerationApi`).
void main() {
  late FakeAdapter adapter;
  late DioRestApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
    );
  }

  List<Object?> requests() => [
    for (final r in adapter.requests)
      [r.method, r.endpoint, r.body ?? r.uri.queryParameters],
  ];

  test('role w pokoju z rooms.roles', () async {
    serve(
      (_) => FakeResponse.json({
        'success': true,
        'roles': [
          {
            'rid': 'R1',
            'u': {'_id': 'u1', 'username': 'bob', 'name': 'Bob'},
            'roles': ['owner', 'moderator'],
          },
        ],
      }),
    );
    final roles = await api.roomRoles('R1');
    expect(roles.single.user.username, 'bob');
    expect(roles.single.has(RoomRole.moderator), isTrue);
    expect(requests(), [
      [
        'GET',
        'rooms.roles',
        {'rid': 'R1'},
      ],
    ]);
  });

  test('users.info po loginie', () async {
    serve(
      (_) => FakeResponse.json({
        'success': true,
        'user': {
          '_id': 'u1',
          'username': 'bob',
          'name': 'Bob',
          'status': 'away',
          'bio': 'Hej',
          'utcOffset': 2,
          'roles': ['user'],
        },
      }),
    );
    final info = await api.userInfo(username: 'bob');
    expect(info.user, const UserRef(id: 'u1', username: 'bob', name: 'Bob'));
    expect(info.status, UserPresence.away);
    expect(info.bio, 'Hej');
    expect(info.utcOffset, 2);
    expect(adapter.requests.single.uri.queryParameters, {'username': 'bob'});
  });

  test('wyciszenie, ban, ignorowanie, blokada, zgłoszenie', () async {
    serve((_) => _ok);
    await api.setMuted('R1', 'u1', muted: true);
    await api.setMuted('R1', 'u1', muted: false);
    await api.setBanned('R1', 'u1', banned: true);
    await api.setBanned('R1', 'u1', banned: false);
    await api.setIgnored('R1', 'u1', ignored: true);
    await api.setBlocked('D1', blocked: true);
    await api.reportUser('u1', 'spam');
    final user = {'roomId': 'R1', 'userId': 'u1'};
    expect(requests(), [
      ['POST', 'rooms.muteUser', user],
      ['POST', 'rooms.unmuteUser', user],
      ['POST', 'rooms.banUser', user],
      ['POST', 'rooms.unbanUser', user],
      [
        'GET',
        'chat.ignoreUser',
        {'rid': 'R1', 'userId': 'u1', 'ignore': 'true'},
      ],
      [
        'POST',
        'im.blockUser',
        {'roomId': 'D1', 'block': true},
      ],
      [
        'POST',
        'moderation.reportUser',
        {'userId': 'u1', 'description': 'spam'},
      ],
    ]);
  });

  test('archiwizacja i usunięcie pokoju albo zespołu', () async {
    serve((_) => _ok);
    await api.setArchived('R1', archived: true);
    await api.setArchived('R1', archived: false);
    await api.deleteRoom('R1');
    await api.deleteRoom('R2', teamId: 'T2');
    expect(requests(), [
      [
        'POST',
        'rooms.changeArchivationState',
        {'rid': 'R1', 'action': 'archive'},
      ],
      [
        'POST',
        'rooms.changeArchivationState',
        {'rid': 'R1', 'action': 'unarchive'},
      ],
      [
        'POST',
        'rooms.delete',
        {'roomId': 'R1'},
      ],
      [
        'POST',
        'teams.delete',
        {'teamId': 'T2'},
      ],
    ]);
  });

  test('zespół: teams.create, potem pokój główny z rooms.info', () async {
    serve(
      (request) => switch (request.endpoint) {
        'teams.create' => FakeResponse.json({
          'success': true,
          'team': {'_id': 'T1', 'roomId': 'R9'},
        }),
        _ => FakeResponse.json({
          'success': true,
          'room': {
            '_id': 'R9',
            't': 'p',
            'name': 'zespol',
            'teamId': 'T1',
            'teamMain': true,
          },
        }),
      },
    );
    final room = await api.createRoom(
      const CreateRoomRequest(
        name: 'zespol',
        private: true,
        members: ['bob'],
        topic: 'Plan',
        team: true,
      ),
    );
    expect(room.teamMain, isTrue);
    expect(requests().first, [
      'POST',
      'teams.create',
      {
        'name': 'zespol',
        'type': 1,
        'members': ['bob'],
        'room': {
          'readOnly': false,
          'extraData': {'encrypted': false, 'topic': 'Plan'},
        },
      },
    ]);
    expect(adapter.requests.last.endpoint, 'rooms.info');
  });

  test('pokoje zespołu z teams.listRooms', () async {
    serve(
      (_) => FakeResponse.json({
        'success': true,
        'total': 1,
        'rooms': [
          {
            '_id': 'R2',
            't': 'c',
            'name': 'kanal',
            'teamDefault': true,
            'usersCount': 3,
          },
        ],
      }),
    );
    final page = await api.teamRooms('T1');
    expect(page.total, 1);
    expect(page.rooms.single.name, 'kanal');
    expect(page.rooms.single.autoJoin, isTrue);
    expect(adapter.requests.single.uri.queryParameters['teamId'], 'T1');
  });
}
