import 'package:media_kit/media_kit.dart';

/// Bez urządzenia dźwięku (np. brak serwera dźwięku) mpv kończyłby plik od razu; tak gra
/// dalej bez dźwięku, a obraz i czas idą.
Future<void> configurePlayer(Player player) async {
  if (player.platform case final NativePlayer native) {
    await native.setProperty('audio-fallback-to-null', 'yes');
  }
}
