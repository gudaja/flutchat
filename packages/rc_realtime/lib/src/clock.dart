import 'dart:async';

/// Źródło czasu i timerów połączenia. Testy podstawiają własną wersję, żeby nie czekać naprawdę.
abstract interface class RealtimeClock {
  /// Czas monotoniczny: nie cofa się przy zmianie zegara systemowego.
  Duration get elapsed;

  /// Jednorazowy timer.
  Timer timer(Duration delay, void Function() callback);
}

/// Prawdziwy zegar: [Stopwatch] i [Timer] z bieżącej strefy.
class SystemRealtimeClock implements RealtimeClock {
  SystemRealtimeClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  @override
  Duration get elapsed => _stopwatch.elapsed;

  @override
  Timer timer(Duration delay, void Function() callback) =>
      Timer(delay, callback);
}
