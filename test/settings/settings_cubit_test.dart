import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SettingsStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'motyw': 'dark', 'jezyk': 'en'});
    store = SettingsStore(await SharedPreferences.getInstance());
  });

  test('stan początkowy jest gotowy od razu, bez czekania', () {
    final cubit = SettingsCubit(store);

    expect(cubit.state.themeMode, AppThemeMode.dark);
    expect(cubit.state.languageCode, 'en');
  });

  test('zmiany trafiają do stanu i magazynu', () async {
    final cubit = SettingsCubit(store);

    await cubit.setThemeMode(AppThemeMode.highContrast);
    await cubit.setLanguage(null);
    await cubit.rememberServer(Uri.parse('https://chat.example.com'));
    await cubit.rememberAccount('u1@https://chat.example.com');

    final expected = AppSettings(
      themeMode: AppThemeMode.highContrast,
      lastServer: Uri.parse('https://chat.example.com'),
      lastAccount: 'u1@https://chat.example.com',
    );
    expect(cubit.state, expected);
    expect(store.read(), expected);
  });

  test('nieobsługiwany język oznacza język systemu', () async {
    final cubit = SettingsCubit(store);

    await cubit.setLanguage('de');

    expect(cubit.state.languageCode, isNull);
  });
}
