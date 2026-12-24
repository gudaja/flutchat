import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/room/content/isolated_playback.dart';
import 'package:flutchat/src/room/content/kit_status.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// [PlaybackEngine] z media_kit; tworzony w izolacie odtwarzacza.
PlaybackEngine kitPlaybackEngine() => KitPlaybackEngine();

/// Odtwarzacz media_kit w izolacie odtwarzacza ([IsolatedPlayback]).
final class KitPlaybackEngine implements PlaybackEngine {
  Player? _player;
  final _status = ValueNotifier(const PlaybackStatus());
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _size = StreamController<(int, int, int)>.broadcast();
  (int, int, int)? _lastSize;

  /// Otwarty tylko po pierwszą klatkę: bez bufora i bez ścieżki dźwięku.
  bool _preview = false;

  Player get _ready => _player!;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Stream<(int, int, int)> get videoSize => _size.stream;

  @override
  Future<int?> prepare({required bool video}) async {
    forgetMediaKitReferences();
    MediaKit.ensureInitialized();
    final player = _player = Player();
    // Rdzeń sprawdza urządzenia dźwięku zaraz po utworzeniu (media_kit obserwuje
    // `audio-device-list`). Lista przychodzi, gdy sprawdzanie się skończyło; jeśli utknęło,
    // ten izolat czeka, a izolat główny po swoim limicie pokazuje błąd.
    final devices = player.stream.audioDevices.first;
    await configurePlayer(player);
    final output = audioOutputFor([for (final d in await devices) d.name]);
    await setPlayerOption(player, 'ao', output);
    if (video) {
      // Jak `VideoController` media_kit_video, przed utworzeniem tekstury.
      await setPlayerOption(player, 'vo', 'libmpv');
      await setPlayerOption(player, 'hwdec', 'auto');
      await setPlayerOption(player, 'vid', 'auto');
      // Obrót z metadanych robi Flutter ([videoSize]): libmpv przy rysowaniu programowym
      // (bez GL, np. maszyna wirtualna) kończy proces na asercji `mp_image_crop` przy filmie
      // obróconym.
      await setPlayerOption(player, 'video-rotate', 'no');
    }
    _subscriptions
      ..addAll(bindKitStatus(player, _status))
      ..add(
        player.stream.videoParams.listen((params) async {
          final (w, h) = (params.dw ?? 0, params.dh ?? 0);
          if (w <= 0 || h <= 0) return;
          // Obrót z pliku (`video-params` są bez niego przez `video-rotate=no`); starszy mpv
          // bez `current-tracks`: z parametrów dekodera.
          Future<int?> property(String name) async => switch (player.platform) {
            final NativePlayer native => int.tryParse(
              await native.getProperty(name),
            ),
            _ => null,
          };
          final rotate =
              await property('current-tracks/video/demux-rotation') ??
              await property('video-dec-params/rotate');
          final size = (w, h, (rotate ?? 0) ~/ 90 % 4);
          if (size == _lastSize || _size.isClosed) return;
          _lastSize = size;
          _size.add(size);
        }),
      );
    return video ? await player.handle : null;
  }

  @override
  Future<void> open(
    String url,
    Map<String, String> headers, {
    required bool play,
  }) async {
    final player = _ready;
    // Sama pierwsza klatka bez bufora (mpv pobierałby film, którego nikt nie odtwarza) i bez
    // dźwięku: nie otwiera wyjścia dźwięku dla każdego filmu, który mignie na osi.
    _preview = !play;
    await setPlayerCache(player, enabled: play);
    await setPlayerOption(player, 'aid', play ? 'auto' : 'no');
    await player.open(Media(url, httpHeaders: headers), play: play);
  }

  @override
  Future<void> play() async {
    final player = _ready;
    if (_preview) {
      _preview = false;
      await setPlayerCache(player, enabled: true);
      await setPlayerOption(player, 'aid', 'auto');
    }
    await player.play();
  }

  @override
  Future<void> pause() => _ready.pause();

  @override
  Future<void> seek(Duration position) => _ready.seek(position);

  @override
  Future<void> setRate(double rate) => _ready.setRate(rate);

  @override
  Future<void> stop() async {
    await _ready.stop();
    // Odtwarzacz może dostać kolejny plik: bez stanu i rozmiaru poprzedniego.
    _lastSize = null;
    _status.value = PlaybackStatus(rate: _status.value.rate);
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _size.close();
    final player = _player;
    if (player == null) return;
    await player.dispose();
    // media_kit niszczy rdzeń mpv 5 s po `dispose` (opóźnione `mpv_terminate_destroy` w
    // tym izolacie): izolat musi tyle pożyć.
    await Future<void>.delayed(const Duration(seconds: 6));
  }
}

/// Wyjście dźwięku mpv według urządzeń, które rdzeń znalazł: serwer dźwięku, jeśli
/// odpowiada, potem ALSA, a bez żadnego bez dźwięku (obraz i czas idą dalej). Wprost
/// wybrane wyjście nie próbuje PipeWire, którego nie ma.
@visibleForTesting
String audioOutputFor(List<String> devices) {
  bool has(String driver) =>
      devices.any((d) => d == driver || d.startsWith('$driver/'));
  for (final driver in const ['pipewire', 'pulse', 'alsa']) {
    if (has(driver)) return driver;
  }
  return 'null';
}

/// Tylko wersja debug: media_kit zapisuje uchwyty odtwarzaczy w buforze wskazanym przez plik
/// w katalogu tymczasowym (`NativeReferenceHolder`, do sprzątania po hot restart), a każdy
/// izolat przy `MediaKit.ensureInitialized` wysyła `quit` do wszystkich zapisanych, także
/// tych z innych izolatów. Kolejny odtwarzacz w osobnym izolacie (albo izolat dźwięków
/// powiadomień) zamykałby wtedy odtwarzacze, które już grają. Bez pliku izolat zakłada
/// własny, pusty bufor.
void forgetMediaKitReferences() {
  if (!kDebugMode) return;
  try {
    File(
      '${Directory.systemTemp.path}/'
      'com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
    ).deleteSync();
  } on FileSystemException {
    // Nie było pliku.
  }
}
