import 'package:flutchat/src/notifications/app_activity.dart';

/// Dźwięk powiadomień poza przeglądarką: ostrzeżenie systemu (dźwięki serwera wymagałyby
/// biblioteki audio spoza zaakceptowanej listy).
NotificationSoundPlayer createSoundPlayer(Uri serverUrl) =>
    const SystemAlertSound();
