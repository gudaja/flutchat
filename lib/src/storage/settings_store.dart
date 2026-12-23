import 'dart:convert';

import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wygląd wybrany przez użytkownika.
enum AppThemeMode { system, light, dark, highContrast, black }

/// Skala czcionki w dozwolonym zakresie 0,75–2.
double clampFontScale(double scale) =>
    scale.isFinite ? scale.clamp(0.75, 2).toDouble() : 1;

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
    this.fontScale = 1,
    this.accountOrder = const [],
    this.mutedAccounts = const {},
    this.serverThemes = const {},
    this.customThemes = const [],
    this.customTheme,
    this.mediaAutoDownload = const MediaAutoDownloadSettings(),
  });

  final AppThemeMode themeMode;

  /// Motywy własne (THM-03): na urządzeniu, wspólne dla wszystkich kont.
  final List<RcCustomTheme> customThemes;

  /// Wybrany motyw własny (id z [customThemes]); null albo nieznany: [themeMode].
  final String? customTheme;

  /// Pobieranie multimediów z wiadomości bez dotknięcia (MED-11).
  final MediaAutoDownloadSettings mediaAutoDownload;

  /// Wybrany motyw własny, jeśli istnieje.
  RcCustomTheme? get activeCustomTheme {
    for (final theme in customThemes) {
      if (theme.id == customTheme) return theme;
    }
    return null;
  }

  /// Motyw własny ekranu dla serwera [baseUrl]: motyw wybrany dla serwera (THM-04) ma
  /// pierwszeństwo, więc wtedy null.
  RcCustomTheme? customThemeFor(Uri? baseUrl) =>
      baseUrl != null && serverThemes.containsKey(serverThemeKey(baseUrl))
      ? null
      : activeCustomTheme;

  /// Rozmiar czcionki i całego interfejsu (preferencja `fontSize`): 1 to 100%.
  final double fontScale;
  final String? languageCode;

  /// Adres ostatnio sprawdzonego serwera.
  final Uri? lastServer;

  /// Klucz konta (`Session.accountKey`) ostatnio używanego konta.
  final String? lastAccount;

  /// Kolejność kont na pasku serwerów (klucze kont).
  final List<String> accountOrder;

  /// Konta z wyciszonymi powiadomieniami (klucze kont).
  final Set<String> mutedAccounts;

  /// Motyw wybrany dla serwera (THM-04): klucz to [serverThemeKey] adresu serwera.
  final Map<String, AppThemeMode> serverThemes;

  /// Motyw ekranu dla serwera [baseUrl]: wybrany dla niego albo globalny.
  AppThemeMode themeFor(Uri? baseUrl) =>
      (baseUrl == null ? null : serverThemes[serverThemeKey(baseUrl)]) ??
      themeMode;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    String? Function()? languageCode,
    Uri? Function()? lastServer,
    String? Function()? lastAccount,
    double? fontScale,
    List<String>? accountOrder,
    Set<String>? mutedAccounts,
    Map<String, AppThemeMode>? serverThemes,
    List<RcCustomTheme>? customThemes,
    String? Function()? customTheme,
    MediaAutoDownloadSettings? mediaAutoDownload,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    languageCode: languageCode == null ? this.languageCode : languageCode(),
    lastServer: lastServer == null ? this.lastServer : lastServer(),
    lastAccount: lastAccount == null ? this.lastAccount : lastAccount(),
    fontScale: fontScale ?? this.fontScale,
    accountOrder: accountOrder ?? this.accountOrder,
    mutedAccounts: mutedAccounts ?? this.mutedAccounts,
    serverThemes: serverThemes ?? this.serverThemes,
    customThemes: customThemes ?? this.customThemes,
    customTheme: customTheme == null ? this.customTheme : customTheme(),
    mediaAutoDownload: mediaAutoDownload ?? this.mediaAutoDownload,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.languageCode == languageCode &&
      other.lastServer == lastServer &&
      other.lastAccount == lastAccount &&
      other.fontScale == fontScale &&
      listEquals(other.accountOrder, accountOrder) &&
      setEquals(other.mutedAccounts, mutedAccounts) &&
      mapEquals(other.serverThemes, serverThemes) &&
      listEquals(other.customThemes, customThemes) &&
      other.customTheme == customTheme &&
      other.mediaAutoDownload == mediaAutoDownload;

  @override
  int get hashCode => Object.hash(
    themeMode,
    languageCode,
    lastServer,
    lastAccount,
    fontScale,
    Object.hashAll(accountOrder),
    Object.hashAllUnordered(mutedAccounts),
    Object.hashAllUnordered(serverThemes.entries.map((e) => (e.key, e.value))),
    Object.hashAll(customThemes),
    customTheme,
    mediaAutoDownload,
  );

  @override
  String toString() =>
      'AppSettings($themeMode, $languageCode, $lastServer, $lastAccount, '
      '$fontScale, order: ${accountOrder.length}, muted: ${mutedAccounts.length}, '
      'serverThemes: $serverThemes, custom: ${customThemes.length} $customTheme, '
      '$mediaAutoDownload)';
}

/// Klucz serwera dla motywu (WYG-24): adres bez końcowego `/`.
String serverThemeKey(Uri baseUrl) {
  final text = baseUrl.toString();
  return text.endsWith('/') ? text.substring(0, text.length - 1) : text;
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
  static const _fontScaleKey = 'rozmiar_czcionki';
  static const _appearanceSyncKey = 'wyglad_z_serwerem.';
  static const _orderKey = 'kolejnosc_kont';
  static const _mutedKey = 'wyciszone_konta';
  static const _serverThemesKey = 'motywy_serwerow';
  static const _lastLocationKey = 'ostatni_adres.';
  static const _supportNoticeKey = 'ostrzezenie_wersji.';
  static const _customThemesKey = 'motywy_wlasne';
  static const _customThemeKey = 'motyw_wlasny';
  static const _mediaModeKey = 'media_automatycznie';
  static const _mediaLimitKey = 'media_limit';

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
      fontScale: switch (_prefs.get(_fontScaleKey)) {
        final double scale => clampFontScale(scale),
        _ => 1,
      },
      accountOrder: _strings(_orderKey),
      mutedAccounts: _strings(_mutedKey).toSet(),
      serverThemes: {
        for (final entry in _strings(_serverThemesKey))
          if (_serverTheme(entry) case (final key, final mode)) key: mode,
      },
      customThemes: List.unmodifiable(_customThemes()),
      customTheme: _string(_customThemeKey),
      mediaAutoDownload: MediaAutoDownloadSettings(
        mode:
            MediaAutoDownloadMode.values.asNameMap()[_string(_mediaModeKey)] ??
            MediaAutoDownloadMode.always,
        maxBytes: switch (_prefs.get(_mediaLimitKey)) {
          final int bytes when bytes > 0 => bytes,
          _ => null,
        },
      ),
    );
  }

  /// Motywy własne: każdy wpis to plik motywu z polem `id`. Uszkodzone wpisy i powtórzone
  /// id są pomijane, bo zapis wraca z tego samego formatu co import.
  List<RcCustomTheme> _customThemes() {
    final out = <RcCustomTheme>[];
    for (final entry in _strings(_customThemesKey)) {
      try {
        final json = jsonDecode(entry);
        final id = json is Map<String, Object?> ? json['id'] : null;
        if (id is! String || id.isEmpty || out.any((t) => t.id == id)) {
          continue;
        }
        out.add(RcCustomTheme.fromJson(json, id: id));
      } on FormatException {
        continue;
      } on RcThemeFileException {
        continue;
      }
    }
    return out;
  }

  /// Wpis `<tryb> <adres>`; adres jest na końcu, bo może zawierać dowolne znaki.
  static (String, AppThemeMode)? _serverTheme(String entry) {
    final space = entry.indexOf(' ');
    if (space <= 0) return null;
    final mode = AppThemeMode.values.asNameMap()[entry.substring(0, space)];
    final key = entry.substring(space + 1);
    return mode == null || key.isEmpty ? null : (key, mode);
  }

  Future<void> write(AppSettings settings) async {
    await Future.wait([
      _prefs.setString(_themeKey, settings.themeMode.name),
      _set(_languageKey, settings.languageCode),
      _set(_serverKey, settings.lastServer?.toString()),
      _set(_accountKey, settings.lastAccount),
      _prefs.setDouble(_fontScaleKey, settings.fontScale),
      _setList(_orderKey, settings.accountOrder),
      _setList(_mutedKey, settings.mutedAccounts.toList()..sort()),
      _setList(
        _serverThemesKey,
        [
          for (final MapEntry(:key, :value) in settings.serverThemes.entries)
            '${value.name} $key',
        ]..sort(),
      ),
      _setList(_customThemesKey, [
        for (final theme in settings.customThemes)
          jsonEncode({'id': theme.id, ...theme.toJson()}),
      ]),
      _set(_customThemeKey, settings.customTheme),
      _prefs.setString(_mediaModeKey, settings.mediaAutoDownload.mode.name),
      switch (settings.mediaAutoDownload.maxBytes) {
        final bytes? => _prefs.setInt(_mediaLimitKey, bytes),
        null => _prefs.remove(_mediaLimitKey),
      },
    ]);
  }

  /// Ostatni adres w aplikacji konta [accountKey] (powrót po przełączeniu konta).
  String? lastLocation(String accountKey) =>
      _string('$_lastLocationKey$accountKey');

  Future<void> setLastLocation(String accountKey, String? location) =>
      _set('$_lastLocationKey$accountKey', location);

  /// Stan synchronizacji wyglądu konta z serwerem (JSON, `AppearanceSync`).
  String? appearanceSync(String accountKey) =>
      _string('$_appearanceSyncKey$accountKey');

  Future<void> setAppearanceSync(String accountKey, String value) =>
      _prefs.setString('$_appearanceSyncKey$accountKey', value);

  /// Zamknięte ostrzeżenie o wersji serwera [server] (KS-12): `<stan> <czas ISO>`.
  String? supportNotice(String server) => _string('$_supportNoticeKey$server');

  Future<void> setSupportNotice(String server, String value) =>
      _prefs.setString('$_supportNoticeKey$server', value);

  // Inny typ pod kluczem (np. po ręcznej edycji pliku) traktujemy jak brak wartości.
  String? _string(String key) => switch (_prefs.get(key)) {
    final String value => value,
    _ => null,
  };

  List<String> _strings(String key) => switch (_prefs.get(key)) {
    final List<Object?> values => [
      for (final value in values)
        if (value is String) value,
    ],
    _ => const [],
  };

  Future<bool> _setList(String key, List<String> values) =>
      values.isEmpty ? _prefs.remove(key) : _prefs.setStringList(key, values);

  Future<bool> _set(String key, String? value) =>
      value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}
