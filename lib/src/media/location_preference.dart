import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ustawienie tego urządzenia „Usuwaj położenie ze zdjęć i filmów” (domyślnie włączone).
/// Kolejka wysyłek czyta je tuż przed przygotowaniem każdego pliku, więc zmiana działa od
/// następnego pliku.
class StripLocationPreference extends ValueNotifier<bool> {
  StripLocationPreference({Future<SharedPreferences> Function()? open})
    : _open = open ?? SharedPreferences.getInstance,
      super(true);

  /// Wspólne dla całej aplikacji (wszystkich kont), jak inne ustawienia urządzenia.
  static final instance = StripLocationPreference();

  /// Klucz w preferencjach aplikacji.
  static const key = 'usuwaj_polozenie_multimediow';

  final Future<SharedPreferences> Function() _open;
  Future<void>? _loading;
  bool _loaded = false;

  /// Bieżąca wartość z pamięci urządzenia. Gdy pamięć nie odpowiada (kanał wtyczki bez
  /// obsługi), po chwili zostaje wartość domyślna: włączone, czyli bezpieczniej.
  Future<bool> read() async {
    await (_loading ??= _load()).timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
    return value;
  }

  Future<void> _load() async {
    try {
      final prefs = await _open();
      final stored = prefs.getBool(key);
      if (!_loaded) value = stored ?? true;
    } on Object {
      // Bez dostępu do preferencji zostaje bezpieczna wartość domyślna.
    }
    _loaded = true;
  }

  /// Zapomina wczytaną wartość (testy: każdy zaczyna od pamięci urządzenia).
  @visibleForTesting
  void forget() {
    _loading = null;
    _loaded = false;
    value = true;
  }

  /// Zmienia ustawienie (widać od razu, zapis w tle).
  Future<void> set({required bool enabled}) async {
    _loaded = true;
    value = enabled;
    final prefs = await _open();
    await prefs.setBool(key, enabled);
  }
}
