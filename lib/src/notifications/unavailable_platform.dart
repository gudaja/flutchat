import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';

/// Brak powiadomień systemowych: zostają banery w aplikacji.
class UnavailableNotificationPlatform implements NotificationPlatform {
  const UnavailableNotificationPlatform();

  @override
  NotificationCapabilities get capabilities => const NotificationCapabilities();

  @override
  Future<bool> initialize(NotificationTexts texts) async => false;

  @override
  void updateTexts(NotificationTexts texts) {}

  @override
  Future<NotificationPermission> checkPermission() async =>
      NotificationPermission.unavailable;

  @override
  Future<NotificationPermission> requestPermission() async =>
      NotificationPermission.unavailable;

  @override
  Future<void> show(SystemNotification notification) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Stream<NotificationResponse> get responses => const Stream.empty();

  @override
  Future<List<NotificationResponse>> launchResponses() async => const [];
}
