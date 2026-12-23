import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/login/entry_settings_cubit.dart';
import 'package:flutchat/src/login/external_login_view.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutchat/src/login/two_factor_card.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Logowanie na wybranym serwerze: hasło, usługi zewnętrzne (KS-10/KS-11), linki do rejestracji
/// i resetu hasła. Po wejściu na konto przekierowanie prowadzi do listy pokoi.
class LoginPage extends StatelessWidget {
  const LoginPage({
    this.onRegister,
    this.onResetPassword,
    this.initialUser,
    super.key,
  });

  /// Przejście do rejestracji i resetu hasła (null: bez linku).
  final VoidCallback? onRegister;
  final VoidCallback? onResetPassword;

  /// Login do wpisania (np. po założeniu konta); inaczej login odrzuconej sesji.
  final String? initialUser;

  @override
  Widget build(BuildContext context) {
    final server = context.select<ServerCubit, ServerInfo?>(
      (cubit) => cubit.state.server,
    );
    // Przekierowanie nie wpuszcza tu bez serwera; brak może trwać tylko jedną klatkę.
    if (server == null) return const Scaffold();
    final session = context.read<SessionCubit>();
    final api = context.read<RcServerApi>();
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    return MultiBlocProvider(
      key: ValueKey(server.baseUrl),
      providers: [
        BlocProvider(
          create: (context) => LoginCubit(
            api,
            baseUrl: server.baseUrl,
            onSession: session.signIn,
            initialUser:
                initialUser ?? session.state.rejected?.me.username ?? '',
          ),
        ),
        BlocProvider(
          create: (_) =>
              EntrySettingsCubit(api, baseUrl: server.baseUrl)..load(),
        ),
        BlocProvider(
          create: (context) => context.read<ExternalLoginFactory>().create(
            baseUrl: server.baseUrl,
            onSession: (account) async {
              final opened = await session.signIn(account);
              if (opened) showSignedIn(messenger, l10n, account);
              return opened;
            },
          ),
        ),
      ],
      child: LoginView(
        server: server,
        onRegister: onRegister,
        onResetPassword: onResetPassword,
      ),
    );
  }
}

/// Komunikat błędu logowania: konto niezatwierdzone i niepotwierdzony e-mail mają własne
/// teksty (serwer odrzuca je tak samo jak złe hasło, HTTP 401).
String loginFailureMessage(AppLocalizations l10n, Failure failure) =>
    switch (failure.code) {
      LoginErrorCodes.notActivated => l10n.loginNotActivated,
      LoginErrorCodes.emailNotVerified => l10n.loginEmailNotVerified,
      _ => failureMessage(l10n, failure),
    };

/// Wygląd logowania dla [server]; [LoginCubit], [EntrySettingsCubit] i [ExternalLoginCubit]
/// muszą być nad nim. Po wczytaniu ustawień serwera pobiera listę usług logowania.
class LoginView extends StatefulWidget {
  const LoginView({
    required this.server,
    this.onRegister,
    this.onResetPassword,
    super.key,
  });

  final ServerInfo server;
  final VoidCallback? onRegister;
  final VoidCallback? onResetPassword;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  /// Linki systemowe; null w testach bez nich.
  LinkHub? _links;

  /// Link czeka, aż logowanie zewnętrzne skończy wczytywać usługi albo inną próbę.
  StreamSubscription<ExternalLoginState>? _external;

  @override
  void initState() {
    super.initState();
    final settings = context.read<EntrySettingsCubit>().state;
    if (settings.resolved) _loadServices(settings);
    _links = context.read<LinkHub?>();
    if (_links != null) {
      _links!.pendingLogin.addListener(_takeLink);
      _external = context.read<ExternalLoginCubit>().stream.listen(
        (_) => _takeLink(),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeLink());
    }
  }

  @override
  void dispose() {
    _links?.pendingLogin.removeListener(_takeLink);
    unawaited(_external?.cancel());
    super.dispose();
  }

  /// Link logowania z systemu (już potwierdzony w oknie zgody) dla tego serwera.
  void _takeLink() {
    if (!mounted) return;
    final external = context.read<ExternalLoginCubit>();
    final step = external.state.step;
    if (external.state.busy ||
        (step != ExternalLoginStep.idle &&
            step != ExternalLoginStep.choosing)) {
      return;
    }
    final link = _links?.takeLogin(widget.server.baseUrl);
    if (link != null) unawaited(external.loginWithLink(link));
  }

  void _loadServices(EntrySettingsState settings) {
    final external = context.read<ExternalLoginCubit>();
    if (external.state.step != ExternalLoginStep.idle) return;
    external.useSettings(settings.settings ?? const ServerSettings({}));
    unawaited(external.loadServices());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final server = widget.server;
    final step = context.select<LoginCubit, LoginStep>(
      (cubit) => cubit.state.step,
    );
    final externalStep = context.select<ExternalLoginCubit, ExternalLoginStep>(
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
    final Widget card;
    if (step == LoginStep.twoFactor) {
      card = const _TwoFactorForm();
    } else if (externalLoginTakesOver(externalStep)) {
      card = const ExternalLoginCard();
    } else {
      card = _CredentialsForm(
        onRegister: widget.onRegister,
        onResetPassword: widget.onResetPassword,
      );
    }
    return BlocListener<EntrySettingsCubit, EntrySettingsState>(
      listenWhen: (previous, current) => !previous.resolved && current.resolved,
      listener: (context, settings) => _loadServices(settings),
      child: EntryLayout(
        header: [
          _Workspace(server: server),
          if (server.baseUrl.scheme == 'http')
            EntryNotice(l10n.serverInsecure, kind: EntryNoticeKind.warning),
          if (versionWarning != null)
            EntryNotice(versionWarning, kind: EntryNoticeKind.warning),
        ],
        card: card,
      ),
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
  const _CredentialsForm({this.onRegister, this.onResetPassword});

  final VoidCallback? onRegister;
  final VoidCallback? onResetPassword;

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
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final state = context.watch<LoginCubit>().state;
    final settings = context.watch<EntrySettingsCubit>().state;
    final failure = state.failure;
    final gap = SizedBox(height: m.spacing(16));
    final onReset = widget.onResetPassword;
    final onRegister = widget.onRegister;
    final registrationText = settings.registrationText;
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
            // Jak w oryginale: link pod hasłem, przy prawej krawędzi.
            if (settings.canResetPassword && onReset != null) ...[
              SizedBox(height: m.spacing(8)),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: EntryLink(
                  text: l10n.loginForgotPassword,
                  onPressed: state.busy ? null : onReset,
                ),
              ),
            ],
            if (failure != null) ...[
              gap,
              EntryNotice(
                loginFailureMessage(l10n, failure),
                kind: EntryNoticeKind.error,
              ),
            ],
          ],
        ),
      ),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EntryButtons(
            children: [
              RcButton(
                onPressed: state.busy ? null : _submit,
                child: Text(
                  state.busy ? l10n.loginSigningIn : l10n.loginSubmit,
                ),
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
          if (settings.canRegister && onRegister != null) ...[
            gap,
            Wrap(
              spacing: m.spacing(4),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.loginNewHere,
                  style: t.p2.copyWith(color: c.fontSecondaryInfo),
                ),
                EntryLink(
                  text: l10n.loginCreateAccount,
                  onPressed: state.busy ? null : onRegister,
                ),
              ],
            ),
          ] else if (registrationText.isNotEmpty) ...[
            gap,
            Text(
              registrationText,
              style: t.p2.copyWith(color: c.fontSecondaryInfo),
            ),
          ],
          ExternalLoginButtons(enabled: !state.busy),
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

/// Drugi składnik logowania hasłem.
class _TwoFactorForm extends StatefulWidget {
  const _TwoFactorForm();

  @override
  State<_TwoFactorForm> createState() => _TwoFactorFormState();
}

class _TwoFactorFormState extends State<_TwoFactorForm> {
  final _card = GlobalKey<TwoFactorCardState>();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<LoginCubit>();
    final state = context.watch<LoginCubit>().state;
    final failure = state.failure;
    return BlocListener<LoginCubit, LoginState>(
      listenWhen: (previous, current) =>
          previous.busy && !current.busy && current.step == LoginStep.twoFactor,
      listener: (context, state) => _card.currentState?.responded(
        invalidCode: state.failure?.kind == FailureKind.invalidCode,
      ),
      child: TwoFactorCard(
        key: _card,
        method: state.method,
        busy: state.busy,
        codeSent: state.codeSent,
        error: failure == null ? null : loginFailureMessage(l10n, failure),
        onSubmit: cubit.submitCode,
        onResend: cubit.resendCode,
        onBack: cubit.backToCredentials,
      ),
    );
  }
}
