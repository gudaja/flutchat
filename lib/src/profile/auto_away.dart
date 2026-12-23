import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/room/clock.dart';
import 'package:rc_core/rc_core.dart';

/// Sygnał używania aplikacji.
enum ActivitySignal {
  /// Klawisz, ruch albo dotyk wskaźnika, przewinięcie.
  input,

  /// Aplikacja wróciła na pierwszy plan.
  foreground,

  /// Aplikacja zeszła w tło (zminimalizowana, inna aplikacja na telefonie).
  background,
}

/// Źródło sygnałów używania aplikacji. W aplikacji to `FlutterActivitySource`
/// (klawiatura, wskaźnik, cykl życia), w testach zwykły strumień.
abstract interface class ActivitySource {
  /// Sygnały mogą przychodzić bardzo często (każdy ruch myszy), więc odbiorca ma je
  /// obsługiwać tanio.
  Stream<ActivitySignal> get signals;
}

/// Automatyczny status „nieobecny” (PRF-02).
///
/// Po [UserPreferences.idleTimeLimit] bez sygnałów [ActivitySignal.input] wysyła
/// `setActive(active: false)` (serwer pokazuje wtedy „nieobecny”, o ile użytkownik nie
/// ustawił statusu ręcznie), a przy pierwszym sygnale wraca do `active: true`. Działa
/// tylko z włączonym [UserPreferences.enableAutoAway].
///
/// Licznik jest jeden i jednorazowy: sygnał zapisuje tylko godzinę, a licznik po
/// odpaleniu sprawdza, ile minęło, i w razie potrzeby nastawia się na resztę. Gdy
/// użytkownik jest nieobecny, automatyczny status wyłączony albo (z [awayInBackground])
/// aplikacja jest w tle, żaden licznik nie czeka.
///
/// Z [awayInBackground] (telefon) zejście w tło od razu oznacza nieobecność. Bez niego
/// (komputer) tło nie zmienia niczego: brak sygnałów i tak po czasie da nieobecność.
class AutoAwayController {
  AutoAwayController({
    required this._realtime,
    required ActivitySource source,
    required UserPreferences preferences,
    Stream<UserPreferences>? preferenceChanges,
    this._clock = const SystemRoomClock(),
    this.awayInBackground = false,
  }) {
    _last = _clock.now();
    _apply(preferences);
    _signals = source.signals.listen(_onSignal);
    _preferences = preferenceChanges?.listen(_apply, onError: (Object _) {});
    _realtime.setActive(active: true);
    _arm();
  }

  /// Najkrótszy czas bezczynności: krótsze wartości z ustawień są podnoszone, żeby licznik
  /// nie budził urządzenia co chwilę.
  static const minimumIdleLimit = Duration(seconds: 10);

  final RcRealtime _realtime;
  final RoomClock _clock;
  final bool awayInBackground;

  late final StreamSubscription<ActivitySignal> _signals;
  StreamSubscription<UserPreferences>? _preferences;
  Timer? _timer;
  late DateTime _last;
  var _enabled = false;
  var _limit = Duration.zero;
  var _idle = false;
  var _background = false;
  var _disposed = false;

  /// Wysłano `active: false`.
  bool get away => _idle || _background;

  void _apply(UserPreferences preferences) {
    final limit = preferences.idleTimeLimit;
    final enabled = preferences.enableAutoAway && limit > Duration.zero;
    final clamped = enabled
        ? Duration(
            microseconds: math.max(
              limit.inMicroseconds,
              minimumIdleLimit.inMicroseconds,
            ),
          )
        : Duration.zero;
    if (enabled == _enabled && clamped == _limit) return;
    _enabled = enabled;
    _limit = clamped;
    // Krótszy limit wymaga wcześniejszego licznika; dłuższy licznik sam by przestawił.
    _timer?.cancel();
    _timer = null;
    if (!enabled && _idle) {
      _idle = false;
      _send();
    }
    _arm();
  }

  void _onSignal(ActivitySignal signal) {
    switch (signal) {
      case ActivitySignal.input:
      case ActivitySignal.foreground:
        _last = _clock.now();
        if (_idle || _background) {
          _idle = false;
          _background = false;
          _send();
        }
        _arm();
      case ActivitySignal.background:
        if (!awayInBackground || _background) return;
        _background = true;
        _timer?.cancel();
        _timer = null;
        _send();
    }
  }

  void _arm() {
    if (_disposed || _timer != null || !_enabled || away) return;
    final now = _now();
    final due = _last.add(_limit).difference(now);
    _timer = _clock.timer(due.isNegative ? Duration.zero : due, _check);
  }

  void _check() {
    _timer = null;
    if (_disposed || !_enabled || away) return;
    if (_now().difference(_last) >= _limit) {
      _idle = true;
      _send();
    } else {
      _arm();
    }
  }

  /// Teraz według zegara ściennego. Zegar cofnięty przed ostatni sygnał (zmiana czasu,
  /// synchronizacja) przesuwa ostatni sygnał na teraz: inaczej nieobecność spóźniłaby się
  /// o całe cofnięcie.
  DateTime _now() {
    final now = _clock.now();
    if (now.isBefore(_last)) _last = now;
    return now;
  }

  void _send() => _realtime.setActive(active: !away);

  /// Kończy obserwację; status zostaje taki, jak był.
  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    await _signals.cancel();
    await _preferences?.cancel();
  }
}
