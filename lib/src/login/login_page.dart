import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Logowanie na wybranym serwerze. Po wejściu na konto przekierowanie prowadzi do listy pokoi.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final server = context.select<ServerCubit, ServerInfo?>(
      (cubit) => cubit.state.server,
    );
    // Przekierowanie nie wpuszcza tu bez serwera; brak może trwać tylko jedną klatkę.
    if (server == null) return const Scaffold();
    final session = context.read<SessionCubit>();
    return BlocProvider(
      key: ValueKey(server.baseUrl),
      create: (context) => LoginCubit(
        context.read<RcServerApi>(),
        baseUrl: server.baseUrl,
        onSession: session.signIn,
        initialUser: session.state.rejected?.me.username ?? '',
      ),
      child: LoginView(server: server),
    );
  }
}

/// Wygląd logowania dla [server]; [LoginCubit] musi być nad nim.
class LoginView extends StatelessWidget {
  const LoginView({required this.server, super.key});

  final ServerInfo server;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final step = context.select<LoginCubit, LoginStep>(
      (cubit) => cubit.state.step,
    );
    final versionWarning = switch (server.versionSupport) {
      ServerVersionSupport.supported => null,
      ServerVersionSupport.outdated => l10n.serverVersionOutdated(
        server.version,
        '${minimumServerVersion.major}.${minimumServerVersion.minor}',
      ),
      ServerVersionSupport.unknown => l10n.serverVersionUnknown,
    };
    return EntryLayout(
      header: [
        _Workspace(server: server),
        if (server.baseUrl.scheme == 'http')
          EntryNotice(l10n.serverInsecure, kind: EntryNoticeKind.warning),
        if (versionWarning != null)
          EntryNotice(versionWarning, kind: EntryNoticeKind.warning),
      ],
      card: step == LoginStep.twoFactor
          ? const _TwoFactorForm()
          : const _CredentialsForm(),
    );
  }
}

/// Logo i nazwa przestrzeni roboczej z serwera oraz jej adres.
class _Workspace extends StatelessWidget {
  const _Workspace({required this.server});

  final ServerInfo server;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final name = server.name ?? server.baseUrl.host;
    final logo = server.logo;
    // Logo domyślne to znak Rocket.Chat (nie pokazujemy go), a SVG wymagałoby
    // dodatkowej biblioteki.
    final showLogo = logo != null && !logo.isDefault && !logo.isSvg;
    // Logo ma wysokość linii nazwy, więc rośnie razem z tekstem.
    final logoHeight =
        MediaQuery.textScalerOf(context).scale(t.h2.fontSize!) * t.h2.height!;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showLogo) ...[
              Image.network(
                logo.url.toString(),
                height: logoHeight,
                semanticLabel: context.l10n.serverLogoLabel(name),
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              SizedBox(width: m.spacing(8)),
            ],
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: t.h2.copyWith(color: c.fontTitlesLabels),
                ),
              ),
            ),
          ],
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

class _CredentialsForm extends StatefulWidget {
  const _CredentialsForm();

  @override
  State<_CredentialsForm> createState() => _CredentialsFormState();
}

class _CredentialsFormState extends State<_CredentialsForm> {
  late final _user = TextEditingController(
    text: context.read<LoginCubit>().state.user,
  );
  final _password = TextEditingController();
  final _userFocus = FocusNode();
  final _passwordFocus = FocusNode();

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    _userFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _submit() => context.read<LoginCubit>().submit(
    user: _user.text,
    password: _password.text,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final state = context.watch<LoginCubit>().state;
    final failure = state.failure;
    final gap = SizedBox(height: m.spacing(16));
    final card = RcCard(
      title: Text(l10n.loginTitle),
      body: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RcTextField(
              controller: _user,
              focusNode: _userFocus,
              label: l10n.loginUserLabel,
              isRequired: true,
              autofocus: _user.text.isEmpty,
              enabled: !state.busy,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            gap,
            RcPasswordField(
              controller: _password,
              focusNode: _passwordFocus,
              label: l10n.loginPasswordLabel,
              isRequired: true,
              showLabel: l10n.loginShowPassword,
              hideLabel: l10n.loginHidePassword,
              autofocus: _user.text.isNotEmpty,
              enabled: !state.busy,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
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
            onPressed: state.busy ? null : _submit,
            child: Text(state.busy ? l10n.loginSigningIn : l10n.loginSubmit),
          ),
          RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: state.busy
                ? null
                : () => context.read<ServerCubit>().change(),
            child: Text(l10n.loginChangeServer),
          ),
        ],
      ),
    );
    return BlocListener<LoginCubit, LoginState>(
      // Pola są wyłączone w czasie logowania i tracą fokus; po błędzie wraca on do pola,
      // które trzeba poprawić.
      listenWhen: (previous, current) =>
          previous.busy && !current.busy && current.failure != null,
      listener: (context, state) => _focusAfterBusy(
        _user.text.trim().isEmpty ? _userFocus : _passwordFocus,
      ),
      child: card,
    );
  }
}

/// Fokus po odblokowaniu formularza: pole wyłączone w czasie żądania przyjmie go dopiero
/// po przebudowie.
void _focusAfterBusy(FocusNode node) =>
    WidgetsBinding.instance.addPostFrameCallback((_) => node.requestFocus());

class _TwoFactorForm extends StatefulWidget {
  const _TwoFactorForm();

  @override
  State<_TwoFactorForm> createState() => _TwoFactorFormState();
}

class _TwoFactorFormState extends State<_TwoFactorForm> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _submit() => context.read<LoginCubit>().submitCode(_code.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<LoginCubit>();
    final state = context.watch<LoginCubit>().state;
    final failure = state.failure;
    final isPassword = state.method == TwoFactorMethod.password;
    final gap = SizedBox(height: m.spacing(16));
    final label = isPassword
        ? l10n.loginPasswordLabel
        : l10n.twoFactorCodeLabel;
    final field = isPassword
        ? RcPasswordField(
            controller: _code,
            focusNode: _codeFocus,
            label: label,
            isRequired: true,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            autofocus: true,
            enabled: !state.busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          )
        : RcTextField(
            controller: _code,
            focusNode: _codeFocus,
            label: label,
            isRequired: true,
            autofocus: true,
            enabled: !state.busy,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _submit(),
          );
    return BlocListener<LoginCubit, LoginState>(
      // Pole jest wyłączone w czasie żądania i traci fokus; po odpowiedzi bez przejścia
      // dalej wraca on do pola. Po błędnym kodzie pole jest czyszczone.
      listenWhen: (previous, current) =>
          previous.busy && !current.busy && current.step == LoginStep.twoFactor,
      listener: (context, state) {
        if (state.failure?.kind == FailureKind.invalidCode) _code.clear();
        _focusAfterBusy(_codeFocus);
      },
      // Esc wraca do loginu i hasła, jak przycisk „Wróć”.
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) => state.busy ? null : cubit.backToCredentials(),
          ),
        },
        child: RcCard(
          title: Text(l10n.twoFactorTitle),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(switch (state.method) {
                TwoFactorMethod.email =>
                  state.codeSent
                      ? l10n.twoFactorEmailSent
                      : l10n.twoFactorEmail,
                TwoFactorMethod.password => l10n.twoFactorPassword,
                _ => l10n.twoFactorTotp,
              }),
              gap,
              field,
              if (failure != null) ...[
                gap,
                EntryNotice(
                  failureMessage(l10n, failure),
                  kind: EntryNoticeKind.error,
                ),
              ],
            ],
          ),
          footer: EntryButtons(
            children: [
              RcButton(
                onPressed: state.busy ? null : _submit,
                child: Text(
                  state.busy ? l10n.twoFactorChecking : l10n.twoFactorVerify,
                ),
              ),
              if (state.method == TwoFactorMethod.email)
                RcButton(
                  variant: RcButtonVariant.secondary,
                  onPressed: state.busy ? null : cubit.resendCode,
                  child: Text(l10n.twoFactorResend),
                ),
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: state.busy ? null : cubit.backToCredentials,
                child: Text(l10n.back),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
