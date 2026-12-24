import 'dart:ui';

import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Okno i zasobnik; poza komputerem nie ma ich (null).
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
}) async => null;
