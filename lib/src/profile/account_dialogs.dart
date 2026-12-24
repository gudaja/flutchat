import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/profile/own_account_cubit.dart';
import 'package:flutchat/src/profile/second_factor.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okno drugiego składnika (hasło, kod z aplikacji albo z e-maila) dla operacji czekającej
/// w [cubit]. Zamyka się samo, gdy prośba zniknie ze stanu (operacja skończona albo błąd);
/// zamknięcie przez użytkownika woła [cancel].
Future<void> showSecondFactorDialog<S>(
  BuildContext context,
  BlocBase<S> cubit, {
  required SecondFactorPrompt? Function(S state) prompt,
  required bool Function(S state) busy,
  required Future<void> Function(String input) confirm,
  required VoidCallback cancel,
  Future<void> Function()? resend,
}) async {
  var closedByState = false;
  await showRcModal<void>(
    context: context,
    dismissible: false,
    builder: (dialogContext) => BlocConsumer<BlocBase<S>, S>(
      bloc: cubit,
      listenWhen: (_, current) => prompt(current) == null,
      listener: (context, _) {
        // Kolejne stany bez prośby przychodzą jeszcze w czasie zamykania okna.
        if (closedByState) return;
        closedByState = true;
        Navigator.pop(context);
      },
      builder: (context, state) {
        final current = prompt(state);
        if (current == null) return const SizedBox.shrink();
        return _SecondFactorDialog(
          prompt: current,
          busy: busy(state),
          confirm: confirm,
          resend: resend,
        );
      },
    ),
  );
  if (!closedByState) cancel();
}

class _SecondFactorDialog extends StatefulWidget {
  const _SecondFactorDialog({
    required this.prompt,
    required this.busy,
    required this.confirm,
    required this.resend,
  });

  final SecondFactorPrompt prompt;
  final bool busy;
  final Future<void> Function(String input) confirm;
  final Future<void> Function()? resend;

  @override
  State<_SecondFactorDialog> createState() => _SecondFactorDialogState();
}

class _SecondFactorDialogState extends State<_SecondFactorDialog> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_SecondFactorDialog old) {
    super.didUpdateWidget(old);
    // Nowa prośba to odpowiedź serwera, po której okno zostaje: zły kod znika z pola,
    // a fokus, który Enter zdjął, wraca do niego.
    if (!identical(widget.prompt, old.prompt)) {
      if (widget.prompt.invalidCode) _input.clear();
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.busy || _input.text.trim().isEmpty) return;
    unawaited(widget.confirm(_input.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final prompt = widget.prompt;
    final password = prompt.method == TwoFactorMethod.password;
    final error = prompt.invalidCode ? l10n.errorInvalidCode : null;
    final resend = widget.resend;
    return RcModal(
      title: l10n.twoFactorTitle,
      closeLabel: l10n.close,
      actions: [
        if (resend != null && prompt.method == TwoFactorMethod.email)
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            onPressed: widget.busy ? null : () => unawaited(resend()),
            child: Text(l10n.twoFactorResend),
          ),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.maybePop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _input,
          builder: (context, _) => RcButton(
            size: RcButtonSize.medium,
            onPressed: widget.busy || _input.text.trim().isEmpty
                ? null
                : _submit,
            child: Text(l10n.twoFactorVerify),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (prompt.method) {
            TwoFactorMethod.password => l10n.twoFactorPassword,
            TwoFactorMethod.totp => l10n.twoFactorTotp,
            TwoFactorMethod.email => l10n.twoFactorEmail,
          }),
          if (prompt.codeSent) ...[
            SizedBox(height: m.spacing(8)),
            Text(
              l10n.twoFactorEmailSent,
              style: t.c1.copyWith(color: c.fontHint),
            ),
          ],
          SizedBox(height: m.spacing(16)),
          if (password)
            RcPasswordField(
              controller: _input,
              focusNode: _focus,
              label: l10n.loginPasswordLabel,
              showLabel: l10n.loginShowPassword,
              hideLabel: l10n.loginHidePassword,
              errorText: error,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            )
          else
            RcTextField(
              controller: _input,
              focusNode: _focus,
              label: l10n.twoFactorCodeLabel,
              errorText: error,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: prompt.method == TwoFactorMethod.totp
                  ? TextInputType.number
                  : TextInputType.text,
              autofillHints: const [AutofillHints.oneTimeCode],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
        ],
      ),
    );
  }
}

/// Okno z polem na kod z aplikacji (wyłączenie TOTP, nowe kody zapasowe). Wynik: wpisany kod
/// albo null.
Future<String?> showTotpCodeDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirmLabel,
  bool danger = false,
}) => showRcModal<String>(
  context: context,
  builder: (context) =>
      _TotpCodeDialog(title, hint, confirmLabel, danger: danger),
);

class _TotpCodeDialog extends StatefulWidget {
  const _TotpCodeDialog(
    this.title,
    this.hint,
    this.confirmLabel, {
    required this.danger,
  });

  final String title;
  final String hint;
  final String confirmLabel;
  final bool danger;

  @override
  State<_TotpCodeDialog> createState() => _TotpCodeDialogState();
}

class _TotpCodeDialogState extends State<_TotpCodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _code.text.trim();
    if (code.isNotEmpty) Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return RcModal(
      title: widget.title,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ListenableBuilder(
          listenable: _code,
          builder: (context, _) => RcButton(
            variant: widget.danger
                ? RcButtonVariant.danger
                : RcButtonVariant.primary,
            size: RcButtonSize.medium,
            onPressed: _code.text.trim().isEmpty ? null : _submit,
            child: Text(widget.confirmLabel),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.hint),
          SizedBox(height: m.spacing(16)),
          RcTextField(
            controller: _code,
            label: l10n.twoFactorCodeLabel,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.oneTimeCode],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}

/// Kody zapasowe pokazane jeden raz, z kopiowaniem (`BackupCodesModal`).
Future<void> showBackupCodesDialog(BuildContext context, List<String> codes) =>
    showRcModal<void>(
      context: context,
      dismissible: false,
      builder: (context) => BackupCodesDialog(codes),
    );

/// Treść okna kodów zapasowych (do pokazania przez [showBackupCodesDialog]).
class BackupCodesDialog extends StatelessWidget {
  const BackupCodesDialog(this.codes, {super.key});

  final List<String> codes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return RcModal(
      title: l10n.accountBackupCodes,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: codes.join(' ')));
            if (context.mounted) {
              showNotice(context, l10n.accountBackupCodesCopied);
            }
          },
          child: Text(l10n.accountBackupCodesCopy),
        ),
        RcButton(
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.accountBackupCodesDone),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.accountBackupCodesOnce),
          SizedBox(height: m.spacing(16)),
          Container(
            padding: EdgeInsets.all(m.spacing(16)),
            decoration: BoxDecoration(
              color: c.surfaceTint,
              borderRadius: BorderRadius.circular(m.radiusDefault),
              border: Border.all(color: c.strokeLight, width: m.borderDefault),
            ),
            child: SelectionArea(
              child: Wrap(
                spacing: m.spacing(24),
                runSpacing: m.spacing(8),
                children: [
                  for (final code in codes)
                    Text(
                      code,
                      style: t.monoBlock.copyWith(color: c.fontDefault),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Usunięcie własnego konta (KS-16): hasło albo nazwa użytkownika, potem przy pokojach bez
/// innego właściciela druga zgoda z ich listą (`ConfirmOwnerChangeModal`). Wpisany składnik
/// żyje tylko do końca tych dwóch okien. Po sukcesie sesja wylogowuje się sama.
///
/// [erasureType] to `Message_ErasureType` serwera: od niego zależy, co stanie się
/// z wiadomościami, więc i treść ostrzeżenia (`Delete_User_Warning_<typ>` oryginału).
Future<void> showDeleteAccountDialog(
  BuildContext context,
  OwnAccountCubit cubit, {
  required bool hasPassword,
  Object? erasureType,
}) async {
  final pending = await showRcModal<(DeleteNeedsRelinquish, String)>(
    context: context,
    builder: (_) => DeleteAccountDialog(
      cubit,
      hasPassword: hasPassword,
      erasureType: erasureType,
    ),
  );
  if (pending == null || !context.mounted) return;
  await showRcModal<void>(
    context: context,
    builder: (_) =>
        _RelinquishDialog(cubit, pending.$1, pending.$2, erasureType),
  );
}

/// Ostrzeżenie przed usunięciem konta według `Message_ErasureType` (domyślnie `Delete`, jak
/// w oryginale).
String deleteAccountWarning(AppLocalizations l10n, Object? erasureType) =>
    switch (erasureType) {
      'Keep' => l10n.accountDeleteWarningKeep,
      'Unlink' => l10n.accountDeleteWarningUnlink,
      _ => l10n.accountDeleteWarningDelete,
    };

/// Pierwsze okno usuwania konta; wynik: pokoje bez innego właściciela i wpisany składnik.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog(
    this.cubit, {
    required this.hasPassword,
    this.erasureType,
    super.key,
  });

  final OwnAccountCubit cubit;
  final bool hasPassword;
  final Object? erasureType;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _credential = TextEditingController();
  final _focus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _credential.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final credential = _credential.text;
    if (credential.trim().isEmpty || widget.cubit.state != null) return;
    final result = await widget.cubit.deleteAccount(credential);
    if (!mounted) return;
    switch (result) {
      case AccountDeleted():
        Navigator.pop(context);
      case DeleteNeedsRelinquish():
        Navigator.pop(context, (result, credential));
      case DeleteCredentialRejected():
        setState(
          () => _error = widget.hasPassword
              ? l10n.accountDeleteInvalidPassword
              : l10n.accountDeleteInvalidUsername,
        );
        // Enter zdejmuje fokus z pola; po błędzie wraca on do niego.
        _focus.requestFocus();
      case DeleteNotStarted():
        setState(() => _error = l10n.accountDeleteNotStarted);
      case DeleteFailed(:final failure):
        setState(() => _error = failureMessage(l10n, failure));
        _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final label = widget.hasPassword
        ? l10n.accountDeletePassword
        : l10n.accountDeleteUsername;
    return BlocBuilder<OwnAccountCubit, OwnAccountAction?>(
      bloc: widget.cubit,
      builder: (context, action) => RcModal(
        title: l10n.accountDeleteTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          ListenableBuilder(
            listenable: _credential,
            builder: (context, _) => RcButton(
              variant: RcButtonVariant.danger,
              size: RcButtonSize.medium,
              onPressed: action != null || _credential.text.trim().isEmpty
                  ? null
                  : _delete,
              child: Text(l10n.accountDeleteConfirm),
            ),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(deleteAccountWarning(l10n, widget.erasureType)),
            SizedBox(height: m.spacing(16)),
            if (widget.hasPassword)
              RcPasswordField(
                controller: _credential,
                focusNode: _focus,
                label: label,
                isRequired: true,
                showLabel: l10n.loginShowPassword,
                hideLabel: l10n.loginHidePassword,
                errorText: _error,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _delete(),
              )
            else
              RcTextField(
                controller: _credential,
                focusNode: _focus,
                label: label,
                isRequired: true,
                errorText: _error,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _delete(),
              ),
          ],
        ),
      ),
    );
  }
}

class _RelinquishDialog extends StatefulWidget {
  const _RelinquishDialog(
    this.cubit,
    this.rooms,
    this.credential,
    this.erasureType,
  );

  final OwnAccountCubit cubit;
  final DeleteNeedsRelinquish rooms;
  final String credential;
  final Object? erasureType;

  @override
  State<_RelinquishDialog> createState() => _RelinquishDialogState();
}

class _RelinquishDialogState extends State<_RelinquishDialog> {
  String? _error;

  Future<void> _delete() async {
    final l10n = context.l10n;
    final result = await widget.cubit.deleteAccount(
      widget.credential,
      confirmRelinquish: true,
    );
    if (!mounted) return;
    switch (result) {
      case AccountDeleted():
        Navigator.pop(context);
      case DeleteCredentialRejected() || DeleteNeedsRelinquish():
        setState(() => _error = l10n.errorBadCredentials);
      case DeleteNotStarted():
        setState(() => _error = l10n.accountDeleteNotStarted);
      case DeleteFailed(:final failure):
        setState(() => _error = failureMessage(l10n, failure));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final changeOwner = widget.rooms.changeOwner;
    final removed = widget.rooms.removed;
    final error = _error;
    return BlocBuilder<OwnAccountCubit, OwnAccountAction?>(
      bloc: widget.cubit,
      builder: (context, action) => RcModal(
        title: l10n.accountDeleteOwnerTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: action != null ? null : _delete,
            child: Text(l10n.accountDeleteConfirm),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(deleteAccountWarning(l10n, widget.erasureType)),
            if (changeOwner.isNotEmpty) ...[
              SizedBox(height: m.spacing(16)),
              Text(l10n.accountDeleteChangeOwner(changeOwner.join(', '))),
            ],
            if (removed.isNotEmpty) ...[
              SizedBox(height: m.spacing(16)),
              Text(l10n.accountDeleteRemoved(removed.join(', '))),
            ],
            if (error != null) ...[
              SizedBox(height: m.spacing(16)),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(error, style: t.p2.copyWith(color: c.fontDanger)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
