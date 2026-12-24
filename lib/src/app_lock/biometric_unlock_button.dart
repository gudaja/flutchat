import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/biometric_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przycisk „Odblokuj odciskiem palca lub twarzą” pod polem kodu (`LockScreen`). Pokazuje
/// się tylko przy włączonej opcji i gdy urządzenie ma teraz zapisany odcisk albo twarz.
/// Rezygnacja, błąd i blokada czytnika nie odblokowują i nie zmieniają licznika złych
/// kodów; kod PIN obok działa zawsze.
class BiometricUnlockButton extends StatefulWidget {
  const BiometricUnlockButton({
    required this.controller,
    this.autoPrompt = false,
    this.onAutoPrompted,
    super.key,
  });

  final AppLockController controller;

  /// Od razu okno systemu (telefon, raz na zablokowanie).
  final bool autoPrompt;
  final VoidCallback? onAutoPrompted;

  @override
  State<BiometricUnlockButton> createState() => _BiometricUnlockButtonState();
}

class _BiometricUnlockButtonState extends State<BiometricUnlockButton> {
  bool _available = false;
  bool _busy = false;
  String? _message;

  BiometricAuth? get _auth => widget.controller.biometrics;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  /// Zapisane odciski mogły zniknąć od włączenia opcji: wtedy tylko kod.
  Future<void> _check() async {
    final auth = _auth;
    if (auth == null || !widget.controller.biometricEnabled) return;
    final available = await auth.available();
    if (!mounted) return;
    setState(() => _available = available);
    if (available && widget.autoPrompt) {
      widget.onAutoPrompted?.call();
      await _authenticate();
    }
  }

  Future<void> _authenticate() async {
    final auth = _auth;
    if (auth == null || _busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _message = null;
    });
    final outcome = await auth.authenticate(l10n.appLockBiometricReason);
    if (!mounted) return;
    if (outcome == BiometricOutcome.success &&
        widget.controller.unlockWithBiometrics()) {
      return;
    }
    setState(() {
      _busy = false;
      _message = switch (outcome) {
        BiometricOutcome.lockedOut => l10n.appLockBiometricLockedOut,
        BiometricOutcome.failed => l10n.appLockBiometricFailed,
        BiometricOutcome.success || BiometricOutcome.cancelled => null,
        BiometricOutcome.unavailable => null,
      };
      if (outcome == BiometricOutcome.unavailable) _available = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_available || !widget.controller.biometricEnabled) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(8),
      children: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          expand: true,
          onPressed: _busy ? null : () => unawaited(_authenticate()),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(8),
            children: [
              Icon(RcIcons.fingerprint, size: m.iconSize),
              Flexible(child: Text(l10n.appLockBiometricUnlock)),
            ],
          ),
        ),
        if (_message case final message?)
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontDanger),
            ),
          ),
      ],
    );
  }
}
