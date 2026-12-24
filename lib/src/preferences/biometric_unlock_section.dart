import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/biometric_auth.dart';
import 'package:flutchat/src/app_lock/pin_form.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przełącznik „Odblokowanie odciskiem palca lub twarzą” w sekcji blokady (PRF-08).
/// Domyślnie wyłączony; bez biometrii na platformie (Linux, web) go nie ma, a bez
/// zapisanego odcisku albo twarzy jest nieaktywny z wyjaśnieniem. Włączenie wymaga kodu
/// PIN i udanego sprawdzenia odcisku; wyłączenie nie (osłabia tylko wygodę).
class BiometricUnlockToggle extends StatefulWidget {
  const BiometricUnlockToggle({required this.lock, super.key});

  final AppLockController lock;

  @override
  State<BiometricUnlockToggle> createState() => _BiometricUnlockToggleState();
}

class _BiometricUnlockToggleState extends State<BiometricUnlockToggle> {
  bool? _available;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final available = await widget.lock.biometrics?.available() ?? false;
    if (mounted) setState(() => _available = available);
  }

  @override
  Widget build(BuildContext context) {
    final lock = widget.lock;
    if (lock.biometrics == null || !lock.enabled) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final available = _available ?? false;
    return Padding(
      padding: EdgeInsetsDirectional.only(top: m.spacing(16)),
      child: PreferenceToggle(
        label: l10n.appLockBiometricToggle,
        description: available || lock.biometricEnabled
            ? l10n.appLockBiometricHint
            : l10n.appLockBiometricUnavailable,
        value: lock.biometricEnabled,
        onChanged: lock.biometricEnabled
            ? (_) => unawaited(lock.setBiometric(enabled: false))
            : available
            ? (_) => unawaited(_enable(context))
            : null,
      ),
    );
  }

  Future<void> _enable(BuildContext context) => showRcModal<void>(
    context: context,
    builder: (_) => _EnableDialog(lock: widget.lock),
  );
}

/// Kod PIN, potem okno systemu z odciskiem palca albo twarzą.
class _EnableDialog extends StatefulWidget {
  const _EnableDialog({required this.lock});

  final AppLockController lock;

  @override
  State<_EnableDialog> createState() => _EnableDialogState();
}

class _EnableDialogState extends State<_EnableDialog> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final auth = widget.lock.biometrics;
    if (_busy || auth == null) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (!isValidPin(_pin.text) || !await widget.lock.verify(_pin.text)) {
      if (!mounted) return;
      return setState(() {
        _busy = false;
        _error = l10n.appLockBadPin;
      });
    }
    final outcome = await auth.authenticate(l10n.appLockBiometricEnableTitle);
    String? error;
    if (outcome == BiometricOutcome.success) {
      try {
        await widget.lock.setBiometric(enabled: true);
      } on Object {
        error = l10n.appLockSaveFailed;
      }
    } else {
      error = switch (outcome) {
        BiometricOutcome.lockedOut => l10n.appLockBiometricLockedOut,
        BiometricOutcome.unavailable => l10n.appLockBiometricUnavailable,
        _ => l10n.appLockBiometricNotConfirmed,
      };
    }
    if (!mounted) return;
    if (error == null) return Navigator.pop(context);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RcModal(
      title: l10n.appLockBiometricEnableTitle,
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
          onPressed: _busy ? null : _confirm,
          child: Text(l10n.appLockBiometricEnable),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: RcMetrics.of(context).spacing(16),
        children: [
          Text(l10n.appLockBiometricEnableBody),
          PinField(
            controller: _pin,
            label: l10n.appLockCurrentPin,
            errorText: _error,
            autofocus: true,
            enabled: !_busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _confirm(),
          ),
        ],
      ),
    );
  }
}
