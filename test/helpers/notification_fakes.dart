import 'dart:async';

import 'package:flutchat/src/notifications/app_activity.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';

/// Atrapa platformy powiadomień: zapisuje pokazane i usunięte, pozwala udawać kliknięcia,
/// brak usługi i zgodę.
class FakeNotificationPlatform implements NotificationPlatform {
  FakeNotificationPlatform({
    this.available = true,
    this.permission = NotificationPermission.granted,
    this.capabilities = const NotificationCapabilities(reply: true),
    this.launch,
  });

  bool available;
  NotificationPermission permission;
  NotificationPermission permissionAfterRequest =
      NotificationPermission.granted;
  NotificationResponse? launch;

  /// Następne [show] rzuci (np. demon powiadomień zniknął).
  bool failNextShow = false;

  /// Gdy ustawione, [show] czeka na nie (powolna usługa, np. D-Bus).
  Completer<void>? showGate;

  /// Gdy ustawione, [checkPermission] czeka na nie.
  Completer<void>? permissionGate;

  @override
  final NotificationCapabilities capabilities;

  /// Wszystkie wywołania [show], po kolei.
  final shown = <SystemNotification>[];
  final cancelled = <int>[];
  int permissionRequests = 0;
  NotificationTexts? texts;

  /// Widoczne teraz powiadomienia według id.
  final visible = <int, SystemNotification>{};

  final _responses = StreamController<NotificationResponse>.broadcast();

  void click(SystemNotification n) =>
      _responses.add(NotificationResponse(payload: n.payload));

  void reply(SystemNotification n, String text) => _responses.add(
    NotificationResponse(
      payload: n.payload,
      actionId: replyActionId,
      input: text,
    ),
  );

  void respond(NotificationResponse response) => _responses.add(response);

  @override
  Future<bool> initialize(NotificationTexts texts) async {
    this.texts = texts;
    return available;
  }

  @override
  void updateTexts(NotificationTexts texts) => this.texts = texts;

  @override
  Future<NotificationPermission> checkPermission() async {
    await permissionGate?.future;
    return permission;
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    permissionRequests++;
    return permission = permissionAfterRequest;
  }

  @override
  Future<void> show(SystemNotification notification) async {
    await showGate?.future;
    if (failNextShow) {
      failNextShow = false;
      throw StateError('brak usługi');
    }
    shown.add(notification);
    visible[notification.id] = notification;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    visible.remove(id);
  }

  @override
  Stream<NotificationResponse> get responses => _responses.stream;

  @override
  Future<List<NotificationResponse>> launchResponses() async => [?launch];
}

/// Zapisuje zagrane dźwięki.
class RecordingSound implements NotificationSoundPlayer {
  final played = <(String, double)>[];

  @override
  void play(String sound, double volume) => played.add((sound, volume));
}
