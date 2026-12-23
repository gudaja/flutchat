import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/login/two_factor_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Nazwy wbudowanych dostawców OAuth (nazwy własne, bez tłumaczenia).
const _providerNames = {
  'apple': 'Apple',
  'github': 'GitHub',
  'gitlab': 'GitLab',
  'google': 'Google',
  'nextcloud': 'Nextcloud',
};

/// Nazwa usługi na przycisku: tekst z serwera, nazwa dostawcy albo opis rodzaju.
String loginServiceName(AppLocalizations l10n, LoginService service) {
  if (service.label.isNotEmpty) return service.label;
  return switch (service.kind) {
    LoginServiceKind.oauth => _providerNames[service.name] ?? service.name,
    LoginServiceKind.saml => l10n.externalLoginSaml,
    LoginServiceKind.cas => l10n.externalLoginCas,
    LoginServiceKind.browser => l10n.externalLoginOtherMethod,
  };
}

/// Tekst przycisku usługi. Etykieta z serwera jest pełnym tekstem przycisku, jak w oryginale.
String loginServiceButton(AppLocalizations l10n, LoginService service) =>
    service.label.isNotEmpty || service.kind == LoginServiceKind.browser
    ? loginServiceName(l10n, service)
    : l10n.externalLoginContinueWith(loginServiceName(l10n, service));

/// Ikona usługi z czcionki ikon motywu. Czcionka Rocket.Chat nie ma znaków firmowych
/// (GitHub, Google…), więc ikona mówi o rodzaju logowania, a nazwę niesie tekst.
IconData loginServiceIcon(LoginService service) => switch (service.kind) {
  LoginServiceKind.oauth => RcIcons.key,
  LoginServiceKind.saml => RcIcons.shieldCheck,
  LoginServiceKind.cas => RcIcons.shield,
  LoginServiceKind.browser => RcIcons.newWindow,
};

/// Komunikat dla problemu logowania zewnętrznego (null: brak albo pokazywany przy polu).
String? externalLoginProblemText(
  AppLocalizations l10n,
  ExternalLoginState state,
) {
  final failure = state.failure;
  return switch (state.problem) {
    null => null,
    ExternalLoginProblem.unsupported => l10n.externalLoginUnsupported,
    ExternalLoginProblem.servicesUnavailable =>
      l10n.externalLoginServicesUnavailable,
    ExternalLoginProblem.browserUnavailable =>
      l10n.externalLoginBrowserUnavailable,
    ExternalLoginProblem.cancelled => l10n.externalLoginCancelled,
    ExternalLoginProblem.invalidCallback => l10n.externalLoginInvalidCallback,
    ExternalLoginProblem.hostMismatch => l10n.externalLoginHostMismatch,
    ExternalLoginProblem.rejected => l10n.externalLoginRejected,
    ExternalLoginProblem.failed =>
      failure == null
          ? l10n.externalLoginFailed
          : '${l10n.externalLoginFailed} ${failureMessage(l10n, failure)}',
    ExternalLoginProblem.sessionOpen => l10n.errorSessionOpen,
    ExternalLoginProblem.otherAccount => l10n.externalLoginOtherAccount,
    ExternalLoginProblem.usernameEmpty => l10n.usernameEmpty,
    ExternalLoginProblem.usernameInvalid => l10n.usernameInvalid,
    ExternalLoginProblem.usernameTaken => l10n.usernameTaken,
    ExternalLoginProblem.usernameRejected => l10n.usernameRejected,
  };
}

/// Czy krok logowania zewnętrznego zastępuje kartę logowania hasłem.
bool externalLoginTakesOver(ExternalLoginStep step) => switch (step) {
  ExternalLoginStep.browser ||
  ExternalLoginStep.exchanging ||
  ExternalLoginStep.twoFactor ||
  ExternalLoginStep.username ||
  ExternalLoginStep.done => true,
  _ => false,
};

/// Usługi logowania pod formularzem hasła: „lub”, przyciski usług serwera i „inna metoda
/// w przeglądarce”. CAS ma tylko informację, bez przycisku ([startsInApp]). Na web (logowanie
/// zewnętrzne niedostępne) nic nie pokazuje.
class ExternalLoginButtons extends StatelessWidget {
  const ExternalLoginButtons({required this.enabled, super.key});

  /// Fałsz w czasie logowania hasłem.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<ExternalLoginCubit>();
    if (!cubit.isSupported) return const SizedBox.shrink();
    final state = context.watch<ExternalLoginCubit>().state;
    // Do odpowiedzi serwera nic nie pokazujemy, żeby karta nie skakała.
    if (state.step == ExternalLoginStep.idle ||
        state.step == ExternalLoginStep.loading) {
      return const SizedBox.shrink();
    }
    final active = enabled && !state.busy;
    final problem = externalLoginProblemText(l10n, state);
    final gap = SizedBox(height: m.spacing(8));
    final cas = state.services.any((s) => !startsInApp(s));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: m.spacing(24)),
        EntryDivider(l10n.loginOr),
        SizedBox(height: m.spacing(16)),
        if (problem != null) ...[
          EntryNotice(
            problem,
            kind: state.problem == ExternalLoginProblem.cancelled
                ? EntryNoticeKind.info
                : EntryNoticeKind.error,
          ),
          SizedBox(height: m.spacing(16)),
        ],
        if (cas) ...[
          EntryNotice(
            l10n.externalLoginCasUnavailable,
            kind: EntryNoticeKind.info,
          ),
          SizedBox(height: m.spacing(16)),
        ],
        for (final service in [
          ...state.services.where(startsInApp),
          LoginService.browser,
        ]) ...[
          _ServiceButton(
            service: service,
            onPressed: active ? () => cubit.start(service) : null,
          ),
          gap,
        ],
      ],
    );
  }
}

class _ServiceButton extends StatelessWidget {
  const _ServiceButton({required this.service, required this.onPressed});

  final LoginService service;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final text = loginServiceButton(context.l10n, service);
    // Bez własnego Semantics: etykietę daje tekst, a węzeł przycisku zostaje
    // fokusowalny i z akcją naciśnięcia (A11Y-01, próba z AT-SPI).
    return RcButton(
      variant: RcButtonVariant.secondary,
      onPressed: onPressed,
      child: Builder(
        // Kolor ikony jak tekst przycisku (zależy od stanu i wariantu).
        builder: (context) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              loginServiceIcon(service),
              size: m.iconSize,
              color: DefaultTextStyle.of(context).style.color,
            ),
            SizedBox(width: m.spacing(8)),
            Flexible(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

/// Karta w miejscu logowania hasłem na czas logowania zewnętrznego: czekanie na okno
/// przeglądarki, wymiana tokenu, kod 2FA albo wybór nazwy użytkownika.
class ExternalLoginCard extends StatelessWidget {
  const ExternalLoginCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ExternalLoginCubit>().state;
    switch (state.step) {
      case ExternalLoginStep.twoFactor:
        return const _ExternalTwoFactor();
      case ExternalLoginStep.username:
        return const _UsernameCard();
      case ExternalLoginStep.browser:
      case ExternalLoginStep.exchanging:
      case ExternalLoginStep.done:
      case ExternalLoginStep.idle:
      case ExternalLoginStep.loading:
      case ExternalLoginStep.choosing:
        return _WaitingCard(state: state);
    }
  }
}

/// Kod 2FA przy wymianie tokenu (SAML, link `auth`): ta sama karta co przy haśle.
class _ExternalTwoFactor extends StatefulWidget {
  const _ExternalTwoFactor();

  @override
  State<_ExternalTwoFactor> createState() => _ExternalTwoFactorState();
}

class _ExternalTwoFactorState extends State<_ExternalTwoFactor> {
  final _card = GlobalKey<TwoFactorCardState>();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<ExternalLoginCubit>();
    final state = context.watch<ExternalLoginCubit>().state;
    final invalid = state.problem == ExternalLoginProblem.rejected;
    return BlocListener<ExternalLoginCubit, ExternalLoginState>(
      listenWhen: (previous, current) =>
          previous.busy &&
          !current.busy &&
          current.step == ExternalLoginStep.twoFactor,
      listener: (context, state) => _card.currentState?.responded(
        invalidCode: state.problem == ExternalLoginProblem.rejected,
      ),
      child: TwoFactorCard(
        key: _card,
        method: state.method,
        busy: state.busy,
        error: invalid
            ? l10n.errorInvalidCode
            : externalLoginProblemText(l10n, state),
        onSubmit: (code) {
          if (code.trim().isEmpty) return;
          cubit.submitCode(code);
        },
        onBack: cubit.cancel,
      ),
    );
  }
}

/// Okno logowania otwarte (albo trwa wymiana tokenu): opis i „Przerwij”; Esc to samo.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.state});

  final ExternalLoginState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<ExternalLoginCubit>();
    final inBrowser = state.step == ExternalLoginStep.browser;
    final service = state.service;
    final done = state.step == ExternalLoginStep.done;
    return Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) => done ? null : cubit.cancel(),
        ),
      },
      child: Focus(
        autofocus: true,
        child: RcCard(
          title: Text(
            service == null
                ? l10n.loginTitle
                : loginServiceButton(l10n, service),
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EntryProgress(
                inBrowser ? l10n.externalLoginWaiting : l10n.loginSigningIn,
              ),
              if (inBrowser) ...[
                SizedBox(height: m.spacing(16)),
                Text(l10n.externalLoginWaitingHint),
              ],
            ],
          ),
          footer: EntryButtons(
            children: [
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: done ? null : cubit.cancel,
                child: Text(l10n.externalLoginAbort),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pierwsze logowanie konta bez nazwy użytkownika (KS-11): pole z propozycją serwera.
class _UsernameCard extends StatefulWidget {
  const _UsernameCard();

  @override
  State<_UsernameCard> createState() => _UsernameCardState();
}

class _UsernameCardState extends State<_UsernameCard> {
  late final _name = TextEditingController(
    text: context.read<ExternalLoginCubit>().state.usernameSuggestion ?? '',
  );
  final _focus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() =>
      context.read<ExternalLoginCubit>().submitUsername(_name.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<ExternalLoginCubit>();
    final state = context.watch<ExternalLoginCubit>().state;
    final fieldError = switch (state.problem) {
      ExternalLoginProblem.usernameEmpty ||
      ExternalLoginProblem.usernameInvalid ||
      ExternalLoginProblem.usernameTaken ||
      ExternalLoginProblem.usernameRejected => externalLoginProblemText(
        l10n,
        state,
      ),
      _ => null,
    };
    final otherError = fieldError == null
        ? externalLoginProblemText(l10n, state)
        : null;
    return BlocListener<ExternalLoginCubit, ExternalLoginState>(
      listenWhen: (previous, current) =>
          (previous.busy && !current.busy) ||
          (current.problem != null && previous.problem != current.problem),
      listener: (context, state) =>
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _focus.requestFocus();
          }),
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) => state.busy ? null : cubit.cancel(),
          ),
        },
        child: RcCard(
          title: Text(l10n.usernameTitle),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.usernameHint),
              SizedBox(height: m.spacing(16)),
              RcTextField(
                controller: _name,
                focusNode: _focus,
                label: l10n.usernameLabel,
                isRequired: true,
                autofocus: true,
                enabled: !state.busy,
                autocorrect: false,
                enableSuggestions: false,
                errorText: fieldError,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newUsername],
                onSubmitted: (_) => _submit(),
              ),
              if (otherError != null) ...[
                SizedBox(height: m.spacing(16)),
                EntryNotice(otherError, kind: EntryNoticeKind.error),
              ],
            ],
          ),
          footer: EntryButtons(
            children: [
              RcButton(
                onPressed: state.busy ? null : _submit,
                child: Text(
                  state.busy ? l10n.usernameSaving : l10n.usernameSave,
                ),
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: state.busy ? null : cubit.cancel,
                child: Text(l10n.cancel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Komunikat „zalogowano jako…” po wejściu na konto przez usługę zewnętrzną albo link:
/// użytkownik widzi, na czyje konto trafił (strona logowania mogła oddać zapamiętaną sesję
/// przeglądarki albo podsunięty token).
String signedInMessage(AppLocalizations l10n, Session session) {
  final me = session.me;
  final host = session.baseUrl.host;
  final name = me.name?.trim() ?? '';
  return name.isEmpty || name == me.username
      ? l10n.signedInAsUsername(me.username, host)
      : l10n.signedInAs(name, me.username, host);
}

/// Pokazuje [signedInMessage] w głównym pasku komunikatów aplikacji (zostaje po przejściu
/// do listy pokoi).
void showSignedIn(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Session session,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(signedInMessage(l10n, session))));
}
