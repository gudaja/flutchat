import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ustawienia pulpitu i powiadomień na tym urządzeniu (`shared_preferences`), z podglądem
/// zmian dla ekranu ustawień, `DesktopShell` i `NotificationCenter`.
class LocalNotificationSettings {
  LocalNotificationSettings(this._prefs)
    : closeToTray = ValueNotifier(_prefs.getBool(_closeToTrayKey) ?? false),
      options = ValueNotifier(
        NotificationOptions(
          systemNotifications: _prefs.getBool(_systemKey) ?? true,
          hideContent: _prefs.getBool(_hideContentKey) ?? false,
          sound: _prefs.getBool(_soundKey) ?? true,
        ),
      );

  static const _closeToTrayKey = 'pulpit.zamykanie_do_zasobnika';
  static const _systemKey = 'powiadomienia.systemowe';
  static const _hideContentKey = 'powiadomienia.ukryj_tresc';
  static const _soundKey = 'powiadomienia.dzwiek';

  final SharedPreferences _prefs;

  /// Zamknięcie okna chowa je do zasobnika (domyślnie wyłączone). Działa tylko wtedy, gdy
  /// zasobnik jest; inaczej okno zamyka się normalnie.
  final ValueNotifier<bool> closeToTray;

  final ValueNotifier<NotificationOptions> options;

  Future<void> setCloseToTray(bool value) async {
    closeToTray.value = value;
    await _prefs.setBool(_closeToTrayKey, value);
  }

  Future<void> setOptions(NotificationOptions value) async {
    options.value = value;
    await Future.wait([
      _prefs.setBool(_systemKey, value.systemNotifications),
      _prefs.setBool(_hideContentKey, value.hideContent),
      _prefs.setBool(_soundKey, value.sound),
    ]);
  }

  void dispose() {
    closeToTray.dispose();
    options.dispose();
  }
}
