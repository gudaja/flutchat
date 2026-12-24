import 'dart:async';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/biometric_unlock_button.dart';
import 'package:flutchat/src/app_lock/forgot_pin.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/lock_screen.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Blokada dla ekranów (menu konta, preferencje, ogłoszenia czytnika).
class AppLockScope extends InheritedNotifier<AppLockController> {
  const AppLockScope({
    required AppLockController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static AppLockController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLockScope>()?.notifier;

  /// Czy treść jest teraz zakryta; przebudowuje przy zmianie. Pliki przeciągane z systemu
  /// trafiają do celów pod zasłoną (`desktop_drop` nie sprawdza trafienia), więc te cele
  /// muszą się wtedy wyłączyć.
  static bool covers(BuildContext context) {
    final lock = maybeOf(context);
    return lock != null && (lock.isLocked || lock.needsSetup);
  }

  /// Czy treść jest zakryta albo zakryje się przy najbliższym sprawdzeniu (po wybudzeniu
  /// komputera). Bez blokady w drzewie: nie.
  static bool hidesContent(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<AppLockScope>()
          ?.notifier
          ?.hidesContent ??
      false;
}

/// Skrót ręcznej blokady: Ctrl+Shift+L (na Apple Cmd+Shift+L).
bool isLockShortcut(KeyEvent event) {
  if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyL) {
    return false;
  }
  final keyboard = HardwareKeyboard.instance;
  final apple =
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final primary = apple ? keyboard.isMetaPressed : keyboard.isControlPressed;
  return primary && keyboard.isShiftPressed && !keyboard.isAltPressed;
}

/// Zakrywa całą aplikację (strony, okna, menu, podgląd mediów, banery), gdy jest
/// zablokowana. Treść pod spodem zostaje zbudowana (stan ekranów nie ginie), ale nie jest
/// rysowana, nie dostaje dotyku ani fokusu klawiatury i nie ma jej w drzewie dostępności.
///
/// Wymaga nad sobą [SessionCubit]: wymogi serwerów (`Force_Screen_Lock`) bierze
/// z ustawień otwartych kont, a „Nie pamiętam kodu” wylogowuje wszystkie konta.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    required this.controller,
    required this.child,
    this.obscureInBackground,
    this.sessionStore,
    super.key,
  });

  final AppLockController controller;
  final Widget child;

  /// Magazyn sesji: „Nie pamiętam kodu” sprawdza, że sesje naprawdę zniknęły z urządzenia.
  final SessionStore? sessionStore;

  /// Zasłona, gdy aplikacja nie jest na pierwszym planie (miniatura w przełączniku
  /// aplikacji). Null: na Androidzie i iOS; na komputerze okno w tle zostaje widoczne.
  final bool? obscureInBackground;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late final SessionCubit _session = context.read<SessionCubit>();
  StreamSubscription<SessionState>? _sessions;
  final _settings = <Account, StreamSubscription<ServerSettings>>{};
  final _rules = <String, ServerLockRule>{};
  bool _away = false;
  final _lockNavigator = GlobalKey<NavigatorState>();

  /// Okno odcisku palca pokazało się już samo przy tym zablokowaniu (na iOS okno Face ID
  /// przełącza aplikację w tło, a zasłona przebudowuje ekran blokady: bez tego okno
  /// wracałoby w kółko).
  bool _biometricPrompted = false;
  final _setupNavigator = GlobalKey<NavigatorState>();

  AppLockController get _lock => widget.controller;

  bool get _obscureInBackground =>
      widget.obscureInBackground ??
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    _lock.addListener(_changed);
    _sessions = _session.stream.listen(_watchAccounts);
    _watchAccounts(_session.state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lock.removeListener(_changed);
    unawaited(_sessions?.cancel());
    for (final subscription in _settings.values) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void _changed() {
    if (_lock.status == AppLockStatus.unlocked) _biometricPrompted = false;
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lock.lifecycleChanged(state);
    final away = state != AppLifecycleState.resumed;
    if (away != _away && mounted) setState(() => _away = away);
  }

  /// Systemowe „wstecz” (Android) przy zakrytej treści: zamyka okno ekranu blokady albo
  /// zostawia aplikację, ale nie cofa ekranów pod zasłoną. Obserwator jest zarejestrowany
  /// przed nawigatorem aplikacji (ten jest niżej w drzewie), więc pyta się go pierwszego.
  @override
  Future<bool> didPopRoute() async {
    final lock = _lock;
    final curtain = _away && _obscureInBackground && lock.enabled;
    if (!lock.isLocked && !lock.needsSetup && !curtain) return false;
    for (final key in [_lockNavigator, _setupNavigator]) {
      if (await key.currentState?.maybePop() ?? false) return true;
    }
    unawaited(SystemNavigator.pop());
    return true;
  }

  bool _onKey(KeyEvent event) {
    if (isLockShortcut(event) && _lock.enabled && !_lock.isLocked) {
      _lock.lockNow();
      return true;
    }
    _lock.reportActivity();
    return false;
  }

  /// Ustawienia serwerów otwartych kont: `Force_Screen_Lock` i `Force_Screen_Lock_After`.
  void _watchAccounts(SessionState state) {
    final open = {
      for (final account in state.openAccounts)
        account: account.session.accountKey,
    };
    for (final account in _settings.keys.toList()) {
      if (open.containsKey(account)) continue;
      unawaited(_settings.remove(account)!.cancel());
    }
    _rules.removeWhere((key, _) => !open.containsValue(key));
    for (final MapEntry(key: account, value: key) in open.entries) {
      if (_settings.containsKey(account)) continue;
      _settings[account] = account.data.watchSettings().listen((settings) {
        _rules[key] = ServerLockRule.fromSettings(settings);
        _lock.setServerRules(_rules);
      }, onError: (Object _) {});
    }
    _lock.setServerRules(_rules);
  }

  @override
  Widget build(BuildContext context) {
    final lock = _lock;
    final setup = lock.needsSetup;
    final curtain = _away && _obscureInBackground && lock.enabled;
    final hidden = lock.isLocked || setup || curtain;
    final Widget? cover = switch (lock.status) {
      // Ekran blokady zostaje pod oknem odcisku palca (Android i iOS przełączają wtedy
      // aplikację w `inactive`): zasłona w jego miejscu kasowała przycisk, a z nim wynik
      // sprawdzenia, więc odcisk nigdy nie odblokowywał. Treści i tak na nim nie ma.
      _ when curtain && lock.status != AppLockStatus.locked =>
        const LockCurtain(),
      AppLockStatus.checking => const LockCurtain(),
      AppLockStatus.locked => LockScreen(
        navigatorKey: _lockNavigator,
        controller: lock,
        alternativeUnlock: lock.biometricEnabled
            ? BiometricUnlockButton(
                controller: lock,
                autoPrompt: _obscureInBackground && !_biometricPrompted,
                onAutoPrompted: () => _biometricPrompted = true,
              )
            : null,
        onForgot: ForgotPinActions.forSession(
          _session,
          afterLogout: lock.reset,
          sessions: switch (widget.sessionStore) {
            final DeletionAware store => store,
            _ => null,
          },
        ),
      ),
      AppLockStatus.unlocked when setup => LockSetupScreen(
        navigatorKey: _setupNavigator,
        controller: lock,
      ),
      AppLockStatus.unlocked => null,
    };
    return AppLockScope(
      controller: lock,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: hidden,
            child: TickerMode(
              enabled: !hidden,
              child: Offstage(
                offstage: hidden,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => lock.reportActivity(),
                  onPointerSignal: (_) => lock.reportActivity(),
                  child: widget.child,
                ),
              ),
            ),
          ),
          ?cover,
        ],
      ),
    );
  }
}
