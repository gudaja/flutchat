import 'package:flutchat/src/room/content/isolated_playback.dart';
import 'package:flutchat/src/room/content/kit_playback_engine.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/video_surface.dart';
import 'package:flutter/foundation.dart';

/// Odtwarzacze w osobnych izolatach ([IsolatedPlayback]) na Linuksie, gdzie wątek interfejsu
/// jest wątkiem GTK, a rdzeń mpv potrafi utknąć w PipeWire. Null: odtwarzacz w izolacie
/// głównym (na innych systemach zamrożenia nie było, a obraz idzie przez `VideoController`).
MediaPlaybackFactory? isolatedPlaybackFactory(TargetPlatform platform) =>
    platform == TargetPlatform.linux
    ? ({required video}) => IsolatedPlayback(
        isVideo: video,
        engine: kitPlaybackEngine,
        surfaces: KitVideoSurfaces.instance,
      )
    : null;
