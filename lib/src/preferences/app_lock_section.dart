import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/pin_form.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/preferences/biometric_unlock_section.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Sekcja „Blokada aplikacji” (PRF-08): ustawienie tego urządzenia, wspólne dla kont.
/// Bez blokady w drzewie (testy) jej nie ma.
class AppLockSection extends StatelessWidget {
  const AppLockSection({super.key});

  @override
  Widget build(BuildContext context) {
    final lock = AppLockScope.maybeOf(context);
    if (lock == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final forced = lock.requirement.forced;
    final hint = t.p2.copyWith(color: c.fontHint);
    return PreferenceSection(
      title: l10n.appLockSection,
      children: [
        Text(l10n.appLockProtects, style: hint),
        SizedBox(height: m.spacing(16)),
        if (!lock.available && !lock.enabled)
          Text(l10n.appLockUnavailable, style: hint)
        else ...[
          PreferenceToggle(
            label: l10n.appLockToggle,
            description: forced ? l10n.appLockForcedNote : null,
            value: lock.enabled,
            onChanged: lock.enabled && forced
                ? null
                : (on) => on ? _enable(context, lock) : _disable(context, lock),
          ),
          if (lock.enabled) ...[
            SizedBox(height: m.spacing(16)),
            PreferenceSelect<int>(
              label: l10n.appLockTimeout,
              value: lock.timeout,
              options: [
                for (final seconds in timeoutChoices(lock))
                  (seconds, timeoutLabel(l10n, lock, seconds)),
              ],
              onChanged: (seconds) => unawaited(lock.setTimeout(seconds)),
            ),
            BiometricUnlockToggle(lock: lock),
            SizedBox(height: m.spacing(16)),
            Wrap(
              spacing: m.spacing(8),
              runSpacing: m.spacing(8),
              children: [
                RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: () => _change(context, lock),
                  child: Text(l10n.appLockChangePin),
                ),
                RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: lock.lockNow,
                  child: Text(l10n.appLockLockNow),
                ),
              ],
            ),
            if (_desktop) ...[
              SizedBox(height: m.spacing(8)),
              Text(l10n.appLockShortcutHint(_shortcut), style: hint),
            ],
          ],
        ],
      ],
    );
  }

  static bool get _desktop =>
      kIsWeb ||
      switch (defaultTargetPlatform) {
        TargetPlatform.linux ||
        TargetPlatform.windows ||
        TargetPlatform.macOS => true,
        _ => false,
      };

  static String get _shortcut =>
      defaultTargetPlatform == TargetPlatform.macOS ? '⌘⇧L' : 'Ctrl+Shift+L';

  Future<void> _enable(BuildContext context, AppLockController lock) =>
      _pinDialog(
        context,
        title: context.l10n.appLockEnableTitle,
        submit: context.l10n.appLockSetPin,
        onSubmit: (_, pin) async {
          await lock.setPin(pin);
          return null;
        },
      );

  Future<void> _change(BuildContext context, AppLockController lock) {
    final l10n = context.l10n;
    return _pinDialog(
      context,
      title: l10n.appLockChangePin,
      submit: l10n.appLockSetPin,
      askCurrent: true,
      onSubmit: (current, pin) async {
        if (!await lock.verify(current!)) return l10n.appLockBadPin;
        await lock.setPin(pin);
        return null;
      },
    );
  }

  Future<void> _disable(BuildContext context, AppLockController lock) =>
      showRcModal<void>(
        context: context,
        builder: (_) => _DisableDialog(lock: lock),
      );

  Future<void> _pinDialog(
    BuildContext context, {
    required String title,
    required String submit,
    required Future<String?> Function(String? current, String pin) onSubmit,
    bool askCurrent = false,
  }) {
    final l10n = context.l10n;
    return showRcModal<void>(
      context: context,
      builder: (context) => RcModal(
        title: title,
        closeLabel: l10n.close,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: RcMetrics.of(context).spacing(16),
          children: [
            Text(l10n.appLockPinHint(pinLength)),
            PinSetupForm(
              submitLabel: submit,
              askCurrent: askCurrent,
              onCancel: () => Navigator.pop(context),
              onSubmit: (current, pin) async {
                final String? error;
                try {
                  error = await onSubmit(current, pin);
                } on Object {
                  return l10n.appLockSaveFailed;
                }
                if (error == null && context.mounted) Navigator.pop(context);
                return error;
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Wyłączenie blokady po wpisaniu obecnego kodu. Pole żyje tyle co okno (także
/// w czasie animacji zamykania).
class _DisableDialog extends StatefulWidget {
  const _DisableDialog({required this.lock});

  final AppLockController lock;

  @override
  State<_DisableDialog> createState() => _DisableDialogState();
}

class _DisableDialogState extends State<_DisableDialog> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    final ok = isValidPin(_pin.text) && await widget.lock.verify(_pin.text);
    if (ok) await widget.lock.disable();
    if (!mounted) return;
    if (ok) return Navigator.pop(context);
    setState(() {
      _busy = false;
      _error = l10n.appLockBadPin;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcModal(
      title: l10n.appLockDisableTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: _busy ? null : _confirm,
          child: Text(l10n.appLockDisable),
        ),
      ],
      child: PinField(
        controller: _pin,
        label: l10n.appLockCurrentPin,
        errorText: _error,
        autofocus: true,
        enabled: !_busy,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _confirm(),
      ),
    );
  }
}

/// Czasy do wyboru: lista oryginału bez dłuższych niż wymóg serwera, a sam wymóg
/// i obecny wybór także, gdy ich nie ma na liście.
List<int> timeoutChoices(AppLockController lock) {
  final max = lock.requirement.maxTimeout;
  return {
    for (final seconds in lockTimeouts)
      if (max == null || seconds <= max) seconds,
    ?max,
    lock.timeout,
  }.toList()..sort();
}

/// Nazwa czasu blokady; wymóg serwera z dopiskiem.
String timeoutLabel(
  AppLocalizations l10n,
  AppLockController lock,
  int seconds,
) {
  final base = switch (seconds) {
    0 => l10n.appLockTimeoutNow,
    final s when s % 3600 == 0 => l10n.appLockTimeoutHours(s ~/ 3600),
    final s when s % 60 == 0 => l10n.appLockTimeoutMinutes(s ~/ 60),
    final s => l10n.appLockTimeoutSeconds(s),
  };
  return seconds == lock.requirement.maxTimeout
      ? l10n.appLockTimeoutByServer(base)
      : base;
}
