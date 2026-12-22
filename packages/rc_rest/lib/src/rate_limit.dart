import 'dart:async';

import 'package:rc_core/rc_core.dart' show RcRateLimitedException;

/// Zegar czekania po odpowiedzi 429. Testy podają własny, żeby nie czekać naprawdę.
abstract interface class RetryClock {
  DateTime now();

  /// Wywołuje [callback] po [delay]. Zwrócony [Timer] pozwala to odwołać.
  Timer schedule(Duration delay, void Function() callback);
}

/// Prawdziwy zegar.
class SystemRetryClock implements RetryClock {
  const SystemRetryClock();

  @override
  DateTime now() => DateTime.now();

  @override
  Timer schedule(Duration delay, void Function() callback) =>
      Timer(delay, callback);
}

/// Zasady czekania po odpowiedzi 429 (research/01 §9).
///
/// Klient czeka tyle, ile każe serwer, i ponawia tylko żądania bezpieczne do powtórzenia.
/// Gdy kolejne czekanie przekroczyłoby [maxWait] (łącznie dla jednego wywołania) albo
/// ponowień byłoby więcej niż [maxRetries], wywołanie kończy się [RcRateLimitedException].
class RateLimitPolicy {
  const RateLimitPolicy({
    this.maxRetries = 3,
    this.maxWait = const Duration(seconds: 90),
    this.clock = const SystemRetryClock(),
  });

  /// Bez czekania i ponowień: 429 od razu staje się błędem.
  static const none = RateLimitPolicy(maxRetries: 0, maxWait: Duration.zero);

  final int maxRetries;
  final Duration maxWait;
  final RetryClock clock;
}

/// Stan limitu jednej trasy (metoda + adres bez zapytania), bo serwer liczy limit osobno dla
/// każdej trasy.
///
/// Po 429 trasa jest zablokowana do czasu podanego przez serwer: żądania do niej czekają,
/// zamiast po kolei dostawać ten sam błąd. Po odblokowaniu najpierw idzie jedno żądanie
/// (próbne), a pozostałe czekają na jego wynik, żeby przy dalej wyczerpanym limicie nie
/// uderzyły w serwer wszystkie naraz.
class RouteLimit {
  /// Do kiedy trasa jest zablokowana (czas z [RetryClock]); null, gdy nie jest.
  DateTime? blockedUntil;

  /// Trwa żądanie próbne; kończy się razem z nim.
  Completer<void>? probe;

  /// Blokuje trasę na [wait] od [now], nie skracając już trwającej blokady.
  void block(DateTime now, Duration wait) {
    final until = now.add(wait);
    final current = blockedUntil;
    if (current == null || until.isAfter(current)) blockedUntil = until;
  }

  /// Koniec żądania próbnego; czekające żądania sprawdzają stan od nowa.
  void endProbe() {
    probe?.complete();
    probe = null;
  }
}
