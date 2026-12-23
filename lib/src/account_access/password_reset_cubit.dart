import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum PasswordResetStatus { editing, sending, sent, unavailable, failed }

@immutable
final class PasswordResetState {
  const PasswordResetState({
    this.status = PasswordResetStatus.editing,
    this.email = '',
    this.failure,
  });

  final PasswordResetStatus status;
  final String email;
  final Failure? failure;

  bool get emailValid => isValidEmail(email);
  bool get canSend =>
      emailValid &&
      (status == PasswordResetStatus.editing ||
          status == PasswordResetStatus.failed);

  @override
  bool operator ==(Object other) =>
      other is PasswordResetState &&
      other.status == status &&
      other.email == email &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(status, email, failure);

  @override
  String toString() => 'PasswordResetState($status, $failure)';
}

/// Prośba o link do resetu hasła (KS-08).
///
/// Po wysłaniu zawsze [PasswordResetStatus.sent] z tym samym komunikatem („jeśli konto
/// istnieje, wysłaliśmy link”), bo serwer nie zdradza, czy adres należy do konta, a ekran
/// też nie powinien. [PasswordResetStatus.unavailable], gdy reset jest wyłączony
/// (`Accounts_PasswordReset`) już w ustawieniach albo w odpowiedzi serwera.
class PasswordResetCubit extends Cubit<PasswordResetState> {
  PasswordResetCubit({
    required this._api,
    required this._baseUrl,
    ServerSettings? settings,
    String email = '',
  }) : super(
         PasswordResetState(
           email: email,
           status:
               settings != null &&
                   !RegistrationSettings.of(settings).passwordReset
               ? PasswordResetStatus.unavailable
               : PasswordResetStatus.editing,
         ),
       );

  final RcServerApi _api;
  final Uri _baseUrl;

  void setEmail(String value) {
    if (state.status != PasswordResetStatus.editing &&
        state.status != PasswordResetStatus.failed) {
      return;
    }
    emit(PasswordResetState(email: value));
  }

  Future<void> send() async {
    if (!state.canSend) return;
    final email = state.email.trim();
    emit(
      PasswordResetState(
        email: state.email,
        status: PasswordResetStatus.sending,
      ),
    );
    try {
      await _api.forgotPassword(_baseUrl, email);
      if (!isClosed) _set(PasswordResetStatus.sent);
    } on RcApiException catch (error) {
      if (isClosed) return;
      if (error.message.contains(RegistrationMessages.resetDisabled)) {
        _set(PasswordResetStatus.unavailable);
      } else {
        _set(PasswordResetStatus.failed, Failure.fromRc(error));
      }
    } on RcException catch (error) {
      if (!isClosed) _set(PasswordResetStatus.failed, Failure.fromRc(error));
    }
  }

  /// Wraca do formularza po wysłaniu (np. „wyślij ponownie”).
  void again() {
    if (state.status != PasswordResetStatus.sent) return;
    _set(PasswordResetStatus.editing);
  }

  void _set(PasswordResetStatus status, [Failure? failure]) => emit(
    PasswordResetState(email: state.email, status: status, failure: failure),
  );
}
