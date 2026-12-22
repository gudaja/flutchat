import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
