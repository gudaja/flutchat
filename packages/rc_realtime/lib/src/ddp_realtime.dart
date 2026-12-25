import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/src/clock.dart';
import 'package:rc_realtime/src/config.dart';
import 'package:rc_realtime/src/ddp_error.dart';
import 'package:rc_realtime/src/event_parser.dart';
import 'package:rc_realtime/src/socket_connect_stub.dart'
    if (dart.library.io) 'package:rc_realtime/src/socket_connect_io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Tworzy kanał WebSocket do podanego adresu `ws(s)://…/websocket`.
typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);

/// Etap połączenia; [RealtimeStatus] jest jego uproszczeniem dla aplikacji.
enum _Phase {
  stopped,
  opening,
  handshaking,
  authenticating,
  subscribing,
  live,
  waiting,
  unauthorized,
}

enum _SubState { idle, pending, ready, rejected, waitingRetry }

/// Pożądana subskrypcja strumienia. Żyje niezależnie od gniazda.
class _Sub {
  _Sub(this.name, this.eventName, {this.rid});

  final String name;
  final String eventName;

  /// Pokój z [DdpRealtime.watchRoom]; null dla subskrypcji użytkownika.
  final String? rid;
  List<Object?> get params => [
    eventName,
    {'useCollection': false, 'args': <Object?>[]},
  ];

  String? id;
  _SubState state = _SubState.idle;
  Timer? retry;

  void reset() {
    retry?.cancel();
    retry = null;
    id = null;
    state = _SubState.idle;
  }
}

/// Zmiana listy obecności wysłana i czekająca na odpowiedź.
class _PresenceRequest {
  _PresenceRequest(this.id, this.added, this.removed);
  final String id;
  final Set<String> added;
  final Set<String> removed;
}

/// Jedno gniazdo. Ramki i timery należą do niego; po wymianie gniazda stare są ignorowane.
class _Connection {
  _Connection(this.startedAt) : lastInbound = startedAt;

  final Duration startedAt;
  WebSocketChannel? channel;
  StreamSubscription<Object?>? subscription;
  bool connectSent = false;
  bool connected = false;
  bool loggedIn = false;
  Duration lastInbound;

  /// Kiedy wysłano `connect` i ile trwało jedno okrążenie do `connected`.
  Duration? connectSentAt;
  Duration roundTrip = Duration.zero;

  Timer? phaseTimer;
  Timer? watchdog;
  Timer? probeTimer;
  String? probeId;
  Timer? presenceTimer;
  Timer? lateSubsTimer;

  final methods = <String, Completer<Object?>>{};
  final subsById = <String, _Sub>{};

  final presenceOnServer = <String>{};
  _PresenceRequest? presenceInFlight;
  bool initialPresencePending = false;
  bool? activeSent;

  /// Odłącza się od gniazda i je zamyka. Nie czeka na serwer.
  void close() {
    cancelTimers();
    final pending = subscription?.cancel();
    if (pending != null) unawaited(pending);
    subscription = null;
    channel?.sink.close(1000).ignore();
  }

  void cancelTimers() {
    for (final timer in [
      phaseTimer,
      watchdog,
      probeTimer,
      presenceTimer,
      lateSubsTimer,
    ]) {
      timer?.cancel();
    }
    phaseTimer = watchdog = probeTimer = presenceTimer = lateSubsTimer = null;
    probeId = null;
  }
}

/// Własne „pisze…” w jednym pokoju albo wątku.
class _OutgoingTyping {
  _OutgoingTyping(this.rid, this.threadId);
  final String rid;
  final String? threadId;
  bool started = false;
  Timer? startTimer;
  Timer? renewTimer;
  Timer? idleTimer;

  void cancel() {
    startTimer?.cancel();
    renewTimer?.cancel();
    idleTimer?.cancel();
  }
}

/// Cudze „pisze…”, wygaszane po czasie bez odświeżenia.
class _Typer {
  _Typer(this.rid, this.username, this.threadId);
  final String rid;
  final String username;
  final String? threadId;
  Timer? expiry;
}

/// [RcRealtime] na DDP przez WebSocket (`/websocket` serwera Rocket.Chat 9.x).
///
/// Kolejność na każdym gnieździe: `connect`, `login {resume}`, subskrypcje. Stan
/// [RealtimeStatus.connected] pojawia się dopiero, gdy każda subskrypcja dostała `ready`
/// albo została odrzucona. Po zerwaniu połączenie wraca z rosnącym, losowo rozrzuconym
/// opóźnieniem, a subskrypcje są zakładane od nowa z listy pożądanych.
class DdpRealtime
    implements RcRealtime, RcE2eRealtime, RcVideoConferenceSignals {
  DdpRealtime(
    this.session, {
    WebSocketChannelFactory? channelFactory,
    RealtimeClock? clock,
    Random? random,
    this.config = const DdpConfig(),
    bool Function()? useRealName,
    bool Function()? inBackground,
    void Function(String message)? log,
  }) : _channelFactory = channelFactory ?? connectWebSocket,
       _clock = clock ?? SystemRealtimeClock(),
       _random = random ?? Random(),
       _useRealName = useRealName ?? _never,
       _inBackground = inBackground ?? _never,
       _log = log ?? _silent {
    final uid = session.userId;
    for (final event in const [
      'subscriptions-changed',
      'rooms-changed',
      'notification',
      'userData',
      'force_logout',
      // Wiadomości efemeryczne (odpowiedzi komend) i odpowiedzi aplikacji UiKit.
      'message',
      'uiInteraction',
      // Prośby innych członków o klucz pokoju szyfrowanego end-to-end.
      'e2ekeyRequest',
      // Dzwonienie w rozmowie bezpośredniej przez aplikację-dostawcę.
      'video-conference',
    ]) {
      _addSub('stream-notify-user', '$uid/$event');
    }
    _addSub('stream-notify-logged', 'updateAvatar');
    _addSub('stream-notify-logged', 'updateEmojiCustom');
    _addSub('stream-notify-logged', 'deleteEmojiCustom');
    // Zmiany uprawnień i ról: akcje pokazują się i chowają bez ponownego uruchomienia.
    _addSub('stream-notify-logged', 'permissions-changed');
    _addSub('stream-notify-logged', 'roles-change');
    _addSub('stream-notify-all', 'public-settings-changed');
    // Zmiany aplikacji: przyciski akcji i słowniki trzeba pobrać od nowa.
    _addSub('stream-apps', 'apps');
  }

  final Session session;
  final DdpConfig config;

  final WebSocketChannelFactory _channelFactory;
  final RealtimeClock _clock;
  final Random _random;
  final bool Function() _useRealName;

  /// Aplikacja w tle na telefonie: rzadsze własne pingi ([DdpConfig.backgroundIdleTimeout]).
  final bool Function() _inBackground;
  final void Function(String message) _log;

  /// Adres gniazda DDP dla adresu serwera, z zachowaniem podkatalogu.
  static Uri websocketUri(Uri baseUrl) {
    var path = baseUrl.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return Uri(
      scheme: baseUrl.scheme == 'https' || baseUrl.scheme == 'wss'
          ? 'wss'
          : 'ws',
      host: baseUrl.host,
      port: baseUrl.hasPort ? baseUrl.port : null,
      path: '$path/websocket',
    );
  }

  static const _roomEvents = [
    'user-activity',
    'deleteMessage',
    'deleteMessageBulk',
    // Zmiana rozmowy wideo pokoju (uczestnicy, koniec): blok wiadomości pobiera ją od nowa.
    'videoconf',
  ];

  final _statusController = StreamController<RealtimeStatus>.broadcast();
  final _eventController = StreamController<RealtimeEvent>.broadcast();

  _Phase _phase = _Phase.stopped;
  RealtimeStatus _status = RealtimeStatus.stopped;
  _Connection? _connection;
  Timer? _backoffTimer;
  int _attempt = 0;

  /// Początek ostatniej próby, chwila zaplanowanej następnej i najwcześniejsza dozwolona
  /// (limit logowań serwera) — według zegara [_clock].
  Duration? _lastAttemptAt;
  Duration? _retryAt;
  Duration _notBefore = Duration.zero;
  int _nextId = 0;

  /// Klucz `nazwa|eventName`, w kolejności zakładania.
  final _subs = <String, _Sub>{};
  final _roomRefs = <String, int>{};

  /// Pokoje, których wszystkie subskrypcje działają na bieżącym gnieździe w stanie `connected`.
  final _startedRooms = <String>{};
  Set<String> _presenceWanted = {};
  bool _active = true;
  Timer? _activityTimer;
  final _outgoingTyping = <String, _OutgoingTyping>{};
  final _typers = <String, _Typer>{};

  @override
  RealtimeStatus get status => _status;

  @override
  Stream<RealtimeStatus> get statusChanges => Stream.multi((controller) {
    controller.add(_status);
    final subscription = _statusController.stream.listen(
      controller.add,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });

  @override
  Stream<RealtimeEvent> get events => _eventController.stream;

  @override
  void start() {
    if (_phase != _Phase.stopped) return;
    _attempt = 0;
    _connect();
  }

  @override
  Future<void> stop() async {
    if (_phase == _Phase.stopped) return;
    for (final typing in _outgoingTyping.values) {
      typing.cancel();
      if (typing.started) _sendTyping(typing, typing: false);
    }
    _outgoingTyping.clear();
    _activityTimer?.cancel();
    _activityTimer = null;
    _backoffTimer?.cancel();
    _backoffTimer = null;
    _retryAt = null;
    final connection = _connection;
    if (connection != null) _teardown(connection);
    _setPhase(_Phase.stopped);
  }

  @override
  void reconnectNow() {
    final now = _clock.elapsed;
    switch (_phase) {
      case _Phase.waiting:
        // Od razu, ale nie częściej niż co [DdpConfig.nudgeInterval] i nie przed końcem
        // limitu serwera; licznik prób zostaje, więc kolejne porażki nadal czekają dłużej.
        var at = _notBefore;
        if (_lastAttemptAt case final last?) {
          final earliest = last + config.nudgeInterval;
          if (earliest > at) at = earliest;
        }
        if (at <= now) {
          _connect();
        } else if (_retryAt == null || at < _retryAt!) {
          _schedule(at - now);
        }
      case _Phase.opening || _Phase.handshaking:
        // Gniazdo otwierane jeszcze bez sieci potrafi czekać do [DdpConfig.openTimeout].
        final connection = _connection!;
        if (now - connection.startedAt < config.nudgeInterval) return;
        _log('DDP: łączenie trwa, zaczynam od nowa');
        _teardown(connection);
        _connect();
      case _Phase.live:
        final connection = _connection!;
        // Po powrocie z tła zegar mógł być nastawiony na dłuższą ciszę.
        _armWatchdog(connection, _idleTimeout);
        // Trwające sprawdzenie zostaje: kolejne wywołania nie odsuwają jego końca.
        if (connection.probeId != null) return;
        _probe(
          connection,
          _patience(connection, config.probeTimeout),
          onFail: () {
            _log('DDP: brak odpowiedzi na sprawdzenie, łączę od nowa');
            _teardown(connection);
            _connect();
          },
        );
      case _Phase.stopped ||
          _Phase.unauthorized ||
          _Phase.authenticating ||
          _Phase.subscribing:
        break;
    }
  }

  @override
  void watchRoom(String rid) {
    final count = (_roomRefs[rid] ?? 0) + 1;
    _roomRefs[rid] = count;
    if (count > 1) return;
    final added = [
      _addSub('stream-room-messages', rid, rid: rid),
      for (final event in _roomEvents)
        _addSub('stream-notify-room', '$rid/$event', rid: rid),
    ];
    final connection = _connection;
    if (connection != null && connection.loggedIn) {
      for (final sub in added) {
        _sendSub(connection, sub);
      }
    }
  }

  @override
  void unwatchRoom(String rid) {
    final count = _roomRefs[rid];
    if (count == null) return;
    if (count > 1) {
      _roomRefs[rid] = count - 1;
      return;
    }
    _roomRefs.remove(rid);
    _startedRooms.remove(rid);
    final connection = _connection;
    for (final (name, eventName) in [
      ('stream-room-messages', rid),
      for (final event in _roomEvents) ('stream-notify-room', '$rid/$event'),
    ]) {
      final sub = _subs.remove(_key(name, eventName));
      if (sub == null) continue;
      final id = sub.id;
      if (connection != null && id != null) {
        connection.subsById.remove(id);
        if (sub.state == _SubState.pending || sub.state == _SubState.ready) {
          _send(connection, {'msg': 'unsub', 'id': id});
        }
      }
      sub.reset();
    }
    _clearTypers(rid: rid);
    if (connection != null) _checkLive(connection);
  }

  @override
  void watchPresence(Set<String> userIds) {
    _presenceWanted = {...userIds};
    final connection = _connection;
    if (connection != null && connection.loggedIn) {
      _schedulePresence(connection);
    }
  }

  /// Bez połączenia prośba przepada: klucz i tak przyjdzie przez kolejkę oczekujących na
  /// serwerze (`usersWaitingForE2EKeys`), a klient E2EE ponawia prośbę.
  @override
  Future<void> requestE2eKey(String rid, String keyId) async {
    final connection = _connection;
    if (connection == null || !connection.loggedIn) return;
    try {
      await _call(connection, 'stream-notify-room-users', [
        '$rid/e2ekeyRequest',
        rid,
        keyId,
      ]);
    } on Object catch (error) {
      _log('DDP: prośba o klucz pokoju odrzucona: ${error.runtimeType}');
    }
  }

  /// Jak prośba o klucz: bez połączenia sygnał przepada (dzwoniący ponawia go co 3 s).
  @override
  Future<void> sendVideoConferenceSignal(
    String toUserId,
    String action, {
    required String callId,
    required String uid,
    required String rid,
  }) async {
    final connection = _connection;
    if (connection == null || !connection.loggedIn) return;
    try {
      await _call(connection, 'stream-notify-user', [
        '$toUserId/video-conference',
        {
          'action': action,
          'params': {'callId': callId, 'uid': uid, 'rid': rid},
        },
      ]);
    } on Object catch (error) {
      _log('DDP: sygnał rozmowy odrzucony: ${error.runtimeType}');
    }
  }

  @override
  void setTyping(String rid, {required bool typing, String? threadId}) {
    final key = '$rid\u0000${threadId ?? ''}';
    if (!typing) {
      _stopTyping(key);
      return;
    }
    final state = _outgoingTyping.putIfAbsent(key, () {
      final created = _OutgoingTyping(rid, threadId);
      created.startTimer = _clock.timer(config.typingStartDelay, () {
        created
          ..startTimer = null
          ..started = true;
        _sendTyping(created, typing: true);
        _armTypingRenew(created);
      });
      return created;
    });
    state.idleTimer?.cancel();
    state.idleTimer = _clock.timer(
      config.typingIdleStop,
      () => _stopTyping(key),
    );
  }

  @override
  void setActive({required bool active}) {
    if (_active == active) return;
    _active = active;
    _activityTimer?.cancel();
    _activityTimer = _clock.timer(config.activityDebounce, () {
      _activityTimer = null;
      final connection = _connection;
      if (connection != null && connection.loggedIn) {
        _sendActivity(connection);
      }
    });
  }

  // --- Połączenie -----------------------------------------------------------

  void _connect() {
    _backoffTimer?.cancel();
    _backoffTimer = null;
    _retryAt = null;
    _lastAttemptAt = _clock.elapsed;
    final connection = _Connection(_clock.elapsed);
    _connection = connection;
    _setPhase(_Phase.opening);
    connection.phaseTimer = _clock.timer(
      config.openTimeout,
      () => _fail(connection, 'gniazdo nie otworzyło się w czasie'),
    );
    final WebSocketChannel channel;
    try {
      channel = _channelFactory(websocketUri(session.baseUrl));
    } catch (error) {
      _fail(connection, 'nie udało się otworzyć gniazda: $error');
      return;
    }
    connection
      ..channel = channel
      ..subscription = channel.stream.listen(
        (data) => _onData(connection, data),
        onError: (Object error) => _fail(connection, 'błąd gniazda: $error'),
        onDone: () => _fail(
          connection,
          'gniazdo zamknięte (${channel.closeCode} ${channel.closeReason ?? ''})',
        ),
      );
    channel.ready.then(
      (_) {
        if (!_isCurrent(connection)) return;
        final now = _clock.elapsed;
        // Otwarcie gniazda trwa kilka okrążeń sieci, więc wolna sieć dostaje dłuższy
        // limit na `connected`, a milczący serwer w szybkiej sieci nadal wychodzi szybko.
        connection
          ..phaseTimer?.cancel()
          ..phaseTimer = _clock.timer(
            config.handshakeTimeout + (now - connection.startedAt),
            () => _fail(connection, 'brak odpowiedzi na connect'),
          )
          ..connectSentAt = now;
        // `connect` musi być pierwszą ramką: inaczej serwer zamyka gniazdo kodem 1002.
        connection.connectSent = true;
        _send(connection, {
          'msg': 'connect',
          'version': '1',
          'support': ['1', 'pre2', 'pre1'],
        });
        _setPhase(_Phase.handshaking);
      },
      onError: (Object error) =>
          _fail(connection, 'nie udało się połączyć: $error'),
    );
  }

  bool _isCurrent(_Connection connection) => identical(connection, _connection);

  /// Zamyka bieżące gniazdo i planuje kolejną próbę.
  void _fail(_Connection connection, String reason, {Duration? atLeast}) {
    if (!_isCurrent(connection)) return;
    _log('DDP: $reason');
    _teardown(connection);
    final delay = _nextBackoff(atLeast);
    _notBefore = atLeast == null ? Duration.zero : _clock.elapsed + atLeast;
    _setPhase(_Phase.waiting);
    _schedule(delay);
  }

  void _schedule(Duration delay) {
    _backoffTimer?.cancel();
    _retryAt = _clock.elapsed + delay;
    _backoffTimer = _clock.timer(delay, () {
      _backoffTimer = null;
      _connect();
    });
  }

  Duration _nextBackoff(Duration? atLeast) {
    final base = config.minBackoff * pow(2, min(_attempt, 30)).toDouble();
    _attempt++;
    final capped = base > config.maxBackoff ? config.maxBackoff : base;
    final jitter = 1 + (_random.nextDouble() * 2 - 1) * config.backoffJitter;
    var delay = capped * jitter;
    if (delay > config.maxBackoff) delay = config.maxBackoff;
    if (atLeast != null && delay < atLeast) delay = atLeast;
    return delay;
  }

  void _teardown(_Connection connection) {
    if (!_isCurrent(connection)) return;
    _connection = null;
    connection.close();
    const lost = RcNetworkException('Połączenie DDP przerwane');
    for (final method in connection.methods.values) {
      method.completeError(lost);
    }
    connection.methods.clear();
    for (final sub in _subs.values) {
      sub.reset();
    }
    _startedRooms.clear();
    _clearTypers();
  }

  void _setPhase(_Phase phase) {
    _phase = phase;
    final status = switch (phase) {
      _Phase.stopped => RealtimeStatus.stopped,
      _Phase.opening ||
      _Phase.handshaking ||
      _Phase.authenticating ||
      _Phase.subscribing => RealtimeStatus.connecting,
      _Phase.live => RealtimeStatus.connected,
      _Phase.waiting => RealtimeStatus.waiting,
      _Phase.unauthorized => RealtimeStatus.unauthorized,
    };
    if (status == _status) return;
    _status = status;
    _statusController.add(status);
  }

  void _send(_Connection connection, Map<String, Object?> frame) {
    try {
      connection.channel?.sink.add(jsonEncode(frame));
    } catch (error) {
      _log('DDP: nie udało się wysłać ramki ${frame['msg']}: $error');
    }
  }

  Future<Object?> _call(
    _Connection connection,
    String method,
    List<Object?> params,
  ) {
    final id = 'm${++_nextId}';
    final completer = Completer<Object?>();
    connection.methods[id] = completer;
    _send(connection, {
      'msg': 'method',
      'id': id,
      'method': method,
      'params': ejsonEncode(params),
    });
    return completer.future;
  }

  /// Limit odpowiedzi na żywym gnieździe: nie krótszy niż dwa zmierzone okrążenia.
  Duration _patience(_Connection connection, Duration limit) {
    final twice = connection.roundTrip * 2;
    return twice > limit ? twice : limit;
  }

  void _probe(
    _Connection connection,
    Duration timeout, {
    required void Function() onFail,
  }) {
    final id = 'p${++_nextId}';
    connection
      ..probeTimer?.cancel()
      ..probeId = id
      ..probeTimer = _clock.timer(timeout, () {
        if (_isCurrent(connection) && connection.probeId == id) onFail();
      });
    _send(connection, {'msg': 'ping', 'id': id});
  }

  Duration get _idleTimeout =>
      _inBackground() ? config.backgroundIdleTimeout : config.idleTimeout;

  Duration get _pingTimeout =>
      _inBackground() ? config.backgroundPingTimeout : config.pingTimeout;

  void _armWatchdog(_Connection connection, Duration wait) {
    connection.watchdog?.cancel();
    connection.watchdog = _clock.timer(wait, () {
      if (!_isCurrent(connection)) return;
      final idle = _clock.elapsed - connection.lastInbound;
      final limit = _idleTimeout;
      if (idle < limit) {
        _armWatchdog(connection, limit - idle);
        return;
      }
      if (connection.probeId == null) {
        _probe(
          connection,
          _patience(connection, _pingTimeout),
          onFail: () => _fail(connection, 'brak pong na ping'),
        );
      }
      _armWatchdog(connection, limit);
    });
  }

  // --- Ramki przychodzące -----------------------------------------------------

  void _onData(_Connection connection, Object? data) {
    if (!_isCurrent(connection)) return;
    connection.lastInbound = _clock.elapsed;
    final Object? decoded;
    try {
      decoded = data is String ? jsonDecode(data) : null;
    } on FormatException {
      _log('DDP: pominięta ramka, która nie jest JSON-em');
      return;
    }
    if (decoded is! Map<String, Object?>) {
      _log('DDP: pominięta ramka bez obiektu JSON');
      return;
    }
    final id = decoded['id'];
    switch (decoded['msg']) {
      case 'connected':
        _onConnected(connection);
      case 'ping':
        // Przed `connected` odpowiedź zamknęłaby gniazdo (1002).
        if (connection.connected) {
          _send(connection, {'msg': 'pong', 'id': ?id});
        }
      case 'pong':
        if (id != null && id == connection.probeId) {
          connection
            ..probeTimer?.cancel()
            ..probeTimer = null
            ..probeId = null;
        }
      case 'result':
        final completer = connection.methods.remove(id);
        if (completer == null) return;
        if (decoded['error'] != null) {
          completer.completeError(DdpError.fromJson(decoded['error']));
        } else {
          completer.complete(ejsonDecode(decoded['result']));
        }
      case 'ready':
        final subs = decoded['subs'];
        if (subs is List<Object?>) {
          for (final subId in subs) {
            _onSubResult(connection, subId, null);
          }
        }
      case 'nosub':
        final error = decoded['error'];
        _onSubResult(
          connection,
          id,
          error == null ? null : DdpError.fromJson(error),
          nosub: true,
        );
      case 'changed':
        _onChanged(connection, decoded);
      case 'error':
        _log('DDP: serwer odrzucił ramkę: ${decoded['reason']}');
    }
  }

  void _onConnected(_Connection connection) {
    if (!connection.connectSent || connection.connected) return;
    connection
      ..connected = true
      ..roundTrip = _clock.elapsed - connection.connectSentAt!
      ..phaseTimer?.cancel();
    _armWatchdog(connection, _idleTimeout);
    _setPhase(_Phase.authenticating);
    connection.phaseTimer = _clock.timer(
      config.loginTimeout,
      () => _fail(connection, 'brak odpowiedzi na login'),
    );
    _call(connection, 'login', [
      {'resume': session.authToken},
    ]).then(
      (_) {
        if (!_isCurrent(connection)) return;
        connection.phaseTimer?.cancel();
        _subscribeAll(connection);
      },
      onError: (Object error) {
        if (!_isCurrent(connection)) return;
        if (error is DdpError && error.isUnauthorized) {
          _log('DDP: serwer odrzucił token');
          _teardown(connection);
          for (final typing in _outgoingTyping.values) {
            typing.cancel();
          }
          _outgoingTyping.clear();
          _setPhase(_Phase.unauthorized);
        } else if (error is DdpError && error.isRateLimited) {
          _fail(
            connection,
            'limit logowań',
            atLeast:
                (error.timeToReset ?? config.defaultRateLimitWait) +
                config.rateLimitMargin,
          );
        } else {
          _fail(connection, 'logowanie nieudane: $error');
        }
      },
    );
  }

  void _subscribeAll(_Connection connection) {
    connection
      ..loggedIn = true
      ..activeSent = true;
    _setPhase(_Phase.subscribing);
    connection.phaseTimer = _clock.timer(
      config.subscribeTimeout,
      () => _fail(connection, 'brak odpowiedzi na subskrypcje'),
    );
    for (final sub in _subs.values.toList()) {
      _sendSub(connection, sub);
    }
    connection.initialPresencePending = _flushPresence(connection);
    if (!_active) _sendActivity(connection);
    _checkLive(connection);
  }

  void _sendSub(_Connection connection, _Sub sub) {
    final id = 's${++_nextId}';
    sub
      ..id = id
      ..state = _SubState.pending;
    connection.subsById[id] = sub;
    _send(connection, {
      'msg': 'sub',
      'id': id,
      'name': sub.name,
      'params': sub.params,
    });
  }

  void _onSubResult(
    _Connection connection,
    Object? id,
    DdpError? error, {
    bool nosub = false,
  }) {
    if (id is! String) return;
    if (connection.presenceInFlight?.id == id) {
      _onPresenceResult(connection, error);
      return;
    }
    final sub = connection.subsById[id];
    if (sub == null) return;
    if (error == null) {
      if (nosub) {
        connection.subsById.remove(id);
        sub.state = _SubState.rejected;
      } else {
        final wasReady = sub.state == _SubState.ready;
        sub.state = _SubState.ready;
        if (!wasReady && _phase == _Phase.live) {
          _onLateReady(connection, sub);
        }
      }
    } else {
      connection.subsById.remove(id);
      if (error.isRateLimited) {
        final wait =
            (error.timeToReset ?? config.defaultRateLimitWait) +
            config.rateLimitMargin;
        _log('DDP: limit subskrypcji ${sub.name}, ponowię za $wait');
        sub
          ..state = _SubState.waitingRetry
          ..retry = _clock.timer(wait, () {
            sub.retry = null;
            if (_isCurrent(connection) &&
                identical(_subs[_key(sub.name, sub.eventName)], sub)) {
              _sendSub(connection, sub);
            }
          });
      } else {
        _log('DDP: odrzucona subskrypcja ${sub.name}: $error');
        sub.state = _SubState.rejected;
      }
    }
    _checkLive(connection);
  }

  void _checkLive(_Connection connection) {
    if (_phase != _Phase.subscribing || !_isCurrent(connection)) return;
    if (connection.initialPresencePending) return;
    if (_subs.values.any((sub) => sub.state == _SubState.pending)) return;
    connection.phaseTimer?.cancel();
    connection.phaseTimer = null;
    _attempt = 0;
    // Połączenie, które działało, może po zerwaniu wrócić od razu: odstęp z
    // [DdpConfig.nudgeInterval] dotyczy tylko kolejnych nieudanych prób.
    _lastAttemptAt = null;
    // Wejście w `connected` samo jest sygnałem do uzupełnienia tych pokoi.
    _startedRooms
      ..clear()
      ..addAll(_roomRefs.keys.where(_roomReady));
    _setPhase(_Phase.live);
  }

  bool _roomReady(String rid) {
    var any = false;
    for (final sub in _subs.values) {
      if (sub.rid != rid) continue;
      if (sub.state != _SubState.ready) return false;
      any = true;
    }
    return any;
  }

  /// Subskrypcja zaczęła działać już w stanie `connected`: po `watchRoom` albo po ponowieniu
  /// po limicie. Zmiany sprzed tej chwili mogły przepaść, więc ogłaszamy to aplikacji.
  void _onLateReady(_Connection connection, _Sub sub) {
    final rid = sub.rid;
    if (rid == null) {
      // Subskrypcja użytkownika (np. lista pokoi) po limicie: ponowne wejście w `connected`
      // każe uzupełnić wszystko, co mogło przepaść bez niej. Limit zwykle obejmuje kilka
      // naraz i ruszają one jedna po drugiej, więc wystarczy jedno wejście po ostatniej.
      _log('DDP: ${sub.name} ${sub.eventName} działa po ponowieniu');
      connection.lateSubsTimer?.cancel();
      connection.lateSubsTimer = _clock.timer(config.lateSubscriptionBatch, () {
        connection.lateSubsTimer = null;
        if (!_isCurrent(connection) || _phase != _Phase.live) return;
        _setPhase(_Phase.subscribing);
        _setPhase(_Phase.live);
      });
      return;
    }
    if (_startedRooms.contains(rid) || !_roomReady(rid)) return;
    _startedRooms.add(rid);
    _eventController.add(RoomWatchStarted(rid));
  }

  void _onChanged(_Connection connection, Map<String, Object?> frame) {
    final StreamItem? item;
    try {
      item = parseChanged(frame);
    } catch (error) {
      // Niezrozumiała ramka nie może przerwać strumienia zdarzeń.
      _log('DDP: pominięta ramka ${frame['collection']}: $error');
      return;
    }
    switch (item) {
      case null:
        return;
      case EventItem(:final event):
        _eventController.add(event);
      case final TypingItem typing:
        _onTyping(typing);
      case ForceLogoutItem():
        // Token zwykle jest już nieważny; ponowne logowanie to sprawdzi.
        _fail(connection, 'force_logout');
    }
  }

  // --- Obecność ---------------------------------------------------------------

  void _schedulePresence(_Connection connection) {
    if (connection.presenceTimer != null ||
        connection.presenceInFlight != null) {
      return;
    }
    connection.presenceTimer = _clock.timer(config.presenceBatch, () {
      connection.presenceTimer = null;
      if (_isCurrent(connection)) _flushPresence(connection);
    });
  }

  /// Wysyła różnicę między listą pożądaną a znaną serwerowi. Zwraca, czy coś wysłano.
  bool _flushPresence(_Connection connection) {
    if (connection.presenceInFlight != null) return false;
    final added = _presenceWanted.difference(connection.presenceOnServer);
    final removed = connection.presenceOnServer.difference(_presenceWanted);
    if (added.isEmpty && removed.isEmpty) return false;
    final id = 's${++_nextId}';
    connection.presenceInFlight = _PresenceRequest(id, added, removed);
    _send(connection, {
      'msg': 'sub',
      'id': id,
      'name': 'stream-user-presence',
      'params': [
        '',
        {'added': added.toList(), 'removed': removed.toList()},
      ],
    });
    return true;
  }

  void _onPresenceResult(_Connection connection, DdpError? error) {
    final request = connection.presenceInFlight!;
    connection
      ..presenceInFlight = null
      ..initialPresencePending = false;
    if (error == null) {
      connection.presenceOnServer
        ..addAll(request.added)
        ..removeAll(request.removed);
      final server = connection.presenceOnServer;
      if (server.length != _presenceWanted.length ||
          !server.containsAll(_presenceWanted)) {
        _schedulePresence(connection);
      }
    } else if (error.isRateLimited) {
      connection.presenceTimer?.cancel();
      connection.presenceTimer = _clock.timer(
        (error.timeToReset ?? config.defaultRateLimitWait) +
            config.rateLimitMargin,
        () {
          connection.presenceTimer = null;
          if (_isCurrent(connection)) _flushPresence(connection);
        },
      );
    } else {
      _log('DDP: odrzucona subskrypcja obecności: $error');
    }
    _checkLive(connection);
  }

  void _sendActivity(_Connection connection) {
    if (connection.activeSent == _active) return;
    connection.activeSent = _active;
    _call(
      connection,
      _active ? 'UserPresence:online' : 'UserPresence:away',
      const [],
    ).ignore();
  }

  // --- „Pisze…” ---------------------------------------------------------------

  void _armTypingRenew(_OutgoingTyping typing) {
    typing.renewTimer = _clock.timer(config.typingRenew, () {
      _sendTyping(typing, typing: true);
      _armTypingRenew(typing);
    });
  }

  void _stopTyping(String key) {
    final typing = _outgoingTyping.remove(key);
    if (typing == null) return;
    typing.cancel();
    if (typing.started) _sendTyping(typing, typing: false);
  }

  /// Zapis do `<rid>/user-activity`. Bez połączenia go pomijamy: odbiorca i tak zgasi
  /// wskaźnik po czasie, a odświeżenie pójdzie, gdy połączenie wróci.
  void _sendTyping(_OutgoingTyping state, {required bool typing}) {
    final connection = _connection;
    if (connection == null || !connection.loggedIn) return;
    final me = session.me;
    final name = _useRealName() ? me.name ?? me.username : me.username;
    _call(connection, 'stream-notify-room', [
      '${state.rid}/user-activity',
      name,
      if (typing) ['user-typing'] else <Object?>[],
      {'tmid': ?state.threadId},
    ]).ignore();
  }

  void _onTyping(TypingItem item) {
    final me = session.me;
    if (item.username == me.username ||
        (_useRealName() && item.username == me.name)) {
      return;
    }
    final key = '${item.rid}\u0000${item.threadId ?? ''}\u0000${item.username}';
    if (!item.typing) {
      final typer = _typers.remove(key);
      if (typer == null) return;
      typer.expiry?.cancel();
      _emitTyping(typer, typing: false);
      return;
    }
    final existing = _typers[key];
    final typer = existing ?? _Typer(item.rid, item.username, item.threadId);
    typer.expiry?.cancel();
    typer.expiry = _clock.timer(config.typingExpiry, () {
      if (identical(_typers[key], typer)) {
        _typers.remove(key);
        _emitTyping(typer, typing: false);
      }
    });
    if (existing == null) {
      _typers[key] = typer;
      _emitTyping(typer, typing: true);
    }
  }

  void _emitTyping(_Typer typer, {required bool typing}) {
    _eventController.add(
      TypingChanged(
        typer.rid,
        typer.username,
        typing: typing,
        threadId: typer.threadId,
      ),
    );
  }

  void _clearTypers({String? rid}) {
    final keys = [
      for (final MapEntry(:key, :value) in _typers.entries)
        if (rid == null || value.rid == rid) key,
    ];
    for (final key in keys) {
      final typer = _typers.remove(key)!;
      typer.expiry?.cancel();
      _emitTyping(typer, typing: false);
    }
  }

  // --- Pomocnicze -------------------------------------------------------------

  _Sub _addSub(String name, String eventName, {String? rid}) =>
      _subs.putIfAbsent(
        _key(name, eventName),
        () => _Sub(name, eventName, rid: rid),
      );

  static String _key(String name, String eventName) => '$name|$eventName';
}

bool _never() => false;

void _silent(String message) {}
