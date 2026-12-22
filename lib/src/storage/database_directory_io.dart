import 'dart:io';

/// Katalog baz kont dla bieżącego systemu.
Future<Object> Function()? databaseDirectory() {
  final directory = databaseDirectoryFor(
    linux: Platform.isLinux,
    windows: Platform.isWindows,
    environment: Platform.environment,
    separator: Platform.pathSeparator,
  );
  return directory == null ? null : () async => directory;
}

/// Domyślnie drift_flutter używa katalogu dokumentów, który na Linuksie i Windows jest
/// widocznym folderem użytkownika. Tam bierzemy katalog danych aplikacji według konwencji
/// systemu; na Androidzie, iOS i macOS katalog dokumentów należy do aplikacji (null: domyślny).
String? databaseDirectoryFor({
  required bool linux,
  required bool windows,
  required Map<String, String> environment,
  required String separator,
}) {
  String? base;
  if (linux) {
    final xdg = environment['XDG_DATA_HOME'];
    final home = environment['HOME'];
    // Specyfikacja XDG każe pominąć ścieżkę względną.
    if (xdg != null && xdg.startsWith('/')) {
      base = xdg;
    } else if (home != null && home.isNotEmpty) {
      base = '$home/.local/share';
    }
  } else if (windows) {
    base = environment['APPDATA'];
  }
  if (base == null || base.isEmpty) return null;
  return '$base${separator}flutchat${separator}bazy';
}
