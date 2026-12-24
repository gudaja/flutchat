import 'package:rc_core/src/contracts/repositories.dart';
import 'package:rc_core/src/models/message.dart';

/// Okno historii wokół wiadomości spoza wczytanej osi pokoju (skok do wiadomości).
///
/// Główna oś pokoju ([MessageRepository.watchTimeline]) jest zawsze ciągła: od najnowszej
/// wiadomości do granicy pobranej historii. Skok daleko w przeszłość nie dokleja do niej
/// odległego fragmentu, tylko otwiera osobne okno: też ciągłe, z własnymi granicami. Okno
/// rośnie w obie strony, a gdy jego nowszy koniec dojdzie do osi pokoju, łączy się z nią
/// ([MessageWindowSnapshot.joined]): oś sięga odtąd do starszego końca okna, a ekran wraca
/// do zwykłej osi.
///
/// Wiadomości okna leżą w tej samej bazie co oś, więc zdarzenia i uzupełnianie otwartego
/// pokoju aktualizują je tak samo. Okno nie otwiera pokoju: robi to ekran pokoju.
abstract interface class MessageWindow {
  String get rid;

  /// Wiadomość, wokół której otwarto okno.
  String get targetId;

  /// Najpierw stan bieżący, potem każda zmiana.
  Stream<MessageWindowSnapshot> watch();

  /// Pobiera starszą stronę. Fałsz: okno sięga początku historii.
  Future<bool> loadOlder();

  /// Pobiera nowszą stronę. Fałsz: okno połączyło się z osią pokoju albo nie ma nowszych.
  Future<bool> loadNewer();

  /// Zamyka okno. Pobrane wiadomości zostają w bazie poza osią, dopóki oś do nich nie dojdzie.
  Future<void> close();
}

/// Stan okna wokół wiadomości.
final class MessageWindowSnapshot {
  const MessageWindowSnapshot({
    required this.messages,
    required this.hasOlder,
    required this.hasNewer,
    required this.joined,
  });

  /// Wiadomości okna od najnowszej (jak [MessageRepository.watchTimeline]). Po połączeniu
  /// z osią puste: ekran pokazuje wtedy oś pokoju, która zawiera już całe okno.
  final List<Message> messages;
  final bool hasOlder;
  final bool hasNewer;

  /// Okno połączyło się z osią pokoju (albo wiadomość była na niej od początku).
  final bool joined;

  @override
  bool operator ==(Object other) =>
      other is MessageWindowSnapshot &&
      other.hasOlder == hasOlder &&
      other.hasNewer == hasNewer &&
      other.joined == joined &&
      other.messages.length == messages.length &&
      Iterable<int>.generate(messages.length)
          .every((i) => other.messages[i] == messages[i]);

  @override
  int get hashCode =>
      Object.hash(hasOlder, hasNewer, joined, Object.hashAll(messages));

  @override
  String toString() =>
      'MessageWindowSnapshot(${messages.length}, starsze: $hasOlder, '
      'nowsze: $hasNewer, połączone: $joined)';
}

/// Rzadsze operacje na wiadomościach: przypinanie, gwiazdki, „nieprzeczytane od tej”,
/// zgłoszenia, dyskusje i skok do wiadomości. Metody rzucają wyłącznie `RcException`.
abstract interface class MessageOperations {
  /// `chat.pinMessage` albo `chat.unPinMessage`, potem lokalnie `pinned`. Wiadomość
  /// systemowa `message_pinned` przychodzi zdarzeniem.
  Future<void> setPinned(String messageId, {required bool pinned});

  /// `chat.starMessage` albo `chat.unStarMessage`, potem lokalnie `starred`.
  Future<void> setStarred(String messageId, {required bool starred});

  /// Pokój nieprzeczytany od [messageId] włącznie (`subscriptions.unread`). Serwer
  /// odrzuca własne wiadomości. Lokalnie od razu `alert` i `ls` tuż przed wiadomością.
  Future<void> markUnreadFrom(String messageId);

  /// Zgłoszenie wiadomości administratorom (`chat.reportMessage`).
  Future<void> report(String messageId, String description);

  /// Tworzy dyskusję w pokoju [parentRid], opcjonalnie z wiadomości [parentMessageId]
  /// (jej treść serwer cytuje w dyskusji). [reply] to pierwsza wiadomość dyskusji. Zwraca
  /// `rid` dyskusji; jej subskrypcja trafia na listę pokoi.
  Future<String> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users,
  });

  /// Wiadomość z bazy, a gdy jej nie ma, z serwera (`chat.getMessage`); null, gdy nie
  /// istnieje albo nie mam do niej dostępu. Do rozpoznania odnośnika `?msg=`. [local]: tylko
  /// z bazy (np. w opuszczonym pokoju, którego serwer już nie pokaże).
  Future<Message?> findMessage(String messageId, {bool local = false});

  /// Okno wokół [messageId] w pokoju [rid]. Gdy wiadomość jest już na osi pokoju, okno jest
  /// od razu połączone. Dla odpowiedzi w wątku (poza kanałem) otwórz wątek, nie okno.
  Future<MessageWindow> openWindow(String rid, String messageId);
}
