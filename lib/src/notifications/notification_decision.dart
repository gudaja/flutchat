import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Jak pokazać powiadomienie.
enum NotificationPresentation {
  /// Nic nie pokazywać (najwyżej dźwięk).
  none,

  /// Baner w aplikacji.
  banner,

  /// Powiadomienie systemowe.
  system,
}

/// Dlaczego powiadomienie pominięto.
enum NotificationSkip {
  /// To samo zdarzenie już obsłużono (np. powtórka po ponownym połączeniu).
  duplicate,

  /// Własna wiadomość, np. wysłana z innego urządzenia.
  ownMessage,

  /// Status „zajęty”.
  busy,

  /// Zaproszenie czekające na przyjęcie (RL-15): bez treści pokoju, jak ekran zaproszenia
  /// bez historii. Serwer wysyła powiadomienia także zaproszonym.
  invite,

  /// Pokój wyciszony (`disableNotifications`).
  roomMuted,

  /// Poziom powiadomień na pulpicie „nic” (pokoju albo globalny).
  levelNothing,

  /// Wiadomość jest widoczna w otwartej rozmowie, a `muteFocusedConversations` jest włączone.
  focusedConversation,
}

/// Wynik decyzji: co pokazać, czy zagrać dźwięk i czy zwrócić uwagę na okno.
@immutable
final class NotificationDecision {
  const NotificationDecision._({
    required this.presentation,
    this.skip,
    this.sound,
    this.volume = 0,
    this.drawAttention = false,
  });

  const NotificationDecision.skip(NotificationSkip reason)
    : this._(presentation: NotificationPresentation.none, skip: reason);

  /// Null, gdy coś pokazujemy albo gramy.
  final NotificationSkip? skip;
  final NotificationPresentation presentation;

  /// Id dźwięku (`chime`, `beep`, …) albo null: bez dźwięku.
  final String? sound;

  /// Głośność 0…1 (głośność powiadomień razy głośność ogólna).
  final double volume;

  /// Mignięcie paska zadań, podskok ikony w docku: przy wzmiance albo rozmowie bezpośredniej,
  /// gdy aplikacja nie jest na wierzchu.
  final bool drawAttention;

  bool get playsSound => sound != null && volume > 0;

  @override
  bool operator ==(Object other) =>
      other is NotificationDecision &&
      other.skip == skip &&
      other.presentation == presentation &&
      other.sound == sound &&
      other.volume == volume &&
      other.drawAttention == drawAttention;

  @override
  int get hashCode =>
      Object.hash(skip, presentation, sound, volume, drawAttention);

  @override
  String toString() => skip != null
      ? 'NotificationDecision(pominięte: ${skip!.name})'
      : 'NotificationDecision(${presentation.name}, dźwięk: $sound × $volume, uwaga: $drawAttention)';
}

/// Domyślny dźwięk nowej wiadomości w Rocket.Chat.
const defaultNotificationSound = 'chime';

/// Wszystko, od czego zależy decyzja. Bez stanu i bez zegara, więc łatwo ją sprawdzać tabelą.
@immutable
final class NotificationContext {
  const NotificationContext({
    required this.notification,
    required this.ownUserId,
    this.room,
    this.preferences = UserPreferences.empty,
    this.presence = UserPresence.online,
    this.activity = AppActivity.active,
    this.visible,
    this.systemAvailable = true,
    this.options = const NotificationOptions(),
    this.alreadyHandled = false,
  });

  final IncomingNotification notification;
  final String ownUserId;

  /// Pokój z listy; null, gdy jeszcze go nie ma (np. nowa rozmowa przed synchronizacją).
  final RoomEntry? room;
  final UserPreferences preferences;

  /// Własny status wybrany przez użytkownika.
  final UserPresence presence;
  final AppActivity activity;
  final VisibleConversation? visible;

  /// Usługa powiadomień działa i jest zgoda.
  final bool systemAvailable;
  final NotificationOptions options;

  /// To samo zdarzenie już obsłużono.
  final bool alreadyHandled;
}

/// Decyzja jak w kliencie web 9.1.2 (`useNotifyUser`, `useNewMessageNotification`), uzupełniona
/// o sprawdzenia, które serwer robi przed wysłaniem (`sendNotificationsOnMessage`): w czasie
/// lotu zdarzenia użytkownik mógł zmienić ustawienia, a zdarzenie mogło przyjść drugi raz.
///
/// Kolejność:
/// 1. powtórka, własna wiadomość, status „zajęty”, wyciszony pokój, poziom „nic”: pomijamy;
/// 2. wiadomość widoczna w otwartej rozmowie aktywnego okna: przy `muteFocusedConversations`
///    pomijamy, bez niej tylko dźwięk (web pokazałby jeszcze powiadomienie o rozmowie, którą
///    użytkownik właśnie czyta);
/// 3. aplikacja na wierzchu: baner, w tle: powiadomienie systemowe (gdy go nie ma: baner).
///
/// Poziomu „tylko wzmianki” klient nie sprawdza: serwer wysyła powiadomienie tylko wtedy, gdy
/// poziom na to pozwala, i zna też słowa wyróżniające użytkownika, których klient nie zna.
NotificationDecision decideNotification(NotificationContext c) {
  final n = c.notification;
  if (c.alreadyHandled) {
    return const NotificationDecision.skip(NotificationSkip.duplicate);
  }
  if (n.senderId != null && n.senderId == c.ownUserId) {
    return const NotificationDecision.skip(NotificationSkip.ownMessage);
  }
  if (c.presence == UserPresence.busy) {
    return const NotificationDecision.skip(NotificationSkip.busy);
  }
  final subscription = c.room?.subscription;
  if (subscription != null && subscription.isInvite && !n.invitation) {
    return const NotificationDecision.skip(NotificationSkip.invite);
  }
  if (subscription != null && subscription.disableNotifications) {
    return const NotificationDecision.skip(NotificationSkip.roomMuted);
  }
  if (desktopLevel(subscription, c.preferences) == NotificationLevel.nothing) {
    return const NotificationDecision.skip(NotificationSkip.levelNothing);
  }

  final (sound, volume) = c.options.sound
      ? notificationSound(
          subscription,
          c.preferences,
          serverRoomSound: n.audioNotificationValue,
        )
      : (null, 0.0);

  final focused =
      c.activity == AppActivity.active &&
      (c.visible?.shows(
            n.rid,
            threadId: n.threadId,
            showInChannel: n.showInChannel ?? false,
          ) ??
          false);
  if (focused) {
    if (c.preferences.muteFocusedConversations) {
      return const NotificationDecision.skip(
        NotificationSkip.focusedConversation,
      );
    }
    return NotificationDecision._(
      presentation: NotificationPresentation.none,
      sound: sound,
      volume: volume,
    );
  }

  final presentation = switch (c.activity) {
    AppActivity.active => NotificationPresentation.banner,
    _ when c.systemAvailable && c.options.systemNotifications =>
      NotificationPresentation.system,
    _ => NotificationPresentation.banner,
  };
  final important =
      n.mentionsMe == true ||
      (n.roomType ?? c.room?.type ?? RoomType.unknown) == RoomType.direct;
  return NotificationDecision._(
    presentation: presentation,
    sound: sound,
    volume: volume,
    drawAttention: c.activity != AppActivity.active && important,
  );
}

/// Poziom powiadomień na pulpicie: pokoju, a gdy „domyślny”, z preferencji konta (te zawierają
/// już domyślną wartość serwera, bo `/me` ją dołącza).
NotificationLevel desktopLevel(
  Subscription? subscription,
  UserPreferences preferences,
) {
  final room = NotificationLevel.parse(subscription?.desktopNotifications);
  return room != NotificationLevel.byDefault
      ? room
      : preferences.desktopNotifications;
}

/// Dźwięk i głośność jak w `useNewMessageNotification`: dźwięk pokoju (`none` wycisza), inaczej
/// `newMessageNotification` z preferencji, inaczej [defaultNotificationSound].
///
/// Dźwięk pokoju bierzemy z listy pokoi, a gdy pokoju na niej jeszcze nie ma, z powiadomienia
/// ([serverRoomSound]; klient web zawsze używa tego z powiadomienia).
(String?, double) notificationSound(
  Subscription? subscription,
  UserPreferences preferences, {
  String? serverRoomSound,
}) {
  final volume =
      preferences.notificationsVolume * preferences.masterVolume / 10000;
  final room = subscription == null
      ? serverRoomSound
      : subscription.audioNotificationValue;
  if (room == 'none') return (null, volume);
  if (room != null && room.isNotEmpty && room != 'default' && room != '0') {
    return (room, volume);
  }
  final own = preferences.newMessageSound ?? defaultNotificationSound;
  return (own == 'none' ? null : own, volume);
}
