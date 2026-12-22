import 'dart:async';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_rest/src/http.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

final _base = Uri.parse('https://firma.pl/chat');

final _session = Session(
  baseUrl: _base,
  userId: 'u1',
  authToken: 'TOKEN-abc123',
  me: const Me(id: 'u1', username: 'anna'),
);

const _date = 'Tue, 22 Dec 2026 20:47:38 GMT';
final _serverNow = DateTime.utc(2026, 12, 22, 20, 47, 38);

/// 429 jak z serwera 9.x: liczba sekund tylko w tekście błędu.
FakeResponse _limited(int seconds) => FakeResponse.json({
  'success': false,
  'error':
      'Error, too many requests. Please slow down. You must wait $seconds seconds '
      'before trying this endpoint again. [error-too-many-requests]',
}, status: 429);

FakeResponse _room(String rid) => FakeResponse.json({
  'room': {'_id': rid, 't': 'c', 'name': 'ogolny'},
  'success': true,
});

Json _message(String id) => {
  '_id': id,
  'rid': 'R1',
  'msg': 'cześć',
  'ts': '2026-12-22T20:47:38.259Z',
  '_updatedAt': '2026-12-22T20:47:38.259Z',
  'u': {'_id': 'u1', 'username': 'anna'},
};

/// Pozwala dojść do końca mikrozadaniom i odpowiedziom atrapy.
Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeAdapter adapter;
  late FakeRetryClock clock;

  DioRestApi rest(
    Handler handler, {
    int maxRetries = 3,
    Duration maxWait = const Duration(seconds: 90),
    bool autoElapse = true,
  }) {
    adapter = FakeAdapter(handler);
    clock = FakeRetryClock(autoElapse: autoElapse);
    return DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(
        maxRetries: maxRetries,
        maxWait: maxWait,
        clock: clock,
      ),
    );
  }

  DioServerApi server(Handler handler) {
    adapter = FakeAdapter(handler);
    clock = FakeRetryClock();
    return DioServerApi(
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: clock),
    );
  }

  int sent(String endpoint) =>
      adapter.requests.where((r) => r.endpoint == endpoint).length;

  group('odczyty', () {
    test('po 429 czeka tyle, ile każe serwer, i ponawia', () async {
      var calls = 0;
      final api = rest((_) => calls++ == 0 ? _limited(37) : _room('R1'));
      final room = await api.room('R1');
      expect(room.id, 'R1');
      expect(adapter.requests, hasLength(2));
      expect(clock.scheduled, [const Duration(seconds: 37)]);
    });

    test('czas z X-RateLimit-Reset względem nagłówka Date serwera', () async {
      var calls = 0;
      final api = rest(
        (_) => calls++ == 0
            ? FakeResponse(
                429,
                '{"success":false}',
                headers: {
                  'date': [_date],
                  'x-ratelimit-reset': [
                    '${_serverNow.millisecondsSinceEpoch + 5500}',
                  ],
                },
              )
            : _room('R1'),
      );
      await api.room('R1');
      expect(clock.scheduled, [const Duration(milliseconds: 5500)]);
    });

    test(
      'po wyczerpaniu ponowień zgłasza dotychczasowy błąd z czasem',
      () async {
        final api = rest((_) => _limited(1), maxRetries: 2);
        await expectLater(
          api.room('R1'),
          throwsA(
            isA<RcRateLimitedException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 1),
            ),
          ),
        );
        expect(adapter.requests, hasLength(3));
        expect(clock.scheduled, hasLength(2));
      },
    );

    test('łączne czekanie nie przekracza limitu', () async {
      final api = rest((_) => _limited(60));
      await expectLater(api.room('R1'), throwsA(isA<RcRateLimitedException>()));
      // 60 s mieści się w 90 s, kolejne 60 s już nie.
      expect(adapter.requests, hasLength(2));
      expect(clock.scheduled, [const Duration(seconds: 60)]);
    });

    test('czekanie dłuższe niż limit od razu kończy się błędem', () async {
      final api = rest((_) => _limited(120));
      await expectLater(
        api.room('R1'),
        throwsA(
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 120),
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
      expect(clock.scheduled, isEmpty);
    });

    test('bez polityki 429 od razu jest błędem', () async {
      adapter = FakeAdapter((_) => _limited(1));
      final api = DioRestApi(
        _session,
        dio: fakeDio(adapter),
        rateLimit: RateLimitPolicy.none,
      );
      await expectLater(api.room('R1'), throwsA(isA<RcRateLimitedException>()));
      expect(adapter.requests, hasLength(1));
    });
  });

  group('zapisy', () {
    test('wysyłka jest ponawiana z tym samym _id, bez kopii', () async {
      var calls = 0;
      final api = rest(
        (request) => calls++ == 0
            ? _limited(2)
            : FakeResponse.json({
                'message': _message(
                  (request.json['message']! as Json)['_id']! as String,
                ),
                'success': true,
              }),
      );
      final message = await api.sendMessage(id: 'M1', rid: 'R1', text: 'x');
      expect(message.id, 'M1');
      expect(sent('chat.sendMessage'), 2);
      expect(sent('chat.getMessage'), 0);
      expect(adapter.requests.map((r) => (r.json['message']! as Json)['_id']), [
        'M1',
        'M1',
      ]);
    });

    test('operacje idempotentne są ponawiane', () async {
      var calls = 0;
      final api = rest(
        (_) => (calls++).isEven
            ? _limited(1)
            : FakeResponse.json({'success': true}),
      );
      await api.markRead('R1');
      await api.react(id: 'M1', emoji: ':tada:', add: true);
      expect(sent('subscriptions.read'), 2);
      expect(sent('chat.react'), 2);
    });

    test('wylogowanie nie czeka', () async {
      final api = rest((_) => _limited(5));
      await expectLater(api.logout(), throwsA(isA<RcRateLimitedException>()));
      expect(adapter.requests, hasLength(1));
      expect(clock.scheduled, isEmpty);
    });
  });

  group('logowanie i 2FA', () {
    test('logowanie nie jest ponawiane', () async {
      final api = server((_) => _limited(30));
      await expectLater(
        api.login(_base, user: 'anna', password: 'haslo'),
        throwsA(
          isA<RcRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
      expect(clock.scheduled, isEmpty);
    });

    test('kod 2FA e-mailem nie jest wysyłany ponownie', () async {
      final api = server((_) => _limited(30));
      await expectLater(
        api.sendTwoFactorEmail(_base, user: 'anna'),
        throwsA(isA<RcRateLimitedException>()),
      );
      expect(adapter.requests, hasLength(1));
    });

    test(
      'przy zablokowanym logowaniu kolejna próba nie trafia do serwera',
      () async {
        final api = server(
          (_) => adapter.requests.length == 1
              ? _limited(30)
              : FakeResponse.fixture('login_success.json'),
        );
        Future<Session> login() =>
            api.login(_base, user: 'anna', password: 'haslo');

        await expectLater(login(), throwsA(isA<RcRateLimitedException>()));
        clock.elapse(const Duration(seconds: 10));
        await expectLater(
          login(),
          throwsA(
            isA<RcRateLimitedException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 20),
            ),
          ),
        );
        expect(adapter.requests, hasLength(1));

        clock.elapse(const Duration(seconds: 20));
        await login();
        expect(adapter.requests, hasLength(2));
      },
    );

    test('odczyt ustawień przy wykrywaniu serwera jest ponawiany', () async {
      var limitedOnce = false;
      final api = server((request) {
        if (request.uri.path.endsWith('/api/info')) {
          return FakeResponse.fixture('info.json');
        }
        if (!limitedOnce) {
          limitedOnce = true;
          return _limited(3);
        }
        return FakeResponse.json({
          'settings': [
            {'_id': 'Site_Name', 'value': 'Firma'},
          ],
          'success': true,
        });
      });
      final info = await api.discover('firma.pl/chat');
      expect(info.name, 'Firma');
      expect(clock.scheduled, [const Duration(seconds: 3)]);
    });
  });

  group('przerwanie czekania', () {
    test('zamknięcie klienta kończy czekanie od razu', () async {
      final api = rest((_) => _limited(30), autoElapse: false);
      final result = api.room('R1');
      final failure = expectLater(
        result,
        throwsA(isA<RcRateLimitedException>()),
      );
      await _settle();
      expect(clock.scheduled, [const Duration(seconds: 30)]);
      api.close();
      await failure;
      expect(adapter.requests, hasLength(1));
      expect(clock.pending, 0);
    });

    test('anulowanie kończy czekanie od razu', () async {
      adapter = FakeAdapter((_) => _limited(30));
      clock = FakeRetryClock(autoElapse: false);
      final http = RcHttp(
        fakeDio(adapter),
        rateLimit: RateLimitPolicy(clock: clock),
      );
      final cancel = CancelToken();
      final failure = expectLater(
        http.call(
          'GET',
          apiUri(_base, 'rooms.info'),
          retry: true,
          cancelToken: cancel,
        ),
        throwsA(isA<RcRateLimitedException>()),
      );
      await _settle();
      expect(clock.pending, 1);
      cancel.cancel();
      await failure;
      expect(adapter.requests, hasLength(1));
      expect(clock.pending, 0);
    });

    test(
      'żądanie anulowane przed czekaniem w kolejce nie jest wysyłane',
      () async {
        var calls = 0;
        adapter = FakeAdapter((_) => calls++ == 0 ? _limited(30) : _room('R1'));
        clock = FakeRetryClock(autoElapse: false);
        final http = RcHttp(
          fakeDio(adapter),
          rateLimit: RateLimitPolicy(clock: clock),
        );
        final first = http.call(
          'GET',
          apiUri(_base, 'rooms.info'),
          retry: true,
        );
        await _settle();
        final cancel = CancelToken();
        final second = expectLater(
          http.call(
            'GET',
            apiUri(_base, 'rooms.info'),
            retry: true,
            cancelToken: cancel,
          ),
          throwsA(isA<RcRateLimitedException>()),
        );
        await _settle();
        cancel.cancel();
        await second;
        clock.elapse(const Duration(seconds: 30));
        await first;
        expect(adapter.requests, hasLength(2));
      },
    );
  });

  group('wspólny limit trasy', () {
    test('równoległe żądania czekają na blokadę i jedną próbę', () async {
      final probe = Completer<FakeResponse>();
      var roomCalls = 0;
      final api = rest((request) {
        if (request.endpoint == 'me') {
          return FakeResponse.json({
            '_id': 'u1',
            'username': 'anna',
            'success': true,
          });
        }
        roomCalls++;
        if (roomCalls == 1) return _limited(10);
        if (roomCalls == 2) return probe.future;
        return _room(request.uri.queryParameters['roomId']!);
      }, autoElapse: false);

      final a = api.room('A');
      await _settle();
      final b = api.room('B');
      final c = api.room('C');
      await _settle();
      // B i C nie uderzają w limit, który A już zna.
      expect(sent('rooms.info'), 1);

      // Inna trasa ma własny limit.
      await api.me();
      expect(sent('me'), 1);

      clock.elapse(const Duration(seconds: 10));
      await _settle();
      // Po blokadzie najpierw idzie jedno żądanie, reszta czeka na jego wynik.
      expect(sent('rooms.info'), 2);

      probe.complete(_room('A'));
      final rooms = await Future.wait([a, b, c]);
      expect(rooms.map((r) => r.id), ['A', 'B', 'C']);
      expect(sent('rooms.info'), 4);
    });

    test('próba znów z 429: pozostałe czekają dalej', () async {
      var roomCalls = 0;
      final api = rest((request) {
        roomCalls++;
        if (roomCalls <= 2) return _limited(10);
        return _room(request.uri.queryParameters['roomId']!);
      }, autoElapse: false);

      final a = api.room('A');
      await _settle();
      final b = api.room('B');
      await _settle();
      clock.elapse(const Duration(seconds: 10));
      await _settle();
      expect(sent('rooms.info'), 2);
      expect(clock.pending, 2);

      clock.elapse(const Duration(seconds: 10));
      final rooms = await Future.wait([a, b]);
      expect(rooms.map((r) => r.id), ['A', 'B']);
      expect(sent('rooms.info'), 4);
    });

    test('wyczerpany limit z nagłówków wstrzymuje kolejne żądanie', () async {
      var calls = 0;
      final api = rest((_) {
        calls++;
        return FakeResponse(
          200,
          '{"room":{"_id":"R$calls","t":"c"},"success":true}',
          headers: {
            'date': [_date],
            'x-ratelimit-limit': ['10'],
            'x-ratelimit-remaining': [if (calls == 1) '0' else '9'],
            'x-ratelimit-reset': [
              '${_serverNow.millisecondsSinceEpoch + 3000}',
            ],
          },
        );
      });
      await api.room('R1');
      expect(clock.scheduled, isEmpty);
      await api.room('R2');
      expect(clock.scheduled, [const Duration(seconds: 3)]);
      expect(adapter.requests, hasLength(2));
    });
  });
}
