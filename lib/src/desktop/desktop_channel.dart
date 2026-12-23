import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kanał `flutchat/desktop` do kodu runnerów (`linux/runner/my_application.cc`,
/// `macos/Runner/MainFlutterWindow.swift`). Gdy runner go nie ma (testy, Windows),
/// metody nie robią nic, a [trayAvailable] mówi „jest”.
class DesktopChannel {
  DesktopChannel({MethodChannel? channel, TargetPlatform? platform})
    : _channel = channel ?? const MethodChannel('flutchat/desktop'),
      _platform = platform ?? defaultTargetPlatform {
    _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final TargetPlatform _platform;
  final _activations = StreamController<void>.broadcast();

  /// Druga kopia aplikacji poprosiła o pokazanie okna (Linux).
  Stream<void> get activations => _activations.stream;

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method == 'activated') _activations.add(null);
    return null;
  }

  /// Czy panel przyjmie ikonę w zasobniku. Linux: czy działa `StatusNotifierWatcher`
  /// (GNOME bez rozszerzenia AppIndicator go nie ma); Windows i macOS: zawsze.
  Future<bool> trayAvailable() async {
    if (_platform != TargetPlatform.linux) return true;
    try {
      return await _channel.invokeMethod<bool>('trayAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Wyróżnienie okna na pasku zadań (Linux) albo podskok ikony w doku (macOS), gdy okno
  /// nie jest aktywne.
  Future<void> requestAttention() => _call('requestAttention');

  /// Licznik na ikonie w doku Linuksa (`com.canonical.Unity.LauncherEntry`).
  Future<void> setLauncherEntry({
    required int count,
    required bool countVisible,
    bool urgent = false,
  }) => _call('setLauncherEntry', {
    'count': count,
    'countVisible': countVisible,
    'urgent': urgent,
  });

  /// Plakietka na ikonie w doku macOS; pusty tekst ją usuwa.
  Future<void> setBadgeLabel(String label) =>
      _call('setBadgeLabel', {'label': label});

  Future<void> _call(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Runner bez kanału: funkcja niedostępna.
    } on PlatformException catch (error) {
      debugPrint('Kanał pulpitu: $method (${error.code})');
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_activations.close());
  }
}
