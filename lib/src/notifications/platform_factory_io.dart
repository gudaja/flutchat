import 'package:flutchat/src/notifications/local_notifications_platform.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/unavailable_platform.dart';
import 'package:flutter/foundation.dart';

/// Platforma powiadomień dla bieżącego systemu: `flutter_local_notifications` na Androidzie,
/// iOS, macOS, Linuksie i Windows.
NotificationPlatform createNotificationPlatform() =>
    defaultTargetPlatform == TargetPlatform.fuchsia
    ? const UnavailableNotificationPlatform()
    : LocalNotificationsPlatform();
