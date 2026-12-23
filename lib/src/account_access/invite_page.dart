import 'dart:async';

import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przyjęcie zaproszenia do pokoju (KS-09) z [InviteFlow]: pytanie o obcy serwer, ważność,
/// logowanie albo rejestracja i dołączenie. Wymaga nad sobą [InviteFlow], [SessionCubit]
/// i [ServerCubit].
class InvitePage extends StatefulWidget {
  const InvitePage({
    required this.onSignIn,
    required this.onRegister,
    required this.onJoined,
    required this.onClose,
    super.key,
  });

  /// Do logowania na serwerze zaproszenia (już wybranym w [ServerCubit]).
  final VoidCallback onSignIn;

  /// Do rejestracji na serwerze zaproszenia z tokenem zaproszenia jako sekretem.
  final ValueChanged<String> onRegister;

  /// Dołączono: otworzyć pokój.
  final ValueChanged<InviteRoom> onJoined;

  /// Rezygnacja albo koniec bez dołączenia.
  final VoidCallback onClose;

  @override
  State<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<InvitePage> {
  late final InviteFlow _flow;

  /// Ekran otwarto z zaproszeniem (a nie sam adres bez niego).
  late final bool _hadInvite;

  @override
  void initState() {
    super.initState();
    _flow = context.read<InviteFlow>();
    _hadInvite = _flow.state.accept != null;
  }

  @override
  void dispose() {
    // Po dołączeniu zaproszenie jest zakończone; strona pokoju już się otwiera.
    if (_flow.state.accept?.state.status == InviteAcceptStatus.joined) {
      _flow.clear();
    }
    super.dispose();
  }

  void _close() {
    _flow.clear();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final accept = context.select<InviteFlow, InviteAcceptCubit?>(
      (flow) => flow.state.accept,
    );
    if (accept == null) {
      // Zaproszenie skończyło się na tym ekranie: zaraz go opuszczamy.
      if (_hadInvite) return const Scaffold();
      return _InviteMissing(onClose: widget.onClose);
    }
    return BlocProvider.value(
      value: accept,
      child: InviteView(
        onSignIn: widget.onSignIn,
        onRegister: widget.onRegister,
        onJoined: widget.onJoined,
        onClose: _close,
      ),
    );
  }
}

/// Adres `/zaproszenie` otwarty bez zaproszenia (np. wpisany ręcznie w przeglądarce).
class _InviteMissing extends StatelessWidget {
  const _InviteMissing({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return EntryLayout(
      card: _Dismissible(
        onDismiss: onClose,
        child: RcCard(
          title: Text(l10n.inviteTitle),
          body: EntryNotice(l10n.inviteInvalid, kind: EntryNoticeKind.error),
          footer: EntryButtons(
            children: [
              RcButton(
                autofocus: true,
                onPressed: onClose,
                child: Text(l10n.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gdzie jest użytkownik względem serwera zaproszenia.
enum _Account { none, here, elsewhere }

/// Wygląd zaproszenia; nad nim [InviteAcceptCubit] (z [InviteFlow.state]), [InviteFlow],
/// [SessionCubit] i [ServerCubit].
class InviteView extends StatefulWidget {
  const InviteView({
    required this.onSignIn,
    required this.onRegister,
    required this.onJoined,
    required this.onClose,
    super.key,
  });

  final VoidCallback onSignIn;
  final ValueChanged<String> onRegister;
  final ValueChanged<InviteRoom> onJoined;
  final VoidCallback onClose;

  @override
  State<InviteView> createState() => _InviteViewState();
}

class _InviteViewState extends State<InviteView> {
  /// Sprawdzanie serwera zaproszenia przed logowaniem albo rejestracją.
  bool _preparing = false;
  String? _serverError;
  bool _autoJoinScheduled = false;

  /// Pokój z zaproszenia trafia do bazy konta dopiero z synchronizacją. Bez czekania strona
  /// pokoju mignęłaby komunikatem „nie znaleziono”; po [roomWait] otwieramy ją i tak.
  static const roomWait = Duration(seconds: 10);

  Future<void> _waitForRoom(Account account, String rid) async {
    final arrived = Completer<void>();
    void finish() {
      if (!arrived.isCompleted) arrived.complete();
    }

    // Błąd bazy albo koniec strumienia: strona pokoju pokaże własny stan.
    final subscription = account.data.rooms
        .watchRoom(rid)
        .listen(
          (entry) {
            if (entry != null) finish();
          },
          onError: (Object _) => finish(),
          onDone: finish,
        );
    try {
      await arrived.future.timeout(roomWait);
    } on TimeoutException {
      // Otwieramy mimo to; strona pokoju pokaże pokój, gdy dojdzie.
    } finally {
      unawaited(subscription.cancel());
    }
  }

  Future<void> _continue({required bool register}) async {
    final link = context.read<InviteAcceptCubit>().state.link;
    final server = context.read<ServerCubit>();
    final flow = context.read<InviteFlow>()..joinAfterLogin();
    final current = server.state.server;
    final ready =
        server.state.status == ServerStatus.ready &&
        current != null &&
        sameServer(current.baseUrl, link.target);
    if (!ready) {
      setState(() {
        _preparing = true;
        _serverError = null;
      });
      await server.check(link.target.toString());
      if (!mounted) return;
      final failure = server.state.failure;
      setState(() {
        _preparing = false;
        _serverError = server.state.status == ServerStatus.ready
            ? null
            : failureMessage(
                context.l10n,
                failure ?? const Failure(FailureKind.server),
              );
      });
      if (_serverError != null || flow.state.accept == null) return;
    }
    if (register) {
      widget.onRegister(link.token);
    } else {
      widget.onSignIn();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final state = context.watch<InviteAcceptCubit>().state;
    final flow = context.watch<InviteFlow>();
    final session = context.watch<SessionCubit>().state;
    final link = state.link;
    final host = serverLabelInline(link.target);
    final account = session.status == SessionStatus.loggedIn
        ? session.account
        : null;
    final where = account == null
        ? _Account.none
        : sameServer(account.session.baseUrl, link.target)
        ? _Account.here
        : _Account.elsewhere;
    final gap = SizedBox(height: m.spacing(16));

    if (state.status == InviteAcceptStatus.valid &&
        where == _Account.here &&
        flow.state.joinAfterLogin &&
        !flow.state.joinAttempted &&
        !_autoJoinScheduled) {
      _autoJoinScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) flow.join(account!.api);
      });
    }

    final close = RcButton(
      variant: RcButtonVariant.secondary,
      onPressed: widget.onClose,
      child: Text(l10n.cancel),
    );
    RcButton primaryClose() => RcButton(
      autofocus: true,
      onPressed: widget.onClose,
      child: Text(l10n.close),
    );

    final List<Widget> body;
    final List<Widget> buttons;
    var busy = false;
    switch (state.status) {
      case InviteAcceptStatus.confirmServer:
        body = [Text(l10n.inviteForeignServer(host))];
        buttons = [
          RcButton(
            autofocus: true,
            onPressed: context.read<InviteAcceptCubit>().validate,
            child: Text(l10n.inviteCheck),
          ),
          close,
        ];
      case InviteAcceptStatus.validating:
        body = [EntryProgress(l10n.inviteValidating)];
        buttons = [close];
      case InviteAcceptStatus.joining || InviteAcceptStatus.joined:
        busy = true;
        body = [EntryProgress(l10n.inviteJoining)];
        buttons = [];
      case InviteAcceptStatus.valid when _preparing:
        busy = true;
        body = [EntryProgress(l10n.loading)];
        buttons = [];
      case InviteAcceptStatus.valid:
        final serverError = _serverError;
        body = [
          Text(l10n.inviteValid(host)),
          if (where == _Account.elsewhere) ...[
            gap,
            EntryNotice(
              l10n.inviteOtherAccount(
                host,
                serverLabelInline(account!.session.baseUrl),
              ),
              kind: EntryNoticeKind.info,
            ),
          ],
          if (serverError != null) ...[
            gap,
            EntryNotice(serverError, kind: EntryNoticeKind.error),
          ],
        ];
        buttons = switch (where) {
          _Account.here => [
            RcButton(
              autofocus: true,
              onPressed: () => flow.join(account!.api),
              child: Text(l10n.inviteJoin),
            ),
            close,
          ],
          _Account.elsewhere => [primaryClose()],
          _Account.none => [
            RcButton(
              autofocus: true,
              onPressed: () => _continue(register: false),
              child: Text(l10n.inviteSignIn),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: () => _continue(register: true),
              child: Text(l10n.inviteRegister),
            ),
            close,
          ],
        };
      case InviteAcceptStatus.invalid:
        body = [EntryNotice(l10n.inviteInvalid, kind: EntryNoticeKind.error)];
        buttons = [primaryClose()];
      case InviteAcceptStatus.banned:
        body = [EntryNotice(l10n.inviteBanned, kind: EntryNoticeKind.error)];
        buttons = [primaryClose()];
      case InviteAcceptStatus.failed:
        final failure = state.failure;
        final title = flow.state.joinAttempted
            ? l10n.inviteJoinFailed
            : l10n.inviteFailed;
        body = [
          EntryNotice(
            failure == null ? title : '$title ${failureMessage(l10n, failure)}',
            kind: EntryNoticeKind.error,
          ),
        ];
        buttons = [
          RcButton(
            autofocus: true,
            onPressed: () =>
                flow.retry(where == _Account.here ? account!.api : null),
            child: Text(l10n.retry),
          ),
          close,
        ];
    }

    return BlocListener<InviteAcceptCubit, InviteAcceptState>(
      listenWhen: (previous, current) =>
          current.status == InviteAcceptStatus.joined &&
          previous.status != InviteAcceptStatus.joined,
      listener: (context, state) async {
        final room = state.room;
        if (room == null) return;
        final account = context.read<SessionCubit>().state.account;
        if (account != null) await _waitForRoom(account, room.rid);
        if (mounted) widget.onJoined(room);
      },
      child: EntryLayout(
        header: [
          Text(
            host,
            textAlign: TextAlign.center,
            style: t.p2.copyWith(color: c.fontSecondaryInfo),
          ),
        ],
        card: _Dismissible(
          onDismiss: busy ? null : widget.onClose,
          child: RcCard(
            title: Text(l10n.inviteTitle),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: body,
            ),
            footer: buttons.isEmpty ? null : EntryButtons(children: buttons),
          ),
        ),
      ),
    );
  }
}

/// Esc jak „Anuluj”; pod Scaffold, który sam zatrzymałby zamiar.
class _Dismissible extends StatelessWidget {
  const _Dismissible({required this.onDismiss, required this.child});

  final VoidCallback? onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      DismissIntent: CallbackAction<DismissIntent>(
        onInvoke: (_) => onDismiss?.call(),
      ),
    },
    child: child,
  );
}
