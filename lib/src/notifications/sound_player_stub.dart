import 'dart:async';

import 'package:flutchat/src/notifications/app_activity.dart';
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
class KitSoundPlayer implements NotificationSoundPlayer {
  KitSoundPlayer(this._serverUrl);

  final Uri _serverUrl;
  static Player? _player;

  @override
  void play(String sound, double volume) =>
      unawaited(_play(serverSoundUrl(_serverUrl, sound), volume));

  Future<void> _play(Uri url, double volume) async {
    try {
      final player = _player ??= Player();
      await configurePlayer(player);
      await player.setVolume(volume.clamp(0, 1) * 100);
      await player.open(Media(url.toString()));
    } on Object catch (error) {
      debugPrint('Dźwięk powiadomienia: ${error.runtimeType}');
    }
  }
}
