import 'dart:convert';

import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SettingsStore> storeWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SettingsStore(await SharedPreferences.getInstance());
  }

  test('bez zapisanych wartości daje ustawienia domyślne', () async {
    final store = await storeWith({});

    expect(store.read(), const AppSettings());
  });

  test('zapisuje i odczytuje wszystkie ustawienia', () async {
    final store = await storeWith({});
    final settings = AppSettings(
      themeMode: AppThemeMode.black,
      languageCode: 'en',
      lastServer: Uri.parse('https://chat.example.com/rc'),
      lastAccount: 'u1@https://chat.example.com/rc',
    );

    await store.write(settings);

    expect(store.read(), settings);
    expect(
      SettingsStore(await SharedPreferences.getInstance()).read(),
      settings,
    );
  });

  test('wartość null usuwa wpis', () async {
    final store = await storeWith({});
    await store.write(
      AppSettings(languageCode: 'pl', lastServer: Uri.parse('https://a.pl')),
    );

    await store.write(const AppSettings());

    expect(store.read(), const AppSettings());
  });

  test('nieznane i uszkodzone wartości zastępuje domyślnymi', () async {
    final store = await storeWith({
      'motyw': 'fioletowy',
      'jezyk': 'xx',
      'ostatni_serwer': 'nie adres',
      'ostatnie_konto': 42,
    });

    expect(store.read(), const AppSettings());
  });

  test('każdy tryb motywu przetrwa zapis', () async {
    final store = await storeWith({});
    for (final mode in AppThemeMode.values) {
      await store.write(AppSettings(themeMode: mode));
      expect(store.read().themeMode, mode);
    }
  });

  group('wiele kont (KS-06, THM-04)', () {
    test('kolejność, wyciszenie i motywy serwerów przetrwają zapis', () async {
      final store = await storeWith({});
      const settings = AppSettings(
        accountOrder: ['b@https://b.pl', 'a@https://a.pl'],
        mutedAccounts: {'a@https://a.pl'},
        serverThemes: {
          'https://a.pl': AppThemeMode.dark,
          'http://127.0.0.1:3000/rc z odstępem': AppThemeMode.highContrast,
        },
      );

      await store.write(settings);

      expect(
        SettingsStore(await SharedPreferences.getInstance()).read(),
        settings,
      );
    });

    test('uszkodzone wpisy motywów serwerów są pomijane', () async {
      final store = await storeWith({
        'motywy_serwerow': [
          'fioletowy https://a.pl',
          'dark',
          'light https://b.pl',
        ],
        'kolejnosc_kont': 'nie lista',
      });

      expect(store.read().serverThemes, {'https://b.pl': AppThemeMode.light});
      expect(store.read().accountOrder, isEmpty);
    });

    test('motyw serwera ma pierwszeństwo przed globalnym', () {
      const settings = AppSettings(
        themeMode: AppThemeMode.light,
        serverThemes: {'https://a.pl/rc': AppThemeMode.black},
      );

      expect(
        settings.themeFor(Uri.parse('https://a.pl/rc/')),
        AppThemeMode.black,
      );
      expect(settings.themeFor(Uri.parse('https://b.pl')), AppThemeMode.light);
      expect(settings.themeFor(null), AppThemeMode.light);
    });

    test('ostatni adres konta', () async {
      final store = await storeWith({});

      await store.setLastLocation('a@https://a.pl', '/pokoj/r1');
      expect(store.lastLocation('a@https://a.pl'), '/pokoj/r1');
      expect(store.lastLocation('b@https://a.pl'), isNull);

      await store.setLastLocation('a@https://a.pl', null);
      expect(store.lastLocation('a@https://a.pl'), isNull);
    });

    test('zamknięte ostrzeżenie o wersji serwera (KS-12)', () async {
      final store = await storeWith({});
      expect(store.supportNotice('https://a.pl'), isNull);
      await store.setSupportNotice('https://a.pl', 'ending 2027-06-20T08:00Z');
      expect(
        SettingsStore(await SharedPreferences.getInstance())
            .supportNotice('https://a.pl'),
        'ending 2027-06-20T08:00Z',
      );
      expect(store.supportNotice('https://b.pl'), isNull);
    });
  });

  group('motywy własne (THM-03)', () {
    const dark = RcCustomTheme(
      id: 'w1',
      name: 'Nocny',
      base: 'dark',
      colors: {'surface-room': Color(0xFF101820)},
    );
    const light = RcCustomTheme(id: 'w2', name: 'Jasny 2', base: 'light');

    test('lista i wybór przetrwają zapis', () async {
      final store = await storeWith({});
      const settings = AppSettings(
        customThemes: [dark, light],
        customTheme: 'w1',
      );
      await store.write(settings);
      final read = SettingsStore(await SharedPreferences.getInstance()).read();
      expect(read, settings);
      expect(read.activeCustomTheme, dark);
    });

    test('uszkodzone wpisy i powtórzone id są pomijane', () async {
      final store = await storeWith({
        'motywy_wlasne': [
          'nie json',
          '{"id": "x"}',
          '{"format": "flutchat-theme", "version": 1, "name": "Bez id"}',
          jsonEncode({
            'id': 'a',
            'format': 'flutchat-theme',
            'version': 1,
            'name': 'A',
            'colors': {'nieznany': '#000000'},
          }),
          '{"id": "b", "format": "flutchat-theme", "version": 1, "name": "B"}',
          '{"id": "b", "format": "flutchat-theme", "version": 1, "name": "B2"}',
        ],
        'motyw_wlasny': 'zniknal',
      });
      final read = store.read();
      expect(read.customThemes.map((t) => t.name), ['B']);
      expect(read.activeCustomTheme, isNull);
    });

    test('motyw serwera ma pierwszeństwo przed własnym', () {
      const settings = AppSettings(
        customThemes: [dark],
        customTheme: 'w1',
        serverThemes: {'https://a.pl': AppThemeMode.light},
      );
      expect(settings.customThemeFor(Uri.parse('https://a.pl')), isNull);
      expect(settings.customThemeFor(Uri.parse('https://b.pl')), dark);
      expect(settings.customThemeFor(null), dark);
    });
  });

  group('pobieranie multimediów (MED-11)', () {
    test('domyślnie zawsze i bez limitu', () async {
      final store = await storeWith({});

      expect(store.read().mediaAutoDownload, const MediaAutoDownloadSettings());
      expect(store.read().mediaAutoDownload.mode, MediaAutoDownloadMode.always);
      expect(store.read().mediaAutoDownload.maxBytes, isNull);
    });

    test('tryb i limit przetrwają zapis, brak limitu usuwa wpis', () async {
      final store = await storeWith({});
      for (final mode in MediaAutoDownloadMode.values) {
        final media = MediaAutoDownloadSettings(mode: mode, maxBytes: 5 << 20);
        await store.write(AppSettings(mediaAutoDownload: media));
        expect(
          SettingsStore(await SharedPreferences.getInstance()).read(),
          AppSettings(mediaAutoDownload: media),
        );
      }

      await store.write(const AppSettings());

      expect(store.read(), const AppSettings());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.get('media_limit'), isNull);
    });

    test('nieznane i uszkodzone wartości dają domyślne', () async {
      final store = await storeWith({
        'media_automatycznie': 'czasem',
        'media_limit': -5,
      });
      expect(store.read().mediaAutoDownload, const MediaAutoDownloadSettings());

      final other = await storeWith({'media_limit': 'duzo'});
      expect(other.read().mediaAutoDownload, const MediaAutoDownloadSettings());
    });
  });
}
