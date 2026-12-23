import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _token = 'TOKEN-abc123';
const _me = 'tvz9qvyjeZygcYaNn';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: _me,
  authToken: _token,
  me: const Me(id: _me, username: 'r-rest-u2'),
);

final _ok = FakeResponse.json({'success': true});

/// Odpowiedź `GET me`: te same pola co `me` w odpowiedzi logowania.
FakeResponse _meResponse() {
  final data = fixtureJson('login_success.json')['data']! as Json;
  return FakeResponse.json({...data['me']! as Json, 'success': true});
}

Json _message(
  String id, {
  String rid = 'R1',
  String uid = _me,
  int ts = 1000,
  int? updatedAt,
  String msg = 'tekst',
}) => {
  '_id': id,
  'rid': rid,
  'msg': msg,
  'ts': DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true).toIso8601String(),
  '_updatedAt': DateTime.fromMillisecondsSinceEpoch(
    updatedAt ?? ts,
    isUtc: true,
  ).toIso8601String(),
  'u': {'_id': uid, 'username': 'x'},
};

void main() {
  late FakeAdapter adapter;
  late DioRestApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    // Po 429 klient ponawia; zegar atrapy nie czeka naprawdę.
    api = DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
    );
  }

  RecordedRequest only(String endpoint) =>
      adapter.requests.singleWhere((r) => r.endpoint == endpoint);

  group('uwierzytelnienie i adresy', () {
    test(
      'każde żądanie ma nagłówki sesji, token nigdy nie trafia do adresu',
      () async {
        serve((r) => r.endpoint == 'me' ? _meResponse() : _ok);
        await api.me();
        await api.markRead('R1');
        for (final request in adapter.requests) {
          expect(request.headers['X-User-Id'], _me);
          expect(request.headers['X-Auth-Token'], _token);
          expect(request.uri.toString(), isNot(contains(_token)));
          expect(request.uri.path, startsWith('/chat/api/v1/'));
        }
      },
    );
  });

  group('me i logout', () {
    test('me', () async {
      serve((_) => _meResponse());
      final me = await api.me();
      expect(me.username, 'r-rest-u2');
      expect(only('me').method, 'GET');
    });

    test(
      'logout to POST logout z pustą odpowiedzią, nie users.logout',
      () async {
        serve((_) => FakeResponse(200, ''));
        await api.logout();
        final request = adapter.requests.single;
        expect(request.method, 'POST');
        expect(request.endpoint, 'logout');
      },
    );

    test('logout na nieważnym tokenie kończy się bez błędu', () async {
      serve(
        (_) => FakeResponse.fixture('error_unauthenticated.json', status: 401),
      );
      await api.logout();
    });

    test(
      'odrzucony token zgłasza się przez onUnauthorized, poza logout',
      () async {
        var rejected = 0;
        DioRestApi serving(String fixture, int status) => DioRestApi(
          _session,
          dio: fakeDio(
            FakeAdapter((_) => FakeResponse.fixture(fixture, status: status)),
          ),
          onUnauthorized: () => rejected++,
        );
        final unauthorized = serving('error_unauthenticated.json', 401);
        await unauthorized.logout();
        expect(rejected, 0);
        await expectLater(
          unauthorized.me(),
          throwsA(isA<RcUnauthorizedException>()),
        );
        await expectLater(
          unauthorized.markRead('R'),
          throwsA(isA<RcUnauthorizedException>()),
        );
        expect(rejected, 2);
        await expectLater(
          serving('error_forbidden.json', 403).me(),
          throwsA(isA<RcForbiddenException>()),
        );
        expect(rejected, 2);
      },
    );
  });

  group('listy pokoi', () {
    test('subscriptions bez updatedSince', () async {
      serve((_) => FakeResponse.fixture('subscriptions_get.json'));
      final delta = await api.subscriptions();
      expect(only('subscriptions.get').uri.queryParameters, isEmpty);
      expect(delta.updated, hasLength(7));
      expect(delta.removedIds, isEmpty);
      expect(delta.updated.map((s) => s.type), contains(RoomType.direct));
    });

    test('subscriptions z updatedSince w ISO UTC i id usuniętych', () async {
      serve((_) => FakeResponse.fixture('subscriptions_get_delta.json'));
      final delta = await api.subscriptions(
        updatedSince: DateTime.utc(2026, 12, 22, 20, 52, 49, 1),
      );
      expect(only('subscriptions.get').uri.queryParameters, {
        'updatedSince': '2026-12-22T20:52:49.001Z',
      });
      expect(delta.removedIds, ['6b2ae320dc182f7c2617563f']);
    });

    test('rooms i delta', () async {
      serve(
        (r) => FakeResponse.fixture(
          r.uri.queryParameters.containsKey('updatedSince')
              ? 'rooms_get_delta.json'
              : 'rooms_get.json',
        ),
      );
      final all = await api.rooms();
      expect(all.updated, hasLength(7));
      expect(all.updated.first.lastMessage, isNotNull);
      final delta = await api.rooms(updatedSince: DateTime.utc(2026));
      expect(delta.updated, isEmpty);
      expect(delta.removedIds, ['6b2ae320dc182f7c2617563e']);
    });

    test('room', () async {
      final room = (fixtureJson('rooms_get.json')['update']! as List).first;
      serve((_) => FakeResponse.json({'room': room, 'success': true}));
      final result = await api.room('RID');
      expect(only('rooms.info').uri.queryParameters, {'roomId': 'RID'});
      expect(result.id, (room as Json)['_id']);
    });
  });

  group('history', () {
    test('kształt żądania i odpowiedzi z fixture', () async {
      serve((_) => FakeResponse.fixture('rooms_history.json'));
      final page = await api.history('RID', count: 20);
      expect(only('rooms.history').uri.queryParameters, {
        'roomId': 'RID',
        'count': '20',
        'showThreadMessages': 'false',
      });
      expect(page.messages, hasLength(4));
      final previous =
          (fixtureJson('rooms_history.json')['cursor']! as Json)['previous']!
              as String;
      expect(page.older, '${int.parse(previous) + 1}');
      expect(page.newer, isNull);
    });

    test(
      'kursory older, newer i aroundId trafiają do właściwych parametrów',
      () async {
        serve(
          (_) => FakeResponse.json({
            'messages': <Object>[],
            'cursor': {'next': null, 'previous': null},
            'success': true,
          }),
        );
        await api.history('R', older: '100');
        await api.history('R', newer: '200');
        await api.history('R', aroundId: 'M1', count: 500);
        final [a, b, c] = adapter.requests
            .map((r) => r.uri.queryParameters)
            .toList();
        expect(a['previous'], '100');
        expect(a.containsKey('next'), isFalse);
        expect(b['next'], '200');
        expect(c['aroundId'], 'M1');
        expect(c['count'], '100');
      },
    );

    test('dwa kursory naraz to błąd programisty', () {
      serve((_) => _ok);
      expect(
        () => api.history('R', older: '1', newer: '2'),
        throwsArgumentError,
      );
    });

    test('newer przesunięty o 1 ms w dół, null zostaje null', () async {
      serve(
        (_) => FakeResponse.json({
          'messages': [_message('A', ts: 500)],
          'cursor': {'next': '500', 'previous': null},
          'success': true,
        }),
      );
      final page = await api.history('R', older: '600');
      expect(page.newer, '499');
      expect(page.older, isNull);
    });

    test('bez postępu kursor zostaje nieprzesunięty', () async {
      serve(
        (_) => FakeResponse.json({
          'messages': [_message('A', ts: 99), _message('B', ts: 99)],
          'cursor': {'next': '99', 'previous': '99'},
          'success': true,
        }),
      );
      expect((await api.history('R', older: '100')).older, '99');
      expect((await api.history('R', newer: '98')).newer, '99');
    });

    test(
      'pełna historia z kolizjami czasu: nic nie ginie, pętla się kończy',
      () async {
        final server = _HistoryServer(130);
        serve(server.handle);
        final seen = <String>{};
        String? older;
        var pages = 0;
        do {
          final page = await api.history('R', count: 10, older: older);
          seen.addAll(page.messages.map((m) => m.id));
          older = page.older;
          expect(++pages, lessThan(40));
        } while (older != null);
        expect(seen, server.ids.toSet());
      },
    );

    test('w przód od najstarszej: nic nie ginie', () async {
      final server = _HistoryServer(130);
      serve(server.handle);
      final seen = <String>{};
      String? newer = '0';
      var pages = 0;
      while (newer != null) {
        final page = await api.history('R', count: 10, newer: newer);
        seen.addAll(page.messages.map((m) => m.id));
        newer = page.newer;
        expect(++pages, lessThan(40));
      }
      expect(seen, server.ids.toSet());
    });

    test('grupa o jednym czasie większa niż strona nie zapętla', () async {
      final server = _HistoryServer(30, sameTs: 25);
      serve(server.handle);
      String? older;
      var pages = 0;
      do {
        older = (await api.history('R', count: 10, older: older)).older;
        expect(++pages, lessThan(20));
      } while (older != null);
    });
  });

  group('zmiany po kursorze', () {
    test('updatedMessages: kształt żądania, kursor cofnięty o 1 ms', () async {
      serve(
        (_) => FakeResponse.json({
          'result': {
            'updated': [_message('A', ts: 10, updatedAt: 1797971979004)],
            'deleted': <Object>[],
            'cursor': {'next': '1797971979005', 'previous': '1797971979004'},
          },
          'success': true,
        }),
      );
      final page = await api.updatedMessages(
        'R',
        cursor: '1797971979000',
        count: 2,
      );
      expect(only('chat.syncMessages').uri.queryParameters, {
        'roomId': 'R',
        'type': 'UPDATED',
        'next': '1797971979000',
        'count': '2',
      });
      expect(page.updated.single.id, 'A');
      expect(page.deleted, isEmpty);
      expect(page.next, '1797971979004');
    });

    test('deletedMessages: id i czas usunięcia, koniec to null', () async {
      serve(
        (_) => FakeResponse.json({
          'result': {
            'updated': <Object>[],
            'deleted': [
              {'_id': 'D1', '_deletedAt': '2026-12-22T20:52:49.739Z'},
            ],
            'cursor': {'next': null, 'previous': '1797972769739'},
          },
          'success': true,
        }),
      );
      final page = await api.deletedMessages('R', cursor: '0');
      expect(only('chat.syncMessages').uri.queryParameters['type'], 'DELETED');
      expect(only('chat.syncMessages').uri.queryParameters['count'], '100');
      expect(page.deleted.single.id, 'D1');
      expect(
        page.deleted.single.deletedAt,
        DateTime.utc(2026, 12, 22, 20, 52, 49, 739),
      );
      expect(page.next, isNull);
    });

    test('kolizje _updatedAt na granicy strony: nic nie ginie', () async {
      final server = _SyncServer(57);
      serve(server.handle);
      final seen = <String>{};
      String? next = '0';
      var pages = 0;
      while (next != null) {
        final page = await api.updatedMessages('R', cursor: next, count: 5);
        seen.addAll(page.updated.map((m) => m.id));
        next = page.next;
        expect(++pages, lessThan(40));
      }
      expect(seen, server.ids.toSet());
    });

    // Masowa zmiana (np. zmiana nazwy użytkownika, `updateMany`) nadaje wielu wiadomościom ten sam
    // `_updatedAt`. Kursor serwera (`$gt`) nie umie przejść przez taką grupę większą niż strona.
    for (final (name, group) in <(String, ({int from, int size})?)>[
      ('bez grupy', null),
      ('w środku', (from: 9, size: 23)),
      ('tuż za kursorem', (from: 0, size: 12)),
      ('na końcu', (from: 40, size: 17)),
    ]) {
      test('zmiany: wszystkie strony, grupa o jednym czasie ($name)', () async {
        final server = _ChangesServer(57, group: group);
        serve(server.handle);
        final seen = <String>{};
        String? next = '${_ChangesServer.base}';
        var pages = 0;
        while (next != null) {
          final page = await api.updatedMessages('R', cursor: next, count: 5);
          seen.addAll(page.updated.map((m) => m.id));
          next = page.next;
          expect(++pages, lessThan(30));
        }
        expect(seen, server.updatedIds);
      });

      test('usunięcia w innej kolejności niż _updatedAt ($name)', () async {
        final server = _ChangesServer(57, group: group);
        serve(server.handle);
        final seen = <String>{};
        String? next = '${_ChangesServer.base}';
        var pages = 0;
        while (next != null) {
          final page = await api.deletedMessages('R', cursor: next, count: 5);
          seen.addAll(page.deleted.map((d) => d.id));
          next = page.next;
          expect(++pages, lessThan(30));
        }
        expect(seen, server.deletedIds);
      });
    }

    test(
      'grupa większa niż strona: reszta zmian w jednym żądaniu lastUpdate',
      () async {
        final server = _ChangesServer(20, group: (from: 3, size: 8));
        serve(server.handle);
        final first = await api.updatedMessages(
          'R',
          cursor: '${_ChangesServer.base}',
          count: 5,
        );
        // Strona 1: wiadomości 1–3 i początek grupy 4–11; kursor 1 ms przed grupą.
        expect(first.next, '${_ChangesServer.base + 3}');
        final second = await api.updatedMessages(
          'R',
          cursor: first.next!,
          count: 5,
        );
        final requests = adapter.requests
            .where((r) => r.uri.path.endsWith('chat.syncMessages'))
            .toList();
        expect(requests, hasLength(3));
        expect(requests.last.uri.queryParameters, {
          'roomId': 'R',
          'lastUpdate': DateTime.fromMillisecondsSinceEpoch(
            _ChangesServer.base + 3,
            isUtc: true,
          ).toIso8601String(),
        });
        // Wszystko od grupy do końca, rosnąco; dalej nie ma czego pobierać.
        expect(second.next, isNull);
        expect(
          second.updated.map((m) => m.id),
          unorderedEquals([for (var i = 4; i <= 20; i++) 'U$i']),
        );
        expect(
          second.updated.map((m) => m.updatedAt!.millisecondsSinceEpoch),
          orderedEquals(
            second.updated
                .map((m) => m.updatedAt!.millisecondsSinceEpoch)
                .toList()
              ..sort(),
          ),
        );
      },
    );
  });

  group('message', () {
    test('zwraca wiadomość', () async {
      serve(
        (_) => FakeResponse.json({'message': _message('M1'), 'success': true}),
      );
      final message = await api.message('M1');
      expect(only('chat.getMessage').uri.queryParameters, {'msgId': 'M1'});
      expect(message!.id, 'M1');
    });

    test('brak wiadomości to null', () async {
      serve((_) => FakeResponse.json({'success': false}, status: 400));
      expect(await api.message('M1'), isNull);
    });

    test('brak dostępu to wyjątek', () async {
      serve((_) => FakeResponse.fixture('error_forbidden.json', status: 403));
      await expectLater(
        api.message('M1'),
        throwsA(isA<RcForbiddenException>()),
      );
    });
  });

  group('sendMessage', () {
    test('kształt żądania: własne _id, bez tshow poza wątkiem', () async {
      serve(
        (r) => FakeResponse.json({'message': _message('ID1'), 'success': true}),
      );
      final message = await api.sendMessage(
        id: 'ID1',
        rid: 'R1',
        text: 'cześć',
        showInChannel: true,
      );
      expect(only('chat.sendMessage').method, 'POST');
      expect(only('chat.sendMessage').json, {
        'message': {'_id': 'ID1', 'rid': 'R1', 'msg': 'cześć'},
      });
      expect(message.id, 'ID1');
    });

    test('odpowiedź w wątku z tshow', () async {
      serve(
        (r) => FakeResponse.json({'message': _message('ID1'), 'success': true}),
      );
      await api.sendMessage(
        id: 'ID1',
        rid: 'R1',
        text: 'x',
        threadId: 'T1',
        showInChannel: true,
      );
      expect(only('chat.sendMessage').json['message'], {
        '_id': 'ID1',
        'rid': 'R1',
        'msg': 'x',
        'tmid': 'T1',
        'tshow': true,
      });
    });

    Handler duplicate(Json? saved) =>
        (r) => switch (r.endpoint) {
          'chat.sendMessage' => FakeResponse.fixture(
            'error_send_duplicate_id.json',
            status: 400,
          ),
          'chat.getMessage' =>
            saved == null
                ? FakeResponse.json({'success': false}, status: 400)
                : FakeResponse.json({'message': saved, 'success': true}),
          _ => FakeResponse(404, 'x'),
        };

    test(
      'istniejące _id naszej wiadomości w tym pokoju: zwraca zapisaną',
      () async {
        serve(duplicate(_message('ID1', msg: 'z serwera')));
        final message = await api.sendMessage(id: 'ID1', rid: 'R1', text: 'x');
        expect(message.text, 'z serwera');
        expect(only('chat.getMessage').uri.queryParameters, {'msgId': 'ID1'});
      },
    );

    test('istniejące _id cudzej wiadomości: błąd', () async {
      serve(duplicate(_message('ID1', uid: 'inny')));
      await expectLater(
        api.sendMessage(id: 'ID1', rid: 'R1', text: 'x'),
        throwsA(isA<RcApiException>()),
      );
    });

    test('istniejące _id naszej wiadomości w innym pokoju: błąd', () async {
      serve(duplicate(_message('ID1', rid: 'R2')));
      await expectLater(
        api.sendMessage(id: 'ID1', rid: 'R1', text: 'x'),
        throwsA(isA<RcApiException>()),
      );
    });

    test('odmowa bez zapisanej wiadomości: pierwotny błąd', () async {
      serve(duplicate(null));
      await expectLater(
        api.sendMessage(id: 'ID1', rid: 'R1', text: 'x'),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.message,
            'message',
            contains("reading 'u'"),
          ),
        ),
      );
    });

    test('błąd sieci, wiadomość dotarła: zwraca zapisaną', () async {
      serve(
        (r) => r.endpoint == 'chat.sendMessage'
            ? throw networkError(r)
            : FakeResponse.json({'message': _message('ID1'), 'success': true}),
      );
      final message = await api.sendMessage(id: 'ID1', rid: 'R1', text: 'x');
      expect(message.id, 'ID1');
    });

    test('błąd sieci przy sprawdzaniu: pierwotny błąd sieci', () async {
      serve((r) => throw networkError(r));
      await expectLater(
        api.sendMessage(id: 'ID1', rid: 'R1', text: 'x'),
        throwsA(isA<RcNetworkException>()),
      );
      expect(adapter.requests.map((r) => r.endpoint), [
        'chat.sendMessage',
        'chat.getMessage',
      ]);
    });

    test(
      'odmowa z kodem (np. za długa) nie sprawdza chat.getMessage',
      () async {
        serve(
          (_) => FakeResponse.json({
            'success': false,
            'error': 'Message too long [error-message-size-exceeded]',
            'errorType': 'error-message-size-exceeded',
          }, status: 400),
        );
        await expectLater(
          api.sendMessage(id: 'ID1', rid: 'R1', text: 'x'),
          throwsA(
            isA<RcApiException>().having(
              (e) => e.code,
              'code',
              'error-message-size-exceeded',
            ),
          ),
        );
        expect(adapter.requests, hasLength(1));
      },
    );
  });

  group('operacje na wiadomościach i pokojach', () {
    test('updateMessage', () async {
      serve(
        (_) => FakeResponse.json({
          'message': {
            ..._message('M1', msg: 'nowy'),
            'editedAt': '2026-12-22T20:00:00.000Z',
          },
          'success': true,
        }),
      );
      final message = await api.updateMessage(
        rid: 'R1',
        id: 'M1',
        text: 'nowy',
      );
      expect(only('chat.update').json, {
        'roomId': 'R1',
        'msgId': 'M1',
        'text': 'nowy',
      });
      expect(message.isEdited, isTrue);
    });

    final simple = <String, (Future<void> Function(DioRestApi), String, Json)>{
      'deleteMessage': (
        (a) => a.deleteMessage(rid: 'R1', id: 'M1'),
        'chat.delete',
        {'roomId': 'R1', 'msgId': 'M1'},
      ),
      'react dodaj': (
        (a) => a.react(id: 'M1', emoji: ':thumbsup:', add: true),
        'chat.react',
        {'messageId': 'M1', 'emoji': ':thumbsup:', 'shouldReact': true},
      ),
      'react usuń': (
        (a) => a.react(id: 'M1', emoji: ':thumbsup:', add: false),
        'chat.react',
        {'messageId': 'M1', 'emoji': ':thumbsup:', 'shouldReact': false},
      ),
      'markRead': (
        (a) => a.markRead('R1'),
        'subscriptions.read',
        {'rid': 'R1'},
      ),
      'markRead z wątkami': (
        (a) => a.markRead('R1', includeThreads: true),
        'subscriptions.read',
        {'rid': 'R1', 'readThreads': true},
      ),
      'markUnread': (
        (a) => a.markUnread('R1'),
        'subscriptions.unread',
        {'roomId': 'R1'},
      ),
      'setFavorite': (
        (a) => a.setFavorite('R1', favorite: true),
        'rooms.favorite',
        {'roomId': 'R1', 'favorite': true},
      ),
      'hideRoom': ((a) => a.hideRoom('R1'), 'rooms.hide', {'roomId': 'R1'}),
      'saveDraft': (
        (a) => a.saveDraft('R1', 'szkic'),
        'rooms.saveDraft',
        {'rid': 'R1', 'draft': 'szkic'},
      ),
      'saveDraft w wątku': (
        (a) => a.saveDraft('R1', '', threadId: 'T1'),
        'rooms.saveDraft',
        {'rid': 'R1', 'draft': '', 'tmid': 'T1'},
      ),
      'setStatus': (
        (a) => a.setStatus(UserPresence.busy, text: 'zajęta'),
        'users.setStatus',
        {'status': 'busy', 'message': 'zajęta'},
      ),
      'setStatus bez opisu': (
        (a) => a.setStatus(UserPresence.online),
        'users.setStatus',
        {'status': 'online'},
      ),
      'setPreferences': (
        (a) => a.setPreferences({'sidebarSortby': 'activity'}),
        'users.setPreferences',
        {
          'data': {'sidebarSortby': 'activity'},
        },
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

    test('createDirectMessage dla jednej osoby i grupy', () async {
      serve(
        (_) => FakeResponse.json({
          'room': {
            '_id': 'D1',
            'rid': 'D1',
            't': 'd',
            'usernames': ['alice', 'bob'],
          },
          'success': true,
        }),
      );
      final room = await api.createDirectMessage(['bob']);
      await api.createDirectMessage(['bob', 'carol']);
      expect(room.id, 'D1');
      expect(room.type, RoomType.direct);
      expect(room.usernames, ['alice', 'bob']);
      expect(adapter.requests.map((r) => r.endpoint), [
        'im.create',
        'im.create',
      ]);
      expect(adapter.requests.first.json, {'username': 'bob'});
      expect(adapter.requests.last.json, {'usernames': 'bob,carol'});
      expect(() => api.createDirectMessage([]), throwsArgumentError);
    });

    test('spotlight', () async {
      serve(
        (_) => FakeResponse.json({
          'users': [
            {
              '_id': 'U1',
              'username': 'bob',
              'name': 'Bob',
              'status': 'offline',
              'outside': true,
            },
          ],
          'rooms': [
            {'_id': 'R1', 'name': 'ogolny', 't': 'c'},
          ],
          'success': true,
        }),
      );
      final result = await api.spotlight('bo b');
      expect(only('spotlight').uri.queryParameters, {'query': 'bo b'});
      expect(result.users.single.username, 'bob');
      expect(result.rooms.single.type, RoomType.channel);
    });

    test('permissions', () async {
      serve((_) => FakeResponse.fixture('permissions_listall_sample.json'));
      final permissions = await api.permissions();
      expect(permissions['edit-message'], {'admin', 'owner', 'moderator'});
      expect(permissions['delete-own-message'], contains('user'));
    });

    test('presence: brakujący użytkownik jest offline', () async {
      serve(
        (_) => FakeResponse.json({
          'users': [
            {'_id': 'U1', 'username': 'a', 'status': 'busy'},
            {'_id': 'U2', 'username': 'b', 'status': 'away'},
            {'_id': 'OBCY', 'username': 'c', 'status': 'online'},
          ],
          'full': false,
          'success': true,
        }),
      );
      final result = await api.presence({'U1', 'U2', 'U3'});
      expect(only('users.presence').uri.queryParameters, {'ids': 'U1,U2,U3'});
      expect(result, {
        'U1': UserPresence.busy,
        'U2': UserPresence.away,
        'U3': UserPresence.offline,
      });
    });

    test('presence: pusty zbiór bez żądania, duży w kawałkach', () async {
      serve((_) => FakeResponse.json({'users': <Object>[], 'success': true}));
      expect(await api.presence({}), isEmpty);
      expect(adapter.requests, isEmpty);
      final result = await api.presence({for (var i = 0; i < 250; i++) 'U$i'});
      expect(result, hasLength(250));
      expect(adapter.requests, hasLength(3));
    });
  });

  group('licencja', () {
    test('serwer bez licencji (jak widzi go zwykły użytkownik)', () async {
      serve(
        (_) => FakeResponse.json({
          'license': {
            'activeModules': <String>[],
            'externalModules': <Object>[],
            'preventedActions': {'privateApps': true},
            'limits': <String, Object>{},
            'tags': <Object>[],
            'trial': false,
            'hasValidLicense': false,
          },
          'success': true,
        }),
      );
      final license = await api.license();
      expect(only('licenses.info').method, 'GET');
      expect(license.status, LicenseStatus.community);
      expect(license.modules, isEmpty);
      expect(license.hasModule('read-receipt'), isFalse);
    });

    test('licencja z modułami', () async {
      serve(
        (_) => FakeResponse.json({
          'license': {
            'activeModules': ['auditing', 'read-receipt', 7],
            'trial': true,
            'hasValidLicense': true,
          },
          'success': true,
        }),
      );
      final license = await api.license();
      expect(license.status, LicenseStatus.licensed);
      expect(license.modules, {'auditing', 'read-receipt'});
      expect(license.hasModule('read-receipt'), isTrue);
      expect(license.trial, isTrue);
    });

    final unknown = <String, FakeResponse Function()>{
      'brak endpointu (404 tekstowe)': () =>
          FakeResponse(404, '404 Not Found', contentType: 'text/plain'),
      'odmowa': () => FakeResponse.fixture('error_forbidden.json', status: 403),
      'błąd serwera': () => FakeResponse.json({'success': false}, status: 500),
      'inny kształt': () =>
          FakeResponse.json({'license': 'brak', 'success': true}),
      'brak pola hasValidLicense': () =>
          FakeResponse.json({'license': <String, Object>{}, 'success': true}),
    };
    for (final MapEntry(key: name, value: response) in unknown.entries) {
      test('$name daje „nieznane”', () async {
        serve((_) => response());
        expect((await api.license()).status, LicenseStatus.unknown);
      });
    }

    test('błąd sieci daje „nieznane”', () async {
      serve((request) => throw networkError(request));
      expect(await api.license(), ServerLicense.unknown);
    });
  });

  group('mapowanie błędów', () {
    Future<Object> errorFor(FakeResponse response) async {
      serve((_) => response);
      try {
        await api.room('R1');
      } on Object catch (e) {
        expect(e.toString(), isNot(contains(_token)));
        return e;
      }
      fail('Oczekiwano błędu');
    }

    test('401 poza logowaniem to RcUnauthorizedException', () async {
      expect(
        await errorFor(
          FakeResponse.fixture('error_unauthenticated.json', status: 401),
        ),
        isA<RcUnauthorizedException>(),
      );
    });

    test('403 error-forbidden', () async {
      expect(
        await errorFor(
          FakeResponse.fixture('error_forbidden.json', status: 403),
        ),
        isA<RcForbiddenException>().having(
          (e) => e.code,
          'code',
          'error-forbidden',
        ),
      );
    });

    test('400 error-action-not-allowed to odmowa uprawnień', () async {
      expect(
        await errorFor(
          FakeResponse.json({
            'success': false,
            'error': 'Message editing not allowed [error-action-not-allowed]',
            'errorType': 'error-action-not-allowed',
          }, status: 400),
        ),
        isA<RcForbiddenException>().having(
          (e) => e.code,
          'code',
          'error-action-not-allowed',
        ),
      );
    });

    test('400 walidacja z errorType', () async {
      expect(
        await errorFor(
          FakeResponse.fixture('error_invalid_params.json', status: 400),
        ),
        isA<RcApiException>()
            .having((e) => e.code, 'code', 'error-invalid-params')
            .having((e) => e.statusCode, 'status', 400)
            .having((e) => e.message, 'message', contains('roomId')),
      );
    });

    test('400 z kodem tylko w nawiasie komunikatu', () async {
      expect(
        await errorFor(
          FakeResponse.json({
            'success': false,
            'error': 'No room [error-room-not-found]',
          }, status: 400),
        ),
        isA<RcApiException>().having(
          (e) => e.code,
          'code',
          'error-room-not-found',
        ),
      );
    });

    test('400 bez kodu', () async {
      expect(
        await errorFor(
          FakeResponse.fixture('error_send_duplicate_id.json', status: 400),
        ),
        isA<RcApiException>()
            .having((e) => e.code, 'code', isNull)
            .having((e) => e.statusCode, 'status', 400),
      );
    });

    test('400 totp-required na zwykłym endpoincie', () async {
      expect(
        await errorFor(
          FakeResponse.fixture('endpoint_totp_required.json', status: 400),
        ),
        isA<RcTwoFactorRequiredException>().having(
          (e) => e.method,
          'method',
          TwoFactorMethod.totp,
        ),
      );
    });

    test('404 tekstowe', () async {
      expect(
        await errorFor(
          FakeResponse(404, '404 Not Found', contentType: 'text/plain'),
        ),
        isA<RcApiException>().having((e) => e.statusCode, 'status', 404),
      );
    });

    test('500', () async {
      expect(
        await errorFor(FakeResponse.json({'success': false}, status: 500)),
        isA<RcApiException>().having((e) => e.statusCode, 'status', 500),
      );
    });

    for (final status in [502, 503, 504]) {
      test('$status bramki to błąd sieci', () async {
        expect(
          await errorFor(
            FakeResponse(status, '<html>', contentType: 'text/html'),
          ),
          isA<RcNetworkException>(),
        );
      });
    }

    test('200 z success:false', () async {
      expect(
        await errorFor(FakeResponse.json({'success': false, 'error': 'x'})),
        isA<RcApiException>(),
      );
    });

    test('200 z nie-JSON', () async {
      expect(
        await errorFor(FakeResponse(200, '<html>', contentType: 'text/html')),
        isA<RcApiException>(),
      );
    });

    test('200 z nieoczekiwanym kształtem', () async {
      expect(
        await errorFor(
          FakeResponse.json({'room': 'nie obiekt', 'success': true}),
        ),
        isA<RcApiException>(),
      );
    });

    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionError,
      DioExceptionType.badCertificate,
      DioExceptionType.cancel,
      DioExceptionType.unknown,
    ]) {
      test('${type.name} to RcNetworkException', () async {
        serve(
          (r) => throw DioException(
            requestOptions: RequestOptions(path: r.uri.toString()),
            type: type,
          ),
        );
        await expectLater(api.room('R1'), throwsA(isA<RcNetworkException>()));
      });
    }

    group('429', () {
      test('czas z komunikatu serwera', () async {
        expect(
          await errorFor(
            FakeResponse.json({
              'success': false,
              'error': 'Error, too many requests. Please slow down. You must wait 37 seconds before trying this endpoint again.',
            }, status: 429),
          ),
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 37),
          ),
        );
      });

      test('nagłówek Retry-After', () async {
        expect(
          await errorFor(
            FakeResponse(
              429,
              '{"success":false,"error":"Too many requests. Please try again later."}',
              headers: {
                'retry-after': ['12'],
              },
            ),
          ),
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 12),
          ),
        );
      });

      test('X-RateLimit-Reset względem czasu serwera', () async {
        final date = DateTime.utc(2026, 12, 22, 20, 47, 38);
        expect(
          await errorFor(
            FakeResponse(
              429,
              '{"success":false}',
              headers: {
                'date': ['Tue, 22 Dec 2026 20:47:38 GMT'],
                'x-ratelimit-reset': ['${date.millisecondsSinceEpoch + 5500}'],
              },
            ),
          ),
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(milliseconds: 5500),
          ),
        );
      });

      test('bez informacji 60 s', () async {
        expect(
          await errorFor(FakeResponse(429, '', contentType: 'text/plain')),
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 60),
          ),
        );
      });
    });
  });
}

/// Atrapa `rooms.history` z ostrymi kursorami jak na serwerze: `previous` daje `ts < kursor`,
/// `next` daje `ts > kursor` (najstarsze najpierw), wynik zawsze od najnowszej, kursory null
/// przy niepełnej stronie. Co trzecia para wiadomości ma identyczny czas.
class _HistoryServer {
  _HistoryServer(int total, {int sameTs = 2}) {
    var ts = 1000;
    for (var i = 1; i <= total; i++) {
      if (i % 3 != 0 || sameTs > 2) ts += 1;
      if (sameTs > 2 && i <= sameTs) ts = 1000;
      messages.add(_message('M${i.toString().padLeft(4, '0')}', ts: ts));
    }
  }

  final messages = <Json>[];

  List<String> get ids => [for (final m in messages) m['_id']! as String];

  static int _ts(Json m) =>
      DateTime.parse(m['ts']! as String).millisecondsSinceEpoch;

  int _cmp(Json a, Json b) {
    final byTs = _ts(b).compareTo(_ts(a));
    return byTs != 0
        ? byTs
        : (b['_id']! as String).compareTo(a['_id']! as String);
  }

  FakeResponse handle(RecordedRequest r) {
    final q = r.uri.queryParameters;
    final count = int.parse(q['count']!);
    List<Json> page;
    if (q['next'] case final next?) {
      final after = messages.where((m) => _ts(m) > int.parse(next)).toList()
        ..sort((a, b) => -_cmp(a, b));
      page = after.take(count).toList()..sort(_cmp);
    } else {
      final before =
          messages
              .where(
                (m) =>
                    q['previous'] == null || _ts(m) < int.parse(q['previous']!),
              )
              .toList()
            ..sort(_cmp);
      page = before.take(count).toList();
    }
    final full = page.length == count;
    return FakeResponse.json({
      'messages': page,
      'cursor': {
        'next': page.isEmpty || (q['next'] != null && !full)
            ? null
            : q['next'] == null && q['previous'] == null
            ? null
            : '${_ts(page.first)}',
        'previous': page.isEmpty || (q['next'] == null && !full)
            ? null
            : '${_ts(page.last)}',
      },
      'success': true,
    });
  }
}

/// Atrapa `chat.syncMessages type=UPDATED`: `_updatedAt > next`, rosnąco, `next` null przy niepełnej
/// stronie. Co druga para ma identyczny `_updatedAt`.
class _SyncServer {
  _SyncServer(int total) {
    for (var i = 1; i <= total; i++) {
      messages.add(_message('U$i', ts: i, updatedAt: 5000 + i ~/ 2));
    }
  }

  final messages = <Json>[];

  List<String> get ids => [for (final m in messages) m['_id']! as String];

  static int _updated(Json m) =>
      DateTime.parse(m['_updatedAt']! as String).millisecondsSinceEpoch;

  FakeResponse handle(RecordedRequest r) {
    final q = r.uri.queryParameters;
    final count = int.parse(q['count']!);
    final after =
        messages.where((m) => _updated(m) > int.parse(q['next']!)).toList()
          ..sort((a, b) => _updated(a).compareTo(_updated(b)));
    final page = after.take(count).toList();
    return FakeResponse.json({
      'result': {
        'updated': page,
        'deleted': <Object>[],
        'cursor': {
          'next': page.length < count ? null : '${_updated(page.last)}',
          'previous': page.isEmpty ? null : '${_updated(page.first)}',
        },
      },
      'success': true,
    });
  }
}

/// Atrapa `chat.syncMessages` wierna 9.1.2 (`server/publications/messages.ts`).
///
/// Kursor: `_updatedAt`/`_deletedAt` `$gt next`, limit `count + 1`, sortowanie zawsze po
/// `_updatedAt` (także dla usuniętych), `next` z przedostatniej, null przy niepełnej stronie.
/// `lastUpdate`: wszystkie zmiany i usunięcia `$gt lastUpdate`, bez limitu, malejąco po `ts`.
///
/// Wiadomości `U1…Un` mają `_updatedAt` = [base] + i; usunięte `D1…Dn` mają `_deletedAt` =
/// [base] + i, a `_updatedAt` odwrotnie (usuwane od najnowszej). [group] nadaje wiadomościom
/// `from + 1 … from + size` jeden czas, jak masowa zmiana.
class _ChangesServer {
  _ChangesServer(int total, {({int from, int size})? group}) {
    int time(int i) =>
        group != null && i > group.from && i <= group.from + group.size
        ? base + group.from + 1
        : base + i;
    for (var i = 1; i <= total; i++) {
      updated.add(_message('U$i', ts: i, updatedAt: time(i)));
      deleted.add((
        id: 'D$i',
        ts: i,
        updatedAt: base + total - i,
        deletedAt: time(i),
      ));
    }
  }

  static const base = 1797970000000;

  final updated = <Json>[];
  final deleted = <({String id, int ts, int updatedAt, int deletedAt})>[];

  Set<String> get updatedIds => {for (final m in updated) m['_id']! as String};
  Set<String> get deletedIds => {for (final d in deleted) d.id};

  static int _ms(Object? iso) =>
      DateTime.parse(iso! as String).millisecondsSinceEpoch;

  static String _iso(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  static Json _deletedJson(
    ({String id, int ts, int updatedAt, int deletedAt}) d,
  ) => {'_id': d.id, '_deletedAt': _iso(d.deletedAt)};

  FakeResponse handle(RecordedRequest r) {
    final q = r.uri.queryParameters;
    if (q['lastUpdate'] case final lastUpdate?) {
      final after = _ms(lastUpdate);
      return FakeResponse.json({
        'result': {
          'updated': [
            for (final m in updated.reversed)
              if (_ms(m['_updatedAt']) > after) m,
          ],
          'deleted': [
            for (final d in deleted.reversed)
              if (d.deletedAt > after) _deletedJson(d),
          ],
        },
        'success': true,
      });
    }
    final next = int.parse(q['next']!);
    final count = int.parse(q['count']!);
    final isUpdated = q['type'] == 'UPDATED';
    final List<({Json json, int time, int sortKey})> matching = isUpdated
        ? [
            for (final m in updated)
              (
                json: m,
                time: _ms(m['_updatedAt']),
                sortKey: _ms(m['_updatedAt']),
              ),
          ]
        : [
            for (final d in deleted)
              (json: _deletedJson(d), time: d.deletedAt, sortKey: d.updatedAt),
          ];
    final page =
        (matching.where((e) => e.time > next).toList()
              ..sort((a, b) => a.sortKey.compareTo(b.sortKey)))
            .take(count + 1)
            .toList();
    final cursor = page.length > count ? '${page[page.length - 2].time}' : null;
    if (page.length > count) page.removeLast();
    return FakeResponse.json({
      'result': {
        'updated': isUpdated ? [for (final e in page) e.json] : <Object>[],
        'deleted': isUpdated ? <Object>[] : [for (final e in page) e.json],
        'cursor': {
          'next': cursor,
          'previous': page.isEmpty ? null : '${page.first.time}',
        },
      },
      'success': true,
    });
  }
}
