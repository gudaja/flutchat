import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wpis „uruchamiaj razem z systemem” w systemie (SYS-10) za własnym interfejsem;
/// implementację (`launch_at_startup`) podaje aplikacja, testy podają atrapę.
abstract interface class LaunchAtLoginPort {
  /// Program i argumenty, z którymi system uruchomi aplikację przy kolejnym [enable].
  void setProgram(String executable, List<String> arguments);

  /// Fałsz, gdy system nie przyjął zmiany.
  bool enable();
  bool disable();

  /// Prawdziwy stan w systemie (wpis mógł zmienić użytkownik albo inny program).
  bool get isEnabled;
}

/// Identyfikator wpisu: nazwa pliku `~/.config/autostart/<id>.desktop` na Linuksie
/// i nazwa wartości w kluczu `Run` rejestru Windows.
const autostartId = 'io.github.gudaja.flutchat';

/// Ścieżka wpisu na Linuksie (jak w nativeapi: `$XDG_CONFIG_HOME` albo `~/.config`).
String linuxAutostartPath(Map<String, String> environment) {
  final config = environment['XDG_CONFIG_HOME'];
  final base = config != null && config.isNotEmpty
      ? config
      : '${environment['HOME'] ?? ''}/.config';
  return '$base/autostart/$autostartId.desktop';
}

/// Argument w wpisie autostartu: okno startuje schowane, widać tylko ikonę w zasobniku.
const startInTrayArgument = '--start-in-tray';

/// Plik do uruchomienia przy starcie systemu: przy AppImage plik obrazu (`APPIMAGE`), bo
/// `/proc/self/exe` wskazuje wtedy katalog zamontowany tylko na czas działania, który przy
/// następnym starcie nie istnieje; w zwykłej paczce sam program.
String autostartExecutable(
  Map<String, String> environment,
  String resolvedExecutable,
) {
  final image = environment['APPIMAGE'];
  return image != null && image.isNotEmpty ? image : resolvedExecutable;
}

/// Czy autostart da się ustawić tak, żeby działał: w Flatpaku i Snapie zapis trafiłby do
/// katalogu piaskownicy, którego system przy logowaniu nie czyta (potrzebny portal tła).
bool autostartPossible(Map<String, String> environment) =>
    !environment.containsKey('FLATPAK_ID') && !environment.containsKey('SNAP');

/// Czy plik `.desktop` z `~/.config/autostart` naprawdę uruchomi program: środowiska
/// wyłączają wpis polem `Hidden=true` albo `X-GNOME-Autostart-enabled=false`, a plik zostaje.
bool linuxAutostartEntryActive(String content) {
  var inEntry = false;
  for (final raw in content.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('[')) {
      inEntry = line == '[Desktop Entry]';
      continue;
    }
    if (!inEntry) continue;
    final eq = line.indexOf('=');
    if (eq < 0) continue;
    final key = line.substring(0, eq).trim();
    final value = line.substring(eq + 1).trim().toLowerCase();
    if (key == 'Hidden' && value == 'true') return false;
    if (key == 'X-GNOME-Autostart-enabled' && value == 'false') return false;
  }
  return true;
}

/// Uruchamianie razem z systemem i start w zasobniku (SYS-10), domyślnie wyłączone.
///
/// Stan „włączone” zawsze czytamy z systemu ([LaunchAtLoginPort.isEnabled]), nie z własnej
/// pamięci: użytkownik mógł wyłączyć wpis w ustawieniach systemu. Przy starcie aplikacji
/// włączony wpis jest zapisywany od nowa z bieżącą ścieżką ([refresh]): przeniesiony plik
/// AppImage albo nowa wersja w innym katalogu dalej się uruchomią.
class DesktopStartup extends ChangeNotifier {
  DesktopStartup({
    required this._port,
    required this._prefs,
    required this._executable,
    this.supportsStartArguments = true,
  });

  static const _startInTrayKey = 'pulpit.start_w_zasobniku';

  final LaunchAtLoginPort? _port;
  final SharedPreferences _prefs;
  final String _executable;

  /// Wpis przyjmuje argumenty (Linux, Windows). macOS (SMAppService) uruchamia aplikację
  /// bez argumentów, więc startu w zasobniku tam nie ma.
  final bool supportsStartArguments;

  bool _enabled = false;
  bool _failed = false;

  /// Platforma ma autostart i da się go ustawić.
  bool get supported => _port != null;

  /// Stan w systemie (po [refresh] albo zmianie).
  bool get enabled => _enabled;

  /// Ostatnia zmiana nie przeszła (system odmówił albo czeka na zgodę użytkownika).
  bool get failed => _failed;

  /// Po starcie z systemem okno zostaje schowane, widać tylko ikonę w zasobniku.
  bool get startInTray =>
      supportsStartArguments && (_prefs.getBool(_startInTrayKey) ?? false);

  List<String> get _arguments => [if (startInTray) startInTrayArgument];

  /// Odczyt stanu z systemu; włączony wpis dostaje bieżącą ścieżkę i argumenty.
  Future<void> refresh() async {
    final port = _port;
    if (port == null) return;
    try {
      _enabled = port.isEnabled;
      if (_enabled) {
        port.setProgram(_executable, _arguments);
        port.enable();
      }
    } on Object catch (error) {
      debugPrint('Autostart: odczyt (${error.runtimeType})');
      _enabled = false;
    }
    notifyListeners();
  }

  Future<void> setEnabled({required bool enabled}) async {
    final port = _port;
    if (port == null) return;
    try {
      port.setProgram(_executable, _arguments);
      if (enabled) {
        port.enable();
      } else {
        port.disable();
      }
      _enabled = port.isEnabled;
    } on Object catch (error) {
      debugPrint('Autostart: zmiana (${error.runtimeType})');
    }
    _failed = _enabled != enabled;
    notifyListeners();
  }

  Future<void> setStartInTray({required bool enabled}) async {
    await _prefs.setBool(_startInTrayKey, enabled);
    // Wpis w systemie dostaje nowe argumenty od razu.
    if (_enabled) return setEnabled(enabled: true);
    notifyListeners();
  }
}
