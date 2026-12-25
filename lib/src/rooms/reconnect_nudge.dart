import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutchat/src/desktop/network_channel.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Ponowne połączenie bez czekania na kolejną próbę (NAP-40): po zmianie sieci (zdarzenie
/// systemu, w przeglądarce `online`/`offline` jak w oryginale), po wznowieniu aplikacji
/// i po ruchu użytkownika (klik, dotyk, klawisz; najwyżej raz na [userInterval]).
///
/// Woła `reconnectNow` każdego otwartego konta z [targets]; to ono pilnuje, żeby serwera
/// nie zasypać próbami, a przy żywym połączeniu tylko sprawdza je pingiem.
///
/// Zmianę sieci sprawdza dwa razy: od razu i [settle] po ostatnim zdarzeniu, bo VPN
/// podnosi interfejs wcześniej niż trasy i DNS.
class ReconnectNudge extends StatefulWidget {
  const ReconnectNudge({
    required this.targets,
    required this.child,
    this.networkChanges,
    this.userInterval = const Duration(seconds: 15),
    this.settle = const Duration(seconds: 3),
    this.now = DateTime.now,
    super.key,
  });

  /// Połączenia otwartych kont w chwili zdarzenia.
  final Iterable<RcRealtime> Function() targets;
  final Widget child;

  /// Zmiany sieci; domyślnie z `connectivity_plus`, a na Linuksie także z [networkRoutes].
  final Stream<Object?>? networkChanges;
  final Duration userInterval;
  final Duration settle;
  final DateTime Function() now;

  @override
  State<ReconnectNudge> createState() => _ReconnectNudgeState();
}

class _ReconnectNudgeState extends State<ReconnectNudge> {
  StreamSubscription<Object?>? _network;
  StreamSubscription<void>? _routes;
  Timer? _settling;
  late final AppLifecycleListener _lifecycle;
  DateTime? _lastUser;

  @override
  void initState() {
    super.initState();
    _network = (widget.networkChanges ?? _systemNetwork()).listen(
      (_) => _onNetwork(),
      // Brak usługi sieci w systemie (np. bez NetworkManagera): zostają pozostałe sygnały.
      onError: (Object _) {},
    );
    if (widget.networkChanges == null) {
      _routes = networkRoutes().listen((_) => _onNetwork());
    }
    _lifecycle = AppLifecycleListener(onResume: _nudge);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  static Stream<Object?> _systemNetwork() {
    try {
      // Na części platform pierwsze zdarzenie to stan bieżący: zbędne sprawdzenie pingiem.
      return Connectivity().onConnectivityChanged;
    } on Object {
      return const Stream.empty();
    }
  }

  @override
  void dispose() {
    unawaited(_network?.cancel());
    unawaited(_routes?.cancel());
    _settling?.cancel();
    _lifecycle.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _onNetwork() {
    _nudge();
    _settling?.cancel();
    _settling = Timer(widget.settle, _nudge);
  }

  void _nudge() {
    for (final realtime in widget.targets()) {
      realtime.reconnectNow();
    }
  }

  void _onUser() {
    final now = widget.now();
    final last = _lastUser;
    if (last != null && now.difference(last) < widget.userInterval) return;
    _lastUser = now;
    _nudge();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _onUser();
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _onUser(),
    child: widget.child,
  );
}
