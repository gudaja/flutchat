import 'package:rc_core/src/models/message.dart';

/// Lokalne archiwum konta: wiadomości usunięte przez serwer po terminie przechowywania
/// zostają na urządzeniu, a historię pokoi można pobrać w tle. Metody rzucają wyłącznie
/// `RcException`.
abstract interface class MessageArchive {
  /// Czy archiwum jest włączone (domyślnie nie): najpierw stan bieżący, potem zmiany.
  Stream<bool> watchEnabled();

  /// Wyłączenie zatrzymuje archiwizację nowych wiadomości; zachowane zostają do
  /// [clearArchived] albo wylogowania.
  Future<void> setEnabled({required bool enabled});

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

  /// Postęp pobierania: najpierw stan bieżący, potem zmiany.
  Stream<ArchiveDownloadProgress> watchDownload();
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
  });

  /// Pokoje objęte pobieraniem (także już pobrane).
  final Map<String, RoomDownloadProgress> rooms;

  /// Pobieranie czeka na połączenie z serwerem.
  final bool waitingForNetwork;

  int get roomsDone =>
      rooms.values.where((r) => r.phase == ArchiveDownloadPhase.done).length;

  int get messages => rooms.values.fold(0, (sum, r) => sum + r.messages);

  /// Wszystkie pokoje pobrane (albo żadnego nie zlecono).
  bool get done => roomsDone == rooms.length;

  @override
  bool operator ==(Object other) =>
      other is ArchiveDownloadProgress &&
      other.waitingForNetwork == waitingForNetwork &&
      other.rooms.length == rooms.length &&
      rooms.entries.every((e) => other.rooms[e.key] == e.value);

  @override
  int get hashCode =>
      Object.hash(waitingForNetwork, Object.hashAllUnordered(rooms.values));

  @override
  String toString() =>
      'ArchiveDownloadProgress($roomsDone/${rooms.length}, $messages, '
      'czeka na sieć: $waitingForNetwork)';
}

/// Zapytanie szukania lokalnego. [text] to słowa w dowolnej kolejności (każde musi wystąpić,
/// także jako fragment słowa) i frazy w cudzysłowie; bez znaczenia wielkości liter i ogonków.
/// Tekst nigdy nie jest składnią zapytania: znaki specjalne są zwykłymi znakami.
final class MessageSearchQuery {
  const MessageSearchQuery({
    this.text = '',
    this.authorId,
    this.rids,
    this.from,
    this.to,
    this.hasFile = false,
    this.hasLink = false,
    this.pinnedOnly = false,
  });

  final String text;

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
  Future<MessageSearchPage> search(
    MessageSearchQuery query, {
    String? next,
    int limit = 30,
  });

  /// Stan indeksu: najpierw bieżący, potem zmiany.
  Stream<SearchIndexState> watchIndex();
}
