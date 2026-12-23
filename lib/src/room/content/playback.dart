import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Stan odtwarzania pliku z wiadomości.
@immutable
final class PlaybackStatus {
  const PlaybackStatus({
    this.playing = false,
    this.loading = false,
    this.failed = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.rate = 1,
  });

  final bool playing;

  /// Wczytywanie albo buforowanie.
  final bool loading;
  final bool failed;
  final Duration position;
  final Duration duration;

  /// Prędkość odtwarzania (1 = zwykła).
  final double rate;

  PlaybackStatus copyWith({
    bool? playing,
    bool? loading,
    bool? failed,
    Duration? position,
    Duration? duration,
    double? rate,
  }) => PlaybackStatus(
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    rate: rate ?? this.rate,
  );

  @override
  bool operator ==(Object other) =>
      other is PlaybackStatus &&
      other.playing == playing &&
      other.loading == loading &&
      other.failed == failed &&
      other.position == position &&
      other.duration == duration &&
      other.rate == rate;

  @override
  int get hashCode =>
      Object.hash(playing, loading, failed, position, duration, rate);
}

/// Odtwarzacz jednego pliku (w aplikacji media_kit, w testach atrapa).
abstract interface class MediaPlayback {
  ValueListenable<PlaybackStatus> get status;

  /// Otwiera [url] z nagłówkami [headers]; z [play] zaczyna odtwarzać, bez niego
  /// zatrzymuje się na pierwszej klatce.
  Future<void> open(Uri url, {Map<String, String> headers, bool play});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);

  /// Obraz wideo (tylko odtwarzacz utworzony z `video: true`).
  Widget video(BuildContext context);
  Future<void> dispose();
}

typedef MediaPlaybackFactory = MediaPlayback Function({required bool video});
