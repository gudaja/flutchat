import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/profile/account_dialogs.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/profile_page.dart';
import 'package:flutchat/src/profile/qr_code.dart';
import 'package:flutchat/src/profile/two_factor_cubit.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Strona bezpieczeństwa (`/konto/bezpieczenstwo`, PRF-07), jak „Security” oryginału:
/// zmiana hasła z zasadami serwera i weryfikacja dwuetapowa (aplikacja z kodem QR, kody
/// zapasowe, kody e-mailem).
class SecurityPage extends StatelessWidget {
  const SecurityPage({this.leaveGuard, super.key});

  final AccountLeaveGuard? leaveGuard;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    return MultiBlocProvider(
      key: ObjectKey(account),
      providers: [
        BlocProvider(
          create: (_) => ProfileCubit(
            rest: account.api,
            events: account.realtime.events,
            settings: account.data.watchSettings(),
          ),
        ),
        BlocProvider(
          create: (_) => TwoFactorCubit(
            rest: account.api,
            events: account.realtime.events,
            settings: account.data.watchSettings(),
          ),
        ),
      ],
      child: SecurityView(leaveGuard: leaveGuard),
    );
  }
}

/// Treść strony nad [ProfileCubit] (hasło) i [TwoFactorCubit].
class SecurityView extends StatefulWidget {
  const SecurityView({this.leaveGuard, super.key});

  final AccountLeaveGuard? leaveGuard;

  @override
  State<SecurityView> createState() => _SecurityViewState();
}

class _SecurityViewState extends State<SecurityView> {
  VoidCallback? _detach;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileCubit>();
    _detach = widget.leaveGuard?.attach(() => profile.state.isDirty);
  }

  @override
  void dispose() {
    _detach?.call();
    super.dispose();
  }

  Future<void> _save() async {
    final cubit = context.read<ProfileCubit>();
    final l10n = context.l10n;
    final result = await cubit.save();
    if (!mounted) return;
    if (result == ProfileSaveResult.saved) {
      showNotice(context, l10n.accountPasswordChanged);
    } else if (result == ProfileSaveResult.secondFactorRequired) {
      await showSecondFactorDialog<ProfileState>(
        context,
        cubit,
        prompt: (state) => state.secondFactor,
        busy: (state) => state.saving,
        confirm: (input) async {
          final confirmed = await cubit.confirmSecondFactor(input);
          if (mounted && confirmed == ProfileSaveResult.saved) {
            showNotice(context, l10n.accountPasswordChanged);
          }
        },
        cancel: cubit.cancelSecondFactor,
        resend: cubit.resendEmailCode,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    final twoFactor = context.select<TwoFactorCubit, bool>(
      (cubit) => cubit.state.settings.enabled,
    );
    final failure = profile.failure;
    return _TwoFactorListener(
      child: AccountPageFrame(
        title: l10n.accountSecurity,
        footer: profile.isDirty
            ? [
                RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: profile.saving ? null : cubit.discard,
                  child: Text(l10n.cancel),
                ),
                RcButton(
                  size: RcButtonSize.medium,
                  onPressed: profile.canSave ? _save : null,
                  child: Text(l10n.accountSave),
                ),
              ]
            : null,
        children: [
          if (failure != null) FailureText(profileFailureText(l10n, failure)),
          PreferenceSection(
            title: l10n.accountPassword,
            initiallyExpanded: true,
            children: [
              if (profile.status == ProfileStatus.ready) const _PasswordForm(),
            ],
          ),
          if (twoFactor)
            PreferenceSection(
              title: l10n.twoFactorTitle,
              initiallyExpanded: true,
              children: const [_TwoFactorForm()],
            ),
        ],
      ),
    );
  }
}

class _PasswordForm extends StatelessWidget {
  const _PasswordForm();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    if (!state.rules.password) {
      return Text(
        l10n.accountPasswordDisabled,
        style: t.p2.copyWith(color: c.fontHint),
      );
    }
    final rules = state.policy.rules;
    final unmet = state.unmetPasswordRules;
    final typed = state.newPassword.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SyncedText(
          value: state.newPassword,
          builder: (context, controller) => RcPasswordField(
            controller: controller,
            label: l10n.accountNewPassword,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            onChanged: cubit.setNewPassword,
          ),
        ),
        if (rules.isNotEmpty) ...[
          SizedBox(height: m.spacing(8)),
          Text(
            l10n.accountPasswordRules,
            style: t.c1.copyWith(color: c.fontHint),
          ),
          for (final rule in rules)
            _RuleRow(
              label: passwordRuleText(l10n, rule),
              met: typed && !unmet.contains(rule),
            ),
        ],
        SizedBox(height: m.spacing(16)),
        SyncedText(
          value: state.confirmPassword,
          builder: (context, controller) => RcPasswordField(
            controller: controller,
            label: l10n.accountConfirmPassword,
            showLabel: l10n.loginShowPassword,
            hideLabel: l10n.loginHidePassword,
            enabled: typed,
            errorText: state.confirmPassword.isNotEmpty && !state.passwordsMatch
                ? l10n.accountPasswordsDiffer
                : null,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onChanged: cubit.setConfirmPassword,
          ),
        ),
      ],
    );
  }
}

/// Zasada hasła w języku interfejsu.
String passwordRuleText(AppLocalizations l10n, PasswordRule rule) =>
    switch (rule.kind) {
      PasswordRuleKind.minLength => l10n.accountRuleMinLength(rule.limit ?? 0),
      PasswordRuleKind.maxLength => l10n.accountRuleMaxLength(rule.limit ?? 0),
      PasswordRuleKind.repeatingCharacters => l10n.accountRuleRepeating(
        rule.limit ?? 0,
      ),
      PasswordRuleKind.lowercase => l10n.accountRuleLowercase,
      PasswordRuleKind.uppercase => l10n.accountRuleUppercase,
      PasswordRuleKind.number => l10n.accountRuleNumber,
      PasswordRuleKind.specialCharacter => l10n.accountRuleSpecial,
    };

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final color = met ? c.statusFontOnSuccess : c.fontHint;
    return Semantics(
      container: true,
      label: met ? l10n.accountRuleMet(label) : l10n.accountRuleUnmet(label),
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: m.spacing(4)),
        child: Row(
          children: [
            Icon(
              met ? RcIcons.check : RcIcons.cross,
              size: m.iconSizeSmall,
              color: color,
            ),
            SizedBox(width: m.spacing(4)),
            Expanded(
              child: Text(label, style: t.c1.copyWith(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Okna i komunikaty po zmianach stanu 2FA: prośba o drugi składnik, kody zapasowe, wynik.
class _TwoFactorListener extends StatelessWidget {
  const _TwoFactorListener({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<TwoFactorCubit>();
    return MultiBlocListener(
      listeners: [
        BlocListener<TwoFactorCubit, TwoFactorState>(
          listenWhen: (previous, current) =>
              previous.secondFactor == null && current.secondFactor != null,
          listener: (context, _) => unawaited(
            showSecondFactorDialog<TwoFactorState>(
              context,
              cubit,
              prompt: (state) => state.secondFactor,
              busy: (state) => state.busy != null,
              confirm: cubit.confirmSecondFactor,
              cancel: cubit.cancelSecondFactor,
            ),
          ),
        ),
        BlocListener<TwoFactorCubit, TwoFactorState>(
          listenWhen: (previous, current) =>
              previous.backupCodes == null && current.backupCodes != null,
          listener: (context, state) async {
            await showBackupCodesDialog(context, state.backupCodes!);
            cubit.acknowledgeCodes();
          },
        ),
        BlocListener<TwoFactorCubit, TwoFactorState>(
          listenWhen: (previous, current) =>
              previous.status == TwoFactorStatus.ready &&
              previous.totpEnabled != current.totpEnabled,
          listener: (context, state) => showNotice(
            context,
            state.totpEnabled
                ? l10n.accountTotpEnabled
                : l10n.accountTotpDisabled,
          ),
        ),
        BlocListener<TwoFactorCubit, TwoFactorState>(
          // Zły kod przy włączaniu widać pod polem; tu przy wyłączaniu i nowych kodach.
          listenWhen: (previous, current) =>
              !previous.invalidCode &&
              current.invalidCode &&
              current.setup == null,
          listener: (context, _) => showNotice(context, l10n.errorInvalidCode),
        ),
        BlocListener<TwoFactorCubit, TwoFactorState>(
          listenWhen: (previous, current) =>
              previous.failure != current.failure &&
              current.failure != null &&
              current.status == TwoFactorStatus.ready,
          listener: (context, state) =>
              showNotice(context, profileFailureText(l10n, state.failure!)),
        ),
      ],
      child: child,
    );
  }
}

class _TwoFactorForm extends StatelessWidget {
  const _TwoFactorForm();

  Future<void> _disableTotp(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<TwoFactorCubit>();
    final code = await showTotpCodeDialog(
      context,
      title: l10n.accountTotpDisableTitle,
      hint: l10n.accountTotpCodeHint,
      confirmLabel: l10n.twoFactorVerify,
      danger: true,
    );
    if (code != null) await cubit.disableTotp(code);
  }

  Future<void> _regenerate(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<TwoFactorCubit>();
    final code = await showTotpCodeDialog(
      context,
      title: l10n.accountBackupCodesRegenerate,
      hint: l10n.accountBackupCodesRegenerateHint,
      confirmLabel: l10n.accountBackupCodesRegenerate,
    );
    if (code != null) await cubit.regenerateCodes(code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<TwoFactorCubit>().state;
    final cubit = context.read<TwoFactorCubit>();
    if (state.status == TwoFactorStatus.loading) {
      return Center(child: RcLoadingIndicator(label: context.l10n.loading));
    }
    if (state.status == TwoFactorStatus.failed) {
      return Text(l10n.accountLoadFailed);
    }
    final idle = state.busy == null;
    final setup = state.setup;
    final remaining = state.remainingCodes;
    final verified = state.profile?.emailVerified ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.settings.totp || state.totpEnabled)
          PreferenceToggle(
            label: l10n.accountTotp,
            value: state.totpEnabled || setup != null,
            onChanged: !idle
                ? null
                : state.totpEnabled
                ? (_) => _disableTotp(context)
                : setup != null
                ? (_) => cubit.cancelEnrollment()
                : (_) => cubit.startTotp(),
          ),
        if (setup != null) ...[
          SizedBox(height: m.spacing(16)),
          _TotpEnrollment(setup),
        ],
        if (state.totpEnabled) ...[
          SizedBox(height: m.spacing(16)),
          if (remaining != null)
            Text(
              l10n.accountBackupCodesRemaining(remaining),
              style: t.p2.copyWith(color: c.fontDefault),
            ),
          SizedBox(height: m.spacing(8)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: idle ? () => _regenerate(context) : null,
              child: Text(l10n.accountBackupCodesRegenerate),
            ),
          ),
        ],
        if (state.settings.email || state.emailEnabled) ...[
          SizedBox(height: m.spacing(16)),
          PreferenceToggle(
            label: l10n.accountEmailTwoFactor,
            description: state.emailEnabled || verified
                ? null
                : l10n.accountEmailTwoFactorNeedsVerified,
            value: state.emailEnabled,
            onChanged: state.emailEnabled
                ? (idle ? (_) => cubit.disableEmail() : null)
                : (state.canEnableEmail ? (_) => cubit.enableEmail() : null),
          ),
        ],
      ],
    );
  }
}

/// Włączanie TOTP: kod QR, klucz do przepisania, kopiowanie i pole na kod z aplikacji.
class _TotpEnrollment extends StatefulWidget {
  const _TotpEnrollment(this.setup);

  final TotpSetup setup;

  @override
  State<_TotpEnrollment> createState() => _TotpEnrollmentState();
}

class _TotpEnrollmentState extends State<_TotpEnrollment> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _copy(String text) async {
    final l10n = context.l10n;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showNotice(context, l10n.accountCopied);
  }

  Future<void> _verify() async {
    if (_code.text.trim().isEmpty) return;
    final cubit = context.read<TwoFactorCubit>();
    await cubit.verifyTotp(_code.text);
    // Enter zdejmuje fokus z pola; po złym kodzie wraca on do niego.
    if (mounted && cubit.state.invalidCode) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<TwoFactorCubit>().state;
    final cubit = context.read<TwoFactorCubit>();
    final idle = state.busy == null;
    final hint = t.c1.copyWith(color: c.fontHint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.accountTotpScan, style: t.p2.copyWith(color: c.fontDefault)),
        SizedBox(height: m.spacing(16)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: QrCodeView(
            data: widget.setup.url,
            size: m.spacing(200),
            semanticLabel: l10n.accountTotpQr,
          ),
        ),
        SizedBox(height: m.spacing(16)),
        Text(l10n.accountTotpManual, style: hint),
        SizedBox(height: m.spacing(4)),
        SelectableText(
          widget.setup.secret,
          style: t.mono.copyWith(color: c.fontDefault),
        ),
        SizedBox(height: m.spacing(8)),
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: () => _copy(widget.setup.secret),
              child: Text(l10n.accountTotpCopyKey),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: () => _copy(widget.setup.url),
              child: Text(l10n.accountTotpCopyLink),
            ),
          ],
        ),
        SizedBox(height: m.spacing(16)),
        RcTextField(
          controller: _code,
          focusNode: _focus,
          label: l10n.accountTotpCode,
          errorText: state.invalidCode ? l10n.errorInvalidCode : null,
          description: l10n.accountTotpOtherSessions,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => unawaited(_verify()),
        ),
        SizedBox(height: m.spacing(8)),
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: cubit.cancelEnrollment,
              child: Text(l10n.cancel),
            ),
            ListenableBuilder(
              listenable: _code,
              builder: (context, _) => RcButton(
                size: RcButtonSize.medium,
                onPressed: idle && _code.text.trim().isNotEmpty
                    ? _verify
                    : null,
                child: Text(l10n.twoFactorVerify),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
