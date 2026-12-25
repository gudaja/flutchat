import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

typedef Frame = Map<String, Object?>;

/// Zegar sterowany z testu. Timery odpalają się tylko w [elapse].
class FakeClock implements RealtimeClock {
  Duration _now = Duration.zero;
  final _timers = <FakeTimer>[];
  int _sequence = 0;

  @override
  Duration get elapsed => _now;

  @override
  Timer timer(Duration delay, void Function() callback) {
    final timer = FakeTimer._(
      this,
      _now + (delay.isNegative ? Duration.zero : delay),
      _sequence++,
      callback,
    );
    _timers.add(timer);
    return timer;
  }

  /// Aktywne timery: po `stop` nie powinno ich być.
  List<FakeTimer> get activeTimers =>
      _timers.where((timer) => timer.isActive).toList();

  /// Przesuwa czas, odpalając po drodze timery w kolejności terminów.
  Future<void> elapse(Duration duration) async {
    final target = _now + duration;
    while (true) {
      await pumpEventQueue();
      final due =
          _timers
              .where((timer) => timer.isActive && timer.due <= target)
              .toList()
            ..sort(
              (a, b) => a.due != b.due
                  ? a.due.compareTo(b.due)
                  : a.sequence.compareTo(b.sequence),
            );
      if (due.isEmpty) break;
      final next = due.first;
      _now = next.due;
      next._fire();
    }
    _now = target;
    await pumpEventQueue();
  }
}

class FakeTimer implements Timer {
  FakeTimer._(this._clock, this.due, this.sequence, this._callback);

  final FakeClock _clock;
  final Duration due;
  final int sequence;
  final void Function() _callback;
  bool _active = true;

  void _fire() {
    _active = false;
    _clock._timers.remove(this);
    _callback();
  }

  @override
  void cancel() {
    _active = false;
    _clock._timers.remove(this);
  }

  @override
  bool get isActive => _active;

  @override
  int get tick => _active ? 0 : 1;
}

/// Losowość o stałej wartości, żeby opóźnienia były przewidywalne.
class FixedRandom implements Random {
  FixedRandom(this.value);
  double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => value >= 0.5;

  @override
  int nextInt(int max) => (value * max).floor();
}

/// Kanał w pamięci: test gra rolę serwera.
class FakeChannel implements WebSocketChannel {
  FakeChannel(this.uri);

  final Uri uri;
  final _incoming = StreamController<Object?>();
  final _ready = Completer<void>();
  final sentRaw = <Object?>[];
  late final FakeSink _sink = FakeSink(this);

  /// Ramki wysłane przez klienta (zdekodowane).
  List<Frame> get sent => [
    for (final raw in sentRaw)
      if (raw is String) jsonDecode(raw) as Frame,
  ];

  bool get sinkClosed => _sink.closed;
  int? get sinkCloseCode => _sink.code;

  @override
  int? closeCode;

  @override
  String? closeReason;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => _ready.future;

  @override
  WebSocketSink get sink => _sink;

  @override
  Stream<Object?> get stream => _incoming.stream;

  void open() => _ready.complete();

  void failOpen(Object error) {
    _ready.completeError(error);
    _incoming
      ..addError(error)
      ..close();
  }

  void receive(Frame frame) => _incoming.add(jsonEncode(frame));

  void receiveRaw(Object? data) => _incoming.add(data);

  void serverClose([int? code]) {
    closeCode = code;
    _incoming.close();
  }

  /// Ostatnie wysłane wywołanie metody o podanej nazwie.
  Frame? lastMethod(String method) => sent.lastWhereOrNull(
    (f) => f['msg'] == 'method' && f['method'] == method,
  );

  List<Frame> subs() => sent.where((f) => f['msg'] == 'sub').toList();

  @override
  // Reszta interfejsu StreamChannel nie jest testom potrzebna.
  // ignore: unnecessary_overrides
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSink implements WebSocketSink {
  FakeSink(this._channel);

  final FakeChannel _channel;
  bool closed = false;
  int? code;

  @override
  void add(Object? data) {
    if (closed) throw StateError('Sink zamknięty');
    _channel.sentRaw.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<Object?> stream) => stream.forEach(add);

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    closed = true;
    code = closeCode;
  }

  @override
  Future<void> get done => Future.value();
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}

Session testSession({Uri? baseUrl}) => Session(
  baseUrl: baseUrl ?? Uri.parse('http://rc.example.test'),
  userId: 'HTvrmpuR8zmExoXdm',
  authToken: 'token-123',
  me: const Me(id: 'HTvrmpuR8zmExoXdm', username: 'r-ddp-u1', name: 'DDP u1'),
);

/// Zestaw do testów automatu: klient, zegar, kanały i zebrane zdarzenia.
class Harness {
  Harness({
    Session? session,
    DdpConfig config = const DdpConfig(),
    double random = 0.5,
    bool useRealName = false,
    bool Function()? inBackground,
  }) : random = FixedRandom(random) {
    realtime = DdpRealtime(
      session ?? testSession(),
      channelFactory: (uri) {
        final channel = FakeChannel(uri);
        channels.add(channel);
        return channel;
      },
      clock: clock,
      random: this.random,
      config: config,
      useRealName: () => useRealName,
      inBackground: inBackground,
      log: logs.add,
    );
    realtime.events.listen(events.add);
    realtime.statusChanges.listen(statuses.add);
  }

  final clock = FakeClock();
  final FixedRandom random;
  final channels = <FakeChannel>[];
  final events = <RealtimeEvent>[];
  final statuses = <RealtimeStatus>[];
  final logs = <String>[];
  late final DdpRealtime realtime;

  FakeChannel get channel => channels.last;

  Future<void> pump() => clock.elapse(Duration.zero);

  /// Otwiera gniazdo i odpowiada `connected` na `connect`.
  Future<void> handshake([FakeChannel? target]) async {
    final ch = target ?? channel;
    ch.open();
    await pump();
    expect(ch.sent.first['msg'], 'connect');
    ch.receive({'msg': 'connected', 'session': 'sess'});
    await pump();
  }

  /// Odpowiada na `login`: sukcesem albo podanym błędem.
  Future<void> answerLogin({Frame? error, FakeChannel? target}) async {
    final ch = target ?? channel;
    final login = ch.lastMethod('login')!;
    ch.receive({
      'msg': 'result',
      'id': login['id'],
      if (error != null)
        'error': error
      else
        'result': {
          'id': 'HTvrmpuR8zmExoXdm',
          'token': 'token-123',
          'tokenExpires': {r'$date': 1805748332331},
          'type': 'resume',
        },
    });
    ch.receive({
      'msg': 'updated',
      'methods': [login['id']],
    });
    await pump();
  }

  /// Odpowiada `ready` na wszystkie subskrypcje bez odpowiedzi.
  Future<void> readyAll([FakeChannel? target]) async {
    final ch = target ?? channel;
    final ids = [
      for (final f in ch.subs())
        if (!_answered.contains(f['id'])) f['id'],
    ];
    _answered.addAll(ids);
    if (ids.isNotEmpty) ch.receive({'msg': 'ready', 'subs': ids});
    await pump();
  }

  final _answered = <Object?>{};

  /// Pełne połączenie: start (jeśli trzeba), handshake, login, ready.
  Future<void> connect() async {
    if (realtime.status == RealtimeStatus.stopped) realtime.start();
    await pump();
    await handshake();
    await answerLogin();
    await readyAll();
    expect(realtime.status, RealtimeStatus.connected);
  }

  void push(Frame frame) => channel.receive(frame);
}
