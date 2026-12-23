import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ustawienia lokalne: stan to zawsze to, co zapisano w [SettingsStore].
class SettingsCubit extends Cubit<AppSettings> {
  /// Stan początkowy czyta synchronicznie, więc jest gotowy przed pierwszą klatką.
  SettingsCubit(this._store) : super(_store.read());

  final SettingsStore _store;

  Future<void> setThemeMode(AppThemeMode mode) =>
      _update(state.copyWith(themeMode: mode));

  Future<void> setFontScale(double scale) =>
      _update(state.copyWith(fontScale: clampFontScale(scale)));

  /// Null: język systemu.
  Future<void> setLanguage(String? languageCode) => _update(
    state.copyWith(
      languageCode: () =>
          supportedLanguageCodes.contains(languageCode) ? languageCode : null,
    ),
  );

  Future<void> rememberServer(Uri server) =>
      _update(state.copyWith(lastServer: () => server));

  Future<void> rememberAccount(String? accountKey) =>
      _update(state.copyWith(lastAccount: () => accountKey));

  /// Kolejność kont na pasku serwerów.
  Future<void> rememberAccountOrder(List<String> order) =>
      _update(state.copyWith(accountOrder: List.unmodifiable(order)));

  /// Wyciszenie powiadomień konta (wszystkich jego pokoi).
  Future<void> setAccountMuted(String accountKey, {required bool muted}) =>
      _update(
        state.copyWith(
          mutedAccounts: Set.unmodifiable(
            muted
                ? {...state.mutedAccounts, accountKey}
                : state.mutedAccounts.difference({accountKey}),
          ),
        ),
      );

  /// Motyw dla serwera [baseUrl] (THM-04); null: jak globalnie.
  Future<void> setServerTheme(Uri baseUrl, AppThemeMode? mode) {
    final key = serverThemeKey(baseUrl);
    final next = {...state.serverThemes}..remove(key);
    if (mode != null) next[key] = mode;
    return _update(state.copyWith(serverThemes: Map.unmodifiable(next)));
  }

  /// Zapisuje motyw własny (nowy na końcu listy, istniejący w miejscu poprzedniego).
  Future<void> saveCustomTheme(RcCustomTheme theme) {
    final themes = [...state.customThemes];
    final i = themes.indexWhere((t) => t.id == theme.id);
    if (i < 0) {
      themes.add(theme);
    } else {
      themes[i] = theme;
    }
    return _update(state.copyWith(customThemes: List.unmodifiable(themes)));
  }

  /// Usuwa motyw własny; wybrany wraca do motywu z [AppSettings.themeMode].
  Future<void> deleteCustomTheme(String id) => _update(
    state.copyWith(
      customThemes: List.unmodifiable(
        state.customThemes.where((t) => t.id != id),
      ),
      customTheme: state.customTheme == id ? () => null : null,
    ),
  );

  /// Wybór motywu własnego; null: motyw wbudowany z [AppSettings.themeMode].
  Future<void> selectCustomTheme(String? id) =>
      _update(state.copyWith(customTheme: () => id));

  /// Pobieranie multimediów bez dotknięcia (MED-11).
  Future<void> setMediaAutoDownload(MediaAutoDownloadSettings settings) =>
      _update(state.copyWith(mediaAutoDownload: settings));

  /// Zapomina konto: kolejność i wyciszenie (po wylogowaniu).
  Future<void> forgetAccount(String accountKey) => _update(
    state.copyWith(
      accountOrder: List.unmodifiable(
        state.accountOrder.where((key) => key != accountKey),
      ),
      mutedAccounts: Set.unmodifiable(
        state.mutedAccounts.difference({accountKey}),
      ),
    ),
  );

  /// Zamknięte ostrzeżenie o wersji serwera (KS-12); poza stanem, bo nie zmienia wyglądu.
  String? supportNotice(String server) => _store.supportNotice(server);

  Future<void> setSupportNotice(String server, String value) =>
      _store.setSupportNotice(server, value);

  Future<void> _update(AppSettings next) async {
    if (next == state || isClosed) return;
    emit(next);
    await _store.write(next);
  }
}
