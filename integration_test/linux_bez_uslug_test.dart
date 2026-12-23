/// Linux bez demona powiadomień i bez zasobnika (np. GNOME bez AppIndicator, sesja bez D-Bus):
/// aplikacja działa dalej, powiadomienia przechodzą w baner w aplikacji, okno zamyka się
/// normalnie. Uruchamiać na własnym Xvfb, z atrapą `fake_desktop_bus.py --no-notifications
/// --no-tray` albo bez sesji D-Bus (`DBUS_SESSION_BUS_ADDRESS` na nieistniejące gniazdo).
/// Wymaga `F5_NO_SERVICES=1`, inaczej jest pomijany.
@Tags(['live'])
library;

import 'dart:io';

import 'package:flutchat/src/desktop/desktop_integration.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/local_notifications_platform.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'bez usług pulpitu nic się nie wywraca',
    skip: Platform.environment['F5_NO_SERVICES'] != '1',
    (tester) async {
      await tester.runAsync(() async {
        final platform = LocalNotificationsPlatform();
        final hub = NotificationHub(platform);
        await hub.initialize();
        expect(hub.systemAvailable, isFalse);
        expect(hub.permission.value, NotificationPermission.unavailable);
        final shown = await hub.show(
          const SystemNotification(
            id: 1,
            title: '#pokoj',
            body: 'bob: cześć',
            payload: '{"a":"k","r":"r"}',
            threadKey: 'k',
          ),
        );
        expect(shown, isFalse);
        await hub.cancel(1);

        SharedPreferences.setMockInitialValues({
          'pulpit.zamykanie_do_zasobnika': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final settings = LocalNotificationSettings(prefs);
        final unread = ValueNotifier(
          const UnreadSummary(count: 2, alert: true),
        );
        final shell = (await startDesktopShell(
          prefs: prefs,
          settings: settings,
          unread: unread,
          style: const TrayIconStyle(
            foreground: Color.from(alpha: 1, red: 0, green: 0, blue: 0),
            badgeBackground: Color.from(alpha: 1, red: 1, green: 0, blue: 0),
            badgeForeground: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
            label: TextStyle(),
          ),
        ))!;
        expect(shell.hasTray, isFalse, reason: 'bez obserwatora zasobnika');
        // Licznik w doku i zwrócenie uwagi bez odbiorców nie rzucają.
        final stop = bindBadge(unread, createBadgePresenter());
        unread.value = const UnreadSummary(count: 5, alert: true);
        await shell.drawAttention();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        stop();
        shell.dispose();
        settings.dispose();
        await hub.close();
        platform.dispose();
      });
    },
  );
}
