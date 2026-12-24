import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Co przepadnie po wylogowaniu wszystkich kont. Bez treści i bez hasła szyfrowania: okno
/// widzi każdy, kto trzyma zablokowane urządzenie.
@immutable
final class ForgetSummary {
  const ForgetSummary({
    this.accounts = 0,
    this.unsentMessages = 0,
    this.uploads = 0,
    this.unsavedE2ePassword = false,
  });

  final int accounts;
  final int unsentMessages;
  final int uploads;

  /// Któreś konto ma niezapisane hasło szyfrowania end-to-end.
  final bool unsavedE2ePassword;
}

/// Sesji któregoś konta nie udało się skasować z magazynu haseł: kod zostaje, bo po
/// ponownym uruchomieniu konto wróciłoby bez kodu.
final class ForgetIncomplete implements Exception {
  const ForgetIncomplete();
}

/// Działania „Nie pamiętam kodu”: podsumowanie strat i wylogowanie wszystkich kont.
final class ForgotPinActions {
  const ForgotPinActions({required this.summary, required this.logOutAll});

  /// Działania na kontach z [session]; po wylogowaniu [afterLogout] (usunięcie kodu).
  /// Gdy [sessions] nie skasował którejś sesji, [logOutAll] rzuca [ForgetIncomplete], a kod
  /// zostaje; ponowne wywołanie ponawia kasowanie.
  factory ForgotPinActions.forSession(
    SessionCubit session, {
    required Future<void> Function() afterLogout,
    DeletionAware? sessions,
  }) => ForgotPinActions(
    summary: () async {
      final state = await _restored(session);
      var unsent = 0;
      var uploads = 0;
      var unsaved = false;
      for (final account in state.openAccounts) {
        final risks = await logoutRisks(account);
        unsent += risks.unsentMessages;
        uploads += risks.uploads;
        unsaved = unsaved || risks.unsavedPassword != null;
      }
      return ForgetSummary(
        accounts: state.accounts.length,
        unsentMessages: unsent,
        uploads: uploads,
        unsavedE2ePassword: unsaved,
      );
    },
    logOutAll: () async {
      final state = await _restored(session);
      for (final key in [for (final entry in state.accounts) entry.key]) {
        await session.logOutAccount(key);
      }
      // Konto, którego wylogowanie jeszcze trwa (zaczęte przed blokadą), zostaje na
      // liście; skasowanie kodu otworzyłoby je bez kodu.
      if (session.state.accounts.isNotEmpty) return;
      if (sessions != null &&
          sessions.undeleted.isNotEmpty &&
          !await sessions.retryDeletes()) {
        throw const ForgetIncomplete();
      }
      await afterLogout();
    },
  );

  final Future<ForgetSummary> Function() summary;
  final Future<void> Function() logOutAll;

  static Future<SessionState> _restored(SessionCubit session) async =>
      session.state.status == SessionStatus.restoring
      ? session.stream.firstWhere((s) => s.status != SessionStatus.restoring)
      : session.state;
}

/// Ostrzeżenie przed wylogowaniem wszystkich kont, a po zgodzie samo wylogowanie. Nic nie
/// dzieje się bez wyraźnego potwierdzenia.
Future<void> showForgotPinDialog(
  BuildContext context,
  ForgotPinActions actions,
) async {
  final summary = await actions.summary();
  if (!context.mounted) return;
  final confirmed = await showRcModal<bool>(
    context: context,
    useRootNavigator: false,
    builder: (context) => _ForgotPinDialog(summary: summary),
  );
  if (!(confirmed ?? false) || !context.mounted) return;
  await showRcModal<void>(
    context: context,
    useRootNavigator: false,
    dismissible: false,
    builder: (context) => _LoggingOut(run: actions.logOutAll),
  );
}

class _ForgotPinDialog extends StatelessWidget {
  const _ForgotPinDialog({required this.summary});

  final ForgetSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return RcModal(
      title: l10n.appLockForgotTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          autofocus: true,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.appLockForgotConfirm(summary.accounts)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(16),
        children: [
          Text(l10n.appLockForgotBody(summary.accounts)),
          E2eeWarning(l10n.appLockForgotHistory, danger: true),
          if (summary.unsavedE2ePassword)
            E2eeWarning(l10n.appLockForgotE2ee, danger: true),
          if (summary.unsentMessages > 0)
            E2eeWarning(l10n.logoutUnsent(summary.unsentMessages)),
          if (summary.uploads > 0)
            E2eeWarning(l10n.logoutUploads(summary.uploads)),
          Text(l10n.appLockForgotServer),
        ],
      ),
    );
  }
}

/// Postęp wylogowania; zamyka się sam po końcu. Gdy sesji nie udało się skasować, mówi to
/// wprost i pozwala spróbować ponownie (kod zostaje).
class _LoggingOut extends StatefulWidget {
  const _LoggingOut({required this.run});

  final Future<void> Function() run;

  @override
  State<_LoggingOut> createState() => _LoggingOutState();
}

class _LoggingOutState extends State<_LoggingOut> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    setState(() => _failed = false);
    widget.run().then(
      (_) {
        if (mounted) Navigator.pop(context);
      },
      onError: (Object error) {
        debugPrint('Nie pamiętam kodu: ${error.runtimeType}');
        if (mounted) setState(() => _failed = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_failed) {
      return RcModal(
        title: l10n.appLockForgotFailedTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
          RcButton(
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: _start,
            child: Text(l10n.retry),
          ),
        ],
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(l10n.appLockForgotFailed),
        ),
      );
    }
    return RcModal(
      title: l10n.appLockLoggingOut,
      showCloseButton: false,
      child: Center(child: RcLoadingIndicator(label: l10n.appLockLoggingOut)),
    );
  }
}
