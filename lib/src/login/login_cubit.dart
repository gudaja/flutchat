import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Kody serwera przy odrzuconym logowaniu, które nie oznaczają złego hasła (Rocket.Chat 9.1
/// odsyła je z HTTP 401, więc klient REST daje [RcUnauthorizedException] z kodem w opisie).
abstract final class LoginErrorCodes {
  /// Konto czeka na zatwierdzenie przez administratora (`Accounts_ManuallyApproveNewUsers`)
  /// albo zostało wyłączone.
  static const notActivated = 'error-user-is-not-activated';

  /// Adres e-mail niepotwierdzony (`Accounts_EmailVerification`).
  static const emailNotVerified = 'error-invalid-email';

  static const _all = [notActivated, emailNotVerified];

  /// Kod z opisu odrzuconego logowania albo null (zwykłe złe dane logowania).
  static String? of(RcUnauthorizedException error) {
    for (final code in _all) {
      if (error.message.contains('[$code]')) return code;
    }
    return null;
  }
}

enum LoginStep {
  /// Login i hasło.
  credentials,

  /// Drugi składnik logowania.
  twoFactor,

  /// Zalogowano; dalej prowadzi stan sesji.
  done,
}

@immutable
final class LoginState {
  const LoginState({
    this.step = LoginStep.credentials,
    this.busy = false,
    this.user = '',
    this.failure,
    this.method,
    this.codeSent = false,
  });

  final LoginStep step;

  /// Trwa żądanie; formularz jest zablokowany.
  final bool busy;

  /// Login do wstępnego wypełnienia (np. po wygaśnięciu sesji).
  final String user;
  final Failure? failure;

  /// Sposób podania kodu, gdy [step] to [LoginStep.twoFactor].
  final TwoFactorMethod? method;

  /// Serwer wysłał kod e-mailem.
  final bool codeSent;

  LoginState copyWith({
    LoginStep? step,
    bool? busy,
    String? user,
    Failure? Function()? failure,
    TwoFactorMethod? Function()? method,
    bool? codeSent,
  }) => LoginState(
    step: step ?? this.step,
    busy: busy ?? this.busy,
    user: user ?? this.user,
    failure: failure == null ? this.failure : failure(),
    method: method == null ? this.method : method(),
    codeSent: codeSent ?? this.codeSent,
  );

  @override
  bool operator ==(Object other) =>
      other is LoginState &&
      other.step == step &&
      other.busy == busy &&
      other.user == user &&
      other.failure == failure &&
      other.method == method &&
      other.codeSent == codeSent;

  @override
  int get hashCode => Object.hash(step, busy, user, failure, method, codeSent);

  @override
  String toString() =>
      'LoginState($step, busy: $busy, $user, $failure, $method, sent: $codeSent)';
}

/// Logowanie hasłem z drugim składnikiem. Hasło jest tylko w polu prywatnym, nie w stanie,
/// żeby nie trafiło do logów.
class LoginCubit extends Cubit<LoginState> {
  LoginCubit(
    this._api, {
    required this._baseUrl,
    required this._onSession,
    String initialUser = '',
  }) : super(LoginState(user: initialUser));

  final RcServerApi _api;
  final Uri _baseUrl;
  final Future<bool> Function(Session session) _onSession;
  String _password = '';

  Future<void> submit({required String user, required String password}) async {
    if (state.busy) return;
    final trimmed = user.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      emit(
        LoginState(
          user: trimmed,
          failure: const Failure(FailureKind.emptyCredentials),
        ),
      );
      return;
    }
    _password = password;
    emit(LoginState(user: trimmed, busy: true));
    await _login();
  }

  /// Ponowienie logowania z kodem drugiego składnika.
  Future<void> submitCode(String code) async {
    if (state.busy || state.step != LoginStep.twoFactor) return;
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      emit(state.copyWith(failure: () => const Failure(FailureKind.emptyCode)));
      return;
    }
    emit(state.copyWith(busy: true, failure: () => null));
    await _login(code: trimmed);
  }

  /// Ponowne wysłanie kodu e-mailem.
  Future<void> resendCode() async {
    if (state.busy || state.method != TwoFactorMethod.email) return;
    emit(state.copyWith(busy: true, failure: () => null));
    try {
      await _api.sendTwoFactorEmail(_baseUrl, user: state.user);
      _emitIfOpen(state.copyWith(busy: false, codeSent: true));
    } on RcException catch (error) {
      _emitIfOpen(
        state.copyWith(busy: false, failure: () => Failure.fromRc(error)),
      );
    }
  }

  /// Rezygnacja z drugiego składnika: powrót do loginu i hasła.
  void backToCredentials() {
    _password = '';
    emit(LoginState(user: state.user));
  }

  Future<void> _login({String? code}) async {
    try {
      final session = await _api.login(
        _baseUrl,
        user: state.user,
        password: _password,
        twoFactorCode: code,
      );
      if (isClosed) return;
      final opened = await _onSession(session);
      _password = '';
      _emitIfOpen(
        opened
            ? state.copyWith(step: LoginStep.done, busy: false)
            : LoginState(
                user: state.user,
                failure: const Failure(FailureKind.sessionOpen),
              ),
      );
    } on RcTwoFactorRequiredException catch (error) {
      _emitIfOpen(
        state.copyWith(
          step: LoginStep.twoFactor,
          busy: false,
          method: () => error.method,
          codeSent: error.codeSent || state.codeSent,
          failure: () =>
              error.invalidCode ? const Failure(FailureKind.invalidCode) : null,
        ),
      );
    } on RcException catch (error) {
      final code = error is RcUnauthorizedException
          ? LoginErrorCodes.of(error)
          : null;
      final failure = code == null
          ? Failure.fromRc(error)
          : Failure(FailureKind.badCredentials, code: code);
      // Złe hasło przy podawaniu kodu oznacza, że trzeba zacząć od nowa.
      final restart =
          state.step == LoginStep.credentials ||
          failure.kind == FailureKind.badCredentials;
      if (restart) _password = '';
      _emitIfOpen(
        restart
            ? LoginState(user: state.user, failure: failure)
            : state.copyWith(busy: false, failure: () => failure),
      );
    }
  }

  void _emitIfOpen(LoginState next) {
    if (!isClosed) emit(next);
  }
}
