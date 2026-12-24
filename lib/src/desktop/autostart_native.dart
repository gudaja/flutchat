import 'dart:io';

import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

/// [LaunchAtLoginPort] na `launch_at_startup` (nativeapi `LaunchAtLogin`): Linux plik
/// `.desktop` w `$XDG_CONFIG_HOME/autostart`, Windows klucz `Run` z `StartupApproved`
/// (wyłączenie w Menedżerze zadań), macOS 13+ `SMAppService`.
final class NativeLaunchAtLogin implements LaunchAtLoginPort {
  NativeLaunchAtLogin._(this._native);

  /// Null, gdy platforma albo paczka (Flatpak, Snap) autostartu nie ma.
  static NativeLaunchAtLogin? create() {
    if (kIsWeb || !autostartPossible(Platform.environment)) return null;
    try {
      if (!LaunchAtLogin.isSupported()) return null;
      final native = LaunchAtLogin.createWithIdAndDisplayName(
        autostartId,
        'flutchat',
      );
      return native == null ? null : NativeLaunchAtLogin._(native);
    } on Object catch (error) {
      debugPrint('Autostart: brak (${error.runtimeType})');
      return null;
    }
  }

  final LaunchAtLogin _native;

  @override
  void setProgram(String executable, List<String> arguments) =>
      _native.setProgram(executable, arguments);

  @override
  bool enable() => _native.enable();

  @override
  bool disable() => _native.disable();

  @override
  bool get isEnabled {
    if (!_native.isEnabled) return false;
    if (!Platform.isLinux) return true;
    // nativeapi sprawdza tylko, czy plik jest; środowisko mogło go wyłączyć polem.
    final file = File(linuxAutostartPath(Platform.environment));
    try {
      return linuxAutostartEntryActive(file.readAsStringSync());
    } on FileSystemException {
      return false;
    }
  }
}
