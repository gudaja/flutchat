@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/room/content/media_relay_io.dart';
import 'package:flutchat/src/server/tls/certificate_platform_io.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/tls_certificates.dart';

/// Pośrednik odtwarzacza (KS-13): mpv dostaje adres na 127.0.0.1, a plik HTTPS pobiera
/// klient aplikacji z jej zasadami certyfikatów.
void main() {
  final skip = hasOpenssl() ? null : 'brak openssl';
  late Directory dir;
  late HttpServer server;
  final cookies = <String, String?>{};
  final body = List<int>.generate(1000, (i) => i % 256);

  setUpAll(() async {
    if (skip != null) return;
    dir = await Directory.systemTemp.createTemp('flutchat-relay-test');
    await createTestCertificates(dir.path);
    final context = SecurityContext()
      ..useCertificateChain('${dir.path}/self.crt')
      ..usePrivateKey('${dir.path}/self.key');
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    server.listen((request) async {
      cookies['${request.requestedUri.host}${request.uri.path}'] = request
          .headers
          .value('cookie');
      final response = request.response;
      if (request.uri.path == '/obcy') {
        response
          ..statusCode = HttpStatus.found
          ..headers.set('location', 'https://localhost:${server.port}/plik');
        await response.close();
        return;
      }
      response.headers
        ..contentType = ContentType('video', 'mp4')
        ..set(HttpHeaders.acceptRangesHeader, 'bytes');
      final range = request.headers.value('range');
      if (range != null) {
        final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range)!;
        final from = int.parse(match[1]!);
        final to = int.parse(match[2]!);
        response
          ..statusCode = HttpStatus.partialContent
          ..headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $from-$to/${body.length}',
          )
          ..contentLength = to - from + 1
          ..add(body.sublist(from, to + 1));
      } else {
        response
          ..contentLength = body.length
          ..add(body);
      }
      await response.close();
    });
  });

  tearDownAll(() async {
    if (skip != null) return;
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  Future<(int, List<int>, HttpHeaders)> get(Uri url, {String? range}) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(url);
      if (range != null) request.headers.set('range', range);
      final response = await request.close();
      final bytes = await response.expand((chunk) => chunk).toList();
      return (response.statusCode, bytes, response.headers);
    } finally {
      client.close();
    }
  }

  test('bez zgody na certyfikat pośrednik odmawia (502), odtwarzacz nie '
      'dostaje pliku', () async {
    final trust = CertificateTrust();
    final relay = MediaRelay(
      client: () => TrustHttpOverrides(trust).createHttpClient(null),
    );
    addTearDown(relay.close);
    final local = await relay.register(
      Uri.parse('https://127.0.0.1:${server.port}/plik'),
      const {},
    );

    expect(local.host, '127.0.0.1');
    expect(local.scheme, 'http');
    expect((await get(local)).$1, HttpStatus.badGateway);
    expect(trust.lastRejection(host: '127.0.0.1'), isNotNull);
  }, skip: skip);

  test(
    'po zgodzie: zakresy przechodzą, ciasteczko idzie tylko do serwera',
    () async {
      final trust = CertificateTrust();
      final relay = MediaRelay(
        client: () => TrustHttpOverrides(trust).createHttpClient(null),
      );
      addTearDown(relay.close);
      final target = Uri.parse('https://127.0.0.1:${server.port}/plik');
      final local = await relay.register(target, const {
        'Cookie': 'rc_token=t',
      });
      expect(local.toString(), isNot(contains('rc_token')));
      expect((await get(local)).$1, HttpStatus.badGateway);
      await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);

      final (status, bytes, headers) = await get(local, range: 'bytes=10-19');
      expect(status, HttpStatus.partialContent);
      expect(bytes, body.sublist(10, 20));
      expect(headers.value(HttpHeaders.contentRangeHeader), 'bytes 10-19/1000');
      expect(headers.contentType?.mimeType, 'video/mp4');
      expect(cookies['127.0.0.1/plik'], 'rc_token=t');

      // Zły token: nic.
      final wrong = local.replace(pathSegments: ['0' * 32, 'plik']);
      expect((await get(wrong)).$1, HttpStatus.notFound);
    },
    skip: skip,
  );

  test(
    'przekierowanie na inny host: bez ciasteczka i z jego własną zgodą',
    () async {
      final trust = CertificateTrust();
      final relay = MediaRelay(
        client: () => TrustHttpOverrides(trust).createHttpClient(null),
      );
      addTearDown(relay.close);
      final local = await relay.register(
        Uri.parse('https://127.0.0.1:${server.port}/obcy'),
        const {'Cookie': 'rc_token=t'},
      );
      await get(local);
      await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);
      // Zgoda dla 127.0.0.1 nie obejmuje localhost.
      expect((await get(local)).$1, HttpStatus.badGateway);
      await trust.trust(trust.lastRejection(host: 'localhost')!.details);

      final (status, bytes, _) = await get(local);
      expect(status, HttpStatus.ok);
      expect(bytes, body);
      expect(cookies['127.0.0.1/obcy'], 'rc_token=t');
      expect(cookies['localhost/plik'], isNull);
    },
    skip: skip,
  );

  test('odtwarzacz się rozłączył (przewijanie): pośrednik zamyka połączenie '
      'ze źródłem', () async {
    // Zwykłe gniazdo zamiast HttpServer: ten po rozłączeniu klienta po cichu wyrzuca dane.
    // Źródło pisze powoli i patrzy, czy pośrednik zamknął połączenie.
    final upstream = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(upstream.close);
    final outcome = Completer<String>();
    void finish(String result) {
      if (!outcome.isCompleted) outcome.complete(result);
    }

    upstream.listen((socket) async {
      socket.listen(
        (_) {},
        onDone: () => finish('zamknięte'),
        onError: (Object _) => finish('zamknięte'),
      );
      final chunk = List<int>.filled(64 * 1024, 1);
      const chunks = 2000;
      try {
        socket.write(
          'HTTP/1.1 200 OK\r\n'
          'Content-Length: ${chunk.length * chunks}\r\n\r\n',
        );
        for (var i = 0; i < chunks && !outcome.isCompleted; i++) {
          socket.add(chunk);
          await socket.flush();
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        finish('wysłany cały plik');
      } on Object {
        finish('zamknięte');
      } finally {
        socket.destroy();
      }
    });
    final relay = MediaRelay();
    addTearDown(relay.close);
    final local = await relay.register(
      Uri.parse('http://127.0.0.1:${upstream.port}/film.mp4'),
      const {},
    );

    final player = await Socket.connect(local.host, local.port);
    player.write('GET ${local.path} HTTP/1.1\r\nHost: x\r\n\r\n');
    final first = Completer<void>();
    final reading = player.listen((_) {
      if (!first.isCompleted) first.complete();
    });
    await first.future;
    await reading.cancel();
    player.destroy();

    expect(
      await outcome.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => 'otwarte, źródło wstrzymane',
      ),
      'zamknięte',
    );
  });

  test(
    'macOS: aplikacja w piaskownicy może nasłuchiwać (pośrednik na 127.0.0.1)',
    () {
      // Bez `network.server` piaskownica nie pozwala otworzyć gniazda nasłuchującego, także
      // na 127.0.0.1: w wydaniu żaden film ani dźwięk HTTPS by nie ruszył.
      for (final name in ['DebugProfile', 'Release']) {
        final text = File('macos/Runner/$name.entitlements').readAsStringSync();
        expect(
          text,
          matches(
            RegExp(
              r'<key>com\.apple\.security\.network\.server</key>\s*<true/>',
            ),
          ),
          reason: name,
        );
      }
    },
  );

  test('zwykły http też przez pośrednika, plik lokalny bez zmian', () async {
    final url = Uri.parse('http://127.0.0.1:1/plik');
    final (relayed, headers) = await relayedSource(url, const {'a': 'b'});
    addTearDown(() => releaseRelayedSource(relayed));
    expect(relayed.host, '127.0.0.1');
    expect(relayed.port, isNot(1));
    expect(relayed.pathSegments.last, 'plik');
    expect(headers, isEmpty, reason: 'nagłówki zostają w pośredniku');

    final file = Uri.file('/tmp/film.mp4');
    expect(await relayedSource(file, const {}), (
      file,
      const <String, String>{},
    ));
  });

  test('pośrednik, który nie wstał, zgłasza błąd, a następna próba startuje '
      'od nowa', () async {
    var attempts = 0;
    final relay = MediaRelay(
      bind: () async {
        attempts++;
        if (attempts == 1) {
          throw const SocketException('brak gniazda na 127.0.0.1');
        }
        return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      },
    );
    addTearDown(relay.close);
    final target = Uri.parse('https://chat.example.com/plik');

    await expectLater(
      relay.register(target, const {}),
      throwsA(isA<SocketException>()),
    );
    final local = await relay.register(target, const {});
    expect(local.host, '127.0.0.1');
    expect(attempts, 2);
  });
}
