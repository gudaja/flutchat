import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Powiadomienie od serwera (`stream-notify-user <uid>/notification`) uzupełnione o to, co da się
/// ustalić z samej wiadomości.
///
/// Zdarzenie `NotificationReceived` nie niesie `tmid`, `tshow` ani wzmianek, więc [threadId],
/// [showInChannel] i [mentionsMe] pochodzą z wiadomości pobranej osobno; gdy jej nie udało się
/// pobrać, zostają puste i decyzja zachowuje się jak klient web (patrzy tylko na pokój).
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
    this.showInChannel = false,
    this.mentionsMe,
  });

  factory IncomingNotification.fromEvent(NotificationReceived event) =>
      IncomingNotification(
        rid: event.rid,
        title: event.title,
        text: event.text,
        messageId: event.messageId,
        senderId: event.sender?.id,
        senderUsername: event.sender?.username,
      );

  final String rid;
  final String title;

  /// Tekst od serwera, jeszcze z ewentualnymi znacznikami formatowania.
  final String text;
  final String? messageId;
  final String? senderId;
  final String? senderUsername;

  /// Wątek, w którym padła wiadomość; null: główna oś albo nie wiadomo.
  final String? threadId;

  /// Odpowiedź w wątku pokazana też na kanale.
  final bool showInChannel;

  /// Wzmianka o mnie, `@all` albo `@here`; null: nie wiadomo.
  final bool? mentionsMe;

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
      other.mentionsMe == mentionsMe;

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
  );

  @override
  String toString() =>
      'IncomingNotification($rid, $messageId, wątek: $threadId, wzmianka: $mentionsMe)';
}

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
  String toString() => 'InAppBanner($target, "$title", "$body")';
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
