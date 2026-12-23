import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// [AppActivity] ze stanu cyklu życia Fluttera. Na komputerze Flutter zgłasza utratę fokusu
/// okna jako `inactive`, a zminimalizowanie albo schowanie jako `hidden`; w przeglądarce
/// kartę w tle jako `hidden`.
AppActivity activityOf(AppLifecycleState? state) => switch (state) {
  AppLifecycleState.resumed || null => AppActivity.active,
  AppLifecycleState.inactive => AppActivity.inactive,
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => AppActivity.hidden,
};

/// Bieżąca [AppActivity] aplikacji, jedna na proces.
class AppActivityMonitor extends ValueNotifier<AppActivity> {
  AppActivityMonitor()
    : super(activityOf(WidgetsBinding.instance.lifecycleState)) {
    _listener = AppLifecycleListener(
      onStateChange: (state) => value = activityOf(state),
    );
  }

  late final AppLifecycleListener _listener;

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }
}

/// Dźwięk powiadomienia w aplikacji (baner albo sam dźwięk).
abstract interface class NotificationSoundPlayer {
  void play(String sound, double volume);
}

/// Dźwięk ostrzeżenia systemu. Dźwięków Rocket.Chat (`chime`, `beep`, …) nie odtwarzamy, bo
/// wymagałyby biblioteki audio spoza zaakceptowanej listy; wybrany dźwięk i głośność decydują
/// tylko o tym, czy w ogóle zagrać.
class SystemAlertSound implements NotificationSoundPlayer {
  const SystemAlertSound();

  @override
  void play(String sound, double volume) {
    SystemSound.play(SystemSoundType.alert).ignore();
  }
}
