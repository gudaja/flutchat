import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/web_notification_platform.dart';

/// Platforma powiadomień przeglądarki (`Notification` API).
NotificationPlatform createNotificationPlatform() => WebNotificationPlatform();
