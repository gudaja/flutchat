import 'package:rc_core/src/contracts/repositories.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room.dart';

/// Które wątki pokoju pokazać (`chat.getThreadsList`).
enum ThreadFilter {
  /// Wszystkie wątki pokoju.
  all,

  /// Wątki, które obserwuję (jestem w `replies` wiadomości początkowej).
  following,

  /// Wątki z nieprzeczytanymi odpowiedziami (`tunread` subskrypcji).
  unread,
}

/// Strona listy z przesunięciem (`offset`): wiadomości i liczba wszystkich pozycji.
///
/// `total` jest null, gdy serwer go nie podaje (wyszukiwanie): wtedy kolejna strona jest
/// możliwa, dopóki strona jest pełna. Strony z przesunięciem mogą powtórzyć albo pominąć
/// pozycje, jeśli lista zmieniła się między żądaniami; listy z nich są tylko do przeglądania.
typedef MessagePage = ({List<Message> messages, int? total});

/// Strona dyskusji pokoju i liczba wszystkich pasujących.
typedef DiscussionPage = ({List<Room> discussions, int total});

/// Zmiany odpowiedzi w wątku od podanego czasu (`chat.syncThreadMessages`).
///
/// `removed` to usunięte odpowiedzi z czasem usunięcia, jeśli serwer go podał.
typedef ThreadChanges = ({
  List<Message> updated,
  List<({String id, DateTime? deletedAt})> removed,
});

/// Wątek z lokalnej bazy: wiadomość początkowa i ciągłe okno odpowiedzi.
final class ThreadSnapshot {
  const ThreadSnapshot({
    required this.parent,
    required this.replies,
    required this.hasOlder,
    required this.loaded,
  });

  /// Wiadomość początkowa; null, dopóki nie ma jej w bazie (albo została usunięta).
  final Message? parent;

  /// Odpowiedzi od najstarszej. Tylko okno pobrane z serwera bez luk, plus wysyłane i
  /// nieudane. Odpowiedzi zapisane wcześniej z innych źródeł (zdarzenia, odpowiedzi
  /// pokazane na kanale w historii pokoju) pojawiają się dopiero, gdy okno do nich dojdzie.
  final List<Message> replies;

  /// Na serwerze są starsze odpowiedzi; pobierze je [ThreadRepository.loadOlderReplies].
  final bool hasOlder;

  /// Okno odpowiedzi pobrano z serwera co najmniej raz. Fałsz: [replies] zawiera najwyżej
  /// wiadomości wysyłane i nieudane.
  final bool loaded;

  @override
  bool operator ==(Object other) =>
      other is ThreadSnapshot &&
      other.parent == parent &&
      other.hasOlder == hasOlder &&
      other.loaded == loaded &&
      _listEquals(other.replies, replies);

  @override
  int get hashCode =>
      Object.hash(parent, hasOlder, loaded, Object.hashAll(replies));

  @override
  String toString() =>
      'ThreadSnapshot(${parent?.id}, ${replies.length} odpowiedzi, '
      'starsze: $hasOlder, pobrany: $loaded)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Wątki z lokalnej bazy, uzupełniane przez REST i aktualizowane na żywo.
///
/// Odpowiedzi przychodzą na żywo strumieniem pokoju, więc otwarcie wątku otwiera też pokój
/// ([MessageRepository.openRoom]). Odpowiedź wysyła [MessageRepository.send] z `threadId`.
/// Metody rzucają wyłącznie `RcException`.
abstract interface class ThreadRepository {
  /// Wątek: najpierw stan z bazy, potem każda zmiana.
  Stream<ThreadSnapshot> watchThread(String rid, String threadId);

  /// Otwiera pokój i uzupełnia wątek: pierwsze otwarcie pobiera najnowsze odpowiedzi, kolejne
  /// tylko zmiany od ostatniego uzupełnienia. Każde wejście w `RealtimeStatus.connected`
  /// uzupełnia otwarte wątki ponownie. Parą jest [closeThread], ale tylko dla udanego
  /// otwarcia: błąd oznacza, że wątek nie został otwarty (otwarcia są liczone).
  Future<void> openThread(String rid, String threadId);

  Future<void> closeThread(String rid, String threadId);

  /// Pobiera starsze odpowiedzi. Fałsz: okno sięga już pierwszej odpowiedzi.
  Future<bool> loadOlderReplies(String rid, String threadId);

  /// `chat.readThread`, potem usuwa wątek z `tunread*` lokalnej subskrypcji.
  Future<void> markThreadRead(String rid, String threadId);

  /// Obserwowanie wątku. Lokalnie od razu dopisuje albo usuwa mnie z `replies` wiadomości
  /// początkowej; nowa wersja z serwera przyjdzie zdarzeniem.
  Future<void> setFollowing(String threadId, {required bool following});
}
