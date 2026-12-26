import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutchat/src/desktop/autostart_native.dart';
import 'package:flutchat/src/desktop/desktop_channel.dart';
import 'package:flutchat/src/desktop/desktop_ports.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/desktop/native_ports.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/desktop/window_placement.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Size;
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uruchamia okno i zasobnik na Linuksie, Windows i macOS; null na innych platformach albo
/// gdy natywnego okna nie ma. Druga kopia aplikacji (Linux) pokazuje okno.
Future<DesktopShell?> startDesktopShell({
  required SharedPreferences prefs,
  required LocalNotificationSettings settings,
  required ValueListenable<UnreadSummary> unread,
  required TrayIconStyle style,
  NotificationTexts? texts,
  ValueListenable<UserPresence?>? presence,
  ValueListenable<List<UserPresence>>? statuses,
  void Function(UserPresence presence)? onStatusSelected,
  Future<void> Function()? onQuit,
  Size minimumSize = Size.zero,
  bool startHidden = false,
  VoidCallback? onTrayNotice,
}) async {
  if (!desktopShellSupported) return null;
  final window = NativeShellWindow.current();
  if (window == null) return null;
  final channel = DesktopChannel();
  final shell =
      DesktopShell(
          window: window,
          tray: NativeShellTray(channel),
          attention: NativeShellAttention(channel),
          placements: WindowPlacementStore(prefs),
          closeToTray: settings.closeToTray,
          unread: unread,
          style: style,
          trayAvailable: channel.trayAvailable,
          texts: texts,
          presence: presence,
          statuses: statuses,
          onStatusSelected: onStatusSelected,
          onQuit: onQuit,
          minimumSize: minimumSize,
          startHidden: startHidden,
          // Pierwsze schowanie do zasobnika: jedno powiadomienie, że aplikacja działa dalej.
          onClosedToTray: () {
            if (settings.takeTrayNotice()) onTrayNotice?.call();
          },
        )
        ..startup = DesktopStartup(
          port: NativeLaunchAtLogin.create(),
          prefs: prefs,
          executable: autostartExecutable(
            Platform.environment,
            Platform.resolvedExecutable,
          ),
          supportsStartArguments: defaultTargetPlatform != TargetPlatform.macOS,
        );
  unawaited(shell.startup!.refresh());
  channel.activations.listen((_) => shell.showWindow());
  await shell.start();
  return shell;
}
