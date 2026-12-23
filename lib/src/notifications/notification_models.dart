import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Powiadomienie od serwera (`stream-notify-user <uid>/notification`) uzupełnione o to, co da się
/// ustalić z samej wiadomości.
///
/// Serwer podaje wątek, typ pokoju i surową treść, ale nie `tshow` ani listy wzmianek.
/// [showInChannel] i [mentionsMe] są więc null („nie wiadomo”), dopóki nie wynikną z treści
/// (wzmianka po nazwie użytkownika) albo z wiadomości pobranej osobno.
@immutable
final class IncomingNotification {
  const IncomingNotification({
    required this.rid,
    required this.title,
    required this.text,
    this.messageId,
    this.senderId,
    this.senderUsername,
    this.threadId,
    this.showInChannel,
    this.mentionsMe,
    this.roomType,
    this.audioNotificationValue,
    this.invitation = false,
  });

  /// [ownUsername] pozwala rozpoznać wzmiankę w treści bez pobierania wiadomości.
  factory IncomingNotification.fromEvent(
    NotificationReceived event, {
    String? ownUsername,
  }) {
    final raw = event.messageText;
    return IncomingNotification(
      rid: event.rid,
      title: event.title,
      text: event.text,
      messageId: event.messageId,
      senderId: event.sender?.id,
      senderUsername: event.sender?.username,
      threadId: event.threadId,
      // Odpowiedź w wątku może być pokazana na kanale; bez wątku to zwykła wiadomość.
      showInChannel: event.threadId == null ? false : null,
      mentionsMe:
          raw == null || event.messageType == 'e2e' || ownUsername == null
          ? null
          : mentionsUser(raw, ownUsername),
      roomType: event.roomType,
      audioNotificationValue: event.audioNotificationValue,
    );
  }

  final String rid;
  final String title;

  /// Tekst od serwera, jeszcze z ewentualnymi znacznikami formatowania.
  final String text;
  final String? messageId;
  final String? senderId;
  final String? senderUsername;

  /// Wątek, w którym padła wiadomość; null: główna oś.
  final String? threadId;

  /// Odpowiedź w wątku pokazana też na kanale; null: nie wiadomo.
  final bool? showInChannel;

  /// Wzmianka o mnie, `@all` albo `@here`; null: nie wiadomo.
  final bool? mentionsMe;

  /// Powiadomienie o nowym zaproszeniu do pokoju (RL-15), złożone przez klienta: nie
  /// zawiera treści pokoju, więc nie jest pomijane jak wiadomości z zaproszonego pokoju.
  final bool invitation;

  /// Typ pokoju od serwera; null: nie podał.
  final RoomType? roomType;

  /// Dźwięk pokoju z chwili wysłania (gdy pokoju nie ma jeszcze na liście).
  final String? audioNotificationValue;

  /// Klucz do rozpoznawania powtórzeń tego samego zdarzenia.
  String get dedupKey => '$rid|${messageId ?? text}';

  /// Powiadomienie uzupełnione danymi wiadomości.
  IncomingNotification withMessage(
    Message message, {
    required String ownUserId,
  }) {
    final text = message.text;
    return IncomingNotification(
      rid: rid,
      title: title,
      text: this.text,
      messageId: messageId ?? message.id,
      senderId: senderId ?? message.author.id,
      senderUsername: senderUsername ?? message.author.username,
      threadId: message.threadId,
      showInChannel: message.showInChannel,
      mentionsMe:
          message.mentions.any(
            (m) => m.id == ownUserId || m.id == 'all' || m.id == 'here',
          ) ||
          RegExp(r'(^|\s)@(all|here)\b').hasMatch(text),
      roomType: roomType,
      audioNotificationValue: audioNotificationValue,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is IncomingNotification &&
      other.rid == rid &&
      other.title == title &&
      other.text == text &&
      other.messageId == messageId &&
      other.senderId == senderId &&
      other.senderUsername == senderUsername &&
      other.threadId == threadId &&
      other.showInChannel == showInChannel &&
      other.mentionsMe == mentionsMe &&
      other.roomType == roomType &&
      other.audioNotificationValue == audioNotificationValue &&
      other.invitation == invitation;

  @override
  int get hashCode => Object.hash(
    rid,
    title,
    text,
    messageId,
    senderId,
    senderUsername,
    threadId,
    showInChannel,
    mentionsMe,
    roomType,
    audioNotificationValue,
    invitation,
  );

  @override
  String toString() =>
      'IncomingNotification($rid, $messageId, wątek: $threadId, wzmianka: $mentionsMe)';
}

// Jak `MentionsParser` serwera z domyślnym `UTF8_User_Names_Validation`, rozszerzone o litery
// spoza ASCII: wzmianka zaczyna się na początku, po odstępie albo `>`, a nazwa obejmuje też
// kropki, więc `@ala.` nie jest wzmianką `ala`.
final _mention = RegExp(r'(?:^|\s|>)@([\p{L}\p{N}\-_.]+)', unicode: true);

/// Czy surowa treść wiadomości wspomina [username], `@all` albo `@here`.
bool mentionsUser(String text, String username) => _mention
    .allMatches(text)
    .map((m) => m[1])
    .any((name) => name == username || name == 'all' || name == 'here');

/// Czy aplikacja jest na wierzchu.
enum AppActivity {
  /// Okno ma fokus albo aplikacja jest na pierwszym planie telefonu.
  active,

  /// Widoczna, ale bez fokusu (inne okno na wierzchu, okno dialogowe systemu).
  inactive,

  /// Zminimalizowana, schowana do zasobnika, karta w tle albo aplikacja w tle telefonu.
  hidden,
}

/// Rozmowa, którą użytkownik ma właśnie przed oczami.
@immutable
final class VisibleConversation {
  const VisibleConversation(
    this.rid, {
    this.threadId,
    this.timelineVisible = true,
  });

  final String rid;

  /// Otwarty wątek (panel obok osi albo osobny ekran).
  final String? threadId;

  /// Czy widać główną oś pokoju. Na telefonie ekran wątku ją zasłania.
  final bool timelineVisible;

  /// Czy wiadomość z [rid] i wątku [threadId] jest widoczna w tej rozmowie.
  bool shows(String rid, {String? threadId, bool showInChannel = false}) {
    if (rid != this.rid) return false;
    if (threadId == null) return timelineVisible;
    if (threadId == this.threadId) return true;
    return showInChannel && timelineVisible;
  }

  @override
  bool operator ==(Object other) =>
      other is VisibleConversation &&
      other.rid == rid &&
      other.threadId == threadId &&
      other.timelineVisible == timelineVisible;

  @override
  int get hashCode => Object.hash(rid, threadId, timelineVisible);

  @override
  String toString() =>
      'VisibleConversation($rid, wątek: $threadId, oś: $timelineVisible)';
}

/// Gdzie przejść po kliknięciu powiadomienia.
@immutable
final class NotificationTarget {
  const NotificationTarget({
    required this.accountKey,
    required this.rid,
    this.threadId,
    this.messageId,
  });

  /// `Session.accountKey` konta, do którego należy powiadomienie.
  final String accountKey;
  final String rid;
  final String? threadId;

  /// Wiadomość do podświetlenia (skok jak `?msg=` w kliencie web).
  final String? messageId;

  @override
  bool operator ==(Object other) =>
      other is NotificationTarget &&
      other.accountKey == accountKey &&
      other.rid == rid &&
      other.threadId == threadId &&
      other.messageId == messageId;

  @override
  int get hashCode => Object.hash(accountKey, rid, threadId, messageId);

  @override
  String toString() =>
      'NotificationTarget($accountKey, $rid, wątek: $threadId, wiadomość: $messageId)';
}

/// Baner w aplikacji: dane dla ekranu, który sam decyduje o wyglądzie i czasie wyświetlania.
@immutable
final class InAppBanner {
  const InAppBanner({
    required this.target,
    required this.title,
    required this.body,
    this.senderUsername,
  });

  final NotificationTarget target;
  final String title;

  /// Czysty tekst (bez znaczników), już po ewentualnym ukryciu treści.
  final String body;

  /// Do avatara nadawcy.
  final String? senderUsername;

  @override
  bool operator ==(Object other) =>
      other is InAppBanner &&
      other.target == target &&
      other.title == title &&
      other.body == body &&
      other.senderUsername == senderUsername;

  @override
  int get hashCode => Object.hash(target, title, body, senderUsername);

  @override
  // Bez tytułu i treści: obiekt może trafić do logu albo raportu błędu.
  String toString() => 'InAppBanner($target)';
}

/// Lokalne (na tym urządzeniu) ustawienia powiadomień.
@immutable
final class NotificationOptions {
  const NotificationOptions({
    this.systemNotifications = true,
    this.hideContent = false,
    this.sound = true,
  });

  /// Pokazywać powiadomienia systemowe, gdy aplikacja nie jest na wierzchu.
  final bool systemNotifications;

  /// Zamiast treści wiadomości pokazuj „Nowa wiadomość” (tytuł zostaje).
  final bool hideContent;

  /// Dźwięk na tym urządzeniu (niezależnie od preferencji konta).
  final bool sound;

  NotificationOptions copyWith({
    bool? systemNotifications,
    bool? hideContent,
    bool? sound,
  }) => NotificationOptions(
    systemNotifications: systemNotifications ?? this.systemNotifications,
    hideContent: hideContent ?? this.hideContent,
    sound: sound ?? this.sound,
  );

  @override
  bool operator ==(Object other) =>
      other is NotificationOptions &&
      other.systemNotifications == systemNotifications &&
      other.hideContent == hideContent &&
      other.sound == sound;

  @override
  int get hashCode => Object.hash(systemNotifications, hideContent, sound);

  @override
  String toString() =>
      'NotificationOptions(systemowe: $systemNotifications, ukryj: $hideContent, dźwięk: $sound)';
}
