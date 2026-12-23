import 'package:flutchat/src/account_access/password_reset_cubit.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Prośba o link do zmiany hasła (KS-08) na wybranym serwerze.
class PasswordResetPage extends StatelessWidget {
  const PasswordResetPage({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final server = context.select<ServerCubit, ServerInfo?>(
      (cubit) => cubit.state.server,
    );
    if (server == null) return const Scaffold();
    return BlocProvider(
      key: ValueKey(server.baseUrl),
      create: (context) => PasswordResetCubit(
        api: context.read<RcServerApi>(),
        baseUrl: server.baseUrl,
      ),
      child: PasswordResetView(server: server, onBack: onBack),
    );
  }
}

/// Wygląd resetu hasła; [PasswordResetCubit] musi być nad nim.
class PasswordResetView extends StatefulWidget {
  const PasswordResetView({
    required this.server,
    required this.onBack,
    super.key,
  });

  final ServerInfo server;
  final VoidCallback onBack;

  @override
  State<PasswordResetView> createState() => _PasswordResetViewState();
}

class _PasswordResetViewState extends State<PasswordResetView> {
  late final TextEditingController _email;
  final _focus = FocusNode();
  bool _attempted = false;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(
      text: context.read<PasswordResetCubit>().state.email,
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final cubit = context.read<PasswordResetCubit>();
    if (!cubit.state.emailValid) {
      setState(() => _attempted = true);
      _focus.requestFocus();
      return;
    }
    cubit.send();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<PasswordResetCubit>();
    final state = context.watch<PasswordResetCubit>().state;
    final gap = SizedBox(height: m.spacing(16));
    final sending = state.status == PasswordResetStatus.sending;
    final back = RcButton(
      variant: RcButtonVariant.secondary,
      onPressed: sending ? null : widget.onBack,
      child: Text(l10n.registerBackToLogin),
    );
    final Widget card;
    switch (state.status) {
      case PasswordResetStatus.sent:
        card = RcCard(
          title: Text(l10n.resetTitle),
          body: EntryNotice(l10n.resetSent, kind: EntryNoticeKind.info),
          footer: EntryButtons(
            children: [
              RcButton(
                autofocus: true,
                onPressed: widget.onBack,
                child: Text(l10n.registerBackToLogin),
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: cubit.again,
                child: Text(l10n.resetSendAgain),
              ),
            ],
          ),
        );
      case PasswordResetStatus.unavailable:
        card = RcCard(
          title: Text(l10n.resetTitle),
          body: EntryNotice(l10n.resetUnavailable, kind: EntryNoticeKind.info),
          footer: EntryButtons(
            children: [
              RcButton(
                autofocus: true,
                onPressed: widget.onBack,
                child: Text(l10n.registerBackToLogin),
              ),
            ],
          ),
        );
      case PasswordResetStatus.editing:
      case PasswordResetStatus.sending:
      case PasswordResetStatus.failed:
        final failure = state.failure;
        final invalid = _attempted && !state.emailValid;
        card = RcCard(
          title: Text(l10n.resetTitle),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.resetBody),
              gap,
              RcTextField(
                controller: _email,
                focusNode: _focus,
                label: l10n.registerEmail,
                isRequired: true,
                autofocus: true,
                enabled: !sending,
                errorText: invalid
                    ? (state.email.trim().isEmpty
                          ? l10n.registerRequired
                          : l10n.registerEmailInvalid)
                    : null,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                autofillHints: const [AutofillHints.email],
                onChanged: cubit.setEmail,
                onSubmitted: (_) => _send(),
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
          footer: EntryButtons(
            children: [
              RcButton(
                onPressed: sending ? null : _send,
                child: Text(sending ? l10n.resetSending : l10n.resetSend),
              ),
              back,
            ],
          ),
        );
    }
    return EntryLayout(
      header: [EntryServerName(server: widget.server)],
      // Esc jak „Wróć do logowania”; pod Scaffold, który sam zatrzymałby zamiar.
      card: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) => sending ? null : widget.onBack(),
          ),
        },
        child: card,
      ),
    );
  }
}
