import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Pośrednik TCP udający wolną sieć między klientem a serwerem.
///
/// Każdy kawałek danych dociera na drugą stronę po połowie [rtt]. Dane klienta czekają
/// dodatkowo, aż minie pełne [rtt] od przyjęcia połączenia: tyle w prawdziwej sieci trwa
/// uzgadnianie TCP, zanim klient może cokolwiek wysłać. Kolejność danych zostaje.
///
/// [blackHole] udaje sieć, która nic nie przenosi: połączenie jest przyjmowane, ale dane
/// nie płyną w żadną stronę. [freeze] robi to samo z połączeniami już otwartymi.
class SlowProxy {
  SlowProxy._(this._server, this._target, this.rtt, this.blackHole) {
    _server.listen(_onClient);
  }

  static Future<SlowProxy> start(
    Uri target, {
    required Duration rtt,
    bool blackHole = false,
  }) async => SlowProxy._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    target,
    rtt,
    blackHole,
  );

  final ServerSocket _server;
  final Uri _target;
  final Duration rtt;
  bool blackHole;
  bool _frozen = false;
  final _sockets = <Socket>[];
  final _timers = <Timer>{};

  /// Liczba przyjętych połączeń klienta.
  int accepted = 0;

  Uri get baseUrl => _target.replace(host: '127.0.0.1', port: _server.port);

  /// Od teraz dane nie płyną w żadną stronę, a gniazda zostają otwarte.
  void freeze() => _frozen = true;

  Future<void> close() async {
    for (final timer in _timers) {
      timer.cancel();
    }
    for (final socket in _sockets) {
      socket.destroy();
    }
    await _server.close();
  }

  void _onClient(Socket client) {
    accepted++;
    _sockets.add(client);
    final acceptedAt = DateTime.now();
    if (blackHole) {
      client.listen((_) {}, onError: (_) {}, cancelOnError: true);
      return;
    }
    final half = rtt ~/ 2;
    // Serwer widzi połączenie dopiero wtedy, gdy dochodzą pierwsze dane klienta (koniec
    // uzgadniania TCP przychodzi razem z nimi). Wcześniejsze połączenie z serwerem
    // wyglądałoby jak bezczynny klient, którego prawdziwy serwer po kilku sekundach zamyka.
    Future<Socket>? upstream;
    Future<Socket> connectUpstream() => upstream ??= () async {
      try {
        final socket = await Socket.connect(_target.host, _target.port);
        _sockets.add(socket);
        _pipe(
          socket,
          () async => client,
          notBefore: DateTime.now(),
          delay: half,
        );
        return socket;
      } on SocketException {
        client.destroy();
        rethrow;
      }
    }();
    _pipe(client, connectUpstream, notBefore: acceptedAt.add(rtt), delay: half);
  }

  void _pipe(
    Socket from,
    Future<Socket> Function() to, {
    required DateTime notBefore,
    required Duration delay,
  }) {
    var last = DateTime.fromMillisecondsSinceEpoch(0);
    void later(DateTime at, void Function(Socket to) action) {
      final now = DateTime.now();
      // Kolejne kawałki nigdy przed wcześniejszymi.
      final due = at.isBefore(last) ? last : at;
      last = due;
      late final Timer timer;
      timer = Timer(
        due.isBefore(now) ? Duration.zero : due.difference(now),
        () async {
          _timers.remove(timer);
          if (_frozen) return;
          try {
            action(await to());
          } on Object catch (_) {
            // Druga strona już zamknięta albo niedostępna.
          }
        },
      );
      _timers.add(timer);
    }

    from.listen(
      (Uint8List data) {
        if (_frozen) return;
        final now = DateTime.now();
        final sent = now.isBefore(notBefore) ? notBefore : now;
        later(sent.add(delay), (to) => to.add(data));
      },
      onError: (_) {},
      onDone: () => later(DateTime.now().add(delay), (to) => to.destroy()),
      cancelOnError: true,
    );
  }
}
