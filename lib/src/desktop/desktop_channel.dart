import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kanał `flutchat/desktop` do kodu runnerów (`linux/runner/my_application.cc`,
/// `macos/Runner/MainFlutterWindow.swift`, `windows/runner/desktop_channel.cpp`).
/// Gdy runner nie ma kanału albo metody, metody nie robią nic, a [trayAvailable] mówi „jest”.
///
/// Kanał ma jedną obsługę wywołań z runnera, a instancji bywa kilka (okno, licznik w doku),
/// więc obsługa i strumień aktywacji są wspólne dla wszystkich instancji tego kanału.
class DesktopChannel {
  DesktopChannel({MethodChannel? channel, TargetPlatform? platform})
    : _channel = channel ?? const MethodChannel('flutchat/desktop'),
      _platform = platform ?? defaultTargetPlatform {
    final shared = _shared.putIfAbsent(_channel.name, () {
      final activations = StreamController<void>.broadcast();
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'activated') activations.add(null);
        return null;
      });
      return _Shared(activations);
    });
    shared.users++;
  }

  static final _shared = <String, _Shared>{};

  final MethodChannel _channel;
  final TargetPlatform _platform;
  bool _disposed = false;

  /// Druga kopia aplikacji poprosiła o pokazanie okna (Linux).
  Stream<void> get activations =>
      _shared[_channel.name]?.activations.stream ?? const Stream.empty();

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

  /// Pokazuje menu ikony przy zegarze pod kursorem (Windows) i zwraca numer wybranej pozycji
  /// (`id`); null, gdy użytkownik zamknął menu bez wyboru. Pozycja to mapa: `label` i `id`
  /// (oraz `checked` przy wyborze jednej z grupy), `label` i `entries` dla podmenu, pusta dla
  /// kreski.
  Future<int?> showTrayMenu(List<Map<String, Object>> entries) async {
    try {
      final id = await _channel.invokeMethod<int>('showTrayMenu', entries);
      return id == 0 ? null : id;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('Kanał pulpitu: showTrayMenu (${error.code})');
      return null;
    }
  }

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
    if (_disposed) return;
    _disposed = true;
    final shared = _shared[_channel.name];
    if (shared == null || --shared.users > 0) return;
    _shared.remove(_channel.name);
    _channel.setMethodCallHandler(null);
    unawaited(shared.activations.close());
  }
}

class _Shared {
  _Shared(this.activations);

  final StreamController<void> activations;
  int users = 0;
}
