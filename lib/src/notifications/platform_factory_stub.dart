import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/unavailable_platform.dart';

/// Platforma powiadomień dla bieżącego systemu (tu: żadna).
NotificationPlatform createNotificationPlatform() =>
    const UnavailableNotificationPlatform();
