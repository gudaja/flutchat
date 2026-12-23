import 'package:rc_core/rc_core.dart';

/// Parametry synchronizacji. Domyślne wartości wynikają z `docs/research/02-realtime-ddp.md` §7 i §11.
class SyncConfig {
  const SyncConfig({
    this.overlap = const Duration(seconds: 2),
    this.maxSyncPages = 20,
    this.syncPageSize = 100,
    this.historyPageSize = 50,
    this.retryDelay = const Duration(seconds: 5),
    this.roomWatchWait = const Duration(seconds: 1),
    this.threadPageSize = 50,
    this.threadPageOverlap = 3,
    this.sendQueueMaxAge = const Duration(hours: 24),
  });

  /// Zakładka: synchronizacja zaczyna się tyle przed znacznikiem, bo kursory serwera są ostre.
  final Duration overlap;

  /// Więcej stron zmian oznacza zbyt dużą lukę: wiadomości pokoju są pobierane od nowa.
  final int maxSyncPages;

  /// Rozmiar strony `chat.syncMessages`.
  final int syncPageSize;

  /// Rozmiar strony historii.
  final int historyPageSize;

  /// Odstęp przed ponowieniem nieudanej synchronizacji.
  final Duration retryDelay;

  /// Ile `openRoom` w trakcie połączenia czeka na [RoomWatchStarted] przed uzupełnieniem pokoju.
  /// Uzupełnienie po starcie subskrypcji nie gubi zmian z okna między nimi, więc zwykłe otwarcie
  /// kosztuje jedno uzupełnienie. Zdarzenie spóźnione ponad ten czas daje drugie.
  final Duration roomWatchWait;

  /// Rozmiar strony odpowiedzi w wątku.
  final int threadPageSize;

  /// O ile odpowiedzi strona starszych odpowiedzi zachodzi na pobrane okno wątku: tyle
  /// usunięć na serwerze od pobrania okna nie wymaga cofania się o stronę.
  final int threadPageOverlap;

  /// Jak długo wiadomość wysłana bez sieci czeka w kolejce (od chwili wysłania). Starsza staje
  /// się nieudana zamiast iść z dużym opóźnieniem, którego rozmówca by się nie spodziewał.
  final Duration sendQueueMaxAge;
}
