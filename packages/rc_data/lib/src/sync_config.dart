/// Parametry synchronizacji. Domyślne wartości wynikają z `docs/research/02-realtime-ddp.md` §7 i §11.
class SyncConfig {
  const SyncConfig({
    this.overlap = const Duration(seconds: 2),
    this.maxSyncPages = 20,
    this.syncPageSize = 100,
    this.historyPageSize = 50,
    this.retryDelay = const Duration(seconds: 5),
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
}
