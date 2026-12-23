@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/http.dart';
import 'package:test/test.dart';

/// Przekierowania na prawdziwych gniazdach: token nie może trafić na inny serwer.
void main() {
  const auth = {'x-auth-token': 'tajny', 'x-user-id': 'u1'};
  late HttpServer server;
  late HttpServer foreign;
  late RcHttp http;
  final serverSeen = <HttpHeaders>[];
  final foreignSeen = <HttpHeaders>[];
  late Uri target;

  setUp(() async {
    serverSeen.clear();
    foreignSeen.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    foreign = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    void ok(HttpRequest r) => r.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'success': true, 'path': r.uri.path}))
      ..close();
    foreign.listen((r) {
      foreignSeen.add(r.headers);
      ok(r);
    });
    server.listen((r) {
      serverSeen.add(r.headers);
      if (r.uri.path == '/start') {
        r.response
          ..statusCode = 302
          ..headers.set('location', '$target')
          ..close();
      } else {
        ok(r);
      }
    });
    http = RcHttp(createDio());
  });

  tearDown(() async {
    http.close();
    await server.close(force: true);
    await foreign.close(force: true);
  });

  Uri at(HttpServer s, String path) =>
      Uri.parse('http://127.0.0.1:${s.port}$path');

  test('token nie idzie za przekierowaniem na inny serwer', () async {
    target = at(foreign, '/api');
    await expectLater(
      http.call('GET', at(server, '/start'), headers: auth),
      throwsA(isA<RcApiException>()),
    );
    expect(foreignSeen, isEmpty);
  });

  test('przekierowanie na tym samym serwerze działa z tokenem', () async {
    target = Uri.parse('/api/dalej');
    final json = await http.call('GET', at(server, '/start'), headers: auth);
    expect(json['path'], '/api/dalej');
    expect(serverSeen.last.value('x-auth-token'), 'tajny');
  });

  test('pętla przekierowań z tokenem kończy się błędem', () async {
    target = Uri.parse('/start');
    await expectLater(
      http.call('GET', at(server, '/start'), headers: auth),
      throwsA(isA<RcException>()),
    );
    expect(serverSeen.length, lessThan(10));
  });

  test(
    'bez tokenu przekierowanie na inny adres działa (rozpoznanie serwera)',
    () async {
      target = at(foreign, '/api/info');
      final response = await http.send('GET', at(server, '/start'));
      expect(response.status, 200);
      expect(response.realUri, target);
    },
  );
}
