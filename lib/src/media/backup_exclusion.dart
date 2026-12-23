import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kanał do runnerów iOS (`ios/Runner/AppDelegate.swift`) i macOS
/// (`macos/Runner/MainFlutterWindow.swift`).
const backupChannel = MethodChannel('flutchat/backup');

/// iOS i macOS: wyklucza katalog [path] razem z zawartością z kopii zapasowej (iCloud, kopia
/// w Finderze, Time Machine) przez `URLResourceValues.isExcludedFromBackup` w runnerze.
/// Na Androidzie kopia systemu jest wyłączona w manifeście, a Linux i Windows takiego znacznika
/// nie mają: tam nic. Błąd (np. runner bez kanału) tylko w logu.
Future<void> excludeFromBackup(String path, {bool? apple}) async {
  if (!(apple ?? (Platform.isIOS || Platform.isMacOS))) return;
  try {
    await backupChannel.invokeMethod<void>('exclude', {'path': path});
  } on Object catch (error) {
    debugPrint('Wykluczenie z kopii zapasowej: ${error.runtimeType}');
  }
}
