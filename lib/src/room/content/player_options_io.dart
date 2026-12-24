import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart' as wm;

/// Opcje mpv ustawiane każdemu odtwarzaczowi.
///
/// * `audio-fallback-to-null`: bez urządzenia dźwięku (np. brak serwera dźwięku) mpv
///   kończyłby plik od razu; tak gra dalej bez dźwięku, a obraz i czas idą.
/// * `stream-lavf-o` z pustym `http_proxy`: FFmpeg w mpv bierze pośrednika ze zmiennej
///   `http_proxy` także dla 127.0.0.1 (sprawdzone na żywo z mpv 0.41), więc plik z lokalnego
///   pośrednika odtwarzacza szedłby przez obcy serwer albo wcale. Odtwarzacz dostaje tylko
///   adresy 127.0.0.1 i pliki, a do serwera idzie klient aplikacji (ze zmiennymi środowiska).
const playerOptions = {
  'audio-fallback-to-null': 'yes',
  'stream-lavf-o': 'http_proxy=',
};

Future<void> configurePlayer(Player player) async {
  if (player.platform case final NativePlayer native) {
    for (final MapEntry(:key, :value) in playerOptions.entries) {
      await native.setProperty(key, value);
    }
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
