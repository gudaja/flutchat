import 'dart:async';

import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Przenosi zdarzenia odtwarzacza media_kit do [status]. Wspólne dla odtwarzacza w izolacie
/// głównym i w izolacie odtwarzacza (Linux).
List<StreamSubscription<Object?>> bindKitStatus(
  Player player,
  ValueNotifier<PlaybackStatus> status,
) {
  void set(PlaybackStatus value) => status.value = value;
  final stream = player.stream;
  return [
    stream.playing.listen((v) => set(status.value.copyWith(playing: v))),
    stream.buffering.listen((v) => set(status.value.copyWith(loading: v))),
    stream.position.listen((v) => set(status.value.copyWith(position: v))),
    // Plik z długością się wczytał: wcześniejszy błąd nie był końcem (np. brak
    // urządzenia dźwięku, a mpv gra dalej bez dźwięku).
    stream.duration.listen(
      (v) => set(
        status.value.copyWith(
          duration: v,
          failed: v > Duration.zero ? false : null,
        ),
      ),
    ),
    stream.rate.listen((v) => set(status.value.copyWith(rate: v))),
    stream.error.listen((_) {
      if (status.value.duration == Duration.zero) {
        set(status.value.copyWith(failed: true, loading: false));
      }
    }),
    stream.completed.listen((done) {
      // Po końcu od początku, gotowy do ponownego odtworzenia.
      if (done) {
        unawaited(player.pause().then((_) => player.seek(Duration.zero)));
      }
    }),
  ];
}
