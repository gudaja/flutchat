import 'package:flutchat/src/room/content/isolated_playback.dart';
import 'package:flutchat/src/room/content/kit_frame_grabber.dart';
import 'package:flutchat/src/room/content/kit_playback_engine.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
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

/// Chwytacz klatek do podglądu filmów: na Linuksie w osobnym izolacie (jak odtwarzacze),
/// gdzie indziej w izolacie głównym. Na Windows bez chwytacza (podglądem jest żywy
/// odtwarzacz, jak przed klatkami): `Player.screenshot` w media_kit 1.2.6 przydziela tablicę
/// argumentów mpv za małą o bajty końcowego wskaźnika NULL, a pamięć z `CoTaskMemAlloc` poza
/// przydziałem nie musi być wyzerowana, więc mpv mógłby czytać śmieciowy argument.
VideoFrameGrabber? platformFrameGrabber(TargetPlatform platform) =>
    switch (platform) {
      TargetPlatform.linux => IsolatedFrameGrabber(),
      TargetPlatform.windows => null,
      _ => LocalFrameGrabber(),
    };
