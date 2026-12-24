import 'dart:async';

import 'package:flutchat/src/account_access/password_rules.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_texts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okno pasujące do stanu kluczy: zapis losowego hasła, podanie hasła albo ponowny start po
/// błędzie. Wywołują je baner, menu konta i ekran pokoju szyfrowanego.
Future<void> showE2eeDialogFor(BuildContext context, E2eeCubit cubit) async {
  switch (cubit.state.state) {
    case E2eState.savePassword:
      await showSaveE2eePasswordDialog(context, cubit);
    case E2eState.enterPassword:
      await showEnterE2eePasswordDialog(context, cubit);
    case E2eState.error:
      await cubit.retry();
    case _:
  }
}

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(text)));
}

/// „Zapisz hasło szyfrowania” (`SaveE2EPasswordModal` oryginału): losowe hasło z kopiowaniem
/// i potwierdzenie, że je zapisano. Bez systemowego magazynu haseł ostrzega, że hasło
/// przepadnie razem z zamknięciem programu.
Future<void> showSaveE2eePasswordDialog(
  BuildContext context,
  E2eeCubit cubit,
) async {
  final saved = await showRcModal<bool>(
    context: context,
    builder: (_) => SaveE2eePasswordDialog(cubit: cubit),
  );
  if ((saved ?? false) && context.mounted) {
    _snack(context, context.l10n.e2eeEnabledToast);
  }
}

/// „Podaj hasło szyfrowania” (`EnterE2EPasswordModal`): pole hasła, błędne hasło i przejście
/// do resetu kluczy dla tych, którzy hasła nie pamiętają.
Future<void> showEnterE2eePasswordDialog(
  BuildContext context,
  E2eeCubit cubit,
) async {
  final result = await showRcModal<_EnterResult>(
    context: context,
    builder: (_) => EnterE2eePasswordDialog(cubit: cubit),
  );
  if (result == _EnterResult.reset && context.mounted) {
    await showResetE2eeKeysDialog(context, cubit);
  }
}

enum _EnterResult { unlocked, reset }

/// Zasady nowego hasła szyfrowania, na sztywno w kliencie web (`AccountSecurityPage`,
/// niezależnie od zasad haseł kont serwera).
const e2eePasswordPolicy = PasswordPolicy(
  enabled: true,
  minLength: 30,
  lowercase: true,
  uppercase: true,
  number: true,
  specialCharacter: true,
);

/// „Zmień hasło szyfrowania”: nowe hasło dwa razy, z zasadami [e2eePasswordPolicy] i w
/// Latin-1, jak wymaga klient web.
Future<void> showChangeE2eePasswordDialog(
  BuildContext context,
  E2eeCubit cubit,
) async {
  final changed = await showRcModal<bool>(
    context: context,
    builder: (_) => ChangeE2eePasswordDialog(cubit: cubit),
  );
  if ((changed ?? false) && context.mounted) {
    _snack(context, context.l10n.e2eeChangeDone);
  }
}

/// „Resetuj hasło szyfrowania” z ostrzeżeniem o skutkach: wylogowanie wszędzie i stara
/// historia nieczytelna. Gdy serwer chce drugiego składnika, okno pyta o hasło konta albo kod.
Future<void> showResetE2eeKeysDialog(BuildContext context, E2eeCubit cubit) =>
    showRcModal<void>(
      context: context,
      builder: (_) => ResetE2eeKeysDialog(cubit: cubit),
    );

/// Błąd pod polami okna, od razu czytany przez czytnik ekranu.
class E2eeErrorText extends StatelessWidget {
  const E2eeErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Text(
      text,
      style: RcTypography.of(context).p2
          .copyWith(color: RcColors.of(context).fontDanger),
    ),
  );
}

/// Ostrzeżenie w oknie: ikona i tekst w kolorach ostrzeżenia z motywu.
class E2eeWarning extends StatelessWidget {
  const E2eeWarning(this.text, {this.danger = false, super.key});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final background = danger
        ? c.statusBackgroundDanger
        : c.statusBackgroundWarning;
    final font = danger ? c.statusFontOnDanger : c.statusFontOnWarning;
    // W ciemnych motywach kolorowy tekst ginie na jasnym tle statusu.
    final foreground =
        contrastRatio(font, background) < RcContrastKind.text.threshold
        ? c.fontPureBlack
        : font;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(m.radiusMedium),
      ),
      child: Padding(
        padding: EdgeInsets.all(m.spacing(12)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(RcIcons.warning, size: m.iconSize, color: foreground),
            SizedBox(width: m.spacing(8)),
            Expanded(
              child: Text(
                text,
                style: RcTypography.of(context).p2.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Losowe hasło E2E do przepisania: czcionka o stałej szerokości, zaznaczalne, z kopiowaniem.
class E2eePasswordBox extends StatefulWidget {
  const E2eePasswordBox({required this.password, super.key});

  final String password;

  @override
  State<E2eePasswordBox> createState() => _E2eePasswordBoxState();
}

class _E2eePasswordBoxState extends State<E2eePasswordBox> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.password));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(8),
      children: [
        Text(
          l10n.e2eeSavePasswordIs,
          style: t.p2b.copyWith(color: c.fontDefault),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceTint,
            borderRadius: BorderRadius.circular(m.radiusMedium),
            border: Border.all(color: c.strokeLight, width: m.borderDefault),
          ),
          child: Padding(
            padding: EdgeInsets.all(m.spacing(12)),
            child: SelectableText(
              widget.password,
              style: t.mono.copyWith(color: c.fontTitlesLabels),
            ),
          ),
        ),
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(4),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: () => unawaited(_copy()),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(RcIcons.copy, size: m.iconSizeSmall),
                  SizedBox(width: m.spacing(4)),
                  Flexible(child: Text(l10n.e2eeCopy)),
                ],
              ),
            ),
            if (_copied)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  l10n.e2eeCopied,
                  style: t.c1.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Treść okna „Zapisz hasło szyfrowania”; zamyka się z `true` po potwierdzeniu zapisu.
class SaveE2eePasswordDialog extends StatelessWidget {
  const SaveE2eePasswordDialog({required this.cubit, super.key});

  final E2eeCubit cubit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return BlocConsumer<E2eeCubit, E2eeStatus>(
      bloc: cubit,
      listenWhen: (previous, current) =>
          previous.state == E2eState.savePassword &&
          current.state != E2eState.savePassword,
      listener: (context, status) =>
          Navigator.pop(context, status.state == E2eState.ready),
      builder: (context, status) {
        final password = status.passwordToSave;
        final failure = status.failure;
        return RcModal(
          title: l10n.e2eeSaveTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.e2eeSaveLater),
            ),
            RcButton(
              size: RcButtonSize.medium,
              onPressed: status.busy || password == null
                  ? null
                  : () => unawaited(cubit.confirmPasswordSaved()),
              child: Text(l10n.e2eeSaveConfirm),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: m.spacing(16),
            children: [
              Text(l10n.e2eeSaveBody),
              if (password != null) E2eePasswordBox(password: password),
              Text(l10n.e2eeSaveOnce),
              if (!status.keysPersistent)
                E2eeWarning(l10n.e2eeSaveMemoryOnly, danger: true),
              if (failure != null)
                E2eeErrorText(e2eeFailureText(l10n, failure)),
              Text(
                l10n.e2eeSaveLaterHint,
                style: RcTypography.of(context).c1
                    .copyWith(color: RcColors.of(context).fontSecondaryInfo),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Treść okna „Podaj hasło szyfrowania”; zamyka się po odblokowaniu kluczy.
class EnterE2eePasswordDialog extends StatefulWidget {
  const EnterE2eePasswordDialog({required this.cubit, super.key});

  final E2eeCubit cubit;

  @override
  State<EnterE2eePasswordDialog> createState() =>
      _EnterE2eePasswordDialogState();
}

class _EnterE2eePasswordDialogState extends State<EnterE2eePasswordDialog> {
  final _password = TextEditingController();

  /// Błąd tylko z próby w tym oknie, nie sprzed jego otwarcia.
  bool _tried = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.cubit.state.busy) return;
    setState(() => _tried = true);
    unawaited(widget.cubit.enterPassword(_password.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    return BlocConsumer<E2eeCubit, E2eeStatus>(
      bloc: widget.cubit,
      listenWhen: (previous, current) =>
          previous.state == E2eState.enterPassword &&
          current.state != E2eState.enterPassword,
      listener: (context, status) =>
          Navigator.pop(context, _EnterResult.unlocked),
      builder: (context, status) {
        final failure = _tried && !status.busy ? status.failure : null;
        return RcModal(
          title: l10n.e2eeEnterTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            RcButton(
              size: RcButtonSize.medium,
              onPressed: status.busy ? null : _submit,
              child: Text(l10n.e2eeUnlock),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: m.spacing(16),
            children: [
              Text(l10n.e2eeEnterBody),
              RcPasswordField(
                controller: _password,
                label: l10n.e2eePasswordLabel,
                showLabel: l10n.loginShowPassword,
                hideLabel: l10n.loginHidePassword,
                autofocus: true,
                enabled: !status.busy,
                autofillHints: null,
                textInputAction: TextInputAction.done,
                errorText: failure == null
                    ? null
                    : e2eeFailureText(l10n, failure),
                onSubmitted: (_) => _submit(),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: RcTapTarget(
                  onTap: () => Navigator.pop(context, _EnterResult.reset),
                  semanticLabel: l10n.e2eeForgotPassword,
                  builder: (context, state) => Text(
                    l10n.e2eeForgotPassword,
                    style: RcTypography.of(context).p2.copyWith(
                      color: c.fontInfo,
                      decoration: state.hovered || state.focused
                          ? TextDecoration.underline
                          : null,
                      decorationColor: c.fontInfo,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Treść okna „Zmień hasło szyfrowania”; zamyka się z `true` po zmianie.
class ChangeE2eePasswordDialog extends StatefulWidget {
  const ChangeE2eePasswordDialog({required this.cubit, super.key});

  final E2eeCubit cubit;

  @override
  State<ChangeE2eePasswordDialog> createState() =>
      _ChangeE2eePasswordDialogState();
}

class _ChangeE2eePasswordDialogState extends State<ChangeE2eePasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _localError;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    // Lista zasad odhacza spełnione w trakcie pisania.
    _password.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() => setState(() {});

  @override
  void dispose() {
    _password.removeListener(_onPasswordChanged);
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final cubit = widget.cubit;
    if (cubit.state.busy) return;
    final password = _password.text;
    final error = password.isEmpty || !isLatin1(password)
        ? l10n.e2eeInvalidPassword
        : e2eePasswordPolicy.unmet(password).isNotEmpty
        ? l10n.e2eePasswordPolicy
        : password != _confirm.text
        ? l10n.e2eePasswordsDiffer
        : null;
    setState(() {
      _localError = error;
      _tried = error == null;
    });
    if (error != null) return;
    await cubit.changePassword(password);
    if (mounted && cubit.state.failure == null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return BlocBuilder<E2eeCubit, E2eeStatus>(
      bloc: widget.cubit,
      builder: (context, status) {
        final failure = _tried && !status.busy ? status.failure : null;
        final error =
            _localError ??
            (failure == null ? null : e2eeFailureText(l10n, failure));
        return RcModal(
          title: l10n.e2eeChangeTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            RcButton(
              size: RcButtonSize.medium,
              onPressed: status.busy || !status.isReady
                  ? null
                  : () => unawaited(_submit()),
              child: Text(l10n.e2eeChangeSave),
            ),
          ],
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(16),
              children: [
                Text(l10n.e2eeChangeBody),
                RcPasswordField(
                  controller: _password,
                  label: l10n.e2eeNewPassword,
                  showLabel: l10n.loginShowPassword,
                  hideLabel: l10n.loginHidePassword,
                  autofocus: true,
                  enabled: !status.busy,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                ),
                PasswordRulesList(
                  rules: e2eePasswordPolicy.rules,
                  unmet: e2eePasswordPolicy.unmet(_password.text),
                ),
                RcPasswordField(
                  controller: _confirm,
                  label: l10n.e2eeConfirmPassword,
                  showLabel: l10n.loginShowPassword,
                  hideLabel: l10n.loginHidePassword,
                  enabled: !status.busy,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  errorText: error,
                  onSubmitted: (_) => unawaited(_submit()),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Treść okna „Resetuj hasło szyfrowania”.
class ResetE2eeKeysDialog extends StatefulWidget {
  const ResetE2eeKeysDialog({required this.cubit, super.key});

  final E2eeCubit cubit;

  @override
  State<ResetE2eeKeysDialog> createState() => _ResetE2eeKeysDialogState();
}

class _ResetE2eeKeysDialogState extends State<ResetE2eeKeysDialog> {
  final _code = TextEditingController();
  bool _tried = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cubit = widget.cubit;
    if (cubit.state.busy) return;
    final challenge = cubit.state.twoFactor;
    final code = challenge == null || _code.text.isEmpty
        ? null
        : TwoFactorCode.forMethod(challenge.method, _code.text);
    if (challenge != null && code == null) return;
    setState(() => _tried = true);
    await cubit.resetKeys(twoFactor: code);
    if (mounted && cubit.state.failure == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return BlocBuilder<E2eeCubit, E2eeStatus>(
      bloc: widget.cubit,
      builder: (context, status) {
        final challenge = status.failure == E2eeFailure.twoFactorRequired
            ? status.twoFactor
            : null;
        final failure = _tried && !status.busy ? status.failure : null;
        final error = switch (failure) {
          null => null,
          E2eeFailure.twoFactorRequired when challenge?.invalidCode ?? false =>
            l10n.e2eeResetInvalidCode,
          E2eeFailure.twoFactorRequired => null,
          final failure => e2eeFailureText(l10n, failure),
        };
        return RcModal(
          title: l10n.e2eeResetTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              autofocus: true,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            RcButton(
              variant: RcButtonVariant.danger,
              size: RcButtonSize.medium,
              onPressed: status.busy ? null : () => unawaited(_submit()),
              child: Text(l10n.e2eeResetConfirm),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: m.spacing(16),
            children: [
              Text(l10n.e2eeResetBody),
              E2eeWarning(l10n.e2eeResetWarning, danger: true),
              if (challenge != null) ..._twoFactor(l10n, challenge, status),
              ?(error == null ? null : E2eeErrorText(error)),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _twoFactor(
    AppLocalizations l10n,
    RcTwoFactorRequiredException challenge,
    E2eeStatus status,
  ) => [
    Text(switch (challenge.method) {
      TwoFactorMethod.password => l10n.twoFactorPassword,
      TwoFactorMethod.email => l10n.twoFactorEmail,
      _ => l10n.twoFactorTotp,
    }),
    if (challenge.method == TwoFactorMethod.password)
      RcPasswordField(
        controller: _code,
        label: l10n.e2eeResetAccountPassword,
        showLabel: l10n.loginShowPassword,
        hideLabel: l10n.loginHidePassword,
        autofocus: true,
        enabled: !status.busy,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => unawaited(_submit()),
      )
    else
      RcTextField(
        controller: _code,
        label: l10n.twoFactorCodeLabel,
        autofocus: true,
        enabled: !status.busy,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => unawaited(_submit()),
      ),
  ];
}
