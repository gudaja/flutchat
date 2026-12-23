import 'package:flutchat/src/account_access/password_rules.dart';
import 'package:flutchat/src/account_access/registration_cubit.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Rejestracja (KS-07) na wybranym serwerze. Po założeniu i zalogowaniu przekierowanie samo
/// prowadzi dalej; konto czekające na administratora albo na potwierdzenie adresu kończy się
/// kartą z opisem.
class RegistrationPage extends StatelessWidget {
  const RegistrationPage({
    required this.onBack,
    required this.onSignIn,
    this.secret,
    super.key,
  });

  /// Powrót do logowania.
  final VoidCallback onBack;

  /// Konto założone, ale trzeba się zalogować ręcznie (np. z 2FA): logowanie z nazwą.
  final ValueChanged<String> onSignIn;

  /// Sekret z linku rejestracyjnego albo token zaproszenia.
  final String? secret;

  @override
  Widget build(BuildContext context) {
    final server = context.select<ServerCubit, ServerInfo?>(
      (cubit) => cubit.state.server,
    );
    if (server == null) return const Scaffold();
    final session = context.read<SessionCubit>();
    return BlocProvider(
      key: ValueKey(server.baseUrl),
      create: (context) => RegistrationCubit(
        api: context.read<RcServerApi>(),
        baseUrl: server.baseUrl,
        onSession: session.signIn,
        secret: secret,
      ),
      child: RegistrationView(
        server: server,
        onBack: onBack,
        onSignIn: onSignIn,
      ),
    );
  }
}

/// Wygląd rejestracji; [RegistrationCubit] musi być nad nim.
class RegistrationView extends StatelessWidget {
  const RegistrationView({
    required this.server,
    required this.onBack,
    required this.onSignIn,
    super.key,
  });

  final ServerInfo server;
  final VoidCallback onBack;
  final ValueChanged<String> onSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<RegistrationCubit>().state;
    final Widget card;
    if (state.status == RegistrationStatus.loading) {
      card = RcCard(
        title: Text(l10n.registerTitle),
        body: EntryProgress(l10n.loading),
      );
    } else if (state.status == RegistrationStatus.failed) {
      card = _LoadFailed(onBack: onBack);
    } else if (state.outcome case final outcome?
        when outcome != RegistrationOutcome.signInManually) {
      card = _Outcome(outcome: outcome, onBack: onBack);
    } else if (!state.available) {
      card = _Unavailable(onBack: onBack);
    } else {
      card = _RegistrationForm(onBack: onBack);
    }
    return BlocListener<RegistrationCubit, RegistrationState>(
      listenWhen: (previous, current) =>
          previous.outcome == null &&
          current.outcome == RegistrationOutcome.signInManually,
      listener: (context, state) => onSignIn(state.username.trim()),
      child: EntryLayout(
        header: [EntryServerName(server: server)],
        // Esc jak „Wróć do logowania”; pod Scaffold, który sam zatrzymałby zamiar.
        card: Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) => state.submitting ? null : onBack(),
            ),
          },
          child: card,
        ),
      ),
    );
  }
}

/// Nazwa i adres serwera nad kartą ekranów wejścia innych niż logowanie.
class EntryServerName extends StatelessWidget {
  const EntryServerName({required this.server, super.key});

  final ServerInfo server;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            server.name ?? server.baseUrl.host,
            textAlign: TextAlign.center,
            style: t.h3.copyWith(color: c.fontTitlesLabels),
          ),
        ),
        SizedBox(height: m.spacing(4)),
        Text(
          server.baseUrl.toString(),
          textAlign: TextAlign.center,
          style: t.p2.copyWith(color: c.fontSecondaryInfo),
        ),
      ],
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<RegistrationCubit>();
    final failure = cubit.state.failure;
    return RcCard(
      title: Text(l10n.registerTitle),
      body: EntryNotice(
        failure == null
            ? l10n.registerLoadFailed
            : '${l10n.registerLoadFailed} ${failureMessage(l10n, failure)}',
        kind: EntryNoticeKind.error,
      ),
      footer: EntryButtons(
        children: [
          RcButton(onPressed: cubit.retry, child: Text(l10n.retry)),
          RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: onBack,
            child: Text(l10n.registerBackToLogin),
          ),
        ],
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.read<RegistrationCubit>().state.settings;
    final custom = settings.disabledText.trim();
    final text = switch (settings.mode) {
      RegistrationMode.secretUrl => l10n.registerSecretOnly,
      _ => custom.isNotEmpty ? custom : l10n.registerDisabled,
    };
    return RcCard(
      title: Text(l10n.registerTitle),
      body: EntryNotice(text, kind: EntryNoticeKind.info),
      footer: EntryButtons(
        children: [
          RcButton(
            autofocus: true,
            onPressed: onBack,
            child: Text(l10n.registerBackToLogin),
          ),
        ],
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({required this.outcome, required this.onBack});

  final RegistrationOutcome outcome;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Zalogowano: przekierowanie zaraz zabierze z tego ekranu.
    if (outcome == RegistrationOutcome.signedIn) {
      return RcCard(
        title: Text(l10n.registerDoneTitle),
        body: EntryProgress(l10n.loginSigningIn),
      );
    }
    return RcCard(
      title: Text(l10n.registerDoneTitle),
      body: EntryNotice(switch (outcome) {
        RegistrationOutcome.awaitingApproval => l10n.registerAwaitingApproval,
        RegistrationOutcome.verifyEmail => l10n.registerVerifyEmail,
        _ => l10n.registerSignInManually,
      }, kind: EntryNoticeKind.info),
      footer: EntryButtons(
        children: [
          RcButton(
            autofocus: true,
            onPressed: onBack,
            child: Text(l10n.registerBackToLogin),
          ),
        ],
      ),
    );
  }
}

/// Pola formularza w kolejności oryginału: imię, e-mail, nazwa, hasło, powtórzenie, powód,
/// pola własne.
enum _Field { name, email, username, password, confirm, reason }

class _RegistrationForm extends StatefulWidget {
  const _RegistrationForm({required this.onBack});

  final VoidCallback onBack;

  @override
  State<_RegistrationForm> createState() => _RegistrationFormState();
}

class _RegistrationFormState extends State<_RegistrationForm> {
  final _focus = {for (final field in _Field.values) field: FocusNode()};
  final _customFocus = <String, FocusNode>{};
  final _touched = <Object>{};

  /// Po pierwszej próbie wysłania błędy widać przy wszystkich polach.
  bool _attempted = false;

  @override
  void initState() {
    super.initState();
    for (final MapEntry(:key, :value) in _focus.entries) {
      value.addListener(() => _blur(key, value));
    }
  }

  void _blur(Object field, FocusNode node) {
    if (!node.hasFocus && mounted && _touched.add(field)) setState(() {});
  }

  FocusNode _custom(String name) => _customFocus.putIfAbsent(name, () {
    final node = FocusNode();
    node.addListener(() => _blur('custom/$name', node));
    return node;
  });

  @override
  void dispose() {
    for (final node in [..._focus.values, ..._customFocus.values]) {
      node.dispose();
    }
    super.dispose();
  }

  bool _shows(Object field) => _attempted || _touched.contains(field);

  void _submit() {
    final cubit = context.read<RegistrationCubit>();
    final state = cubit.state;
    if (state.submitting) return;
    if (state.invalidFields.isNotEmpty) {
      setState(() => _attempted = true);
      _firstInvalid(state)?.requestFocus();
      return;
    }
    cubit.submit();
  }

  FocusNode? _firstInvalid(RegistrationState state) {
    final invalid = state.invalidFields;
    for (final (field, node) in [
      (RegistrationField.name, _focus[_Field.name]),
      (RegistrationField.email, _focus[_Field.email]),
      (RegistrationField.username, _focus[_Field.username]),
      (RegistrationField.password, _focus[_Field.password]),
      (RegistrationField.confirmPassword, _focus[_Field.confirm]),
      (RegistrationField.reason, _focus[_Field.reason]),
    ]) {
      if (invalid.contains(field)) return node;
    }
    final errors = state.customFieldErrors;
    for (final field in state.settings.customFields) {
      if (errors.containsKey(field.name)) return _custom(field.name);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<RegistrationCubit>();
    final state = context.watch<RegistrationCubit>().state;
    final settings = state.settings;
    final busy = state.submitting;
    final gap = SizedBox(height: m.spacing(16));
    final invalid = state.invalidFields;
    final error = state.error;

    String? nameError() {
      if (error == RegistrationError.nameInvalid) {
        return l10n.registerNameInvalid;
      }
      if (!_shows(_Field.name) || !invalid.contains(RegistrationField.name)) {
        return null;
      }
      return l10n.registerRequired;
    }

    String? emailError() {
      switch (error) {
        case RegistrationError.emailTaken:
          return l10n.registerEmailTaken;
        case RegistrationError.emailInvalid:
          return l10n.registerEmailInvalid;
        case RegistrationError.emailDomain:
          return l10n.registerEmailDomain;
        default:
      }
      if (!_shows(_Field.email) || state.emailValid) return null;
      return state.email.trim().isEmpty
          ? l10n.registerRequired
          : l10n.registerEmailInvalid;
    }

    String? usernameError() {
      switch (error) {
        case RegistrationError.usernameTaken:
          return l10n.registerUsernameTaken;
        case RegistrationError.usernameInvalid:
          return l10n.registerUsernameInvalid;
        default:
      }
      if (!_shows(_Field.username) || state.usernameValid) return null;
      return state.username.trim().isEmpty
          ? l10n.registerRequired
          : l10n.registerUsernameInvalid;
    }

    String? passwordError() {
      if (error == RegistrationError.passwordPolicy) {
        return l10n.registerPasswordPolicy;
      }
      if (!_shows(_Field.password) ||
          !invalid.contains(RegistrationField.password)) {
        return null;
      }
      return state.password.isEmpty
          ? l10n.registerRequired
          : l10n.registerPasswordPolicy;
    }

    final rejection = state.customFieldRejection;
    final serverReason = state.serverReason;
    final general = switch (error) {
      RegistrationError.secretInvalid => l10n.registerSecretInvalid,
      RegistrationError.customField when rejection != null =>
        l10n.registerCustomFieldRejectedField(rejection.field.title),
      RegistrationError.customField when serverReason != null =>
        l10n.registerCustomFieldRejectedReason(serverReason),
      RegistrationError.customField => l10n.registerCustomFieldRejected,
      RegistrationError.disabled => l10n.registerDisabledNow,
      _ => null,
    };
    final failure = state.failure;
    final rules = state.policy.rules;
    // Odmowa serwera przy konkretnym polu własnym: fokus w nim, jak przy błędach formularza.
    return BlocListener<RegistrationCubit, RegistrationState>(
      listenWhen: (previous, current) =>
          current.customFieldRejection != null &&
          previous.customFieldRejection != current.customFieldRejection,
      listener: (context, state) =>
          _custom(state.customFieldRejection!.field.name).requestFocus(),
      child: RcCard(
        title: Text(l10n.registerTitle),
        body: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RcTextField(
                focusNode: _focus[_Field.name],
                label: l10n.registerName,
                isRequired: settings.requireName,
                autofocus: true,
                enabled: !busy,
                errorText: nameError(),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                onChanged: cubit.setName,
              ),
              gap,
              RcTextField(
                focusNode: _focus[_Field.email],
                label: l10n.registerEmail,
                isRequired: true,
                enabled: !busy,
                errorText: emailError(),
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                onChanged: cubit.setEmail,
              ),
              gap,
              RcTextField(
                focusNode: _focus[_Field.username],
                label: l10n.usernameLabel,
                isRequired: true,
                enabled: !busy,
                errorText: usernameError(),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newUsername],
                onChanged: cubit.setUsername,
              ),
              gap,
              RcPasswordField(
                focusNode: _focus[_Field.password],
                label: l10n.loginPasswordLabel,
                isRequired: true,
                showLabel: l10n.loginShowPassword,
                hideLabel: l10n.loginHidePassword,
                enabled: !busy,
                errorText: passwordError(),
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                onChanged: cubit.setPassword,
              ),
              if (rules.isNotEmpty) ...[
                SizedBox(height: m.spacing(8)),
                PasswordRulesList(
                  rules: rules,
                  unmet: state.unmetPasswordRules,
                ),
              ],
              if (settings.requirePasswordConfirmation) ...[
                gap,
                RcPasswordField(
                  focusNode: _focus[_Field.confirm],
                  label: l10n.registerConfirmPassword,
                  isRequired: true,
                  showLabel: l10n.loginShowPassword,
                  hideLabel: l10n.loginHidePassword,
                  enabled: !busy,
                  errorText:
                      _shows(_Field.confirm) &&
                          state.confirmPassword.isNotEmpty &&
                          !state.passwordsMatch
                      ? l10n.registerPasswordsDontMatch
                      : _attempted && !state.passwordsMatch
                      ? l10n.registerPasswordsDontMatch
                      : null,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  onChanged: cubit.setConfirmPassword,
                ),
              ],
              if (settings.manualApproval) ...[
                gap,
                RcTextField(
                  focusNode: _focus[_Field.reason],
                  label: l10n.registerReason,
                  isRequired: true,
                  enabled: !busy,
                  maxLines: 3,
                  minLines: 2,
                  errorText:
                      _shows(_Field.reason) &&
                          invalid.contains(RegistrationField.reason)
                      ? l10n.registerRequired
                      : null,
                  onChanged: cubit.setReason,
                ),
              ],
              for (final field in settings.customFields) ...[
                gap,
                _CustomField(
                  field: field,
                  value: state.customFields[field.name] ?? '',
                  focusNode: _custom(field.name),
                  enabled: !busy,
                  error:
                      (_shows('custom/${field.name}')
                          ? _customError(l10n, field, state.customFieldErrors)
                          : null) ??
                      (rejection?.field.name == field.name
                          ? _rejectionText(l10n, rejection!)
                          : null),
                  onChanged: (value) => cubit.setCustomField(field.name, value),
                ),
              ],
              if (general != null) ...[
                gap,
                EntryNotice(general, kind: EntryNoticeKind.error),
              ],
              if (failure != null) ...[
                gap,
                EntryNotice(
                  failureMessage(l10n, failure),
                  kind: EntryNoticeKind.error,
                ),
              ],
            ],
          ),
        ),
        footer: EntryButtons(
          children: [
            RcButton(
              onPressed: busy ? null : _submit,
              child: Text(busy ? l10n.registerSubmitting : l10n.registerSubmit),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: busy ? null : widget.onBack,
              child: Text(l10n.registerBackToLogin),
            ),
          ],
        ),
      ),
    );
  }

  static String _rejectionText(
    AppLocalizations l10n,
    CustomFieldRejection rejection,
  ) => switch (rejection.error) {
    CustomFieldError.required => l10n.registerRequired,
    CustomFieldError.notAnOption => l10n.registerChooseOption,
    CustomFieldError.tooShort => l10n.registerTooShort(rejection.limit ?? 0),
    CustomFieldError.tooLong => l10n.registerTooLong(rejection.limit ?? 0),
  };

  static String? _customError(
    AppLocalizations l10n,
    CustomFieldDefinition field,
    Map<String, CustomFieldError> errors,
  ) => switch (errors[field.name]) {
    null => null,
    CustomFieldError.required => l10n.registerRequired,
    CustomFieldError.notAnOption => l10n.registerChooseOption,
    CustomFieldError.tooShort => l10n.registerTooShort(field.minLength ?? 0),
    CustomFieldError.tooLong => l10n.registerTooLong(field.maxLength ?? 0),
  };
}

/// Pole własne serwera (`Accounts_CustomFields`): tekst albo wybór z listy.
class _CustomField extends StatelessWidget {
  const _CustomField({
    required this.field,
    required this.value,
    required this.focusNode,
    required this.enabled,
    required this.error,
    required this.onChanged,
  });

  final CustomFieldDefinition field;
  final String value;
  final FocusNode focusNode;
  final bool enabled;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    if (field.type == CustomFieldType.text) {
      return RcTextField(
        focusNode: focusNode,
        label: field.title,
        isRequired: field.required,
        enabled: enabled,
        errorText: error,
        textInputAction: TextInputAction.next,
        onChanged: onChanged,
      );
    }
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: field.title,
            children: [
              if (field.required)
                TextSpan(
                  text: ' *',
                  style: t.p2m.copyWith(color: c.fontDanger),
                ),
            ],
          ),
          style: t.p2m.copyWith(color: c.fontTitlesLabels),
        ),
        SizedBox(height: m.fieldLabelGap),
        LayoutBuilder(
          builder: (context, constraints) => DropdownMenu<String>(
            focusNode: focusNode,
            enabled: enabled,
            width: constraints.maxWidth,
            initialSelection: field.options.contains(value) ? value : null,
            errorText: error,
            requestFocusOnTap: false,
            textStyle: t.p2.copyWith(color: c.fontDefault),
            // Wysokość jak w polach tekstowych, strzałka z ikon motywu.
            inputDecorationTheme: Theme.of(context).inputDecorationTheme
                .copyWith(
                  isDense: true,
                  constraints: BoxConstraints.tightFor(height: m.inputHeight),
                ),
            trailingIcon: Icon(RcIcons.chevronDown, size: m.iconSizeSmall),
            selectedTrailingIcon: Icon(
              RcIcons.chevronUp,
              size: m.iconSizeSmall,
            ),
            dropdownMenuEntries: [
              for (final option in field.options)
                DropdownMenuEntry(value: option, label: option),
            ],
            onSelected: (option) {
              if (option != null) onChanged(option);
            },
          ),
        ),
      ],
    );
  }
}
