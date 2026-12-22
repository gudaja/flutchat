import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef Frame = Map<String, Object?>;

/// Lokalny serwer DDP zachowujący się jak Rocket.Chat 9.1.2 w zakresie potrzebnym testom.
///
/// Wysyła `server_id` i `ping` zaraz po otwarciu (przed `connect`), zamyka gniazdo kodem
/// 1002, gdy pierwsza ramka klienta nie jest `connect`, sprawdza token w `login {resume}`
/// i odpowiada na subskrypcje `ready` albo błędem limitu.
class FakeDdpServer {
  FakeDdpServer._(this._http) {
    _http.listen(_onRequest);
  }

  static Future<FakeDdpServer> start() async =>
      FakeDdpServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  final connections = <FakeServerConnection>[];

  String validToken = 'good-token';

  /// Klucze `nazwa|eventName`, na które pierwsza subskrypcja dostanie `too-many-requests`.
  final rateLimitOnce = <String, int>{};

  final _connected = StreamController<FakeServerConnection>.broadcast();

  Uri get baseUrl => Uri.parse('http://127.0.0.1:${_http.port}');

  /// Kolejne połączenia po wymianie `connect`/`connected`.
  Stream<FakeServerConnection> get onConnected => _connected.stream;

  Future<void> close() async {
    for (final connection in connections) {
      await connection.socket.close();
    }
    await _http.close(force: true);
    await _connected.close();
  }

  Future<void> _onRequest(HttpRequest request) async {
    if (request.uri.path != '/websocket' ||
        !WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    final connection = FakeServerConnection._(this, socket);
    connections.add(connection);
    connection
      ..send({'msg': 'server_id', 'server_id': '0'})
      // Jak prawdziwy serwer: ping przed `connect`. Odpowiedź na niego to błąd protokołu.
      ..send({'msg': 'ping'});
  }
}

class FakeServerConnection {
  FakeServerConnection._(this._server, this.socket) {
    _subscription = socket.listen(
      _onFrame,
      onDone: () => closed.complete(socket.closeCode),
    );
  }

  final FakeDdpServer _server;
  final WebSocket socket;
  late final StreamSubscription<Object?> _subscription;
  final received = <Frame>[];
  final closed = Completer<int?>();
  bool connected = false;
  bool loggedIn = false;

  /// Kod, którym serwer zamknął gniazdo za złamanie protokołu.
  int? protocolError;

  List<Frame> get subs => received.where((f) => f['msg'] == 'sub').toList();

  Set<String> get subKeys => {
    for (final f in subs)
      '${f['name']}|${(f['params']! as List<Object?>).first}',
  };

  void send(Frame frame) => socket.add(jsonEncode(frame));

  /// Zerwanie od strony serwera, np. timeout bezczynności (4000).
  Future<void> kill([int code = 4000]) async {
    await socket.close(code, 'TIMEOUT');
    await _subscription.cancel();
  }

  void _onFrame(Object? data) {
    if (data is! String) {
      _violate(1007);
      return;
    }
    final frame = jsonDecode(data) as Frame;
    received.add(frame);
    if (!connected) {
      if (frame['msg'] != 'connect') {
        _violate(1002);
        return;
      }
      connected = true;
      send({'msg': 'connected', 'session': 'session-${received.hashCode}'});
      _server._connected.add(this);
      return;
    }
    final id = frame['id'];
    switch (frame['msg']) {
      case 'ping':
        send({'msg': 'pong', 'id': ?id});
      case 'method':
        _onMethod(id! as String, frame);
      case 'sub':
        final params = frame['params']! as List<Object?>;
        final key = '${frame['name']}|${params.first}';
        final reset = _server.rateLimitOnce.remove(key);
        if (!loggedIn && frame['name'] != 'stream-notify-all') {
          send({
            'msg': 'nosub',
            'id': id,
            'error': {'error': 'not-allowed', 'message': '[not-allowed]'},
          });
        } else if (reset != null) {
          send({
            'msg': 'nosub',
            'id': id,
            'error': {
              'isClientSafe': true,
              'errorType': 'Meteor.Error',
              'error': 'too-many-requests',
              'details': {'timeToReset': reset},
            },
          });
        } else {
          send({
            'msg': 'ready',
            'subs': [id],
          });
        }
      case 'unsub':
        send({'msg': 'nosub', 'id': id});
    }
  }

  void _onMethod(String id, Frame frame) {
    final params = frame['params']! as List<Object?>;
    if (frame['method'] == 'login') {
      final resume = (params.first! as Frame)['resume'];
      if (resume == _server.validToken) {
        loggedIn = true;
        send({
          'msg': 'result',
          'id': id,
          'result': {'id': 'u1', 'token': resume, 'type': 'resume'},
        });
      } else {
        send({
          'msg': 'result',
          'id': id,
          'error': {
            'isClientSafe': true,
            'errorType': 'Meteor.Error',
            'error': 401,
            'reason': 'User not found',
            'message': 'User not found [401]',
          },
        });
      }
    } else {
      send({'msg': 'result', 'id': id});
    }
    send({
      'msg': 'updated',
      'methods': [id],
    });
  }

  void _violate(int code) {
    protocolError = code;
    unawaited(socket.close(code));
  }
}
