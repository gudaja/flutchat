import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum EntrySettingsStatus { loading, ready, failed }

/// Ustawienia publiczne serwera potrzebne karcie logowania: czy pokazać rejestrację i reset
/// hasła oraz ustawienia logowania zewnętrznego (CAS, `Site_Url`, wzór nazwy użytkownika).
@immutable
final class EntrySettingsState {
  const EntrySettingsState({
    this.status = EntrySettingsStatus.loading,
    this.settings,
  });

  final EntrySettingsStatus status;

  /// Null do wczytania i po błędzie.
  final ServerSettings? settings;

  bool get resolved => status != EntrySettingsStatus.loading;

  RegistrationSettings? get _registration => switch (settings) {
    final ServerSettings s => RegistrationSettings.of(s),
    null => null,
  };

  /// Link „Załóż konto”: tylko przy rejestracji publicznej, jak w oryginale. W trybie
  /// sekretnego adresu konto zakłada się z linku albo z zaproszenia.
  bool get canRegister => _registration?.mode == RegistrationMode.public;

  /// Link „Nie pamiętasz hasła?”: tylko gdy serwer pozwala (`Accounts_PasswordReset`).
  /// Bez ustawień linku nie ma: lepiej go nie pokazać, niż prowadzić do wyłączonej funkcji.
  bool get canResetPassword => _registration?.passwordReset ?? false;

  /// Tekst administratora zamiast linku rejestracji, gdy rejestracja jest wyłączona.
  String get registrationText {
    final registration = _registration;
    if (registration == null ||
        registration.mode != RegistrationMode.disabled) {
      return '';
    }
    return registration.disabledText.trim();
  }

  @override
  bool operator ==(Object other) =>
      other is EntrySettingsState &&
      other.status == status &&
      other.settings == settings;

  @override
  int get hashCode => Object.hash(status, settings);

  @override
  String toString() => 'EntrySettingsState($status)';
}

/// Pobiera ustawienia publiczne wybranego serwera dla ekranów wejścia.
class EntrySettingsCubit extends Cubit<EntrySettingsState> {
  EntrySettingsCubit(this._api, {required this._baseUrl})
    : super(const EntrySettingsState());

  final RcServerApi _api;
  final Uri _baseUrl;

  Future<void> load() async {
    if (state.resolved && state.settings != null) return;
    if (state.status != EntrySettingsStatus.loading) {
      emit(const EntrySettingsState());
    }
    try {
      final settings = await _api.publicSettings(_baseUrl);
      if (!isClosed) {
        emit(
          EntrySettingsState(
            status: EntrySettingsStatus.ready,
            settings: settings,
          ),
        );
      }
    } on RcException {
      if (!isClosed) {
        emit(const EntrySettingsState(status: EntrySettingsStatus.failed));
      }
    }
  }
}
