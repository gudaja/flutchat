import 'package:flutchat/src/notifications/app_activity.dart';
import 'package:flutchat/src/notifications/sound_worker.dart';
import 'package:flutchat/src/room/content/kit_playback_engine.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/player_options_stub.dart'
    if (dart.library.io) 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Dźwięk powiadomień poza przeglądarką: dźwięk Rocket.Chat z serwera przez odtwarzacz
/// media_kit, a bez odtwarzacza ostrzeżenie systemu.
NotificationSoundPlayer createSoundPlayer(Uri serverUrl) =>
    mediaPlaybackFactory == null
    ? const SystemAlertSound()
    : KitSoundPlayer(serverUrl);

/// Dźwięki serwera (`/sounds/<id>.mp3`) przez jeden odtwarzacz na proces: nowy dźwięk przerywa
/// poprzedni, jak w kliencie web.
///
/// Na Linuksie odtwarzacz działa w osobnym izolacie ([SoundWorker]): rdzeń mpv potrafi utknąć
/// w PipeWire (brak serwera dźwięku albo serwer, który nie odpowiada), a synchroniczne
/// wywołania libmpv z izolatu głównego zamrażały wtedy całą aplikację. Na pozostałych
/// systemach (niesprawdzonych z odtwarzaczem w izolacie) dźwięki grają w izolacie głównym,
/// też po kolei.
class KitSoundPlayer implements NotificationSoundPlayer {
  KitSoundPlayer(this._serverUrl);

  final Uri _serverUrl;
  static final _worker = SoundWorker(
    kitSoundEngine,
    isolated: defaultTargetPlatform == TargetPlatform.linux,
    fallback: () => const SystemAlertSound().play('', 1),
  );

  @override
  void play(String sound, double volume) =>
      _worker.play(serverSoundUrl(_serverUrl, sound).toString(), volume);
}

/// Odtwarzacz media_kit dla [SoundWorker]; tworzony w izolacie, który z niego korzysta.
SoundEngine kitSoundEngine() {
  // W wersji debug inaczej zamknąłby odtwarzacze z izolatów odtwarzaczy w rozmowie.
  forgetMediaKitReferences();
  MediaKit.ensureInitialized();
  return _KitSoundEngine();
}

final class _KitSoundEngine implements SoundEngine {
  Player? _player;

  @override
  Future<void> play(String url, double volume) async {
    var player = _player;
    if (player == null) {
      player = _player = Player();
      // Raz, przy tworzeniu: opcja ustawiana jest synchronicznie, a rdzeń mpv jeszcze nic
      // nie odtwarza.
      await configurePlayer(player);
    }
    await player.setVolume(volume.clamp(0, 1) * 100);
    await player.open(Media(url));
  }
}
