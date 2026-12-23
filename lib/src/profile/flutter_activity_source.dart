import 'dart:async';

import 'package:flutchat/src/profile/auto_away.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Sygnały używania aplikacji z Fluttera: każdy klawisz ([HardwareKeyboard]), każde
/// zdarzenie wskaźnika (globalna trasa [PointerRouter], więc także ruch myszy bez
/// przycisku i przewijanie) oraz cykl życia ([AppLifecycleState.resumed] to pierwszy
/// plan, [AppLifecycleState.hidden] i [AppLifecycleState.paused] to tło). Samo
/// [AppLifecycleState.inactive] (np. okno straciło fokus) niczego nie zmienia.
///
/// Nie obsługuje zdarzeń: klawisze i wskaźnik idą dalej bez zmian.
class FlutterActivitySource
    with WidgetsBindingObserver
    implements ActivitySource {
  FlutterActivitySource({WidgetsBinding? binding})
    : _binding = binding ?? WidgetsBinding.instance {
    _binding.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    _binding.addObserver(this);
  }

  final WidgetsBinding _binding;
  final _signals = StreamController<ActivitySignal>.broadcast(sync: true);

  @override
  Stream<ActivitySignal> get signals => _signals.stream;

  void _onPointer(PointerEvent event) {
    if (event is PointerAddedEvent || event is PointerRemovedEvent) return;
    _signals.add(ActivitySignal.input);
  }

  bool _onKey(KeyEvent event) {
    _signals.add(ActivitySignal.input);
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _signals.add(ActivitySignal.foreground);
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _signals.add(ActivitySignal.background);
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void dispose() {
    _binding.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _binding.removeObserver(this);
    unawaited(_signals.close());
  }
}
