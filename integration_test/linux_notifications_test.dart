/// Powiadomienia, zasobnik, okno i licznik na żywo na Linuksie: prawdziwe wtyczki
/// (`flutter_local_notifications`, `tray_manager`, `window_manager`), prawdziwe konto na serwerze
/// testowym i atrapa usług pulpitu na własnej sesji D-Bus (`test/helpers/fake_desktop_bus.py`).
///
/// Uruchamianie (własny Xvfb i własna sesja D-Bus, nigdy pulpit):
///
/// ```
/// dbus-run-session -- bash -c '
///   python3 test/helpers/fake_desktop_bus.py /tmp/f5/bus.jsonl & sleep 1
///   F5_BUS_LOG=/tmp/f5/bus.jsonl RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… \
///   env -u WAYLAND_DISPLAY GDK_BACKEND=x11 DISPLAY=:93 \
///   flutter test integration_test/linux_notifications_test.dart -d linux'
/// ```
///
/// Bez `F5_BUS_LOG` test jest pomijany. Bez `RC_URL`/`RC_TEST_PASSWORD` pomija część z serwerem.
/// Na serwerze tworzy własną grupę prywatną (bob + carol) i na końcu ją usuwa.
@Tags(['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutchat/src/desktop/desktop_integration.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/local_notifications_platform.dart';
import 'package:flutchat/src/notifications/notification_center.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart' as wm;

final _env = Platform.environment;

/// Wiersze logu atrapy D-Bus.
List<Map<String, Object?>> _bus() {
  final file = File(_env['F5_BUS_LOG']!);
  if (!file.existsSync()) return const [];
  return [
    for (final line in file.readAsLinesSync())
      if (line.trim().isNotEmpty) jsonDecode(line) as Map<String, Object?>,
  ];
}

/// Czeka na zdarzenie atrapy spełniające [test], nowsze niż [after] wierszy.
Future<Map<String, Object?>> _waitBus(
  bool Function(Map<String, Object?> e) test, {
  int after = 0,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    final events = _bus();
    for (final e in events.skip(after)) {
      if (test(e)) return e;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw TimeoutException(
    'Brak zdarzenia D-Bus; log: ${_bus().skip(after).toList()}',
  );
}

Future<String> _gdbus(List<String> args) async {
  final r = await Process.run('gdbus', ['call', '--session', ...args]);
  if (r.exitCode != 0) throw StateError('gdbus: ${r.stderr}');
  return (r.stdout as String).trim();
}

Future<void> _until(
  bool Function() test, {
  Duration timeout = const Duration(seconds: 20),
  String? reason,
}) async {
  final end = DateTime.now().add(timeout);
  while (!test()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException(reason ?? 'czekanie');
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final busLog = _env['F5_BUS_LOG'];
  final url = _env['RC_URL'];
  final password = _env['RC_TEST_PASSWORD'];

  testWidgets(
    'powiadomienie, zastąpienie, kliknięcie i usunięcie po przeczytaniu na innym urządzeniu',
    skip: busLog == null || url == null || password == null,
    (tester) async {
      await tester.runAsync(() async {
        final serverApi = DioServerApi();
        final base = (await serverApi.discover(url!)).baseUrl;
        final carol = await serverApi.login(
          base,
          user: 'carol',
          password: password!,
        );
        final carolElsewhere = await serverApi.login(
          base,
          user: 'carol',
          password: password,
        );
        final bob = await serverApi.login(
          base,
          user: 'bob',
          password: password,
        );
        final bobApi = DioRestApi(bob);
        final otherDevice = DioRestApi(carolElsewhere);

        final account = await openAccount(
          carol,
          serverApi: serverApi,
          onTokenRejected: () => fail('Token odrzucony'),
          executor: NativeDatabase.memory(),
        );
        final platform = LocalNotificationsPlatform();
        var activated = 0;
        final hub = NotificationHub(platform, onActivate: () => activated++);
        await hub.initialize();
        expect(hub.permission.value, NotificationPermission.granted);
        expect(hub.systemAvailable, isTrue);

        final preferences = (account.data as SyncedAccount).preferences;
        final center = NotificationCenter(
          hub: hub,
          accountKey: carol.accountKey,
          ownUserId: carol.userId,
          events: account.realtime.events,
          rooms: account.data.rooms.watchRooms(),
          preferences: preferences.watchPreferences(),
          status: preferences.watchStatus(),
          sendReply: (rid, text, {threadId}) async {
            await account.data.messages.send(rid, text, threadId: threadId);
          },
          lookupMessage: account.api.message,
          activity: ValueNotifier(AppActivity.hidden),
        );
        final opened = <NotificationTarget>[];
        center.openRequests.listen(opened.add);
        await account.data.start();
        if (account.realtime.status != RealtimeStatus.connected) {
          await account.realtime.statusChanges
              .firstWhere((s) => s == RealtimeStatus.connected)
              .timeout(const Duration(seconds: 30));
        }

        final roomName =
            'f5-powiadomienia-${DateTime.now().millisecondsSinceEpoch}';
        final room = await bobApi.createRoom(
          CreateRoomRequest(
            name: roomName,
            private: true,
            members: const ['carol'],
          ),
        );
        try {
          await account.data.rooms
              .watchRoom(room.id)
              .firstWhere((r) => r != null)
              .timeout(const Duration(seconds: 30));

          // 1. Powiadomienie: czysty tekst, tytuł pokoju, akcja domyślna.
          var mark = _bus().length;
          final first = await bobApi.sendMessage(
            id: newRcId(),
            rid: room.id,
            text: 'pierwsza *pogrubiona* :thumbsup:',
          );
          final shown = await _waitBus(
            (e) =>
                e['event'] == 'Notify' && '${e['body']}'.contains('pierwsza'),
            after: mark,
          );
          expect(shown['body'], contains('pierwsza pogrubiona 👍'));
          expect(shown['body'], isNot(contains('*')));
          expect(shown['summary'], contains(roomName));
          expect(shown['actions'], contains('default'));
          expect((shown['hints']! as Map)['category'], 'im.received');
          final id = shown['id']! as int;

          // 2. Zastąpienie: kolejna wiadomość z pokoju podmienia to samo powiadomienie.
          mark = _bus().length;
          await bobApi.sendMessage(id: newRcId(), rid: room.id, text: 'druga');
          final replaced = await _waitBus(
            (e) => e['event'] == 'Notify' && e['body'] == 'bob: druga',
            after: mark,
          );
          expect(replaced['replaces'], id);
          expect(replaced['id'], id);

          // 3. Kliknięcie: przejście do pokoju i pokazanie okna.
          await _gdbus([
            '--dest',
            'org.freedesktop.Notifications',
            '--object-path',
            '/org/freedesktop/Notifications',
            '--method',
            'org.flutchat.TestBus.Invoke',
            '$id',
            'default',
          ]);
          await _until(
            () => opened.isNotEmpty,
            reason: 'brak przejścia po kliknięciu',
          );
          expect(opened.single.rid, room.id);
          expect(opened.single.accountKey, carol.accountKey);
          expect(activated, 1);

          // 4. Usunięcie po przeczytaniu na innym urządzeniu (druga sesja carol).
          mark = _bus().length;
          await bobApi.sendMessage(
            id: newRcId(),
            rid: room.id,
            text: 'w wątku',
            threadId: first.id,
          );
          await bobApi.sendMessage(
            id: newRcId(),
            rid: room.id,
            text: 'trzecia @carol',
          );
          final third = await _waitBus(
            (e) => e['event'] == 'Notify' && '${e['body']}'.contains('trzecia'),
            after: mark,
          );
          // Pokój musi być już nieprzeczytany u carol, zanim przeczyta go drugie urządzenie.
          await account.data.rooms
              .watchRoom(room.id)
              .firstWhere((r) => r?.subscription.alert ?? false)
              .timeout(const Duration(seconds: 20));
          mark = _bus().length;
          await otherDevice.markRead(room.id, includeThreads: true);
          final closed = await _waitBus(
            (e) => e['event'] == 'Close',
            after: mark,
          );
          expect(closed['id'], third['id']);
        } finally {
          await _deleteGroup(base, bob, room.id);
          await center.close();
          await hub.close();
          platform.dispose();
          await account.close();
          await otherDevice.logout();
          await bobApi.logout();
          await DioRestApi(carol).logout();
          bobApi.close();
          otherDevice.close();
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  testWidgets(
    'zasobnik, okno, licznik w doku i zwrócenie uwagi',
    skip: busLog == null,
    (tester) async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          'okno.polozenie': '{"x":120,"y":80,"w":900,"h":650,"max":false}',
          'pulpit.zamykanie_do_zasobnika': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final settings = LocalNotificationSettings(prefs);
        final unread = ValueNotifier(UnreadSummary.none);
        final presence = ValueNotifier<UserPresence?>(UserPresence.online);
        final statuses = <UserPresence>[];
        final mark = _bus().length;
        final shell = (await startDesktopShell(
          prefs: prefs,
          settings: settings,
          unread: unread,
          presence: presence,
          onStatusSelected: statuses.add,
          style: const TrayIconStyle(
            foreground: Color.from(alpha: 1, red: 0.1, green: 0.2, blue: 0.8),
            badgeBackground: Color.from(
              alpha: 1,
              red: 0.93,
              green: 0.05,
              blue: 0.16,
            ),
            badgeForeground: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
            label: TextStyle(),
          ),
        ))!;
        final window = wm.WindowManager.instance.getCurrent()!;

        // Okno: zapamiętane położenie i rozmiar.
        await _until(
          () =>
              window.isVisible &&
              window.bounds.toRect() == const Rect.fromLTWH(120, 80, 900, 650),
          timeout: const Duration(seconds: 5),
          reason: 'położenie nieprzywrócone: ${window.bounds.toRect()}',
        );

        // Zasobnik: ikona zarejestrowana u obserwatora, podpowiedź z licznikiem.
        expect(shell.hasTray, isTrue);
        final registered = await _waitBus(
          (e) => e['event'] == 'RegisterItem',
          after: mark,
        );
        final service = registered['service']! as String;
        unread.value = const UnreadSummary(count: 3, alert: true);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final toolTip = await _gdbus([
          '--dest',
          service,
          '--object-path',
          '/StatusNotifierItem',
          '--method',
          'org.freedesktop.DBus.Properties.Get',
          'org.kde.StatusNotifierItem',
          'ToolTip',
        ]);
        expect(toolTip, contains('Nieprzeczytane: 3'));
        final pixmap = await _gdbus([
          '--dest',
          service,
          '--object-path',
          '/StatusNotifierItem',
          '--method',
          'org.freedesktop.DBus.Properties.Get',
          'org.kde.StatusNotifierItem',
          'IconPixmap',
        ]);
        expect(pixmap.length, greaterThan(1000), reason: 'ikona z pikselami');

        // Menu: pokaż/ukryj, status (podmenu), zakończ.
        final layout = await _gdbus([
          '--dest',
          service,
          '--object-path',
          '/StatusNotifierItem/Menu',
          '--method',
          'com.canonical.dbusmenu.GetLayout',
          '--',
          '0',
          '-1',
          '[]',
        ]);
        for (final label in [
          'Ukryj',
          'Status',
          'Dostępny',
          'Zajęty',
          'Zakończ',
        ]) {
          expect(layout, contains(label));
        }

        // Licznik w doku (Unity LauncherEntry).
        final markBadge = _bus().length;
        final stopBadge = bindBadge(unread, createBadgePresenter());
        final launcher = await _waitBus(
          (e) => e['event'] == 'Launcher',
          after: markBadge,
        );
        expect(
          launcher['uri'],
          'application://io.github.gudaja.flutchat.desktop',
        );
        expect(launcher['props'], {
          'count': 3,
          'count-visible': true,
          'urgent': false,
        });
        stopBadge();

        // Kliknięcie ikony: okno na wierzchu chowa się, drugie kliknięcie je przywraca.
        Future<void> activate() => _gdbus([
          '--dest',
          service,
          '--object-path',
          '/StatusNotifierItem',
          '--method',
          'org.kde.StatusNotifierItem.Activate',
          '0',
          '0',
        ]);
        window.focus();
        await _until(() => window.isFocused, reason: 'okno bez fokusu');
        await activate();
        await _until(() => !window.isVisible, reason: 'okno się nie schowało');
        await activate();
        await _until(() => window.isVisible, reason: 'okno nie wróciło');

        // Zamknięcie z opcją zamykania do zasobnika: okno się chowa, aplikacja działa.
        window.close();
        await _until(
          () => !window.isVisible,
          reason: 'okno nie schowało się do zasobnika',
        );

        // Zwrócenie uwagi na schowane (nieaktywne) okno: wyróżnienie w WM_HINTS.
        // Bez menedżera okien nie da się odebrać fokusu widocznemu oknu, więc sprawdzamy
        // na oknie schowanym do zasobnika.
        final markAttention = _bus().length;
        await shell.drawAttention();
        // Na Wayland GTK 3 pomija wskazówkę pilności, więc wyróżnienie idzie też do doku
        // (pole urgent w LauncherEntry), z ostatnim licznikiem.
        final urgent = await _waitBus(
          (e) => e['event'] == 'Launcher',
          after: markAttention,
        );
        expect(urgent['props'], {
          'count': 3,
          'count-visible': true,
          'urgent': true,
        });
        // GDK zapisuje WM_HINTS schowanego okna dopiero przy pokazaniu. Wskaźnik poza
        // oknem: bez menedżera okien fokus idzie za wskaźnikiem i skasowałby wyróżnienie.
        await Process.run('xdotool', ['mousemove', '1590', '990']);
        window.showInactive();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final hints = await _windowHints();
        expect(
          hints.values.where((h) => h.contains('urgency hint bit is set')),
          isNotEmpty,
          reason: 'WM_HINTS: $hints',
        );
        final markFocus = _bus().length;
        shell.showWindow();
        await _until(() => window.isVisible);
        window.focus();
        // Fokus gasi wyróżnienie w doku (licznik zostaje).
        final calm = await _waitBus(
          (e) => e['event'] == 'Launcher',
          after: markFocus,
        );
        expect(calm['props'], {
          'count': 3,
          'count-visible': true,
          'urgent': false,
        });

        // Przesunięcie zapisuje nowe położenie.
        window.bounds = const Rect.fromLTWH(200, 150, 820, 600).toNative();
        await Future<void>.delayed(const Duration(seconds: 1));
        shell.savePlacement();
        expect(prefs.getString('okno.polozenie'), contains('"w":820.0'));

        shell.dispose();
        settings.dispose();
      });
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

/// WM_HINTS okien aplikacji (id okna X → wynik `xprop`).
Future<Map<String, String>> _windowHints() async {
  final ids = await Process.run('xdotool', ['search', '--class', 'flutchat']);
  return {
    for (final id in (ids.stdout as String).split('\n'))
      if (id.trim().isNotEmpty)
        id.trim():
            (await Process.run('xprop', ['-id', id.trim(), 'WM_HINTS'])).stdout
                as String,
  };
}

Future<void> _deleteGroup(Uri base, Session session, String rid) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(base.resolve('api/v1/groups.delete'));
    request.headers
      ..set('X-Auth-Token', session.authToken)
      ..set('X-User-Id', session.userId)
      ..contentType = ContentType.json;
    request.write(jsonEncode({'roomId': rid}));
    final response = await request.close();
    await response.drain<void>();
  } finally {
    client.close();
  }
}
