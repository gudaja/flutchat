import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wygląd wybrany przez użytkownika.
enum AppThemeMode { system, light, dark, highContrast, black }

/// Języki interfejsu. Null w [AppSettings.languageCode] oznacza język systemu.
const supportedLanguageCodes = {'pl', 'en'};

/// Ustawienia przechowywane lokalnie na urządzeniu.
@immutable
final class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.languageCode,
    this.lastServer,
    this.lastAccount,
  });

  final AppThemeMode themeMode;
  final String? languageCode;

  /// Adres ostatnio sprawdzonego serwera.
  final Uri? lastServer;

  /// Klucz konta (`Session.accountKey`) ostatnio używanego konta.
  final String? lastAccount;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    String? Function()? languageCode,
    Uri? Function()? lastServer,
    String? Function()? lastAccount,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    languageCode: languageCode == null ? this.languageCode : languageCode(),
    lastServer: lastServer == null ? this.lastServer : lastServer(),
    lastAccount: lastAccount == null ? this.lastAccount : lastAccount(),
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.languageCode == languageCode &&
      other.lastServer == lastServer &&
      other.lastAccount == lastAccount;

  @override
  int get hashCode =>
      Object.hash(themeMode, languageCode, lastServer, lastAccount);

  @override
  String toString() =>
      'AppSettings($themeMode, $languageCode, $lastServer, $lastAccount)';
}

/// Ustawienia w `shared_preferences`.
///
/// Odczyt jest synchroniczny: [SharedPreferences.getInstance] wczytuje wszystko przed startem
/// interfejsu, dzięki czemu pierwsza klatka ma już właściwy motyw i język.
final class SettingsStore {
  SettingsStore(this._prefs);

  static const _themeKey = 'motyw';
  static const _languageKey = 'jezyk';
  static const _serverKey = 'ostatni_serwer';
  static const _accountKey = 'ostatnie_konto';

  final SharedPreferences _prefs;

  /// Bieżące ustawienia. Nieznane albo uszkodzone wartości dają ustawienia domyślne.
  AppSettings read() {
    final theme = _string(_themeKey);
    final language = _string(_languageKey);
    final server = _string(_serverKey);
    final serverUri = server == null ? null : Uri.tryParse(server);
    return AppSettings(
      themeMode: AppThemeMode.values.asNameMap()[theme] ?? AppThemeMode.system,
      languageCode: supportedLanguageCodes.contains(language) ? language : null,
      lastServer: serverUri != null && serverUri.hasAuthority
          ? serverUri
          : null,
      lastAccount: _string(_accountKey),
    );
  }

  Future<void> write(AppSettings settings) async {
    await Future.wait([
      _prefs.setString(_themeKey, settings.themeMode.name),
      _set(_languageKey, settings.languageCode),
      _set(_serverKey, settings.lastServer?.toString()),
      _set(_accountKey, settings.lastAccount),
    ]);
  }

  // Inny typ pod kluczem (np. po ręcznej edycji pliku) traktujemy jak brak wartości.
  String? _string(String key) => switch (_prefs.get(key)) {
    final String value => value,
    _ => null,
  };

  Future<bool> _set(String key, String? value) =>
      value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}
