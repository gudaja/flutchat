import 'dart:async';

import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Id powiadomienia „aplikacja działa dalej w zasobniku” (poza kontami i pokojami).
final int trayNoticeId = notificationIdFor('', 'pulpit.zasobnik');

/// Ustawienia pulpitu i powiadomień na tym urządzeniu (`shared_preferences`), z podglądem
/// zmian dla ekranu ustawień, `DesktopShell` i `NotificationCenter`.
class LocalNotificationSettings {
  LocalNotificationSettings(this._prefs)
    : closeToTray = ValueNotifier(_prefs.getBool(_closeToTrayKey) ?? true),
      options = ValueNotifier(
        NotificationOptions(
          systemNotifications: _prefs.getBool(_systemKey) ?? true,
          hideContent: _prefs.getBool(_hideContentKey) ?? false,
          sound: _prefs.getBool(_soundKey) ?? true,
        ),
      );

  static const _closeToTrayKey = 'pulpit.zamykanie_do_zasobnika';
  static const _trayNoticeKey = 'pulpit.zasobnik_powiadomiono';
  static const _systemKey = 'powiadomienia.systemowe';
  static const _hideContentKey = 'powiadomienia.ukryj_tresc';
  static const _soundKey = 'powiadomienia.dzwiek';

  final SharedPreferences _prefs;

  /// Zamknięcie okna chowa je do zasobnika (domyślnie włączone, SYS-10; za pierwszym razem
  /// aplikacja o tym mówi, [trayNoticeShown]). Działa tylko wtedy, gdy zasobnik jest;
  /// inaczej okno zamyka się normalnie.
  final ValueNotifier<bool> closeToTray;

  /// Użytkownik dostał już powiadomienie, że zamknięte okno schowało się do zasobnika.
  bool get trayNoticeShown => _prefs.getBool(_trayNoticeKey) ?? false;

  Future<void> markTrayNoticeShown() => _prefs.setBool(_trayNoticeKey, true);

  /// Prawda tylko za pierwszym razem: wtedy aplikacja mówi, że okno schowało się do
  /// zasobnika (i zapamiętuje, że już powiedziała).
  bool takeTrayNotice() {
    if (trayNoticeShown) return false;
    unawaited(markTrayNoticeShown());
    return true;
  }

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
