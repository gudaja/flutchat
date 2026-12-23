import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

  Future<void> _update(AppSettings next) async {
    if (next == state || isClosed) return;
    emit(next);
    await _store.write(next);
  }
}
