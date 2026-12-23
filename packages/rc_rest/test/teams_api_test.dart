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

/// Zespoły i zaproszenia do pokoi (`RcTeamsApi`, `RcRoomInviteApi`): żądania jak w kliencie
/// web 9.1.2 i odczyt odpowiedzi.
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

  void ok([Json extra = const {}]) =>
      serve((_) => FakeResponse.json({'success': true, ...extra}));

  List<Object?> requests() => [
    for (final r in adapter.requests)
      [r.method, r.endpoint, r.body ?? r.uri.queryParameters],
  ];

  test(
    'moje zespoły (teams.list): strona, liczby kanałów i członków',
    () async {
      ok({
        'total': 2,
        'count': 2,
        'offset': 0,
        'teams': [
          {
            '_id': 'T1',
            'name': 'ekipa',
            'type': 0,
            'roomId': 'R1',
            'createdAt': '2026-11-02T08:30:00.000Z',
            'rooms': 3,
            'numberOfUsers': 7,
          },
          {'_id': 'T2', 'name': 'tajni', 'type': 1, 'roomId': 'R2'},
        ],
      });
      final page = await api.myTeams(offset: 50);
      expect(requests(), [
        [
          'GET',
          'teams.list',
          {'count': '50', 'offset': '50'},
        ],
      ]);
      expect(page.total, 2);
      final [first, second] = page.teams;
      expect(first.id, 'T1');
      expect(first.name, 'ekipa');
      expect(first.roomId, 'R1');
      expect(first.private, isFalse);
      expect(first.channels, 3);
      expect(first.members, 7);
      expect(first.createdAt, DateTime.utc(2026, 11, 2, 8, 30));
      expect(second.private, isTrue);
      expect(second.channels, 0);
      expect(second.members, 0);
      expect(second.createdAt, isNull);
    },
  );

  test('kanały zespołu: filtr, autoJoin, strona i pola kanału', () async {
    ok({
      'total': 3,
      'rooms': [
        {
          '_id': 'R2',
          't': 'p',
          'name': 'kanal',
          'fname': 'Kanał',
          'teamId': 'T1',
          'teamDefault': true,
          'usersCount': 3,
          'topic': 'Plan',
          'u': {'_id': 'u1', 'username': 'bob'},
          'lm': '2026-12-20T10:00:00.000Z',
          'ts': '2026-11-02T08:30:00.000Z',
        },
        {'_id': 'R3', 't': 'c', 'name': 'drugi', 'default': true},
      ],
    });
    final page = await api.teamRooms(
      'T1',
      filter: ' kan ',
      type: TeamRoomFilter.autoJoin,
      offset: 25,
    );
    expect(requests(), [
      [
        'GET',
        'teams.listRooms',
        {
          'teamId': 'T1',
          'filter': 'kan',
          'type': 'autoJoin',
          'count': '25',
          'offset': '25',
        },
      ],
    ]);
    expect(page.total, 3);
    final first = page.rooms.first;
    expect(first.title, 'Kanał');
    expect(first.private, isTrue);
    expect(first.autoJoin, isTrue);
    expect(first.createdAt, DateTime.utc(2026, 11, 2, 8, 30));
    expect(first.topic, 'Plan');
    expect(first.creator?.username, 'bob');
    expect(first.lastMessageAt, DateTime.utc(2026, 12, 20, 10));
    // `default` to kanał domyślny serwera, nie automatyczne dołączanie w zespole.
    expect(page.rooms.last.autoJoin, isFalse);
    expect(page.rooms.last.title, 'drugi');
  });

  test('kanały użytkownika z isLastOwner', () async {
    ok({
      'total': 1,
      'rooms': [
        {'_id': 'R2', 't': 'c', 'name': 'kanal', 'isLastOwner': true},
      ],
    });
    final page = await api.teamRoomsOfUser('T1', 'u1', canUserDelete: true);
    expect(requests(), [
      [
        'GET',
        'teams.listRoomsOfUser',
        {
          'teamId': 'T1',
          'userId': 'u1',
          'canUserDelete': 'true',
          'count': '50',
          'offset': '0',
        },
      ],
    ]);
    expect(page.rooms.single.isLastOwner, isTrue);
  });

  test('informacje o zespole', () async {
    ok({
      'teamInfo': {'_id': 'T1', 'name': 'zespol', 'type': 1, 'roomId': 'R1'},
    });
    expect(
      await api.teamInfo('T1'),
      const Team(id: 'T1', name: 'zespol', roomId: 'R1', private: true),
    );
    expect(requests(), [
      [
        'GET',
        'teams.info',
        {'teamId': 'T1'},
      ],
    ]);
  });

  test('dodanie, wyjęcie i autoJoin kanału', () async {
    serve(
      (request) => FakeResponse.json({
        'success': true,
        if (request.endpoint == 'teams.addRooms')
          'rooms': [
            {'_id': 'R2', 't': 'c', 'name': 'kanal', 'teamId': 'T1'},
          ],
        if (request.endpoint == 'teams.updateRoom')
          'room': {'_id': 'R2', 't': 'c', 'name': 'kanal', 'teamDefault': true},
        if (request.endpoint == 'teams.removeRoom')
          'room': {'_id': 'R2', 't': 'c', 'name': 'kanal'},
      }),
    );
    final added = await api.addTeamRooms('T1', ['R2', 'R3']);
    expect(added.single.teamId, 'T1');
    await api.removeTeamRoom('T1', 'R2');
    final updated = await api.setTeamRoomAutoJoin('R2', autoJoin: true);
    expect(updated.autoJoin, isTrue);
    expect(requests(), [
      [
        'POST',
        'teams.addRooms',
        {
          'teamId': 'T1',
          'rooms': ['R2', 'R3'],
        },
      ],
      [
        'POST',
        'teams.removeRoom',
        {'teamId': 'T1', 'roomId': 'R2'},
      ],
      [
        'POST',
        'teams.updateRoom',
        {'roomId': 'R2', 'isDefault': true},
      ],
    ]);
  });

  test('podpowiedzi pokoi i zespołów', () async {
    serve(
      (request) => FakeResponse.json({
        'success': true,
        if (request.endpoint == 'teams.autocomplete')
          'teams': [
            {
              '_id': 'R9',
              't': 'p',
              'name': 'zespol',
              'fname': 'Zespół',
              'teamId': 'T9',
            },
          ]
        else
          'items': [
            {'_id': 'R2', 't': 'c', 'name': 'kanal', 'avatarETag': 'e1'},
          ],
      }),
    );
    final rooms = await api.roomsAvailableForTeams(' ka');
    expect(
      rooms.single,
      const RoomSuggestion(id: 'R2', name: 'kanal', avatarETag: 'e1'),
    );
    final teams = await api.teamsAutocomplete('ze');
    expect(teams.single.title, 'Zespół');
    expect(teams.single.teamMain, isTrue);
    expect(teams.single.teamId, 'T9');
    expect(teams.single.type, RoomType.privateGroup);
    expect(requests(), [
      [
        'GET',
        'rooms.autocomplete.availableForTeams',
        {'name': 'ka'},
      ],
      [
        'GET',
        'teams.autocomplete',
        {'name': 'ze'},
      ],
    ]);
  });

  test('zamiana w zespół: kanał i grupa mają osobne punkty', () async {
    ok();
    await api.convertToTeam('R1', RoomType.channel);
    await api.convertToTeam('R2', RoomType.privateGroup);
    expect(requests(), [
      [
        'POST',
        'channels.convertToTeam',
        {'channelId': 'R1'},
      ],
      [
        'POST',
        'groups.convertToTeam',
        {'roomId': 'R2'},
      ],
    ]);
  });

  test('zamiana w kanał, opuszczenie, usunięcie i usunięcie członka', () async {
    ok();
    await api.convertTeamToChannel('T1');
    await api.convertTeamToChannel('T1', roomsToRemove: ['R2']);
    await api.leaveTeam('T1');
    await api.leaveTeam('T1', rooms: ['R2']);
    await api.deleteTeam('T1', roomsToRemove: ['R2', 'R3']);
    await api.removeTeamMember('T1', 'u2', rooms: ['R2']);
    await api.removeTeamMember('T1', 'u3');
    expect(requests(), [
      [
        'POST',
        'teams.convertToChannel',
        {'teamId': 'T1'},
      ],
      [
        'POST',
        'teams.convertToChannel',
        {
          'teamId': 'T1',
          'roomsToRemove': ['R2'],
        },
      ],
      [
        'POST',
        'teams.leave',
        {'teamId': 'T1'},
      ],
      [
        'POST',
        'teams.leave',
        {
          'teamId': 'T1',
          'rooms': ['R2'],
        },
      ],
      [
        'POST',
        'teams.delete',
        {
          'teamId': 'T1',
          'roomsToRemove': ['R2', 'R3'],
        },
      ],
      [
        'POST',
        'teams.removeMember',
        {
          'teamId': 'T1',
          'userId': 'u2',
          'rooms': ['R2'],
        },
      ],
      [
        'POST',
        'teams.removeMember',
        {'teamId': 'T1', 'userId': 'u3'},
      ],
    ]);
  });

  test('kanał tworzony w zespole ma teamId w extraData', () async {
    serve(
      (_) => FakeResponse.json({
        'success': true,
        'group': {'_id': 'R5', 't': 'p', 'name': 'nowy', 'teamId': 'T1'},
      }),
    );
    final room = await api.createRoom(
      const CreateRoomRequest(name: 'nowy', private: true, teamId: 'T1'),
    );
    expect(room.teamId, 'T1');
    expect(adapter.requests.single.endpoint, 'groups.create');
    expect(adapter.requests.single.json['extraData'], {
      'encrypted': false,
      'teamId': 'T1',
    });
  });

  test('odpowiedź na zaproszenie do pokoju', () async {
    ok();
    await api.replyToInvite('R1', accept: true);
    await api.replyToInvite('R1', accept: false);
    expect(requests(), [
      [
        'POST',
        'rooms.invite',
        {'roomId': 'R1', 'action': 'accept'},
      ],
      [
        'POST',
        'rooms.invite',
        {'roomId': 'R1', 'action': 'reject'},
      ],
    ]);
  });

  test('błąd serwera bez przedrostka error- jest kodem', () async {
    serve(
      (_) => FakeResponse.json({
        'success': false,
        'error': 'last-owner-can-not-be-removed',
      }, status: 400),
    );
    await expectLater(
      api.leaveTeam('T1'),
      throwsA(
        isA<RcApiException>().having(
          (e) => e.code,
          'code',
          TeamErrorCodes.lastOwner,
        ),
      ),
    );
  });
}
