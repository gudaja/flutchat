/// Zaufanie do certyfikatów (KS-13) na żywym serwerze: przed serwerem staje pośrednik TLS
/// (w tym procesie, certyfikaty z `openssl` w katalogu tymczasowym), a REST, WebSocket (DDP)
/// i pliki idą przez [TrustHttpOverrides], jak w aplikacji.
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live
/// test/server/certificate_live_test.dart`, opcjonalnie `RC_USER` (domyślnie `alice`).
/// Tylko zwykłe użycie: logowanie, połączenie, awatar; nic nie zapisuje na serwerze.
@Tags(['live'])
@TestOn('vm')
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/server/tls/certificate_platform_io.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/tls_certificates.dart';

/// Pośrednik TLS: zdejmuje szyfrowanie i przekazuje bajty do serwera (HTTP i WebSocket).
final class _TlsFront {
  _TlsFront._(this._server, this._sockets);

  static Future<_TlsFront> start(
    Uri target,
    String dir, {
    required String cert,
    required String key,
    bool clientCertificate = false,
    int port = 0,
  }) async {
    final context = SecurityContext()
      ..useCertificateChain('$dir/$cert')
      ..usePrivateKey('$dir/$key');
    if (clientCertificate) context.setTrustedCertificates('$dir/ca.crt');
    final server = await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      port,
      context,
      requestClientCertificate: clientCertificate,
      requireClientCertificate: clientCertificate,
    );
    final sockets = <Socket>{};
    server.listen((client) async {
      sockets.add(client);
      try {
        final upstream = await Socket.connect(target.host, target.port);
        sockets.add(upstream);
        unawaited(
          client.cast<List<int>>().pipe(upstream).catchError((Object _) {}),
        );
        unawaited(
          upstream.cast<List<int>>().pipe(client).catchError((Object _) {}),
        );
      } on Object {
        client.destroy();
      }
    }, onError: (Object _) {});
    return _TlsFront._(server, sockets);
  }

  final SecureServerSocket _server;
  final Set<Socket> _sockets;

  int get port => _server.port;

  Future<void> close() async {
    await _server.close();
    for (final socket in _sockets) {
      socket.destroy();
    }
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : !hasOpenssl()
      ? 'brak openssl'
      : null;

  late Directory dir;
  late Uri target;

  setUpAll(() async {
    if (skip != null) return;
    target = Uri.parse(url!);
    dir = await Directory.systemTemp.createTemp('flutchat-tls-live');
    await createTestCertificates(dir.path);
  });

  tearDownAll(() async {
    if (skip != null) return;
    await dir.delete(recursive: true);
  });

  /// Logowanie, połączenie DDP do `connected` i awatar przez klienta plików.
  Future<void> useServer(Uri base) async {
    final serverApi = DioServerApi();
    final session = await serverApi.login(
      base,
      user: user,
      password: password!,
    );
    final realtime = DdpRealtime(session)..start();
    try {
      await realtime.statusChanges
          .firstWhere((status) => status == RealtimeStatus.connected)
          .timeout(const Duration(seconds: 30));
    } finally {
      await realtime.stop();
    }
    final settings = await serverApi.publicSettings(base);
    final urls = ServerMediaUrls.fromSettings(base, settings);
    final media = DioMediaClient(session, urls);
    try {
      final response = await media.open(
        urls.userAvatar(user, devicePixels: 64),
      );
      expect(
        await response.body.fold<int>(0, (n, c) => n + c.length),
        isPositive,
      );
    } finally {
      media.close(force: true);
    }
    await DioRestApi(session).logout();
  }

  test('certyfikat własny: odrzucony, po zgodzie REST, WebSocket i pliki '
      'działają; zmieniony certyfikat pyta znowu', () async {
    var front = await _TlsFront.start(
      target,
      dir.path,
      cert: 'self.crt',
      key: 'self.key',
    );
    final port = front.port;
    final trust = CertificateTrust();
    try {
      await HttpOverrides.runWithHttpOverrides(() async {
        final address = 'https://127.0.0.1:$port';
        await expectLater(
          DioServerApi().discover(address),
          throwsA(isA<RcNetworkException>()),
        );
        final rejection = trust.lastRejection(host: '127.0.0.1')!;
        expect(rejection.details.hostPort, '127.0.0.1:$port');
        expect(
          rejection.details.sha256,
          await certificateFingerprint('${dir.path}/self.crt'),
        );
        await trust.trust(rejection.details);

        final info = await DioServerApi().discover(address);
        expect(info.baseUrl.toString(), address);
        await useServer(info.baseUrl);

        // Inna para host:port tego samego serwera: zgoda nie obowiązuje.
        await expectLater(
          DioServerApi().discover('https://localhost:$port'),
          throwsA(isA<RcNetworkException>()),
        );

        await front.close();
        front = await _TlsFront.start(
          target,
          dir.path,
          cert: 'other.crt',
          key: 'other.key',
          port: port,
        );
        await expectLater(
          DioServerApi().discover(address),
          throwsA(isA<RcNetworkException>()),
        );
        expect(trust.lastRejection(host: '127.0.0.1')!.changed, isTrue);
      }, TrustHttpOverrides(trust));
    } finally {
      await front.close();
    }
  }, skip: skip);

  test('własny urząd i certyfikat klienta (mTLS): bez nich odmowa, z nimi '
      'REST, WebSocket i pliki działają', () async {
    final front = await _TlsFront.start(
      target,
      dir.path,
      cert: 'leaf.crt',
      key: 'leaf.key',
      clientCertificate: true,
    );
    final trust = CertificateTrust();
    try {
      await HttpOverrides.runWithHttpOverrides(() async {
        final address = 'https://127.0.0.1:${front.port}';
        final hostPort = hostPortKey('127.0.0.1', front.port);
        await expectLater(
          DioServerApi().discover(address),
          throwsA(isA<RcNetworkException>()),
        );
        await trust.setAuthority(
          hostPort,
          CertificateAuthorityFile(
            pem: await File('${dir.path}/ca.crt').readAsString(),
            name: 'ca.crt',
          ),
        );
        // Urząd znany, ale serwer wymaga certyfikatu klienta.
        await expectLater(
          DioServerApi().discover(address),
          throwsA(isA<RcNetworkException>()),
        );
        await trust.setClient(
          hostPort,
          ClientCertificate(
            pkcs12: await File('${dir.path}/client.p12').readAsBytes(),
            password: 'tajne',
            name: 'client.p12',
          ),
        );
        final info = await DioServerApi().discover(address);
        await useServer(info.baseUrl);
        // Zgody nie było potrzeba: certyfikat przeszedł sprawdzenie z urzędem.
        expect(trust.pins, isEmpty);
      }, TrustHttpOverrides(trust));
    } finally {
      await front.close();
    }
  }, skip: skip);
}
