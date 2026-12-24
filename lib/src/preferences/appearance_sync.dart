import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Klucz preferencji rozmiaru czcionki (`fontSize`, np. `100%`).
const fontSizePreference = 'fontSize';

/// Rozmiary czcionki do wyboru, jak w kliencie web (procent rozmiaru podstawowego).
const fontScales = [0.875, 1.0, 1.125, 1.25, 1.5];

/// Wartość serwera dla motywu (`themeAppearence`); czarny to lokalny wariant ciemnego.
String themeToServer(AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => 'auto',
  AppThemeMode.light => 'light',
  AppThemeMode.dark || AppThemeMode.black => 'dark',
  AppThemeMode.highContrast => 'high-contrast',
};

/// Motyw z wartości serwera; `dark` zostawia czarny, jeśli był wybrany na tym urządzeniu.
AppThemeMode themeFromServer(String value, AppThemeMode local) =>
    switch (value) {
      'light' => AppThemeMode.light,
      'dark' => local == AppThemeMode.black ? local : AppThemeMode.dark,
      'high-contrast' => AppThemeMode.highContrast,
      _ => AppThemeMode.system,
    };

/// `fontSize` jako skala: procenty z interfejsu web (`112.5%`) albo piksele (`18px`, 16 to
/// 100%); nieznana wartość daje 1.
double fontScaleFromServer(String value) {
  final text = value.trim();
  double? parse(String suffix, double base) => text.endsWith(suffix)
      ? double.tryParse(text.substring(0, text.length - suffix.length))
            ?.let((v) => v / base)
      : null;
  final scale = parse('%', 100) ?? parse('px', 16);
  return scale == null ? 1 : clampFontScale(scale);
}

/// Skala zapisana w formacie interfejsu web, np. `112.5%`.
String fontScaleToServer(double scale) {
  final percent = (scale * 1000).round() / 10;
  return percent == percent.roundToDouble()
      ? '${percent.round()}%'
      : '$percent%';
}

extension<T extends Object> on T {
  R let<R>(R Function(T value) f) => f(this);
}

/// Motyw i rozmiar czcionki zapisane na urządzeniu ([SettingsCubit]) i na serwerze
/// (`themeAppearence`, `fontSize`).
///
/// Dla każdego klucza pamięta ostatnią uzgodnioną wartość serwera i zmianę, której serwer
/// jeszcze nie przyjął. Przy każdej wartości z serwera:
/// - zmiana w toku czeka, dopóki serwer ma tę samą wartość co przy ostatnim uzgodnieniu
///   (wtedy zapis jest ponawiany); gdy serwer w tym czasie zmienił się gdzie indziej,
///   wygrywa serwer;
/// - bez zmiany w toku nowa wartość serwera trafia na urządzenie, a gdy serwer się nie
///   zmienił, a urządzenie tak (np. wybór przed zalogowaniem), urządzenie trafia na serwer.
class AppearanceSync {
  AppearanceSync({
    required this._preferences,
    required this._settings,
    required this._store,
    required this._accountKey,
    Stream<void>? reconnects,
    bool Function()? pushLocalChanges,
  }) : _pushLocalChanges = pushLocalChanges ?? _always {
    _subscription = _preferences.watchPreferences().listen(
      _onServer,
      onError: (Object _) {},
    );
    _reconnects = reconnects?.listen((_) {
      _failed.clear();
      _onServer(_preferences.preferences);
    });
  }

  final PreferencesRepository _preferences;
  final SettingsCubit _settings;
  final SettingsStore _store;
  final String _accountKey;

  /// Fałsz: wartość z urządzenia, której serwer nie zna, nie idzie na serwer, tylko serwer
  /// nadpisuje urządzenie (kilka kont: inne konto zmieniło urządzenie, KS-06). Wybór
  /// użytkownika ([setThemeMode], [setFontScale]) idzie na serwer zawsze.
  final bool Function() _pushLocalChanges;
  static bool _always() => true;
  late final StreamSubscription<UserPreferences> _subscription;
  StreamSubscription<void>? _reconnects;
  final _writing = <String>{};

  /// Klucze, których zapis się nie udał: ponowienie dopiero po połączeniu, a nie przy
  /// każdej wartości z serwera (cofnięcie zmiany po błędzie też jest taką wartością).
  final _failed = <String>{};
  bool _closed = false;

  late final Map<String, _Key> _keys = {
    PreferenceKeys.themeAppearence: _Key(
      local: () => themeToServer(_settings.state.themeMode),
      apply: (value) => _settings.setThemeMode(
        themeFromServer(value, _settings.state.themeMode),
      ),
      byDefault: 'auto',
    ),
    fontSizePreference: _Key(
      local: () => fontScaleToServer(_settings.state.fontScale),
      apply: (value) => _settings.setFontScale(fontScaleFromServer(value)),
      byDefault: '100%',
    ),
  };

  /// Wybór motywu na tym urządzeniu: od razu widoczny, potem zapis na serwer.
  Future<void> setThemeMode(AppThemeMode mode) async {
    await _settings.setThemeMode(mode);
    await _write(PreferenceKeys.themeAppearence, themeToServer(mode));
  }

  Future<void> setFontScale(double scale) async {
    await _settings.setFontScale(scale);
    await _write(fontSizePreference, fontScaleToServer(clampFontScale(scale)));
  }

  /// Czeka na zapisy w toku (do testów).
  @visibleForTesting
  bool get idle => _writing.isEmpty;

  Map<String, Object?> _state() {
    final text = _store.appearanceSync(_accountKey);
    if (text == null) return {};
    try {
      return switch (jsonDecode(text)) {
        final Map<String, Object?> map => map,
        _ => {},
      };
    } on FormatException {
      return {};
    }
  }

  ({String? last, String? pending}) _read(String key) =>
      switch (_state()[key]) {
        final Map<String, Object?> entry => (
          last: entry['last'] as String?,
          pending: entry['pending'] as String?,
        ),
        _ => (last: null, pending: null),
      };

  Future<void> _save(String key, {String? last, String? pending}) {
    final state = _state()..[key] = {'last': last, 'pending': pending};
    return _store.setAppearanceSync(_accountKey, jsonEncode(state));
  }

  void _onServer(UserPreferences preferences) {
    for (final MapEntry(:key, value: spec) in _keys.entries) {
      if (_writing.contains(key)) continue;
      final server = switch (preferences[key]) {
        final String text when text.isNotEmpty => text,
        _ => null,
      };
      unawaited(_resolve(key, spec, server));
    }
  }

  Future<void> _resolve(String key, _Key spec, String? server) async {
    final (:last, :pending) = _read(key);
    final local = spec.local();
    if (pending != null) {
      if (server == pending) {
        await _save(key, last: server);
      } else if (server == last) {
        if (!_failed.contains(key)) await _write(key, pending);
      } else {
        await spec.apply(server ?? spec.byDefault);
        await _save(key, last: server);
      }
      return;
    }
    if (server == last || server == null) {
      final value = server ?? spec.byDefault;
      if (local == value) return;
      // Wybór użytkownika na tym koncie zawsze ma zmianę w toku (wyżej). Inna wartość
      // urządzenia przy serwerze bez zmian od ostatniego uzgodnienia przyszła więc
      // z innego konta (np. drugiego, już wylogowanego): wygrywa serwer, inaczej wartość
      // tamtego konta nadpisałaby wybór zapisany na tym.
      if (!_pushLocalChanges() || server != null) {
        await spec.apply(value);
        if (server != null) await _save(key, last: server);
        return;
      }
      // Serwer bez wartości (konto nigdy jej nie ustawiło): wybór z urządzenia, np. sprzed
      // zalogowania, idzie na serwer.
      await _write(key, local);
      return;
    }
    await spec.apply(server);
    await _save(key, last: server);
  }

  Future<void> _write(String key, String value) async {
    if (_closed) return;
    final (:last, pending: _) = _read(key);
    await _save(key, last: last, pending: value);
    _writing.add(key);
    try {
      await _preferences.updatePreferences({key: value});
      await _save(key, last: value);
      _failed.remove(key);
    } on RcException catch (error) {
      // Zmiana czeka; kolejna wartość z serwera (np. po połączeniu) ponowi zapis.
      _failed.add(key);
      debugPrint('Wygląd na serwer: ${error.runtimeType}');
    } finally {
      _writing.remove(key);
    }
  }

  Future<void> close() async {
    _closed = true;
    await _subscription.cancel();
    await _reconnects?.cancel();
  }
}

final class _Key {
  const _Key({
    required this.local,
    required this.apply,
    required this.byDefault,
  });

  final String Function() local;
  final Future<void> Function(String value) apply;
  final String byDefault;
}
