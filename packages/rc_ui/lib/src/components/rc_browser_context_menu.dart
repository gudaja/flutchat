import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Link w tekście wiadomości (nie wzmianka): na web prawy przycisk zostawia na nim menu
/// przeglądarki ([RcBrowserContextMenu.hasNativeMenuAt]).
class RcLinkTapRecognizer extends TapGestureRecognizer {
  RcLinkTapRecognizer({super.debugOwner});
}

/// Menu przeglądarki przy prawym przycisku na web (NAP-34).
///
/// Wiersz z własnym menu (wiadomość, pokój na liście) przed otwarciem go wywołuje
/// [suppressFor]: przeglądarka nie pokaże swojego menu nad menu aplikacji. Menu przeglądarki
/// wraca przy następnym naciśnięciu poza takim wierszem, więc pola tekstowe i linki dalej je
/// mają. Nad polem tekstowym albo linkiem z tekstu ([hasNativeMenuAt]) wiersz nie otwiera
/// własnego menu i niczego nie wyłącza. Silnik web obsługuje wyłączenie synchronicznie,
/// a `contextmenu` przychodzi po `pointerdown`, więc wyłączenie w `onPointerDown` zdąży.
///
/// Poza web nic nie robi.
abstract final class RcBrowserContextMenu {
  /// Zastępuje `kIsWeb` w testach.
  @visibleForTesting
  static bool? debugIsWeb;

  static bool get _isWeb => debugIsWeb ?? kIsWeb;

  /// Naciśnięcie, dla którego menu przeglądarki jest wyłączone.
  static int? _pointer;
  static bool _listening = false;

  /// Czy w punkcie [position] widoku [viewId] jest pole tekstowe albo link z tekstu:
  /// tam zostaje menu przeglądarki. Poza web zawsze false.
  static bool hasNativeMenuAt(Offset position, int viewId) {
    if (!_isWeb) return false;
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, position, viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderEditable) return true;
      if (target is TextSpan && target.recognizer is RcLinkTapRecognizer) {
        return true;
      }
    }
    return false;
  }

  /// Prawy przycisk [event] otwiera menu aplikacji: przeglądarka nie pokaże swojego aż do
  /// następnego naciśnięcia.
  static void suppressFor(PointerDownEvent event) {
    if (!_isWeb) return;
    _pointer = event.pointer;
    _invoke('disableContextMenu');
    if (!_listening) {
      _listening = true;
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    }
  }

  static void _onPointer(PointerEvent event) {
    // Wiersz dostaje naciśnięcie przed trasami globalnymi, więc jego [suppressFor] już
    // zapisał to naciśnięcie.
    if (event is! PointerDownEvent || event.pointer == _pointer) return;
    _stop();
    _invoke('enableContextMenu');
  }

  // Wprost do silnika, nie przez [BrowserContextMenu]: ten zmienia `enabled` dopiero po
  // odpowiedzi silnika, a ta przychodzi po puszczeniu przycisku. Pole tekstowe kliknięte
  // zaraz po menu wiadomości widziało jeszcze wyłączone menu przeglądarki i pokazywało
  // własny pasek obok niego. Pola tekstowe nie leżą w wierszach z własnym menu, więc dla
  // nich menu przeglądarki jest zawsze włączone.
  static void _invoke(String method) =>
      unawaited(SystemChannels.contextMenu.invokeMethod<void>(method));

  /// Koniec śledzenia naciśnięć między testami.
  @visibleForTesting
  static void debugReset() => _stop();

  static void _stop() {
    _pointer = null;
    if (_listening) {
      _listening = false;
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
  }
}
