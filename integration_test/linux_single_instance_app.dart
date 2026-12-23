/// Aplikacja do sprawdzenia na żywo okna i zasobnika jako osobnych procesów (Linux):
/// druga kopia pokazuje pierwszą (także schowaną do zasobnika), zamknięcie okna kończy proces
/// i zapisuje położenie. Prowadzi ją `test/helpers/linux_single_instance_check.sh`.
///
/// Zmienne: `F5_APP_LOG` (plik z wierszami stanu), `F5_CLOSE_TO_TRAY=1` (zamykanie do zasobnika).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/desktop/desktop_channel.dart';
import 'package:flutchat/src/desktop/desktop_integration.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _log = File(Platform.environment['F5_APP_LOG'] ?? '/dev/null');

void _write(String line) =>
    _log.writeAsStringSync('$pid $line\n', mode: FileMode.append, flush: true);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(
    'pulpit.zamykanie_do_zasobnika',
    Platform.environment['F5_CLOSE_TO_TRAY'] == '1',
  );
  final settings = LocalNotificationSettings(prefs);
  final badges = UnreadBadges()..set('konto', const UnreadSummary(count: 2));
  // Pusta klatka wystarczy, żeby runner pokazał okno.
  runApp(const SizedBox.expand());
  await WidgetsBinding.instance.endOfFrame;

  final shell = await startDesktopShell(
    prefs: prefs,
    settings: settings,
    unread: badges,
    style: const TrayIconStyle(
      foreground: Color.from(alpha: 1, red: 0.1, green: 0.2, blue: 0.8),
      badgeBackground: Color.from(alpha: 1, red: 0.9, green: 0.1, blue: 0.1),
      badgeForeground: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
      label: TextStyle(),
    ),
    onQuit: () async => _write('quit'),
  );
  // Licznik w doku tworzy własny kanał pulpitu po oknie (jak w aplikacji).
  bindBadge(badges, createBadgePresenter());
  DesktopChannel().activations.listen((_) => _write('activated'));
  _write('started tray=${shell?.hasTray}');
}
