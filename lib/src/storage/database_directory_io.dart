import 'dart:io';

/// Katalog baz kont.
///
/// Domyślnie drift_flutter używa katalogu dokumentów, który na Linuksie i Windows jest
/// widocznym folderem użytkownika. Tam bierzemy katalog danych aplikacji wg konwencji systemu;
/// na Androidzie, iOS i macOS katalog dokumentów należy do aplikacji, więc zostaje domyślny.
Future<Object> Function()? databaseDirectory() {
  final env = Platform.environment;
  final String? base;
  if (Platform.isLinux) {
    final xdg = env['XDG_DATA_HOME'];
    final home = env['HOME'];
    base = xdg != null && xdg.startsWith('/')
        ? xdg
        : home == null
        ? null
        : '$home/.local/share';
  } else if (Platform.isWindows) {
    base = env['APPDATA'];
  } else {
    base = null;
  }
  if (base == null) return null;
  final directory =
      '$base${Platform.pathSeparator}flutchat'
      '${Platform.pathSeparator}bazy';
  return () async => directory;
}
