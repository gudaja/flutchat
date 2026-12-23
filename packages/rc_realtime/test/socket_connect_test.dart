@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';

import 'support/fakes.dart';

/// Liczy klientów HTTP utworzonych przez `HttpClient()`.
final class _Counting extends HttpOverrides {
  int created = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    return super.createHttpClient(context);
  }
}

void main() {
  test(
    'gniazdo DDP powstaje przez bieżące HttpOverrides, także gdy wspólny '
    'klient dart:io już istnieje (KS-13: zasady certyfikatów aplikacji)',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final upgraded = StreamController<WebSocket>();
      server.listen((request) async {
        upgraded.add(await WebSocketTransformer.upgrade(request));
      });
      final sockets = StreamIterator(upgraded.stream);

      // Pierwsze gniazdo w izolacie bez nadpisań tworzy wspólny klient `WebSocket.connect`.
      final early = await WebSocket.connect('ws://127.0.0.1:${server.port}/x');
      await early.close();
      expect(await sockets.moveNext(), isTrue);

      final overrides = _Counting();
      await HttpOverrides.runWithHttpOverrides(() async {
        final realtime = DdpRealtime(
          testSession(baseUrl: Uri.parse('http://127.0.0.1:${server.port}')),
        )..start();
        addTearDown(realtime.stop);
        expect(await sockets.moveNext(), isTrue);
        expect(sockets.current.readyState, WebSocket.open);
      }, overrides);

      expect(overrides.created, 1);
    },
  );
}
