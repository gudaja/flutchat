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
  me: const Me(id: _me, username: 'r-rest-u2'),
);

final _ok = FakeResponse.json({'success': true});

Json _message(String id, {String? tmid, int ts = 1000}) => {
  '_id': id,
  'rid': 'R1',
  'msg': 'tekst $id',
  'ts': DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true).toIso8601String(),
  '_updatedAt': DateTime.fromMillisecondsSinceEpoch(
    ts,
    isUtc: true,
  ).toIso8601String(),
  'u': {'_id': 'U2', 'username': 'bob'},
  'tmid': ?tmid,
};

/// Wątki, dyskusje i rzadsze operacje na wiadomościach (blok f3-watki w [DioRestApi]).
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

  group('wątki', () {
    test(
      'threadMessages: od najnowszej, przesunięcie i liczba wszystkich',
      () async {
        serve(
          (_) => FakeResponse.json({
            'messages': [_message('A', tmid: 'T'), _message('B', tmid: 'T')],
            'count': 2,
            'offset': 4,
            'total': 9,
            'success': true,
          }),
        );
        final page = await api.threadMessages('T', count: 500, offset: 4);
        final request = only('chat.getThreadMessages');
        expect(request.method, 'GET');
        expect(request.uri.queryParameters, {
          'tmid': 'T',
          'count': '100',
          'offset': '4',
          'sort': '{"ts":-1}',
        });
        expect(page.messages.map((m) => m.id), ['A', 'B']);
        expect(page.messages.first.threadId, 'T');
        expect(page.total, 9);
      },
    );

    test('threadMessages od najstarszej, ujemne przesunięcie to 0', () async {
      serve(
        (_) => FakeResponse.json({
          'messages': <Object>[],
          'total': 0,
          'success': true,
        }),
      );
      await api.threadMessages('T', offset: -3, newestFirst: false);
      expect(only('chat.getThreadMessages').uri.queryParameters, {
        'tmid': 'T',
        'count': '50',
        'offset': '0',
        'sort': '{"ts":1}',
      });
    });

    test('threadChanges: zmienione i usunięte z czasem usunięcia', () async {
      serve(
        (_) => FakeResponse.json({
          'messages': {
            'update': [_message('A', tmid: 'T')],
            'remove': [
              {
                '_id': 'B',
                '_deletedAt': '2026-12-22T23:00:27.705Z',
                'tmid': 'T',
              },
              {'_id': 'C'},
            ],
          },
          'success': true,
        }),
      );
      final changes = await api.threadChanges(
        'T',
        since: DateTime.utc(2026, 12, 22, 23),
      );
      expect(only('chat.syncThreadMessages').uri.queryParameters, {
        'tmid': 'T',
        'updatedSince': '2026-12-22T23:00:00.000Z',
      });
      expect(changes.updated.single.id, 'A');
      expect(changes.removed, [
        (id: 'B', deletedAt: DateTime.utc(2026, 12, 22, 23, 0, 27, 705)),
        (id: 'C', deletedAt: null),
      ]);
    });

    test('threads: wszystkie bez parametru type, tekst przycięty', () async {
      serve(
        (_) => FakeResponse.json({
          'threads': [_message('P')],
          'count': 1,
          'offset': 0,
          'total': 1,
          'success': true,
        }),
      );
      final page = await api.threads('R1', text: '  szukaj ', count: 10);
      expect(only('chat.getThreadsList').uri.queryParameters, {
        'rid': 'R1',
        'count': '10',
        'offset': '0',
        'text': 'szukaj',
      });
      expect(page.messages.single.id, 'P');
      expect(page.total, 1);
    });

    for (final filter in [ThreadFilter.following, ThreadFilter.unread]) {
      test('threads z filtrem ${filter.name}', () async {
        serve(
          (_) => FakeResponse.json({
            'threads': <Object>[],
            'total': 0,
            'success': true,
          }),
        );
        await api.threads('R1', filter: filter, text: ' ', offset: 25);
        expect(only('chat.getThreadsList').uri.queryParameters, {
          'rid': 'R1',
          'count': '25',
          'offset': '25',
          'type': filter.name,
        });
      });
    }
  });

  group('operacje', () {
    final simple = <String, (Future<void> Function(DioRestApi), String, Json)>{
      'readThread': (
        (a) => a.readThread('T'),
        'chat.readThread',
        {'tmid': 'T'},
      ),
      'obserwuj': (
        (a) => a.followThread('T', follow: true),
        'chat.followMessage',
        {'mid': 'T'},
      ),
      'przestań obserwować': (
        (a) => a.followThread('T', follow: false),
        'chat.unfollowMessage',
        {'mid': 'T'},
      ),
      'przypnij': (
        (a) => a.pinMessage('M', pinned: true),
        'chat.pinMessage',
        {'messageId': 'M'},
      ),
      'odepnij': (
        (a) => a.pinMessage('M', pinned: false),
        'chat.unPinMessage',
        {'messageId': 'M'},
      ),
      'gwiazdka': (
        (a) => a.starMessage('M', starred: true),
        'chat.starMessage',
        {'messageId': 'M'},
      ),
      'bez gwiazdki': (
        (a) => a.starMessage('M', starred: false),
        'chat.unStarMessage',
        {'messageId': 'M'},
      ),
      'nieprzeczytane od wiadomości': (
        (a) => a.markUnreadFrom('M'),
        'subscriptions.unread',
        {
          'firstUnreadMessage': {'_id': 'M'},
        },
      ),
      'zgłoszenie': (
        (a) => a.reportMessage('M', 'spam'),
        'chat.reportMessage',
        {'messageId': 'M', 'description': 'spam'},
      ),
    };
    for (final MapEntry(key: name, value: (call, endpoint, body))
        in simple.entries) {
      test(name, () async {
        serve((_) => _ok);
        await call(api);
        final request = adapter.requests.single;
        expect(request.method, 'POST');
        expect(request.endpoint, endpoint);
        expect(request.json, body);
      });
    }

    test('przypięcie bez uprawnienia to RcForbiddenException', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'Not Authorized',
          'errorType': 'error-forbidden',
        }, status: 403),
      );
      await expectLater(
        api.pinMessage('M', pinned: true),
        throwsA(isA<RcForbiddenException>()),
      );
    });

    test('własna wiadomość jako nieprzeczytana: błąd z kodem', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'Not allowed [error-action-not-allowed]',
          'errorType': 'error-action-not-allowed',
          'details': {'method': 'unreadMessages', 'action': 'Unread_messages'},
        }, status: 400),
      );
      await expectLater(
        api.markUnreadFrom('M'),
        throwsA(
          isA<RcForbiddenException>().having(
            (e) => e.code,
            'code',
            'error-action-not-allowed',
          ),
        ),
      );
    });
  });

  group('listy wiadomości', () {
    final lists = <String, (Future<MessagePage> Function(DioRestApi), String)>{
      'przypięte': (
        (a) => a.pinnedMessages('R1', count: 5, offset: 10),
        'chat.getPinnedMessages',
      ),
      'z gwiazdką': (
        (a) => a.starredMessages('R1', count: 5, offset: 10),
        'chat.getStarredMessages',
      ),
      'wzmianki': (
        (a) => a.mentionedMessages('R1', count: 5, offset: 10),
        'chat.getMentionedMessages',
      ),
    };
    for (final MapEntry(key: name, value: (call, endpoint)) in lists.entries) {
      test(name, () async {
        serve(
          (_) => FakeResponse.json({
            'messages': [_message('A'), _message('B')],
            'count': 2,
            'offset': 10,
            'total': 12,
            'success': true,
          }),
        );
        final page = await call(api);
        expect(only(endpoint).uri.queryParameters, {
          'roomId': 'R1',
          'count': '5',
          'offset': '10',
        });
        expect(page.messages.map((m) => m.id), ['A', 'B']);
        expect(page.total, 12);
      });
    }

    test('wyszukiwanie bez liczby wszystkich', () async {
      serve(
        (_) => FakeResponse.json({
          'messages': [_message('A', tmid: 'T')],
          'success': true,
        }),
      );
      final page = await api.searchMessages('R1', 'odp', count: 1, offset: 1);
      expect(only('chat.search').uri.queryParameters, {
        'roomId': 'R1',
        'searchText': 'odp',
        'count': '1',
        'offset': '1',
      });
      expect(page.messages.single.threadId, 'T');
      expect(page.total, isNull);
    });
  });

  group('dyskusje', () {
    test('z wiadomości, z pierwszą wiadomością i osobami', () async {
      serve(
        (_) => FakeResponse.json({
          'discussion': {
            '_id': 'D1',
            'rid': 'D1',
            't': 'p',
            'prid': 'R1',
            'fname': 'dysk',
            'name': 'JYJRwNttFW7uZPf2r',
            'topic': 'pokój',
          },
          'success': true,
        }),
      );
      final room = await api.createDiscussion(
        parentRid: 'R1',
        name: 'dysk',
        parentMessageId: 'M',
        reply: 'pierwsza',
        users: ['bob'],
      );
      final request = only('rooms.createDiscussion');
      expect(request.method, 'POST');
      expect(request.json, {
        'prid': 'R1',
        't_name': 'dysk',
        'pmid': 'M',
        'reply': 'pierwsza',
        'users': ['bob'],
      });
      expect(room.id, 'D1');
      expect(room.parentRoomId, 'R1');
      expect(room.friendlyName, 'dysk');
      expect(room.type, RoomType.privateGroup);
    });

    test('z pokoju: tylko nazwa', () async {
      serve(
        (_) => FakeResponse.json({
          'discussion': {'_id': 'D1', 't': 'c', 'prid': 'R1'},
          'success': true,
        }),
      );
      await api.createDiscussion(parentRid: 'R1', name: 'dysk', reply: '');
      expect(only('rooms.createDiscussion').json, {
        'prid': 'R1',
        't_name': 'dysk',
      });
    });

    test('lista dyskusji pokoju z tekstem i stroną', () async {
      serve(
        (_) => FakeResponse.json({
          'discussions': [
            {'_id': 'D1', 't': 'p', 'prid': 'R1', 'fname': 'pierwsza'},
          ],
          'count': 1,
          'offset': 5,
          'total': 6,
          'success': true,
        }),
      );
      final page = await api.discussions(
        'R1',
        text: ' pier ',
        count: 10,
        offset: 5,
      );
      final request = only('rooms.getDiscussions');
      expect(request.method, 'GET');
      expect(request.uri.queryParameters, {
        'roomId': 'R1',
        'text': 'pier',
        'count': '10',
        'offset': '5',
      });
      expect(page.total, 6);
      expect(page.discussions.single.friendlyName, 'pierwsza');
      expect(page.discussions.single.parentRoomId, 'R1');
    });
  });
}
