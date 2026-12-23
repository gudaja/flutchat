import 'dart:collection';

/// Część limitu żądań serwera na jednej ścieżce dla pracy w tle: najwyżej [requests]
/// żądań w każdym oknie [window]. Rocket.Chat liczy limit na ścieżkę i adres, wspólnie
/// dla wszystkich żądań konta, więc reszta zostaje bieżącej synchronizacji.
class RequestBudget {
  RequestBudget({
    required this.requests,
    required this.window,
    Duration Function()? clock,
  }) : _clock = clock ?? monotonicClock();

  final int requests;
  final Duration window;
  final Duration Function() _clock;
  final _sent = Queue<Duration>();

  /// Null: żądanie wolno wysłać teraz (zostało policzone). W przeciwnym razie czas do
  /// zwolnienia miejsca w oknie.
  Duration? reserve() {
    final now = _clock();
    while (_sent.isNotEmpty && now - _sent.first >= window) {
      _sent.removeFirst();
    }
    if (_sent.length < requests) {
      _sent.add(now);
      return null;
    }
    return window - (now - _sent.first);
  }
}

/// Czas od wywołania, niezależny od zmian zegara urządzenia.
Duration Function() monotonicClock() {
  final watch = Stopwatch()..start();
  return () => watch.elapsed;
}
