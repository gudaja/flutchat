import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart' as wm;

/// Bez urządzenia dźwięku (np. brak serwera dźwięku) mpv kończyłby plik od razu; tak gra
/// dalej bez dźwięku, a obraz i czas idą.
Future<void> configurePlayer(Player player) async {
  if (player.platform case final NativePlayer native) {
    await native.setProperty('audio-fallback-to-null', 'yes');
  }
}

/// Bufor mpv: bez niego (pierwsza klatka) czyta tylko sekundę naprzód, z nim do
/// kilkudziesięciu MB, także gdy film stoi.
Future<void> setPlayerCache(Player player, {required bool enabled}) async {
  if (player.platform case final NativePlayer native) {
    await native.setProperty('cache', enabled ? 'yes' : 'no');
  }
}

/// Opcja mpv (np. `ao`, `aid`), synchronicznie: tylko poza izolatem głównym albo gdy rdzeń
/// na pewno nie czeka na wyjście dźwięku.
Future<void> setPlayerOption(Player player, String name, String value) async {
  if (player.platform case final NativePlayer native) {
    await native.setProperty(name, value);
  }
}

/// Okno aplikacji na cały ekran (film na pełnym ekranie); na telefonie aplikacja i tak
/// zajmuje ekran.
void setWindowFullScreen({required bool fullScreen}) {
  const desktop = {
    TargetPlatform.linux,
    TargetPlatform.macOS,
    TargetPlatform.windows,
  };
  if (!desktop.contains(defaultTargetPlatform)) return;
  try {
    wm.WindowManager.instance.getCurrent()?.isFullScreen = fullScreen;
  } on Object catch (error) {
    debugPrint('Okno: bez pełnego ekranu (${error.runtimeType})');
  }
}
