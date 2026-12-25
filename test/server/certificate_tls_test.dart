@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/server/tls/certificate_platform_io.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/tls_certificates.dart';

/// Zaufanie do certyfikatów (KS-13) na prawdziwych gniazdach TLS: serwer na 127.0.0.1
/// z certyfikatami utworzonymi przez `openssl` w katalogu tymczasowym (nic w repozytorium).
void main() {
  late Directory dir;
  final skip = hasOpenssl() ? null : 'brak openssl';

  setUpAll(() async {
    if (skip != null) return;
    dir = await Directory.systemTemp.createTemp('flutchat-tls-test');
    await createTestCertificates(dir.path);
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
        expect(details.sha256, await certificateFingerprint(file('self.crt')));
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
      expect(
        rejection.previous!.sha256,
        await certificateFingerprint(file('self.crt')),
      );
      expect(
        rejection.details.sha256,
        await certificateFingerprint(file('other.crt')),
      );
    }, skip: skip);

    test(
      'WebSocket bez portu w adresie łączy się z portem domyślnym',
      () async {
        // `Uri` nie zna portu domyślnego `ws` i `wss`: `WebSocket.connect` podaje klientowi
        // port 0, a zgody i certyfikaty należą do pary z portem 443.
        final asked = <String>[];
        final client = TrustHttpOverrides(
          CertificateTrust(),
          startPlain: (host, port) {
            asked.add('ws $host:$port');
            throw const SocketException('test');
          },
          startSecure: (host, port, {context, onBadCertificate}) {
            asked.add('wss $host:$port');
            throw const SocketException('test');
          },
        ).createHttpClient(null)..findProxy = (_) => 'DIRECT';
        addTearDown(client.close);

        for (final url in [
          'wss://chat.example.com/websocket',
          'ws://chat.example.com/websocket',
          'wss://chat.example.com:8443/websocket',
        ]) {
          await expectLater(
            WebSocket.connect(url, customClient: client),
            throwsA(isA<SocketException>()),
          );
        }
        expect(asked, [
          'wss chat.example.com:443',
          'ws chat.example.com:80',
          'wss chat.example.com:8443',
        ]);
      },
    );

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
    test(
      'cofnięcie zgody zrywa otwarte połączenia, także gniazdo DDP',
      () async {
        final server = await serve(
          'self.crt',
          'self.key',
          handler: (request) async {
            if (WebSocketTransformer.isUpgradeRequest(request)) {
              final socket = await WebSocketTransformer.upgrade(request);
              socket.add('witaj');
              return;
            }
            request.response.write('ok');
            await request.response.close();
          },
        );
        addTearDown(() => server.close(force: true));
        final trust = CertificateTrust();
        final overrides = TrustHttpOverrides(trust);
        final client = overrides.createHttpClient(null);
        addTearDown(client.close);
        final url = 'https://127.0.0.1:${server.port}/';
        await expectLater(get(client, url), throwsA(isA<HandshakeException>()));
        final details = trust.lastRejection(host: '127.0.0.1')!.details;
        await trust.trust(details);
        expect(await get(client, url), 200);
        final socket = await WebSocket.connect(
          'wss://127.0.0.1:${server.port}/websocket',
          customClient: overrides.createHttpClient(null),
        );
        final messages = socket.toList();

        await trust.forget(details.hostPort);
        expect(await messages.timeout(const Duration(seconds: 5)), ['witaj']);
        await expectLater(get(client, url), throwsA(isA<HandshakeException>()));
        expect(overrides.openConnections(details.hostPort), 0);
      },
      skip: skip,
    );
  });

  test('połączenie przez pośrednika według HTTPS_PROXY i NO_PROXY', () {
    const proxy = {'https_proxy': 'http://proxy.firma.pl:3128'};
    expect(
      connectionUsesProxy('chat.firma.pl:443', environment: proxy),
      isTrue,
    );
    expect(connectionUsesProxy('chat.firma.pl:443', environment: {}), isFalse);
    expect(
      connectionUsesProxy(
        'chat.firma.pl:443',
        environment: {...proxy, 'no_proxy': 'firma.pl'},
      ),
      isFalse,
    );
    expect(connectionUsesProxy('[::1]:8443', environment: {}), isFalse);
  });

  group('przez pośrednika HTTP (HTTPS_PROXY)', () {
    /// Pośrednik CONNECT; [targets] zapisuje, dokąd prowadził tunele.
    Future<ServerSocket> proxy(List<String> targets) async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((client) {
        final head = <int>[];
        late StreamSubscription<List<int>> reading;
        reading = client.listen((data) async {
          head.addAll(data);
          final text = latin1.decode(head);
          if (!text.contains('\r\n\r\n')) return;
          reading.pause();
          final target = text.split(' ')[1];
          targets.add(target);
          final colon = target.lastIndexOf(':');
          final upstream = await Socket.connect(
            target.substring(0, colon),
            int.parse(target.substring(colon + 1)),
          );
          client.write('HTTP/1.1 200 Connection established\r\n\r\n');
          reading
            ..onData(upstream.add)
            ..onDone(upstream.destroy)
            ..resume();
          upstream.listen(
            client.add,
            onDone: () {
              unawaited(reading.cancel());
              client.destroy();
            },
          );
        });
      });
      return server;
    }

    test(
      'zgoda działa tylko dla swojej pary host:port, bez zgody odrzucony',
      () async {
        final server = await serve('self.crt', 'self.key');
        addTearDown(() => server.close(force: true));
        final targets = <String>[];
        final relay = await proxy(targets);
        addTearDown(relay.close);
        final trust = CertificateTrust();
        final client = TrustHttpOverrides(trust).createHttpClient(null)
          ..findProxy = (_) => 'PROXY 127.0.0.1:${relay.port}';
        addTearDown(() => client.close(force: true));

        await expectLater(
          get(client, 'https://127.0.0.1:${server.port}/'),
          throwsA(isA<HandshakeException>()),
        );
        expect(targets, ['127.0.0.1:${server.port}']);
        final rejection = trust.lastRejection(host: '127.0.0.1')!;
        expect(rejection.details.hostPort, '127.0.0.1:${server.port}');
        await trust.trust(rejection.details);

        expect(await get(client, 'https://127.0.0.1:${server.port}/'), 200);
        await expectLater(
          get(client, 'https://localhost:${server.port}/'),
          throwsA(isA<HandshakeException>()),
        );
        expect(targets.last, 'localhost:${server.port}');
      },
      skip: skip,
    );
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

    test('łańcuch urząd → pośredni → serwer: z urzędem działa, bez niego okno '
        'dostaje certyfikat serwera, nie pośredni', () async {
      final server = await serve('deep-chain.crt', 'deep.key');
      addTearDown(() => server.close(force: true));
      final trust = CertificateTrust();
      final client = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(client.close);
      final url = 'https://127.0.0.1:${server.port}/';

      await expectLater(get(client, url), throwsA(isA<HandshakeException>()));
      final details = trust.lastRejection(host: '127.0.0.1')!.details;
      expect(details.sha256, await certificateFingerprint(file('deep.crt')));
      expect(details.subject, contains('127.0.0.1'));

      await trust.setAuthority(
        hostPortKey('127.0.0.1', server.port),
        CertificateAuthorityFile(
          pem: await File(file('ca.crt')).readAsString(),
          name: 'ca.crt',
        ),
      );
      final fresh = TrustHttpOverrides(trust).createHttpClient(null);
      addTearDown(fresh.close);
      expect(await get(fresh, url), 200);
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

    test('usunięcie urzędu zrywa otwarte połączenia z serwerem', () async {
      final server = await serve('leaf.crt', 'leaf.key');
      addTearDown(() => server.close(force: true));
      final trust = CertificateTrust();
      final overrides = TrustHttpOverrides(trust);
      final client = overrides.createHttpClient(null);
      addTearDown(client.close);
      final hostPort = hostPortKey('127.0.0.1', server.port);
      await trust.setAuthority(
        hostPort,
        CertificateAuthorityFile(
          pem: await File(file('ca.crt')).readAsString(),
          name: 'ca.crt',
        ),
      );
      final url = 'https://127.0.0.1:${server.port}/';
      expect(await get(client, url), 200);
      expect(overrides.openConnections(hostPort), 1);

      await trust.removeAuthority(hostPort);
      expect(overrides.openConnections(hostPort), 0);
      // Bezczynne połączenie z puli nie przechodzi dalej na starych zasadach.
      await expectLater(get(client, url), throwsA(isA<HandshakeException>()));
    }, skip: skip);

    test('usunięcie certyfikatu klienta zrywa otwarte połączenia', () async {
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
      await trust.setClient(
        hostPort,
        ClientCertificate(
          pkcs12: await File(file('client.p12')).readAsBytes(),
          password: 'tajne',
          name: 'client.p12',
        ),
      );
      final url = 'https://127.0.0.1:${server.port}/';
      expect(await get(client, url), 200);

      await trust.removeClient(hostPort);
      expect(await get(client, url), 403);
    }, skip: skip);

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
