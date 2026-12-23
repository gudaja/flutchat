import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _me = 'tvz9qvyjeZygcYaNn';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: _me,
  authToken: 'TOKEN-abc123',
  me: const Me(id: _me, username: 'alice'),
);

final _ok = FakeResponse.json({'success': true});

/// Pokoje, członkowie, role, pliki i powiadomienia (blok f4-pokoje w [DioRestApi]).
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

  RecordedRequest only(String endpoint) =>
      adapter.requests.singleWhere((r) => r.endpoint == endpoint);

  group('lista pokoi', () {
    test('openRoom, leaveRoom, joinRoom z hasłem i bez', () async {
      serve((_) => _ok);
      await api.openRoom('R1');
      await api.leaveRoom('R1');
      await api.joinRoom('R1');
      await api.joinRoom('R2', joinCode: 'tajne');
      await api.joinRoom('R3', joinCode: '');
      expect(
        adapter.requests.map((r) => [r.method, r.endpoint, r.body]).toList(),
        [
          [
            'POST',
            'rooms.open',
            {'roomId': 'R1'},
          ],
          [
            'POST',
            'rooms.leave',
            {'roomId': 'R1'},
          ],
          [
            'POST',
            'rooms.join',
            {'roomId': 'R1'},
          ],
          [
            'POST',
            'rooms.join',
            {'roomId': 'R2', 'joinCode': 'tajne'},
          ],
          [
            'POST',
            'rooms.join',
            {'roomId': 'R3'},
          ],
        ],
      );
    });

    test('ostatni właściciel: RcApiException z kodem', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error':
              'You are the last owner. Please set new owner before leaving '
              'the room. [error-you-are-last-owner]',
          'errorType': 'error-you-are-last-owner',
          'details': {'method': 'leaveRoom'},
        }, status: 400),
      );
      await expectLater(
        api.leaveRoom('R1'),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            RoomErrorCodes.lastOwner,
          ),
        ),
      );
    });

    test('sam kod w polu error (rooms.hide drugi raz) jest kodem', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'error-room-already-hidden',
        }, status: 400),
      );
      await expectLater(
        api.hideRoom('R1'),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            RoomErrorCodes.alreadyHidden,
          ),
        ),
      );
    });

    test('komunikat ze spacjami nie jest kodem', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'error something happened',
        }, status: 400),
      );
      await expectLater(
        api.openRoom('R1'),
        throwsA(isA<RcApiException>().having((e) => e.code, 'code', isNull)),
      );
    });
  });

  group('tworzenie', () {
    test('kanał: tylko do odczytu, temat i członkowie', () async {
      serve(
        (_) => FakeResponse.json({
          'channel': {
            '_id': 'C1',
            't': 'c',
            'name': 'nowy',
            'ro': true,
            'topic': 'Temat',
          },
          'success': true,
        }),
      );
      final room = await api.createRoom(
        const CreateRoomRequest(
          name: 'nowy',
          readOnly: true,
          members: ['bob'],
          topic: '  Temat ',
        ),
      );
      expect(only('channels.create').body, {
        'name': 'nowy',
        'members': ['bob'],
        'readOnly': true,
        'extraData': {'topic': 'Temat'},
      });
      expect(room.id, 'C1');
      expect(room.readOnly, isTrue);
    });

    test('grupa broadcast: readOnly wymuszone, bez pustych pól', () async {
      serve(
        (_) => FakeResponse.json({
          'group': {'_id': 'G1', 't': 'p', 'name': 'g', 'broadcast': true},
          'success': true,
        }),
      );
      final room = await api.createRoom(
        const CreateRoomRequest(
          name: 'g',
          private: true,
          broadcast: true,
          topic: ' ',
        ),
      );
      // `encrypted: false` jawnie: przy E2E_Enabled_Default_PrivateRooms serwer bez tego
      // szyfruje grupę (`encrypted ?? true`), choć formularz mówi „bez szyfrowania”.
      expect(only('groups.create').body, {
        'name': 'g',
        'readOnly': true,
        'extraData': {'broadcast': true, 'encrypted': false},
      });
      expect(room.type, RoomType.privateGroup);
      expect(room.broadcast, isTrue);
    });

    test('zajęta nazwa: kod błędu', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error':
              "A channel with name 'x' exists [error-duplicate-channel-name]",
          'errorType': 'error-duplicate-channel-name',
        }, status: 400),
      );
      await expectLater(
        api.createRoom(const CreateRoomRequest(name: 'x')),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            RoomErrorCodes.duplicateName,
          ),
        ),
      );
    });

    test('roomNameExists', () async {
      serve((_) => FakeResponse.json({'exists': true, 'success': true}));
      expect(await api.roomNameExists('ala ma'), isTrue);
      expect(only('rooms.nameExists').uri.queryParameters, {
        'roomName': 'ala ma',
      });
    });
  });

  test('subscription: null, gdy nie należę', () async {
    var member = false;
    serve(
      (_) => FakeResponse.json({
        'subscription': member
            ? {
                '_id': 'S1',
                'rid': 'R1',
                't': 'c',
                'roles': ['owner'],
              }
            : null,
        'success': true,
      }),
    );
    expect(await api.subscription('R1'), isNull);
    member = true;
    final sub = await api.subscription('R1');
    expect(sub?.roles, ['owner']);
    expect(adapter.requests.last.uri.queryParameters, {'roomId': 'R1'});
  });

  test(
    'saveRoomSettings: rid i zmienione pola; pusta zmiana bez żądania',
    () async {
      serve((_) => FakeResponse.json({'rid': 'R1', 'success': true}));
      await api.saveRoomSettings('R1', const RoomSettingsChange());
      expect(adapter.requests, isEmpty);
      await api.saveRoomSettings(
        'R1',
        const RoomSettingsChange(topic: 'T', private: true, joinCode: ''),
      );
      expect(only('rooms.saveRoomSettings').body, {
        'rid': 'R1',
        'roomTopic': 'T',
        'roomType': 'p',
        'joinCode': '',
      });
    },
  );

  group('członkowie', () {
    Json member(String id, {List<String>? roles}) => {
      '_id': id,
      'username': 'u$id',
      'status': 'online',
      'subscription': {'_id': 's$id', 'roles': ?roles},
      'roles': ?roles,
    };

    test('kanał: membersOrderedByRole z filtrem, status[] i stroną', () async {
      serve(
        (_) => FakeResponse.json({
          'members': [
            member('1', roles: ['owner']),
            member('2'),
          ],
          'count': 2,
          'offset': 10,
          'total': 12,
          'success': true,
        }),
      );
      final page = await api.roomMembers(
        'R1',
        RoomType.channel,
        filter: ' al ',
        statuses: const ['online', 'away'],
        offset: 10,
        count: 500,
      );
      final request = only('rooms.membersOrderedByRole');
      expect(request.uri.queryParametersAll, {
        'roomId': ['R1'],
        'count': ['100'],
        'offset': ['10'],
        'filter': ['al'],
        'status[]': ['online', 'away'],
      });
      expect(request.headers['X-Auth-Token'], 'TOKEN-abc123');
      expect(page.total, 12);
      expect(page.members.first.hasRole(RoomRole.owner), isTrue);
      expect(page.members.last.roles, isEmpty);
    });

    test('rozmowa bezpośrednia: im.members, bez pustego filtra', () async {
      serve(
        (_) => FakeResponse.json({
          'members': [member('1')],
          'success': true,
        }),
      );
      final page = await api.roomMembers('D1', RoomType.direct, offset: 3);
      expect(only('im.members').uri.queryParametersAll, {
        'roomId': ['D1'],
        'count': ['50'],
        'offset': ['3'],
      });
      expect(page.total, 4, reason: 'bez total: przesunięcie + strona');
    });

    test('role: właściwy endpoint dla typu i operacji', () async {
      serve((_) => _ok);
      await api.setRoomRole(
        'R1',
        RoomType.channel,
        'U2',
        RoomRole.owner,
        granted: true,
      );
      await api.setRoomRole(
        'R1',
        RoomType.privateGroup,
        'U2',
        RoomRole.moderator,
        granted: false,
      );
      await api.setRoomRole(
        'R1',
        RoomType.channel,
        'U2',
        RoomRole.leader,
        granted: false,
      );
      expect(adapter.requests.map((r) => r.endpoint), [
        'channels.addOwner',
        'groups.removeModerator',
        'channels.removeLeader',
      ]);
      expect(adapter.requests.first.body, {'roomId': 'R1', 'userId': 'U2'});
      expect(
        () => api.setRoomRole(
          'D1',
          RoomType.direct,
          'U2',
          RoomRole.owner,
          granted: true,
        ),
        throwsArgumentError,
      );
    });

    test('zaproszenie i usunięcie', () async {
      serve((_) => _ok);
      await api.inviteToRoom('R1', RoomType.privateGroup, 'U2');
      await api.kickFromRoom('R1', RoomType.channel, 'U3');
      expect(adapter.requests.map((r) => [r.endpoint, r.body]).toList(), [
        [
          'groups.invite',
          {'roomId': 'R1', 'userId': 'U2'},
        ],
        [
          'channels.kick',
          {'roomId': 'R1', 'userId': 'U3'},
        ],
      ]);
      expect(
        () => api.inviteToRoom('D1', RoomType.direct, 'U2'),
        throwsArgumentError,
      );
    });
  });

  test('pliki: endpoint typu, sortowanie, filtry', () async {
    serve(
      (_) => FakeResponse.json({
        'files': [
          {
            '_id': 'F1',
            'name': 'a.png',
            'type': 'image/png',
            'size': 10,
            'uploadedAt': '2026-12-22T10:00:00.000Z',
            'user': {'_id': 'U1', 'username': 'alice'},
          },
        ],
        'count': 1,
        'offset': 0,
        'total': 7,
        'success': true,
      }),
    );
    final page = await api.roomFiles(
      'G1',
      RoomType.privateGroup,
      typeGroup: 'image',
      name: ' a ',
    );
    expect(only('groups.files').uri.queryParameters, {
      'roomId': 'G1',
      'count': '50',
      'offset': '0',
      'sort': '{"uploadedAt":-1}',
      'typeGroup': 'image',
      'name': 'a',
    });
    expect(page.total, 7);
    expect(page.files.single.isImage, isTrue);
    await api.roomFiles('D1', RoomType.direct, name: '');
    expect(adapter.requests.last.endpoint, 'im.files');
    expect(
      adapter.requests.last.uri.queryParameters.containsKey('name'),
      isFalse,
    );
  });

  test('saveRoomNotifications: napisy w notifications', () async {
    serve((_) => _ok);
    await api.saveRoomNotifications(
      'R1',
      const RoomNotificationSettings(
        muteGroupMentions: true,
        mobile: NotificationLevel.nothing,
      ),
    );
    expect(only('rooms.saveNotification').body, {
      'roomId': 'R1',
      'notifications': {
        'disableNotifications': '0',
        'muteGroupMentions': '1',
        'hideUnreadStatus': '0',
        'hideMentionStatus': '0',
        'desktopNotifications': 'default',
        'mobilePushNotifications': 'nothing',
        'emailNotifications': 'default',
        'audioNotificationValue': 'default',
      },
    });
  });
}
