import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';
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

  test('konta: kolejność, wyciszenie, motyw serwera i zapomnienie', () async {
    final cubit = SettingsCubit(store);
    final server = Uri.parse('https://chat.example.com');

    await cubit.rememberAccountOrder(['b', 'a']);
    await cubit.setAccountMuted('a', muted: true);
    await cubit.setServerTheme(server, AppThemeMode.light);
    expect(cubit.state.themeFor(server), AppThemeMode.light);
    expect(store.read().mutedAccounts, {'a'});

    await cubit.setServerTheme(server, null);
    expect(cubit.state.themeFor(server), AppThemeMode.dark, reason: 'globalny');
    await cubit.forgetAccount('a');
    expect(cubit.state.accountOrder, ['b']);
    expect(cubit.state.mutedAccounts, isEmpty);
    expect(store.read(), cubit.state);
  });

  test('motywy własne: zapis, zamiana, wybór i usunięcie wybranego', () async {
    final cubit = SettingsCubit(store);
    const a = RcCustomTheme(id: 'a', name: 'A', base: 'light');
    const b = RcCustomTheme(id: 'b', name: 'B', base: 'dark');
    await cubit.saveCustomTheme(a);
    await cubit.saveCustomTheme(b);
    await cubit.saveCustomTheme(a.copyWith(name: 'A2'));
    expect(cubit.state.customThemes.map((t) => t.name), ['A2', 'B']);
    await cubit.selectCustomTheme('b');
    expect(cubit.state.activeCustomTheme, b);
    expect(store.read().customTheme, 'b');
    await cubit.deleteCustomTheme('a');
    expect(cubit.state.customTheme, 'b');
    await cubit.deleteCustomTheme('b');
    expect(cubit.state.customTheme, isNull);
    expect(cubit.state.customThemes, isEmpty);
    expect(store.read(), cubit.state);
    // Motyw wbudowany zostaje, jak był.
    expect(cubit.state.themeMode, AppThemeMode.dark);
  });

  test('pobieranie multimediów: stan i magazyn (MED-11)', () async {
    final cubit = SettingsCubit(store);
    const media = MediaAutoDownloadSettings(
      mode: MediaAutoDownloadMode.unmetered,
      maxBytes: 20 << 20,
    );

    await cubit.setMediaAutoDownload(media);

    expect(cubit.state.mediaAutoDownload, media);
    expect(store.read().mediaAutoDownload, media);
  });
}
