import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Błąd rozmowy do pokazania jako komunikat (`error-videoconf-*` w web).
enum VideoConfError {
  /// Serwer nie ma aplikacji-dostawcy albo jej nie włączono.
  noProvider,

  /// Rozmówca anulował albo serwer zakończył rozmowę w trakcie odbierania.
  acceptCanceled,

  /// Odebranie nie doszło do skutku w [VideoConfCubit.acceptTimeout].
  acceptTimeout,

  /// Nie udało się rozpocząć albo dołączyć (także adres spoza http i https).
  failed,
}

/// Połączenie przychodzące w rozmowie bezpośredniej.
@immutable
final class IncomingVideoCall {
  const IncomingVideoCall({
    required this.callId,
    required this.uid,
    required this.rid,
    this.accepting = false,
    this.dismissed = false,
  });

  final String callId;

  /// Dzwoniący.
  final String uid;
  final String rid;

  /// Odebrane, czekamy na potwierdzenie dzwoniącego (okienko już schowane).
  final bool accepting;

  /// Wyciszone: nie dzwoni i nie ma okienka, ale dalej można odebrać z wiadomości.
  final bool dismissed;

  OutgoingVideoCall get asCall => (callId: callId, uid: uid, rid: rid);

  IncomingVideoCall copyWith({bool? accepting, bool? dismissed}) =>
      IncomingVideoCall(
        callId: callId,
        uid: uid,
        rid: rid,
        accepting: accepting ?? this.accepting,
        dismissed: dismissed ?? this.dismissed,
      );

  @override
  bool operator ==(Object other) =>
      other is IncomingVideoCall &&
      other.callId == callId &&
      other.uid == uid &&
      other.rid == rid &&
      other.accepting == accepting &&
      other.dismissed == dismissed;

  @override
  int get hashCode => Object.hash(callId, uid, rid, accepting, dismissed);
}

/// Rozmowa bezpośrednia, do której dzwonię.
typedef OutgoingVideoCall = ({String callId, String uid, String rid});

@immutable
final class VideoConfState {
  const VideoConfState({
    this.capabilities,
    this.startRid,
    this.starting = false,
    this.calling,
    this.incoming = const [],
    this.mic = true,
    this.cam = false,
    this.settings = const ServerSettings({}),
  });

  /// Możliwości dostawcy; null, gdy serwer nie ma dostawcy (rozmowy są wtedy ukryte).
  final VideoConferenceCapabilities? capabilities;

  /// Okienko „Rozpocznij rozmowę” w pokoju [startRid].
  final String? startRid;

  /// Trwa `video-conference.start`.
  final bool starting;

  /// Dzwonię i czekam na odebranie.
  final OutgoingVideoCall? calling;
  final List<IncomingVideoCall> incoming;

  /// Wybór mikrofonu i kamery na wejście do rozmowy (domyślnie jak web).
  final bool mic;
  final bool cam;

  /// Publiczne ustawienia serwera: rodzaje pokoi z rozmowami (`VideoConf_Enable_*`).
  final ServerSettings settings;

  bool get available => capabilities != null;

  /// Zajęty jak `isBusy` w web: zaczynam albo dzwonię.
  bool get busy => starting || calling != null;

  /// Coś dzwoni do mnie (pomijając wyciszone).
  bool get ringing => incoming.any((call) => !call.dismissed);

  /// Okienka połączeń przychodzących.
  List<IncomingVideoCall> get popups => [
    for (final call in incoming)
      if (!call.dismissed && !call.accepting) call,
  ];

  VideoConfState copyWith({
    VideoConferenceCapabilities? Function()? capabilities,
    String? Function()? startRid,
    bool? starting,
    OutgoingVideoCall? Function()? calling,
    List<IncomingVideoCall>? incoming,
    bool? mic,
    bool? cam,
    ServerSettings? settings,
  }) => VideoConfState(
    capabilities: capabilities == null ? this.capabilities : capabilities(),
    startRid: startRid == null ? this.startRid : startRid(),
    starting: starting ?? this.starting,
    calling: calling == null ? this.calling : calling(),
    incoming: incoming ?? this.incoming,
    mic: mic ?? this.mic,
    cam: cam ?? this.cam,
    settings: settings ?? this.settings,
  );

  @override
  bool operator ==(Object other) =>
      other is VideoConfState &&
      other.capabilities == capabilities &&
      other.startRid == startRid &&
      other.starting == starting &&
      other.calling == calling &&
      listEquals(other.incoming, incoming) &&
      other.mic == mic &&
      other.cam == cam &&
      identical(other.settings, settings);

  @override
  int get hashCode => Object.hash(
    capabilities,
    startRid,
    starting,
    calling,
    Object.hashAll(incoming),
    mic,
    cam,
  );
}

/// Rozmowy wideo przez aplikację-dostawcę (CALL-01), jak `VideoConfManager` web bez okna
/// konferencji (`VideoConf_Conference_Window_Enabled` wyłączone, domyślnie).
///
/// W rozmowie bezpośredniej dzwoniący co [callInterval] wysyła rozmówcy sygnał `call`
/// (najwyżej [callAttempts] razy), odebranie to `accepted` od rozmówcy i `confirmed` od
/// dzwoniącego, po czym obaj dołączają. Połączenie przychodzące wygasa po [callTimeout] bez
/// kolejnego sygnału. Adres rozmowy trafia do [opens]; otwiera go ekran.
class VideoConfCubit extends Cubit<VideoConfState> {
  VideoConfCubit({
    required this._api,
    required this._signals,
    required this._myId,
    required Stream<RealtimeEvent> events,
    Stream<ServerSettings>? settings,
    this._clock = const SystemRoomClock(),
    this.callInterval = const Duration(seconds: 3),
    this.callAttempts = 10,
    this.callTimeout = const Duration(seconds: 10),
    this.acceptTimeout = const Duration(seconds: 5),
  }) : super(const VideoConfState()) {
    _events = events.listen(_onEvent);
    _settings = settings?.listen((settings) {
      if (!isClosed) emit(state.copyWith(settings: settings));
    });
    unawaited(loadCapabilities());
  }

  final RcVideoConferenceApi _api;
  final RcVideoConferenceSignals? _signals;
  final String _myId;
  final RoomClock _clock;
  final Duration callInterval;
  final int callAttempts;
  final Duration callTimeout;
  final Duration acceptTimeout;

  late final StreamSubscription<RealtimeEvent> _events;
  StreamSubscription<ServerSettings>? _settings;
  final _opens = StreamController<Uri>.broadcast();
  final _errors = StreamController<VideoConfError>.broadcast();
  final _expiry = <String, Timer>{};
  final _accepting = <String, Timer>{};
  final _dismissed = <String>{};
  Timer? _ringing;

  /// Adresy rozmów do otwarcia w przeglądarce systemu (tylko http i https).
  Stream<Uri> get opens => _opens.stream;

  Stream<VideoConfError> get errors => _errors.stream;

  /// `video-conference.capabilities`: błąd (zwykle `no-videoconf-provider-app`) ukrywa
  /// rozmowy. Ponawiane, gdy zmienią się aplikacje serwera.
  Future<void> loadCapabilities() async {
    VideoConferenceCapabilities? capabilities;
    try {
      capabilities = await _api.videoConferenceCapabilities();
    } on RcException {
      capabilities = null;
    }
    if (!isClosed) emit(state.copyWith(capabilities: () => capabilities));
  }

  /// Przycisk rozmowy w pokoju: okienko „Rozpocznij rozmowę”. Najpierw sprawdza dostawcę,
  /// jak web (bez niego komunikat zamiast okienka).
  Future<void> requestStart(String rid) async {
    if (state.busy || state.ringing) return;
    await loadCapabilities();
    if (isClosed) return;
    if (!state.available) {
      _report(VideoConfError.noProvider);
      return;
    }
    emit(state.copyWith(startRid: () => rid));
  }

  void dismissStart() {
    if (!state.starting) emit(state.copyWith(startRid: () => null));
  }

  void setDevices({bool? mic, bool? cam}) =>
      emit(state.copyWith(mic: mic, cam: cam));

  /// `video-conference.start`: w rozmowie bezpośredniej dzwoni, w innej od razu dołącza.
  Future<void> start(String rid, {String? title}) async {
    if (state.busy) return;
    emit(state.copyWith(starting: true));
    final VideoConferenceStart started;
    try {
      started = await _api.startVideoConference(rid, title: title);
    } on RcException {
      if (!isClosed) {
        emit(state.copyWith(starting: false, startRid: () => null));
      }
      _report(VideoConfError.failed);
      return;
    }
    if (isClosed) return;
    final callee = started.calleeId;
    if (started.isDirect && callee != null) {
      emit(state.copyWith(starting: false));
      _call((callId: started.callId, uid: callee, rid: rid));
      return;
    }
    emit(state.copyWith(starting: false, startRid: () => null));
    await join(started.callId);
  }

  void _call(OutgoingVideoCall call) {
    emit(state.copyWith(calling: () => call));
    _ring(call, 1);
  }

  /// Kolejny sygnał `call` (od siebie) i następny za [callInterval]; po [callAttempts]
  /// próbach rezygnacja.
  void _ring(OutgoingVideoCall call, int attempt) {
    if (attempt > callAttempts) {
      unawaited(abort());
      return;
    }
    _signal(call.uid, VideoConferenceActions.call, _mine(call));
    _ringing = _clock.timer(callInterval, () => _ring(call, attempt + 1));
  }

  /// Parametry sygnału ode mnie w rozmowie [call].
  OutgoingVideoCall _mine(OutgoingVideoCall call) =>
      (callId: call.callId, uid: _myId, rid: call.rid);

  /// Rezygnacja z dzwonienia (anuluj albo koniec prób): rozmówca dostaje `canceled`,
  /// a rozmowa jest anulowana na serwerze.
  Future<void> abort() async {
    final call = state.calling;
    if (call == null) return;
    _stopRinging();
    _signal(call.uid, VideoConferenceActions.canceled, _mine(call));
    try {
      await _api.cancelVideoConference(call.callId);
    } on RcException {
      // Serwer i tak oznaczy nieodebraną rozmowę jako wygasłą.
    }
  }

  void _stopRinging() {
    _ringing?.cancel();
    _ringing = null;
    if (!isClosed) {
      emit(state.copyWith(calling: () => null, startRid: () => null));
    }
  }

  /// Odebranie: okienko znika, dzwoniący dostaje `accepted` i odpowiada `confirmed`.
  void accept(String callId) {
    final call = _incoming(callId);
    if (call == null || call.accepting) return;
    _expiry.remove(callId)?.cancel();
    _dismissed.add(callId);
    _accepting[callId] = _clock.timer(acceptTimeout, () {
      _accepting.remove(callId);
      _remove(callId);
      _report(VideoConfError.acceptTimeout);
    });
    _replace(call.copyWith(accepting: true, dismissed: true));
    _signal(call.uid, VideoConferenceActions.accepted, _mine(call.asCall));
  }

  /// Odrzucenie: dzwoniący dostaje `rejected`.
  void reject(String callId) {
    final call = _incoming(callId);
    _dismiss(callId);
    if (call == null) return;
    _signal(call.uid, VideoConferenceActions.rejected, _mine(call.asCall));
    _remove(callId);
  }

  /// „Wycisz i odrzuć”: bez sygnału, rozmowa wygaśnie sama.
  void dismiss(String callId) => _dismiss(callId);

  void _dismiss(String callId) {
    if (!_dismissed.add(callId)) return;
    // Serwer nie pozwoli dzwonić tym samym id długo, więc pamięć wyciszeń jest krótka.
    _clock.timer(callTimeout * 20, () => _dismissed.remove(callId));
    final call = _incoming(callId);
    if (call != null) _replace(call.copyWith(dismissed: true));
  }

  /// `video-conference.join` z wyborem mikrofonu i kamery; adres idzie do [opens].
  Future<void> join(String callId) async {
    _accepting.remove(callId)?.cancel();
    _remove(callId);
    final Uri url;
    try {
      url = await _api.joinVideoConference(
        callId,
        mic: state.mic,
        cam: state.cam,
      );
    } on RcException {
      _report(VideoConfError.failed);
      return;
    }
    // Adres od aplikacji-dostawcy: tylko http i https z hostem.
    final safe = uiKitSafeUrl(url.toString());
    if (safe == null) {
      _report(VideoConfError.failed);
      return;
    }
    if (!_opens.isClosed) _opens.add(safe);
  }

  void _onEvent(RealtimeEvent event) {
    if (isClosed) return;
    switch (event) {
      case AppsChanged():
        unawaited(loadCapabilities());
      case VideoConferenceSignal(:final action, :final callId):
        final call = (callId: callId, uid: event.uid, rid: event.rid);
        switch (action) {
          case VideoConferenceActions.call:
            _onCall(call);
          case VideoConferenceActions.canceled:
            if (_accepting.remove(callId) case final timer?) {
              timer.cancel();
              _report(VideoConfError.acceptCanceled);
            }
            _remove(callId);
          case VideoConferenceActions.accepted:
            if (state.calling?.callId != callId) return;
            final calling = state.calling!;
            _stopRinging();
            unawaited(join(callId));
            _signal(
              calling.uid,
              VideoConferenceActions.confirmed,
              _mine(calling),
            );
          case VideoConferenceActions.confirmed:
            if (_accepting.containsKey(callId)) unawaited(join(callId));
          case VideoConferenceActions.rejected:
            if (state.calling?.callId != callId) return;
            _stopRinging();
            unawaited(_cancelQuietly(callId));
          case VideoConferenceActions.join:
            _onJoined(call);
          case VideoConferenceActions.end:
            if (_incoming(callId) != null) {
              if (_accepting.remove(callId) case final timer?) {
                timer.cancel();
                _report(VideoConfError.acceptCanceled);
              }
              _remove(callId);
            } else if (state.calling?.callId == callId) {
              _stopRinging();
            }
        }
      default:
        break;
    }
  }

  void _onCall(OutgoingVideoCall call) {
    if (_accepting.containsKey(call.callId)) return;
    final existing = _incoming(call.callId);
    if (existing == null && _dismissed.contains(call.callId)) return;
    _expiry.remove(call.callId)?.cancel();
    _expiry[call.callId] = _clock.timer(callTimeout, () {
      _expiry.remove(call.callId);
      if (!_accepting.containsKey(call.callId)) _remove(call.callId);
    });
    if (existing != null) return;
    // Nowe połączenie od tej samej osoby zastępuje poprzednie (jak web: odrzuca stare).
    for (final old in state.incoming) {
      if (old.uid == call.uid) reject(old.callId);
    }
    emit(
      state.copyWith(
        incoming: [
          ...state.incoming,
          IncomingVideoCall(callId: call.callId, uid: call.uid, rid: call.rid),
        ],
      ),
    );
  }

  /// Ktoś dołączył: rozmówca do mojej rozmowy (jak odebranie bez potwierdzenia) albo ja
  /// na innym urządzeniu (koniec dzwonienia tutaj).
  void _onJoined(OutgoingVideoCall call) {
    if (call.uid == _myId) {
      if (state.calling?.callId == call.callId) {
        _stopRinging();
      } else if (_incoming(call.callId) != null) {
        _dismiss(call.callId);
        _remove(call.callId);
      }
      return;
    }
    if (state.calling?.callId != call.callId) return;
    _stopRinging();
    unawaited(join(call.callId));
  }

  Future<void> _cancelQuietly(String callId) async {
    try {
      await _api.cancelVideoConference(callId);
    } on RcException {
      return;
    }
  }

  IncomingVideoCall? _incoming(String callId) =>
      state.incoming.where((call) => call.callId == callId).firstOrNull;

  void _replace(IncomingVideoCall call) => emit(
    state.copyWith(
      incoming: [
        for (final old in state.incoming)
          if (old.callId == call.callId) call else old,
      ],
    ),
  );

  void _remove(String callId) {
    _expiry.remove(callId)?.cancel();
    if (isClosed || _incoming(callId) == null) return;
    emit(
      state.copyWith(
        incoming: [...state.incoming.where((call) => call.callId != callId)],
      ),
    );
  }

  void _signal(String to, String action, OutgoingVideoCall params) => unawaited(
    _signals?.sendVideoConferenceSignal(
      to,
      action,
      callId: params.callId,
      uid: params.uid,
      rid: params.rid,
    ),
  );

  void _report(VideoConfError error) {
    if (!_errors.isClosed) _errors.add(error);
  }

  @override
  Future<void> close() async {
    _ringing?.cancel();
    for (final timer in [..._expiry.values, ..._accepting.values]) {
      timer.cancel();
    }
    await _events.cancel();
    await _settings?.cancel();
    await _opens.close();
    await _errors.close();
    return super.close();
  }
}
