import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_texts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść wiadomości, której nie da się odszyfrować: klucz i opis stanu
/// (`E2eMessageState` od `waitingForKey` do `unsupported`). Bez [state] (wiadomość jeszcze
/// nieprzetworzona albo klient bez E2EE): „Zaszyfrowana wiadomość”.
class E2eUndecryptableBody extends StatelessWidget {
  const E2eUndecryptableBody({required this.state, super.key});

  final E2eMessageState? state;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final text =
        e2eMessageStateText(context.l10n, state) ?? context.l10n.sysEncrypted;
    final retryable = state?.retryable ?? false;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          retryable ? RcIcons.clock : RcIcons.key,
          size: m.iconSizeSmall,
          color: c.fontHint,
        ),
        SizedBox(width: m.spacing(4)),
        Flexible(
          child: Text(
            text,
            style: t.p2.copyWith(
              color: c.fontHint,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }
}

/// Wiadomość zatrzymana przez szyfrowanie (`Message.sendBlock`): powód i co można zrobić.
///
/// Czekająca (`waiting`) wyjdzie sama, więc ma tylko „Odrzuć”. Odrzucona (`failed`) ma też
/// „Ponów”, poza `filesDisabled`, której ponowienie nic nie zmieni. „Wyślij bez szyfrowania”
/// tylko przy `encryptionDisabled` ([onSendUnencrypted]).
class E2eSendBlockNotice extends StatelessWidget {
  const E2eSendBlockNotice({
    required this.reason,
    required this.failed,
    required this.onDiscard,
    this.onRetry,
    this.onSendUnencrypted,
    super.key,
  });

  final E2eSendBlockReason reason;
  final bool failed;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;
  final VoidCallback? onSendUnencrypted;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final color = failed ? c.fontDanger : c.fontSecondaryInfo;
    final canRetry = failed && reason != E2eSendBlockReason.filesDisabled;
    final unencrypted =
        failed && reason == E2eSendBlockReason.encryptionDisabled;
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? RcIcons.warning : RcIcons.clock,
              size: m.iconSizeSmall,
              color: color,
            ),
            SizedBox(width: m.spacing(4)),
            Flexible(
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  e2eSendBlockText(l10n, reason),
                  style: t.c1.copyWith(color: color),
                ),
              ),
            ),
          ],
        ),
        if (canRetry)
          RcButton(
            onPressed: onRetry,
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            child: Text(l10n.messageTileRetry),
          ),
        if (unencrypted)
          RcButton(
            onPressed: onSendUnencrypted,
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            child: Text(l10n.e2eSendUnencrypted),
          ),
        RcButton(
          onPressed: onDiscard,
          variant: RcButtonVariant.secondaryDanger,
          size: RcButtonSize.small,
          child: Text(l10n.e2eDiscard),
        ),
      ],
    );
  }
}

/// Pyta o zgodę i wysyła jawnie wiadomości pokoju [rid] napisane, gdy był szyfrowany.
/// Bez zgody nic nie wychodzi.
Future<void> confirmSendUnencrypted(
  BuildContext context, {
  required E2eeCubit cubit,
  required String rid,
}) async {
  final l10n = context.l10n;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (context) => RcModal(
      title: l10n.e2eSendUnencryptedTitle,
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
          child: Text(l10n.e2eSendUnencrypted),
        ),
      ],
      child: Text(l10n.e2eSendUnencryptedBody),
    ),
  );
  if (!(confirmed ?? false) || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  String? error;
  try {
    await cubit.allowPlaintext(rid);
  } on RcException catch (e) {
    error =
        '${l10n.e2eSendUnencryptedFailed} '
        '${failureMessage(l10n, Failure.fromRc(e))}';
  } on E2eException {
    error = l10n.e2eSendUnencryptedFailed;
  }
  if (error != null) messenger?.showSnackBar(SnackBar(content: Text(error)));
}
