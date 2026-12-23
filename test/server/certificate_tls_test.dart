@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/server/tls/certificate_platform_io.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter_test/flutter_test.dart';

/// Zaufanie do certyfikatów (KS-13) na prawdziwych gniazdach TLS: serwer na 127.0.0.1
/// z certyfikatami utworzonymi przez `openssl` w katalogu tymczasowym (nic w repozytorium).
void main() {
  late Directory dir;
  final skip = _hasOpenssl() ? null : 'brak openssl';

  setUpAll(() async {
    if (skip != null) return;
    dir = await Directory.systemTemp.createTemp('flutchat-tls-test');
    await _certificates(dir.path);
  });

  tearDownAll(() async {
    if (skip != null) return;
    await dir.delete(recursive: true);
  });

  String file(String name) => '${dir.path}/$name';

  Future<HttpServer> serve(
    String cert,
    String key, {
    bool clientCertificate = false,
    int port = 0,
    void Function(HttpRequest request)? handler,
  }) async {
    final context = SecurityContext()
      ..useCertificateChain(file(cert))
      ..usePrivateKey(file(key));
    if (clientCertificate) context.setTrustedCertificates(file('ca.crt'));
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      port,
      context,
      requestClientCertificate: clientCertificate,
    );
    server.listen(
      handler ??
          (request) {
            if (clientCertificate && request.certificate == null) {
              request.response.statusCode = HttpStatus.forbidden;
            }
            request.response.write('ok');
            unawaited(request.response.close());
          },
    );
    return server;
  }

  Future<int> get(HttpClient client, String url) async {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  group('certyfikat własny serwera', () {
    test(
      'bez zgody odrzucony; okno dostaje host, port, wystawcę i odcisk SHA-256',
      () async {
        final server = await serve('self.crt', 'self.key');
        addTearDown(() => server.close(force: true));
        final trust = CertificateTrust();
        final client = TrustHttpOverrides(trust).createHttpClient(null);
        addTearDown(client.close);

        await expectLater(
          get(client, 'https://127.0.0.1:${server.port}/'),
          throwsA(isA<HandshakeException>()),
        );
        final rejection = trust.lastRejection(host: '127.0.0.1');
        expect(rejection, isNotNull);
        final details = rejection!.details;
        expect(details.hostPort, '127.0.0.1:${server.port}');
        expect(details.sha256, await _fingerprint(file('self.crt')));
        expect(details.subject, contains('flutchat-self'));
        expect(details.issuer, contains('flutchat-self'));
        expect(details.notAfter.isAfter(DateTime.now()), isTrue);
        expect(rejection.changed, isFalse);
      },
      skip: skip,
    );

    test(
      'po zgodzie działa, a inny host (localhost) dalej odrzucony',
      () async {
        final server = await serve('self.crt', 'self.key');
        addTearDown(() => server.close(force: true));
        final trust = CertificateTrust();
        final client = TrustHttpOverrides(trust).createHttpClient(null);
        addTearDown(client.close);
        await expectLater(
          get(client, 'https://127.0.0.1:${server.port}/'),
          throwsA(isA<HandshakeException>()),
        );
        await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);

        expect(await get(client, 'https://127.0.0.1:${server.port}/'), 200);
        await expectLater(
          get(client, 'https://localhost:${server.port}/'),
          throwsA(isA<HandshakeException>()),
        );
      },
      skip: skip,
    );

    test('przekierowanie na inny host nie dostaje zgody', () async {
      final target = await serve('self.crt', 'self.key');
      addTearDown(() => target.close(force: true));
      final origin = await serve(
        'self.crt',
        'self.key',
        handler: (request) {
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set('location', 'https://localhost:${target.port}/');
          unawaited(request.response.close());
        },
      );
      addTearDown(() => origin.close(force: true));
      final trust = CertificateTrust();
      final client = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(client.close);
      await expectLater(
        get(client, 'https://127.0.0.1:${origin.port}/'),
        throwsA(isA<HandshakeException>()),
      );
      await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);

      await expectLater(
        get(client, 'https://127.0.0.1:${origin.port}/'),
        throwsA(isA<HandshakeException>()),
      );
      expect(trust.lastRejection(host: 'localhost')?.details.port, target.port);
    }, skip: skip);

    test('zmieniony certyfikat pod tym samym adresem: odrzucony i oznaczony '
        'jako zmieniony', () async {
      var server = await serve('self.crt', 'self.key');
      final port = server.port;
      final trust = CertificateTrust();
      final client = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(client.close);
      await expectLater(
        get(client, 'https://127.0.0.1:$port/'),
        throwsA(isA<HandshakeException>()),
      );
      await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);
      expect(await get(client, 'https://127.0.0.1:$port/'), 200);
      await server.close(force: true);
      client.close(force: true);

      server = await serve('other.crt', 'other.key', port: port);
      addTearDown(() => server.close(force: true));
      final fresh = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(fresh.close);
      await expectLater(
        get(fresh, 'https://127.0.0.1:$port/'),
        throwsA(isA<HandshakeException>()),
      );
      final rejection = trust.lastRejection(host: '127.0.0.1')!;
      expect(rejection.changed, isTrue);
      expect(rejection.previous!.sha256, await _fingerprint(file('self.crt')));
      expect(rejection.details.sha256, await _fingerprint(file('other.crt')));
    }, skip: skip);

    test('WebSocket przez ten sam klient stosuje zgodę', () async {
      final server = await serve(
        'self.crt',
        'self.key',
        handler: (request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          socket.add('witaj');
          await socket.close();
        },
      );
      addTearDown(() => server.close(force: true));
      final trust = CertificateTrust();
      final overrides = TrustHttpOverrides(trust);
      final url = 'wss://127.0.0.1:${server.port}/websocket';
      await expectLater(
        WebSocket.connect(url, customClient: overrides.createHttpClient(null)),
        throwsA(isA<HandshakeException>()),
      );
      await trust.trust(trust.lastRejection(host: '127.0.0.1')!.details);

      final socket = await WebSocket.connect(
        url,
        customClient: overrides.createHttpClient(null),
      );
      expect(await socket.first, 'witaj');
    }, skip: skip);
  });

  group('własny urząd i certyfikat klienta', () {
    test('urząd z pliku PEM działa tylko dla swojej pary host:port', () async {
      final server = await serve('leaf.crt', 'leaf.key');
      addTearDown(() => server.close(force: true));
      final trust = CertificateTrust();
      final client = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(client.close);
      final pem = await File(file('ca.crt')).readAsString();
      checkAuthorityFile(pem);
      await trust.setAuthority(
        hostPortKey('127.0.0.1', server.port),
        CertificateAuthorityFile(pem: pem, name: 'ca.crt'),
      );

      expect(await get(client, 'https://127.0.0.1:${server.port}/'), 200);
      expect(trust.lastRejection(host: '127.0.0.1'), isNull);
      // Ten sam serwer pod inną parą host:port: urząd nie obowiązuje.
      await expectLater(
        get(client, 'https://localhost:${server.port}/'),
        throwsA(isA<HandshakeException>()),
      );
    }, skip: skip);

    test(
      'certyfikat klienta PKCS#12 z hasłem idzie tylko do swojego serwera',
      () async {
        final server = await serve(
          'leaf.crt',
          'leaf.key',
          clientCertificate: true,
        );
        addTearDown(() => server.close(force: true));
        final trust = CertificateTrust();
        final client = TrustHttpOverrides(trust).createHttpClient(null);
        addTearDown(client.close);
        final hostPort = hostPortKey('127.0.0.1', server.port);
        await trust.setAuthority(
          hostPort,
          CertificateAuthorityFile(
            pem: await File(file('ca.crt')).readAsString(),
            name: 'ca.crt',
          ),
        );
        expect(await get(client, 'https://127.0.0.1:${server.port}/'), 403);

        final p12 = await File(file('client.p12')).readAsBytes();
        checkClientCertificate(p12, 'tajne');
        await trust.setClient(
          hostPort,
          ClientCertificate(pkcs12: p12, password: 'tajne', name: 'client.p12'),
        );
        final fresh = TrustHttpOverrides(trust).createHttpClient(null);
        addTearDown(fresh.close);
        expect(await get(fresh, 'https://127.0.0.1:${server.port}/'), 200);
      },
      skip: skip,
    );

    test('złe hasło i zły plik są rozpoznane bez treści błędu', () async {
      final p12 = await File(file('client.p12')).readAsBytes();
      expect(
        () => checkClientCertificate(p12, 'zle'),
        throwsA(
          isA<CertificateFileException>().having(
            (e) => e.badPassword,
            'badPassword',
            isTrue,
          ),
        ),
      );
      expect(
        () => checkClientCertificate(utf8.encode('nie p12'), ''),
        throwsA(isA<CertificateFileException>()),
      );
      expect(
        () => checkAuthorityFile('to nie jest PEM'),
        throwsA(isA<CertificateFileException>()),
      );
    }, skip: skip);
  });
}

bool _hasOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<void> _run(String dir, List<String> args) async {
  final result = await Process.run('openssl', args, workingDirectory: dir);
  if (result.exitCode != 0) {
    throw StateError('openssl ${args.first}: ${result.stderr}');
  }
}

const _ec = ['-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1'];

Future<void> _certificates(String dir) async {
  Future<void> selfSigned(String name) => _run(dir, [
    'req', '-x509', ..._ec, '-nodes', '-days', '2', //
    '-keyout', '$name.key', '-out', '$name.crt',
    '-subj', '/CN=flutchat-$name',
    '-addext', 'subjectAltName=DNS:flutchat-$name.invalid',
  ]);
  await selfSigned('self');
  await selfSigned('other');
  await _run(dir, [
    'req', '-x509', ..._ec, '-nodes', '-days', '2', //
    '-keyout', 'ca.key', '-out', 'ca.crt', '-subj', '/CN=flutchat test CA',
    '-addext', 'basicConstraints=critical,CA:TRUE',
    '-addext', 'keyUsage=keyCertSign',
  ]);
  await File('$dir/leaf.ext').writeAsString('subjectAltName=IP:127.0.0.1\n');
  Future<void> signed(String name, String subject, {String? ext}) async {
    await _run(dir, [
      'req', ..._ec, '-nodes', '-keyout', '$name.key', '-out', '$name.csr', //
      '-subj', subject,
    ]);
    await _run(dir, [
      'x509', '-req', '-in', '$name.csr', '-CA', 'ca.crt', '-CAkey', 'ca.key',
      '-CAcreateserial', '-days', '2', '-out', '$name.crt', //
      if (ext != null) ...['-extfile', ext],
    ]);
  }

  await signed('leaf', '/CN=127.0.0.1', ext: 'leaf.ext');
  await signed('client', '/CN=flutchat-klient');
  await _run(dir, [
    'pkcs12', '-export', '-inkey', 'client.key', '-in', 'client.crt', //
    '-out', 'client.p12', '-passout', 'pass:tajne',
  ]);
}

Future<String> _fingerprint(String path) async {
  final result = await Process.run('openssl', [
    'x509', '-in', path, '-noout', '-fingerprint', '-sha256', //
  ]);
  final text = '${result.stdout}'.trim();
  return text
      .substring(text.indexOf('=') + 1)
      .replaceAll(':', '')
      .toLowerCase();
}
