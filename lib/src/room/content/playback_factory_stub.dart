import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
import 'package:flutter/foundation.dart';

/// W przeglądarce odtwarza element `<video>` w izolacie głównym.
MediaPlaybackFactory? isolatedPlaybackFactory(TargetPlatform platform) => null;

/// W przeglądarce bez chwytacza klatek: podgląd filmu to element `<video>` zatrzymany na
/// pierwszej klatce (przeglądarka nie ma libmpv ani tekstur wtyczki, więc nie ma też ich
/// wzrostu pamięci).
VideoFrameGrabber? platformFrameGrabber(TargetPlatform platform) => null;
