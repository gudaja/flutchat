import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/widgets.dart';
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
      child: _LoginView(server: server),
    );
  }
}

class _LoginView extends StatelessWidget {
  const _LoginView({required this.server});

  final ServerInfo server;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final step = context.select<LoginCubit, LoginStep>(
      (cubit) => cubit.state.step,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          step == LoginStep.twoFactor ? l10n.twoFactorTitle : l10n.loginTitle,
        ),
      ),
      body: Column(
        children: [
          const SessionNotices(),
          Expanded(
            child: FormColumn(
              children: [
                Text(
                  l10n.loginServer(server.name ?? server.baseUrl.host),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(server.baseUrl.toString()),
                SizedBox(height: RcMetrics.of(context).spacing(24)),
                if (step == LoginStep.twoFactor)
                  const _TwoFactorForm()
                else
                  const _CredentialsForm(),
              ],
            ),
          ),
        ],
      ),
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
  final _passwordFocus = FocusNode();
  bool _obscure = true;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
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
    final state = context.watch<LoginCubit>().state;
    final failure = state.failure;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _user,
            autofocus: _user.text.isEmpty,
            enabled: !state.busy,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: InputDecoration(
              labelText: l10n.loginUserLabel,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          SizedBox(height: RcMetrics.of(context).spacing(16)),
          TextField(
            controller: _password,
            focusNode: _passwordFocus,
            autofocus: _user.text.isNotEmpty,
            enabled: !state.busy,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: l10n.loginPasswordLabel,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure
                    ? l10n.loginShowPassword
                    : l10n.loginHidePassword,
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          SizedBox(height: RcMetrics.of(context).spacing(16)),
          if (failure != null) ...[
            ErrorText(failureMessage(l10n, failure)),
            SizedBox(height: RcMetrics.of(context).spacing(16)),
          ],
          FilledButton(
            onPressed: state.busy ? null : _submit,
            child: Text(l10n.loginSubmit),
          ),
          if (state.busy) ...[
            SizedBox(height: RcMetrics.of(context).spacing(16)),
            const LinearProgressIndicator(),
          ],
          SizedBox(height: RcMetrics.of(context).spacing(8)),
          TextButton(
            onPressed: state.busy
                ? null
                : () => context.read<ServerCubit>().change(),
            child: Text(l10n.loginChangeServer),
          ),
        ],
      ),
    );
  }
}

class _TwoFactorForm extends StatefulWidget {
  const _TwoFactorForm();

  @override
  State<_TwoFactorForm> createState() => _TwoFactorFormState();
}

class _TwoFactorFormState extends State<_TwoFactorForm> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() => context.read<LoginCubit>().submitCode(_code.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<LoginCubit>();
    final state = context.watch<LoginCubit>().state;
    final failure = state.failure;
    final isPassword = state.method == TwoFactorMethod.password;
    return BlocListener<LoginCubit, LoginState>(
      // Po błędnym kodzie pole jest czyszczone, żeby od razu wpisać nowy.
      listenWhen: (previous, current) =>
          current.failure?.kind == FailureKind.invalidCode &&
          previous.failure != current.failure,
      listener: (context, state) => _code.clear(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (state.method) {
            TwoFactorMethod.email =>
              state.codeSent ? l10n.twoFactorEmailSent : l10n.twoFactorEmail,
            TwoFactorMethod.password => l10n.twoFactorPassword,
            _ => l10n.twoFactorTotp,
          }),
          SizedBox(height: RcMetrics.of(context).spacing(16)),
          TextField(
            controller: _code,
            autofocus: true,
            enabled: !state.busy,
            obscureText: isPassword,
            autocorrect: false,
            keyboardType: isPassword
                ? TextInputType.visiblePassword
                : TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: [
              if (isPassword)
                AutofillHints.password
              else
                AutofillHints.oneTimeCode,
            ],
            decoration: InputDecoration(
              labelText: isPassword
                  ? l10n.loginPasswordLabel
                  : l10n.twoFactorCodeLabel,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          SizedBox(height: RcMetrics.of(context).spacing(16)),
          if (failure != null) ...[
            ErrorText(failureMessage(l10n, failure)),
            SizedBox(height: RcMetrics.of(context).spacing(16)),
          ],
          FilledButton(
            onPressed: state.busy ? null : _submit,
            child: Text(l10n.twoFactorVerify),
          ),
          if (state.busy) ...[
            SizedBox(height: RcMetrics.of(context).spacing(16)),
            const LinearProgressIndicator(),
          ],
          SizedBox(height: RcMetrics.of(context).spacing(8)),
          if (state.method == TwoFactorMethod.email)
            TextButton(
              onPressed: state.busy ? null : cubit.resendCode,
              child: Text(l10n.twoFactorResend),
            ),
          TextButton(
            onPressed: state.busy ? null : cubit.backToCredentials,
            child: Text(l10n.back),
          ),
        ],
      ),
    );
  }
}
