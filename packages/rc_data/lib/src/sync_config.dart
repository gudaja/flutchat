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
    this.sendProbeDelay = const Duration(seconds: 2),
    this.archivePageSize = 100,
    this.archiveRequestDelay = const Duration(seconds: 12),
    this.archiveRateLimitWait = const Duration(minutes: 1),
    this.archiveReconcileInterval = const Duration(hours: 1),
    this.archiveFullCheckInterval = const Duration(days: 1),
    this.archiveCountDelay = const Duration(seconds: 2),
    this.searchIndexBatch = 500,
    this.searchIndexDelay = const Duration(milliseconds: 20),
    this.searchScrubPages = 256,
    this.backgroundSyncRequests = 5,
    this.backgroundSyncWindow = const Duration(minutes: 1),
    this.deletionCheckFreshness = const Duration(minutes: 2),
    this.removedRoomCheckDelay = const Duration(seconds: 2),
    this.roomTrashKeep = const Duration(days: 29),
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

  /// Po tym czasie bez odpowiedzi na wysłaną wiadomość sprawdzamy połączenie na żywo: serwer
  /// mógł zniknąć bez zamknięcia gniazda (np. rozłączony VPN).
  final Duration sendProbeDelay;

  /// Rozmiar strony pobierania historii przez archiwum (ARC-02).
  final int archivePageSize;

  /// Odstęp między żądaniami pobierania i uzgadniania historii. Domyślny limit Rocket.Chat
  /// to 10 żądań na minutę na ścieżkę i adres, wspólny z bieżącą synchronizacją: archiwum
  /// zostawia jej połowę.
  final Duration archiveRequestDelay;

  /// Przerwa po odmowie z powodu limitu żądań, gdy serwer nie podał, ile czekać.
  final Duration archiveRateLimitWait;

  /// Co ile pobrane pokoje są uzgadniane z serwerem (zmiany i usunięcia); także po każdym
  /// połączeniu.
  final Duration archiveReconcileInterval;

  /// Runda uzgadniania pomija pokoje bez zmian w subskrypcji i pokoju od poprzedniego
  /// uzgodnienia, ale nie dłużej niż przez ten czas: edycje i reakcje starszych wiadomości
  /// nie zmieniają pokoju.
  final Duration archiveFullCheckInterval;

  /// Licznik pobranych wiadomości liczy pokój ze zmienionymi wiadomościami po tym czasie,
  /// raz dla wszystkich zmian z tej chwili, a nie przy każdej wiadomości.
  final Duration archiveCountDelay;

  /// Wiadomości na porcję budowy indeksu szukania dla danych sprzed jego powstania.
  final int searchIndexBatch;

  /// Przerwa między porcjami budowy indeksu (także jednorazowego czyszczenia pliku bazy).
  final Duration searchIndexDelay;

  /// Strony na porcję jednorazowego czyszczenia pliku bazy sprzed bezpiecznego usuwania.
  final int searchScrubPages;

  /// Żądania `chat.syncMessages` w tle (uzgadnianie archiwum, sprawdzanie usunięć
  /// w pokojach z wyników szukania) na [backgroundSyncWindow], wspólnie. Domyślny limit
  /// Rocket.Chat to 10 żądań na minutę na ścieżkę i adres: połowa zostaje bieżącej
  /// synchronizacji.
  final int backgroundSyncRequests;
  final Duration backgroundSyncWindow;

  /// Pokój sprawdzony pod kątem usunięć dla wyników szukania nie jest sprawdzany ponownie
  /// przez ten czas.
  final Duration deletionCheckFreshness;

  /// Po usunięciu subskrypcji z zachowaniem historii (ARC-09) lista pokoi sprawdza po tym
  /// czasie, czy pokój skasowano: serwer 9.1.2 przy skasowaniu pokoju wysyła tylko
  /// usunięcie subskrypcji, a pokój usuwa chwilę później.
  final Duration removedRoomCheckDelay;

  /// Ile serwer pamięta skasowane pokoje dla `rooms.get` (`remove`): kosz 9.1.2 trzyma je
  /// 30 dni, tu z zapasem. Po dłuższej przerwie w uzgadnianiu listy pokoi opuszczone pokoje
  /// są sprawdzane pojedynczo (`rooms.info`).
  final Duration roomTrashKeep;
}
