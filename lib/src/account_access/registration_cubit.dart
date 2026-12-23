import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RegistrationStatus { loading, ready, failed }

/// Wynik udanej rejestracji.
enum RegistrationOutcome {
  /// Konto założone i zalogowane (sesja poszła do `onSession`).
  signedIn,

  /// Konto czeka na zatwierdzenie przez administratora.
  awaitingApproval,

  /// Przed logowaniem trzeba potwierdzić adres e-mail (link w wiadomości).
  verifyEmail,

  /// Konto założone, ale automatyczne logowanie się nie udało: ekran logowania.
  signInManually,
}

/// Odmowa serwera, którą ekran opisuje przy konkretnym polu albo ogólnie.
enum RegistrationError {
  usernameTaken,
  usernameInvalid,
  emailTaken,
  emailInvalid,

  /// Domena adresu nie jest dozwolona (`Accounts_AllowedDomainsList` i podobne).
  emailDomain,
  nameInvalid,
  passwordPolicy,

  /// Zły sekret albo token w trybie [RegistrationMode.secretUrl].
  secretInvalid,
  customField,

  /// Rejestracja wyłączona (zmiana ustawień w trakcie).
  disabled,
}

/// Brak w formularzu, przez który nie da się wysłać.
enum RegistrationField {
  name,
  username,
  email,
  password,
  confirmPassword,
  reason,
  customField,
}

@immutable
final class RegistrationState {
  const RegistrationState({
    this.status = RegistrationStatus.loading,
    this.settings = const RegistrationSettings(),
    this.policy = PasswordPolicy.none,
    this.usernamePattern = ProfileRules.defaultUsernamePattern,
    this.secret,
    this.name = '',
    this.username = '',
    this.email = '',
    this.password = '',
    this.confirmPassword = '',
    this.reason = '',
    this.customFields = const {},
    this.submitting = false,
    this.outcome,
    this.error,
    this.serverReason,
    this.failure,
  });

  final RegistrationStatus status;
  final RegistrationSettings settings;
  final PasswordPolicy policy;
  final String usernamePattern;

  /// Sekret z adresu `/register/<sekret>` albo token zaproszenia.
  final String? secret;
  final String name;
  final String username;
  final String email;
  final String password;
  final String confirmPassword;
  final String reason;

  /// Wartości pól dodatkowych według [CustomFieldDefinition.name].
  final Map<String, String> customFields;
  final bool submitting;
  final RegistrationOutcome? outcome;
  final RegistrationError? error;

  /// Opis odmowy od serwera (po angielsku) przy [RegistrationError.customField].
  final String? serverReason;
  final Failure? failure;

  /// Pole własne odrzucone przez serwer, gdy jego tekst je wskazuje.
  CustomFieldRejection? get customFieldRejection =>
      error == RegistrationError.customField
      ? CustomFieldRejection.parse(serverReason, settings.customFields)
      : null;

  /// Formularz jest dostępny: rejestracja publiczna albo z sekretem w trybie sekretnego adresu.
  /// Inaczej ekran pokazuje [RegistrationSettings.disabledText].
  bool get available => switch (settings.mode) {
    RegistrationMode.public => true,
    RegistrationMode.secretUrl => (secret ?? '').isNotEmpty,
    RegistrationMode.disabled => false,
  };

  bool get usernameValid {
    final value = username.trim();
    return value.isNotEmpty &&
        ProfileRules(usernamePattern: usernamePattern).usernameMatches(value);
  }

  bool get emailValid => isValidEmail(email);
  List<PasswordRule> get unmetPasswordRules => policy.unmet(password);
  bool get passwordsMatch =>
      !settings.requirePasswordConfirmation || password == confirmPassword;

  /// Błędy pól dodatkowych (puste pole nieobowiązkowe jest dobre).
  Map<String, CustomFieldError> get customFieldErrors => {
    for (final field in settings.customFields)
      field.name: ?field.validate(customFields[field.name]),
  };

  /// Pola, które trzeba jeszcze poprawić.
  Set<RegistrationField> get invalidFields => {
    if (settings.requireName && name.trim().isEmpty) RegistrationField.name,
    if (!usernameValid) RegistrationField.username,
    if (!emailValid) RegistrationField.email,
    if (password.isEmpty || unmetPasswordRules.isNotEmpty)
      RegistrationField.password,
    if (!passwordsMatch) RegistrationField.confirmPassword,
    if (settings.manualApproval && reason.trim().isEmpty)
      RegistrationField.reason,
    if (customFieldErrors.isNotEmpty) RegistrationField.customField,
  };

  bool get canSubmit =>
      status == RegistrationStatus.ready &&
      available &&
      !submitting &&
      outcome == null &&
      invalidFields.isEmpty;

  RegistrationState copyWith({
    RegistrationStatus? status,
    RegistrationSettings? settings,
    PasswordPolicy? policy,
    String? usernamePattern,
    String? name,
    String? username,
    String? email,
    String? password,
    String? confirmPassword,
    String? reason,
    Map<String, String>? customFields,
    bool? submitting,
    RegistrationOutcome? Function()? outcome,
    RegistrationError? Function()? error,
    String? Function()? serverReason,
    Failure? Function()? failure,
  }) => RegistrationState(
    status: status ?? this.status,
    settings: settings ?? this.settings,
    policy: policy ?? this.policy,
    usernamePattern: usernamePattern ?? this.usernamePattern,
    secret: secret,
    name: name ?? this.name,
    username: username ?? this.username,
    email: email ?? this.email,
    password: password ?? this.password,
    confirmPassword: confirmPassword ?? this.confirmPassword,
    reason: reason ?? this.reason,
    customFields: customFields ?? this.customFields,
    submitting: submitting ?? this.submitting,
    outcome: outcome == null ? this.outcome : outcome(),
    error: error == null ? this.error : error(),
    serverReason: serverReason == null ? this.serverReason : serverReason(),
    failure: failure == null ? this.failure : failure(),
  );

  @override
  bool operator ==(Object other) =>
      other is RegistrationState &&
      other.status == status &&
      other.settings == settings &&
      other.policy == policy &&
      other.usernamePattern == usernamePattern &&
      other.secret == secret &&
      other.name == name &&
      other.username == username &&
      other.email == email &&
      other.password == password &&
      other.confirmPassword == confirmPassword &&
      other.reason == reason &&
      mapEquals(other.customFields, customFields) &&
      other.submitting == submitting &&
      other.outcome == outcome &&
      other.error == error &&
      other.serverReason == serverReason &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(
    status,
    settings,
    policy,
    usernamePattern,
    secret,
    name,
    username,
    email,
    password,
    confirmPassword,
    reason,
    Object.hashAllUnordered(
      customFields.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    submitting,
    outcome,
    error,
    serverReason,
    failure,
  );

  /// Bez haseł i sekretu.
  @override
  String toString() =>
      'RegistrationState($status, ${settings.mode}, $username, $email, '
      'submitting: $submitting, $outcome, $error, $failure)';
}

/// Rejestracja (KS-07) zgodnie z ustawieniami serwera: tryb publiczny, sekretny adres
/// (sekret z `/register/<sekret>` albo token zaproszenia), wyłączona, pola dodatkowe,
/// zatwierdzanie przez administratora, potwierdzenie adresu.
///
/// Po założeniu konta loguje się nim (`users.register` nie zwraca tokenu) i oddaje sesję
/// do `onSession`; gdy konto czeka na administratora albo na potwierdzenie adresu, kończy
/// na [RegistrationState.outcome] bez logowania.
class RegistrationCubit extends Cubit<RegistrationState> {
  RegistrationCubit({
    required this._api,
    required this._baseUrl,
    required this._onSession,
    ServerSettings? settings,
    String? secret,
  }) : super(RegistrationState(secret: secret)) {
    if (settings != null) {
      _applySettings(settings);
    } else {
      unawaited(retry());
    }
  }

  final RcServerApi _api;
  final Uri _baseUrl;
  final Future<void> Function(Session session) _onSession;

  /// Ponownie pobiera ustawienia publiczne serwera.
  Future<void> retry() async {
    emit(
      state.copyWith(status: RegistrationStatus.loading, failure: () => null),
    );
    try {
      final settings = await _api.publicSettings(_baseUrl);
      if (!isClosed) _applySettings(settings);
    } on RcException catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          status: RegistrationStatus.failed,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  void _applySettings(ServerSettings settings) {
    final registration = RegistrationSettings.of(settings);
    emit(
      state.copyWith(
        status: RegistrationStatus.ready,
        settings: registration,
        policy: PasswordPolicy.fromSettings(settings),
        usernamePattern: ProfileRules.of(settings).usernamePattern,
        customFields: {
          for (final field in registration.customFields)
            field.name:
                state.customFields[field.name] ??
                field.defaultValue ??
                (field.type == CustomFieldType.select &&
                        field.options.isNotEmpty
                    ? field.options.first
                    : ''),
        },
      ),
    );
  }

  void setName(String value) =>
      _edit(state.copyWith(name: value), {RegistrationError.nameInvalid});

  void setUsername(String value) => _edit(state.copyWith(username: value), {
    RegistrationError.usernameTaken,
    RegistrationError.usernameInvalid,
  });

  void setEmail(String value) => _edit(state.copyWith(email: value), {
    RegistrationError.emailTaken,
    RegistrationError.emailInvalid,
    RegistrationError.emailDomain,
  });

  void setPassword(String value) => _edit(state.copyWith(password: value), {
    RegistrationError.passwordPolicy,
  });

  void setConfirmPassword(String value) =>
      _edit(state.copyWith(confirmPassword: value), const {});

  void setReason(String value) =>
      _edit(state.copyWith(reason: value), const {});

  void setCustomField(String name, String value) => _edit(
    state.copyWith(customFields: {...state.customFields, name: value}),
    {RegistrationError.customField},
  );

  /// Zmiana pola gasi błąd serwera, który go dotyczył.
  void _edit(RegistrationState next, Set<RegistrationError> clears) {
    if (state.submitting || state.outcome != null) return;
    final cleared = clears.contains(next.error);
    emit(
      next.copyWith(
        error: cleared ? () => null : null,
        serverReason: cleared ? () => null : null,
        failure: () => null,
      ),
    );
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;
    final settings = state.settings;
    final request = RegistrationRequest(
      username: state.username.trim(),
      name: state.name.trim(),
      email: state.email.trim(),
      password: state.password,
      secret: settings.mode == RegistrationMode.secretUrl ? state.secret : null,
      reason: settings.manualApproval ? state.reason : null,
      customFields: {
        for (final field in settings.customFields)
          if ((state.customFields[field.name] ?? '').trim().isNotEmpty)
            field.name: state.customFields[field.name]!.trim(),
      },
    );
    emit(
      state.copyWith(
        submitting: true,
        error: () => null,
        serverReason: () => null,
        failure: () => null,
      ),
    );
    final RegisteredUser user;
    try {
      user = await _api.register(_baseUrl, request);
    } on RcException catch (error) {
      if (isClosed) return;
      final mapped = _registrationError(error);
      emit(
        state.copyWith(
          submitting: false,
          error: () => mapped,
          serverReason: () => mapped == RegistrationError.customField
              ? (error as RcApiException).serverReason
              : null,
          failure: () => mapped == null ? Failure.fromRc(error) : null,
        ),
      );
      return;
    }
    if (isClosed) return;
    if (!user.active) {
      return _finish(RegistrationOutcome.awaitingApproval);
    }
    if (settings.emailVerification) {
      return _finish(RegistrationOutcome.verifyEmail);
    }
    try {
      final session = await _api.login(
        _baseUrl,
        user: request.username,
        password: request.password,
      );
      await _onSession(session);
      _finish(RegistrationOutcome.signedIn);
    } on RcException {
      // Konto już jest: logowanie (np. z 2FA) dokończy ekran logowania.
      _finish(RegistrationOutcome.signInManually);
    }
  }

  void _finish(RegistrationOutcome outcome) {
    if (isClosed) return;
    emit(
      state.copyWith(
        submitting: false,
        outcome: () => outcome,
        password: '',
        confirmPassword: '',
      ),
    );
  }

  static RegistrationError? _registrationError(RcException error) {
    if (error is! RcApiException) return null;
    switch (_code(error)) {
      case AccountAccessErrorCodes.registrationDisabled:
        return RegistrationError.disabled;
      case AccountAccessErrorCodes.registrationSecret:
        return RegistrationError.secretInvalid;
      case AccountAccessErrorCodes.customField:
        return RegistrationError.customField;
      case AccountAccessErrorCodes.passwordPolicy:
        return RegistrationError.passwordPolicy;
      case AccountAccessErrorCodes.invalidEmail:
        return RegistrationError.emailInvalid;
      case AccountAccessErrorCodes.invalidDomain || _blockedDomain:
        return RegistrationError.emailDomain;
    }
    // Te odmowy serwer wysyła bez kodu, tylko z tekstem.
    final message = error.message;
    if (message.contains(RegistrationMessages.usernameTaken)) {
      return RegistrationError.usernameTaken;
    }
    if (message.contains(RegistrationMessages.emailTaken)) {
      return RegistrationError.emailTaken;
    }
    if (message.contains(RegistrationMessages.usernameInvalid)) {
      return RegistrationError.usernameInvalid;
    }
    if (message.contains(RegistrationMessages.nameInvalid)) {
      return RegistrationError.nameInvalid;
    }
    return null;
  }

  /// Kod odmowy. Część błędów `users.register` (np. pole własne) serwer odsyła jako
  /// `errorType: Meteor.Error` z właściwym kodem w `error`, więc klient REST podaje wtedy
  /// `Meteor.Error`, a kod jest dopiero w opisie.
  static String? _code(RcApiException error) {
    if (error.code != _meteorError) return error.code;
    return _errorCode.firstMatch(error.message)?.group(0);
  }

  static const _meteorError = 'Meteor.Error';

  /// Domena z listy zablokowanych (`Accounts_BlockedDomainsList` i domyślna lista adresów
  /// jednorazowych); `error-invalid-domain` to domena spoza listy dozwolonych.
  static const _blockedDomain = 'error-email-domain-blacklisted';
  static final _errorCode = RegExp(r'error-[a-z0-9-]+');
}
