import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl'),
  userId: 'u1',
  authToken: 'TOKEN',
  me: const Me(id: 'u1', username: 'anna'),
);

/// Serwer Rocket.Chat 8.8: bez `rooms.history`, z metodami historii (zachowanie z kodu 8.8.4).
class _OldServer {
  _OldServer(this.messages);

  final List<Json> messages;
  final calls = <String>[];

  /// Ile najbliższych wywołań metod odrzucić limitem.
  int limited = 0;

  /// Serwer po aktualizacji: jest `rooms.history`, metod już nie ma.
  bool upgraded = false;

  static int ts(Json m) => ((m['ts']! as Json)[r'$date']! as num).toInt();

  FakeResponse handle(RecordedRequest r) {
    calls.add(r.endpoint);
    if (r.endpoint == 'rooms.history') {
      if (!upgraded) {
        return FakeResponse(404, '404 Not Found', contentType: 'text/plain');
      }
      return FakeResponse.json({
        'messages': <Object>[],
        'cursor': {'next': null, 'previous': null},
        'success': true,
      });
    }
    final call = jsonDecode(r.json['message']! as String) as Json;
    expect(r.endpoint, 'method.call/${call['method']}');
    if (upgraded) return _error(404, "Method '${call['method']}' not found");
    if (limited > 0) {
      limited--;
      return _error('too-many-requests', 'Slow down', {'timeToReset': 4200});
    }
    final params = call['params']! as List<Object?>;
    return switch (call['method']) {
      'loadHistory' => _loadHistory(params),
      'loadNextMessages' => _loadNext(params),
      'loadSurroundingMessages' => _around(params),
      _ => throw StateError('$call'),
    };
  }

  static FakeResponse _result(Object? result) => FakeResponse.json({
    'message': jsonEncode({'msg': 'result', 'id': '1', 'result': result}),
    'success': true,
  });

  static FakeResponse _error(Object code, String reason, [Json? details]) =>
      FakeResponse.json({
        'message': jsonEncode({
          'msg': 'result',
          'id': '1',
          'error': {
            'isClientSafe': true,
            'error': code,
            'reason': reason,
            'details': ?details,
            'message': '$reason [$code]',
            'errorType': 'Meteor.Error',
          },
        }),
        'success': false,
      }, status: 400);

  static bool _main(Json m) => m['tmid'] == null || m['tshow'] == true;

  List<Json> _sorted(Iterable<Json> found, int direction) =>
      found.toList()..sort((a, b) => (ts(a) - ts(b)) * direction);

  FakeResponse _loadHistory(List<Object?> p) {
    final [rid, end, limit, _, threads] = p;
    if (rid != 'R1') return _result(false);
    expect(threads, isFalse);
    final before = end == null ? null : (end as Json)[r'$date']! as num;
    return _result({
      'messages': _sorted(
        messages.where((m) => _main(m) && (before == null || ts(m) < before)),
        -1,
      ).take(limit! as int).toList(),
      'unreadNotLoaded': 0,
    });
  }

  FakeResponse _loadNext(List<Object?> p) {
    final [_, end, limit] = p;
    final after = (end! as Json)[r'$date']! as num;
    // Zawsze razem z odpowiedziami z wątków.
    return _result({
      'messages': _sorted(
        messages.where((m) => ts(m) > after),
        1,
      ).take(limit! as int).toList(),
    });
  }

  FakeResponse _around(List<Object?> p) {
    final [message, limit, _] = p;
    final main = messages
        .where((m) => m['_id'] == (message! as Json)['_id'])
        .firstOrNull;
    if (main == null) return _result(false);
    final rest = (limit! as int) - 1;
    final before = _sorted(
      messages.where((m) => _main(m) && ts(m) < ts(main)),
      -1,
    ).take((rest / 2).ceil()).toList();
    final after = _sorted(
      messages.where((m) => _main(m) && ts(m) > ts(main)),
      1,
    ).take(rest ~/ 2).toList();
    return _result({
      'messages': [...before, main, ...after],
      'moreBefore': before.length == (rest / 2).ceil(),
      'moreAfter': after.length == rest ~/ 2,
    });
  }
}

Json _message(int i, int ts, {String? thread, bool shown = false}) => {
  '_id': 'M${i.toString().padLeft(4, '0')}',
  'rid': 'R1',
  'msg': 'tekst $i',
  'ts': {r'$date': ts},
  '_updatedAt': {r'$date': ts},
  'u': {'_id': 'u1', 'username': 'anna'},
  'tmid': ?thread,
  if (shown) 'tshow': true,
};

/// Co trzecia wiadomość ma czas poprzedniej, a w środku jest długa seria odpowiedzi z wątku.
List<Json> _room() {
  var ts = 1000;
  return [
    for (var i = 1; i <= 90; i++)
      _message(
        i,
        i % 3 == 0 ? ts : ++ts,
        thread: i > 40 && i <= 70 ? 'M0001' : null,
        shown: i == 55,
      ),
  ];
}

void main() {
  late _OldServer server;
  late FakeRetryClock clock;
  late DioRestApi api;

  void serve(List<Json> messages) {
    server = _OldServer(messages);
    clock = FakeRetryClock();
    api = DioRestApi(
      _session,
      dio: fakeDio(FakeAdapter(server.handle)),
      rateLimit: RateLimitPolicy(clock: clock),
    );
  }

  final timeline = [
    for (final m in _room())
      if (_OldServer._main(m)) m['_id']! as String,
  ];

  test('najnowsza strona, a potem już bez pytania o rooms.history', () async {
    serve(_room());
    final page = await api.history('R1', count: 10);
    expect(page.messages.map((m) => m.id), timeline.reversed.take(10));
    expect(page.messages.first.ts.isUtc, isTrue);
    expect(page.older, isNotNull);
    expect(page.newer, isNull);
    await api.history('R1', count: 10, older: page.older);
    expect(server.calls, [
      'rooms.history',
      'method.call/loadHistory',
      'method.call/loadHistory',
    ]);
  });

  for (final count in [3, 4, 7, 13, 100]) {
    test('strony po $count w obie strony mają każdą wiadomość osi', () async {
      serve(_room());
      final back = <String>{};
      String? older;
      do {
        final page = await api.history('R1', count: count, older: older);
        back.addAll(page.messages.map((m) => m.id));
        expect(page.older, page.older == null ? isNull : isNot(older));
        older = page.older;
      } while (older != null);
      expect(back, unorderedEquals(timeline));

      final forward = <String>{};
      String? newer = '0';
      while (newer != null) {
        final page = await api.history('R1', count: count, newer: newer);
        // Pusta strona znaczyłaby dla synchronizacji koniec historii.
        expect(page.messages.isNotEmpty || page.newer == null, isTrue);
        final times = [for (final m in page.messages) m.ts];
        expect(times, [...times]..sort((a, b) => b.compareTo(a)));
        forward.addAll(page.messages.map((m) => m.id));
        expect(page.newer, page.newer == null ? isNull : isNot(newer));
        newer = page.newer;
      }
      expect(forward, unorderedEquals(timeline));
    });
  }

  test('skok do wiadomości: strona wokół niej, od najnowszej', () async {
    serve(_room());
    final page = await api.history('R1', count: 9, aroundId: 'M0020');
    final ids = [for (final m in page.messages) m.id];
    expect(ids, contains('M0020'));
    expect(ids, hasLength(9));
    expect(ids, [...ids]..sort((a, b) => b.compareTo(a)));
    expect(page.older, isNotNull);
    expect(page.newer, isNotNull);
    expect(
      (await api.history('R1', count: 1, aroundId: 'M0020')).messages.length,
      lessThanOrEqualTo(3),
    );
  });

  test('skok do nieznanej wiadomości albo z innego pokoju: pusto', () async {
    serve(_room());
    expect((await api.history('R1', aroundId: 'BRAK')).messages, isEmpty);
    expect((await api.history('R2', aroundId: 'M0020')).messages, isEmpty);
  });

  test('pokój bez dostępu: odmowa', () async {
    serve(_room());
    await expectLater(api.history('R2'), throwsA(isA<RcForbiddenException>()));
  });

  test('limit wywołań metody: czeka tyle, ile każe serwer', () async {
    serve(_room());
    server.limited = 2;
    final start = clock.now();
    final page = await api.history('R1', count: 5);
    expect(page.messages, hasLength(5));
    expect(clock.now().difference(start), const Duration(seconds: 10));
  });

  test('nowy serwer bez pokoju: zostaje jego błąd 404', () async {
    final adapter = FakeAdapter(
      (r) => r.endpoint == 'rooms.history'
          ? FakeResponse.json({
              'success': false,
              'error': 'Resource not found',
            }, status: 404)
          : _OldServer._error(404, "Method 'loadHistory' not found"),
    );
    api = DioRestApi(_session, dio: fakeDio(adapter));
    await expectLater(
      api.history('R1'),
      throwsA(
        isA<RcApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.message, 'message', contains('rooms.history')),
      ),
    );
  });

  test('serwer zaktualizowany w trakcie sesji: wraca rooms.history', () async {
    serve(_room());
    await api.history('R1');
    server
      ..upgraded = true
      ..calls.clear();
    await api.history('R1');
    await api.history('R1');
    expect(server.calls, [
      'method.call/loadHistory',
      'rooms.history',
      'rooms.history',
    ]);
  });
}
