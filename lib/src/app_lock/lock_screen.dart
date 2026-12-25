import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/forgot_pin.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/pin_form.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ekran zakrywający całą aplikację: wpisanie kodu, przerwa po błędach i „Nie pamiętam
/// kodu”. Ma własny nawigator, bo leży nad nawigatorem aplikacji (okna otwierają się tutaj,
/// nie pod zasłoną).
class LockScreen extends StatelessWidget {
  const LockScreen({
    required this.controller,
    required this.onForgot,
    this.alternativeUnlock,
    this.navigatorKey,
    super.key,
  });

  final AppLockController controller;

  /// Własny nawigator ekranu („wstecz” zamyka jego okna).
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Wylogowanie wszystkich kont po ostrzeżeniu (`ForgotPin`).
  final ForgotPinActions onForgot;

  /// Inny sposób odblokowania pod polem kodu: `BiometricUnlockButton` (odcisk palca albo
  /// twarz), gdy jest włączony. Kod PIN zostaje zawsze.
  final Widget? alternativeUnlock;

  @override
  Widget build(BuildContext context) => _OwnNavigator(
    navigatorKey: navigatorKey,
    child: _LockPage(
      controller: controller,
      onForgot: onForgot,
      alternativeUnlock: alternativeUnlock,
    ),
  );
}

/// Zasłona bez pól: podczas wczytywania zapisu blokady i w przełączniku aplikacji.
class LockCurtain extends StatelessWidget {
  const LockCurtain({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return ColoredBox(
      color: c.surfaceLight,
      child: Center(
        child: Icon(
          RcIcons.lock,
          size: m.spacing(48),
          color: c.fontHint,
          semanticLabel: context.l10n.appLockTitle,
        ),
      ),
    );
  }
}

/// Ustawienie kodu wymagane przez serwer, zanim pokaże się treść.
class LockSetupScreen extends StatelessWidget {
  const LockSetupScreen({
    required this.controller,
    this.navigatorKey,
    super.key,
  });

  final AppLockController controller;

  /// Własny nawigator ekranu („wstecz” zamyka jego okna).
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => _OwnNavigator(
    navigatorKey: navigatorKey,
    child: Builder(
      builder: (context) {
        final l10n = context.l10n;
        return _LockLayout(
          title: l10n.appLockRequiredTitle,
          description: l10n.appLockRequiredBody,
          children: [
            PinSetupForm(
              submitLabel: l10n.appLockSetPin,
              onSubmit: (_, pin) async {
                try {
                  await controller.setPin(pin);
                  return null;
                } on Object {
                  return l10n.appLockSaveFailed;
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

class _OwnNavigator extends StatelessWidget {
  const _OwnNavigator({required this.child, this.navigatorKey});

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    onGenerateRoute: (_) => PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => child,
      transitionDuration: Duration.zero,
    ),
  );
}

/// Wspólny układ ekranów blokady: wyśrodkowana kolumna z ikoną, tytułem i opisem.
class _LockLayout extends StatelessWidget {
  const _LockLayout({
    required this.title,
    required this.children,
    this.description,
  });

  final String title;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Material(
      color: c.surfaceLight,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(m.spacing(24)),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: m.spacing(360)),
              child: FocusTraversalGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: m.spacing(16),
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        RcIcons.lock,
                        size: m.spacing(48),
                        color: c.fontHint,
                      ),
                    ),
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: t.h2.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                    if (description case final text?)
                      Text(
                        text,
                        textAlign: TextAlign.center,
                        style: t.p2.copyWith(color: c.fontDefault),
                      ),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LockPage extends StatefulWidget {
  const _LockPage({
    required this.controller,
    required this.onForgot,
    this.alternativeUnlock,
  });

  final AppLockController controller;
  final ForgotPinActions onForgot;
  final Widget? alternativeUnlock;

  @override
  State<_LockPage> createState() => _LockPageState();
}

class _LockPageState extends State<_LockPage> {
  final _pin = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _busy = false;
  Timer? _tick;

  AppLockController get _lock => widget.controller;

  @override
  void initState() {
    super.initState();
    _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Odliczanie przerwy co sekundę, dopóki trwa.
  void _startTicking() {
    _tick?.cancel();
    _tick = null;
    if (_lock.retryAt == null) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_lock.retryAt == null) {
        _tick?.cancel();
        _tick = null;
        setState(() => _error = null);
        _focusAfterRebuild();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _submit() async {
    if (_busy || _lock.retryAt != null) return;
    final l10n = context.l10n;
    if (!isValidPin(_pin.text)) {
      // Szósta cyfra sprawdza kod sama. Enter zaraz po niej trafia w puste pole
      // i nie może zasłonić komunikatu o złym kodzie.
      if (_pin.text.isEmpty && _error != null) return;
      setState(() => _error = l10n.appLockPinLength(pinLength));
      return;
    }
    setState(() => _busy = true);
    final result = await _lock.unlock(_pin.text);
    if (!mounted) return;
    _pin.clear();
    setState(() {
      _busy = false;
      _error = switch (result) {
        Unlocked() => null,
        WrongPin(:final failures) when failures < freeAttempts =>
          l10n.appLockWrongPin(freeAttempts - failures),
        WrongPin() || MustWait() => null,
      };
    });
    _startTicking();
    if (_lock.retryAt == null) _focusAfterRebuild();
  }

  /// Ponowny odczyt magazynu haseł, którego nie dało się odczytać.
  Future<void> _retryRead() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await _lock.retryRead();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : l10n.appLockStillUnreadable;
    });
    if (ok) _focusAfterRebuild();
  }

  /// Pole przyjmie kursor dopiero po przebudowie, gdy znów jest włączone.
  void _focusAfterRebuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  String? _waitText(AppLocalizations l10n) {
    final at = _lock.retryAt;
    if (at == null) return null;
    final left = at.difference(_lock.now);
    final seconds = left.inSeconds + (left.inMilliseconds % 1000 > 0 ? 1 : 0);
    return seconds > 90
        ? l10n.appLockWaitMinutes((seconds / 60).ceil())
        : l10n.appLockWaitSeconds(seconds < 1 ? 1 : seconds);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final wait = _waitText(l10n);
    final message = wait == null
        ? _error
        : _lock.counterUnsaved
        ? '${l10n.appLockCounterUnsaved} $wait'
        : wait;
    final corrupted = _lock.corrupted;
    final unreadable = _lock.unreadable;
    return _LockLayout(
      title: l10n.appLockTitle,
      description: unreadable
          ? l10n.appLockUnreadable
          : corrupted
          ? l10n.appLockCorrupted
          : l10n.appLockEnterPin,
      children: [
        if (unreadable) ...[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontDanger),
            ),
          ),
          RcButton(
            size: RcButtonSize.medium,
            expand: true,
            autofocus: true,
            onPressed: _busy ? null : _retryRead,
            child: Text(l10n.retry),
          ),
        ] else if (!corrupted) ...[
          PinField(
            controller: _pin,
            focusNode: _focus,
            label: l10n.appLockPin,
            autofocus: true,
            enabled: !_busy && wait == null,
            textInputAction: TextInputAction.done,
            onChanged: (value) {
              if (value.length == pinLength) unawaited(_submit());
            },
            onSubmitted: (_) => _submit(),
          ),
          // Osobny węzeł, żeby czytnik ogłosił błąd i odliczanie.
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              message ?? '',
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontDanger),
            ),
          ),
          RcButton(
            size: RcButtonSize.medium,
            expand: true,
            onPressed: _busy || wait != null ? null : _submit,
            child: Text(l10n.appLockUnlock),
          ),
          ?widget.alternativeUnlock,
        ],
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          expand: true,
          onPressed: _busy
              ? null
              : () => showForgotPinDialog(context, widget.onForgot),
          child: Text(l10n.appLockForgot),
        ),
      ],
    );
  }
}
