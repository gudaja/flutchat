import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/user.dart';

/// Lokalne archiwum konta: wiadomości usunięte przez serwer po terminie przechowywania
/// zostają na urządzeniu, a historię pokoi można pobrać w tle. Metody rzucają wyłącznie
/// `RcException`.
abstract interface class MessageArchive {
  /// Czy archiwum jest włączone (domyślnie nie): najpierw stan bieżący, potem zmiany.
  Stream<bool> watchEnabled();

  /// Włączone archiwum samo pobiera i uzgadnia historię wszystkich pokoi konta (bez
  /// zaproszeń i pokoi wyłączonych przez [setRoomExcluded]), także dołączonych później.
  /// Wyłączenie zatrzymuje archiwizację nowych wiadomości i pobieranie; zachowane i pobrane
  /// wiadomości zostają do [clearArchived] albo wylogowania.
  Future<void> setEnabled({required bool enabled});

  /// Pokoje wyłączone z pobierania przez [setRoomExcluded]: najpierw stan bieżący, potem
  /// zmiany.
  Stream<Set<String>> watchExcluded();

  /// Wyłącza pokój [rid] z pobierania i uzgadniania albo go przywraca. Wybór jest trwały:
  /// zostaje po ponownym dołączeniu do pokoju i po wyłączeniu i włączeniu archiwum. Pobrane
  /// wiadomości zostają.
  Future<void> setRoomExcluded(String rid, {required bool excluded});

  /// Usuwa z urządzenia wiadomości zachowane przez archiwum.
  Future<void> clearArchived();

  /// Pobiera w tle całą dostępną historię pokoi [rids] (null: wszystkich pokoi konta) razem
  /// z odpowiedziami w wątkach. Pobieranie trwa także po restarcie, czeka na sieć, zwalnia po
  /// limicie żądań serwera i niczego nie oznacza jako przeczytane. Pobrane pokoje są potem
  /// uzgadniane z serwerem (zmiany i usunięcia), żeby historia była aktualna.
  Future<void> download({Set<String>? rids});

  /// Przestaje pobierać i uzgadniać pokoje [rids] (null: wszystkie). Pobrane wiadomości
  /// zostają jak zwykła pamięć podręczna.
  Future<void> cancelDownload({Set<String>? rids});

  /// Wstrzymuje albo wznawia pobieranie i uzgadnianie wszystkich pokoi. Zlecenia i pobrane
  /// wiadomości zostają, a wznowienie rusza od miejsca przerwania (także po restarcie).
  Future<void> setDownloadPaused({required bool paused});

  /// Postęp pobierania: najpierw stan bieżący, potem zmiany.
  Stream<ArchiveDownloadProgress> watchDownload();

  /// Wiadomości konta na urządzeniu i miejsce zajęte przez jego bazę.
  Future<LocalStorageUsage> usage();
}

/// Dane konta na urządzeniu.
final class LocalStorageUsage {
  const LocalStorageUsage({
    required this.messages,
    required this.archived,
    required this.bytes,
  });

  /// Wszystkie wiadomości w bazie, także zachowane przez archiwum.
  final int messages;

  /// Wiadomości, których serwer już nie ma (zachowane przez archiwum).
  final int archived;

  /// Rozmiar bazy konta.
  final int bytes;

  @override
  bool operator ==(Object other) =>
      other is LocalStorageUsage &&
      other.messages == messages &&
      other.archived == archived &&
      other.bytes == bytes;

  @override
  int get hashCode => Object.hash(messages, archived, bytes);
}

/// Etap pobierania historii pokoju.
enum ArchiveDownloadPhase { history, threads, done }

/// Postęp pobierania jednego pokoju.
final class RoomDownloadProgress {
  const RoomDownloadProgress({
    required this.rid,
    required this.phase,
    required this.messages,
    this.threadsLeft = 0,
  });

  final String rid;
  final ArchiveDownloadPhase phase;

  /// Wiadomości i odpowiedzi pobrane dotąd przez archiwum.
  final int messages;

  /// Wątki czekające na pobranie odpowiedzi.
  final int threadsLeft;

  @override
  bool operator ==(Object other) =>
      other is RoomDownloadProgress &&
      other.rid == rid &&
      other.phase == phase &&
      other.messages == messages &&
      other.threadsLeft == threadsLeft;

  @override
  int get hashCode => Object.hash(rid, phase, messages, threadsLeft);

  @override
  String toString() =>
      'RoomDownloadProgress($rid, $phase, $messages, wątki: $threadsLeft)';
}

/// Postęp pobierania historii wszystkich pokoi.
final class ArchiveDownloadProgress {
  const ArchiveDownloadProgress({
    this.rooms = const {},
    this.waitingForNetwork = false,
    this.paused = false,
    this.checkedAt,
  });

  /// Pokoje objęte pobieraniem (także już pobrane).
  final Map<String, RoomDownloadProgress> rooms;

  /// Pobieranie czeka na połączenie z serwerem.
  final bool waitingForNetwork;

  /// Pobieranie wstrzymane ([MessageArchive.setDownloadPaused]).
  final bool paused;

  /// Koniec ostatniej rundy uzgadniania, po której wszystkie pobrane pokoje były zgodne
  /// z serwerem; null, gdy jeszcze jej nie było.
  final DateTime? checkedAt;

  int get roomsDone =>
      rooms.values.where((r) => r.phase == ArchiveDownloadPhase.done).length;

  int get messages => rooms.values.fold(0, (sum, r) => sum + r.messages);

  /// Wszystkie pokoje pobrane (albo żadnego nie zlecono).
  bool get done => roomsDone == rooms.length;

  @override
  bool operator ==(Object other) =>
      other is ArchiveDownloadProgress &&
      other.waitingForNetwork == waitingForNetwork &&
      other.paused == paused &&
      other.checkedAt == checkedAt &&
      other.rooms.length == rooms.length &&
      rooms.entries.every((e) => other.rooms[e.key] == e.value);

  @override
  int get hashCode => Object.hash(
    waitingForNetwork,
    paused,
    checkedAt,
    Object.hashAllUnordered(rooms.values),
  );

  @override
  String toString() =>
      'ArchiveDownloadProgress($roomsDone/${rooms.length}, $messages, '
      'czeka na sieć: $waitingForNetwork, wstrzymane: $paused, '
      'sprawdzone: $checkedAt)';
}

/// Zapytanie szukania lokalnego. [text] to słowa w dowolnej kolejności (każde musi wystąpić,
/// także jako fragment słowa) i frazy w cudzysłowie; bez znaczenia wielkości liter i ogonków.
/// Tekst nigdy nie jest składnią zapytania: znaki specjalne są zwykłymi znakami.
final class MessageSearchQuery {
  const MessageSearchQuery({
    this.text = '',
    this.exclude = const [],
    this.authorId,
    this.rids,
    this.from,
    this.to,
    this.hasFile = false,
    this.hasLink = false,
    this.pinnedOnly = false,
  });

  final String text;

  /// Bez wiadomości, w których występuje któreś z tych słów albo fraz (także jako fragment
  /// słowa, w tych samych polach co [text]); każdy element to zwykły tekst, nie składnia.
  final List<String> exclude;

  /// Tylko wiadomości tego użytkownika (id).
  final String? authorId;

  /// Tylko te pokoje; null: wszystkie pokoje konta.
  final Set<String>? rids;

  /// Wysłane nie wcześniej niż [from] i wcześniej niż [to].
  final DateTime? from;
  final DateTime? to;
  final bool hasFile;
  final bool hasLink;
  final bool pinnedOnly;
}

/// Pole wiadomości, w którym znaleziono tekst.
enum SearchField {
  /// [Message.text].
  text,

  /// Nazwa użytkownika albo imię i nazwisko autora ([Message.author]).
  author,

  /// Tytuł załącznika ([Attachment.title], `index` w [Message.attachments]).
  attachmentTitle,

  /// Opis załącznika ([Attachment.description], `index` w [Message.attachments]).
  attachmentDescription,

  /// Nazwa pliku ([MessageFile.name], `index` w [Message.files]).
  fileName,
}

/// Trafienie do podświetlenia: znaki `[start, end)` pola [field] (indeksy jednostek UTF-16
/// jak w `String`). Dla autora `index` 0 to nazwa użytkownika, 1 imię i nazwisko.
final class SearchHighlight {
  const SearchHighlight(this.field, this.start, this.end, {this.index = 0});

  final SearchField field;
  final int index;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      other is SearchHighlight &&
      other.field == field &&
      other.index == index &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(field, index, start, end);

  @override
  String toString() => 'SearchHighlight(${field.name}[$index] $start-$end)';
}

/// Znaleziona wiadomość z trafieniami do podświetlenia.
final class MessageSearchHit {
  const MessageSearchHit(this.message, this.highlights);

  final Message message;
  final List<SearchHighlight> highlights;
}

/// Strona wyników od najnowszej. [next] podany do kolejnego wywołania daje starsze; null:
/// nie ma więcej.
final class MessageSearchPage {
  const MessageSearchPage(this.hits, {this.next});

  final List<MessageSearchHit> hits;
  final String? next;
}

/// Stan indeksu szukania lokalnego.
final class SearchIndexState {
  const SearchIndexState({required this.ready, this.indexed = 0});

  /// Indeks obejmuje wszystkie wiadomości w bazie. Fałsz: buduje się w tle dla danych
  /// zapisanych przed jego powstaniem, a wyniki mogą być niepełne.
  final bool ready;

  /// Wiadomości zaindeksowane przez budowę w tle.
  final int indexed;

  @override
  bool operator ==(Object other) =>
      other is SearchIndexState &&
      other.ready == ready &&
      other.indexed == indexed;

  @override
  int get hashCode => Object.hash(ready, indexed);
}

/// Szukanie wiadomości w lokalnej bazie konta (wszystkie pokoje, także szyfrowane po
/// odszyfrowaniu i zachowane w archiwum), bez sieci. Metody rzucają wyłącznie `RcException`.
abstract interface class LocalMessageSearch {
  /// Strona trafień. Potem w tle sprawdza na serwerze usunięcia w pokojach z wyników, których
  /// nikt nie obserwuje (zdarzenia usunięcia przychodzą tylko z obserwowanych): usunięte
  /// znikają z bazy, co ogłasza [watchChanges]. Bez sieci wyniki z bazy zostają.
  Future<MessageSearchPage> search(
    MessageSearchQuery query, {
    String? next,
    int limit = 30,
  });

  /// Zmiany wiadomości w bazie: pokoje, których dotyczyły (null: wszystkie). Po nich
  /// pokazane trafienia warto odświeżyć przez [recheck].
  Stream<Set<String>?> watchChanges();

  /// Bieżąca postać trafień [hits] zapytania [query] w tej samej kolejności: bez wiadomości,
  /// których nie ma już w bazie albo które przestały pasować, z nową treścią zmienionych.
  Future<List<MessageSearchHit>> recheck(
    MessageSearchQuery query,
    List<MessageSearchHit> hits,
  );

  /// Stan indeksu: najpierw bieżący, potem zmiany.
  Stream<SearchIndexState> watchIndex();

  /// Czas najstarszej wiadomości, którą da się znaleźć w pokojach [rids] (null: we wszystkich);
  /// null, gdy żadnej nie ma.
  Future<DateTime?> oldest({Set<String>? rids});

  /// Autorzy wiadomości z bazy, których nazwa użytkownika albo imię zawiera [text] (bez
  /// znaczenia wielkości liter i ogonków), od ostatnio piszących.
  Future<List<UserRef>> authors({String text = '', int limit = 20});

  /// Trafienia tekstu [text] w [message] (np. w wynikach szukania na serwerze), liczone
  /// tak jak w [search].
  List<SearchHighlight> highlight(Message message, String text);
}
