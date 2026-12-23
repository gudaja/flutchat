/// Wejście do sprawdzenia powiadomień w przeglądarce (headless Chrome przez CDP):
/// `flutter build web -t integration_test/web_notifications_app.dart -o <katalog>`, potem
/// `python3 test/helpers/web_notifications_check.py <katalog>`.
///
/// Każdy krok wypisuje `F5 …` w konsoli. Pierwsze dotknięcie (gest użytkownika) prosi
/// o zgodę i pokazuje dwa powiadomienia tego samego pokoju, drugie usuwa powiadomienie.
library;

import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_platforms.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final hub = NotificationHub(
    createNotificationPlatform(),
    onActivate: () => debugPrint('F5 activate'),
  );
  await hub.initialize();
  debugPrint('F5 start permission=${hub.permission.value.name}');
  // Bez gestu użytkownika zgoda nie może być zapytana.
  await hub.requestPermission();
  debugPrint('F5 bez gestu permission=${hub.permission.value.name}');
  hub.register('konto', (target, response) {
    debugPrint('F5 open rid=${target.rid} t=${target.threadId}');
  });
  final unread = ValueNotifier(UnreadSummary.none);
  bindBadge(unread, createBadgePresenter());
  runApp(_Harness(hub: hub, unread: unread));
}

class _Harness extends StatefulWidget {
  const _Harness({required this.hub, required this.unread});

  final NotificationHub hub;
  final ValueNotifier<UnreadSummary> unread;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int _taps = 0;
  final _id = notificationIdFor('konto', 'pokoj1');

  Future<void> _onTap() async {
    _taps++;
    final hub = widget.hub;
    if (_taps == 1) {
      // Licznik w tytule karty (po pierwszej klatce, bo MaterialApp ustawia swój tytuł).
      widget.unread.value = const UnreadSummary(count: 3, alert: true);
      final permission = await hub.requestPermission(userInitiated: true);
      debugPrint('F5 gest permission=${permission.name}');
      for (final body in ['bob: pierwsza', 'bob: druga']) {
        final shown = await hub.show(
          SystemNotification(
            id: _id,
            title: '#pokoj1',
            body: body,
            payload: NotificationPayload.encode(
              const NotificationTarget(
                accountKey: 'konto',
                rid: 'pokoj1',
                threadId: 'w1',
              ),
            ),
            threadKey: 'konto',
          ),
        );
        debugPrint('F5 shown=$shown');
      }
    } else {
      await hub.cancel(_id);
      debugPrint('F5 cancelled');
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'flutchat',
    home: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _onTap,
      child: const SizedBox.expand(),
    ),
  );
}
