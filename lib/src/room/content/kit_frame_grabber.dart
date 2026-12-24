import 'dart:async';
import 'dart:isolate';

import 'package:flutchat/src/room/content/frame_image.dart';
import 'package:flutchat/src/room/content/kit_playback_engine.dart';
import 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Robi klatki z plików jednym odtwarzaczem (po stronie izolatu chwytacza albo w izolacie
/// głównym).
abstract interface class FrameEngine {
  Future<VideoFrame?> grab(String url, Map<String, String> headers);
  Future<void> dispose();
}

/// Tworzy [FrameEngine] w izolacie chwytacza: funkcja najwyższego poziomu albo statyczna.
typedef FrameEngineFactory = FrameEngine Function();

/// Opcje mpv chwytacza klatek. Bez wyjścia obrazu (`vo=null`) i bez tekstury wtyczki obrazu:
/// wzrost pamięci natywnej przy filmach (f37) był przy teksturach wtyczki, a sam libmpv
/// z `vo=null` przy setkach klatek stoi w miejscu (pomiar w raporcie f39). Bez dekodowania
/// sprzętowego (mpv nie ładuje sterownika GL, w którym f37 złapał `double free`), bez
/// dźwięku i napisów, bez bufora. Bez filtrów obrazu: libmpv na Androidzie nie ma filtrów
/// FFmpeg i z filtrem nie robiła klatek, więc zmniejszenie (i obrót, którego mpv nie zrobił
/// sam) robi [framePng].
@visibleForTesting
const frameEngineOptions = {
  // media_kit bez `VideoController` wyłącza obraz (`vid=no`).
  'vid': 'auto',
  'hwdec': 'no',
  'ao': 'null',
  'aid': 'no',
  'sid': 'no',
  'cache': 'no',
};

/// [FrameEngine] z media_kit: `open` zatrzymany na początku, `screenshot-raw` po pierwszej
/// klatce, potem `stop` (bez niego kolejny plik mógłby dostać obraz poprzedniego).
final class KitFrameEngine implements FrameEngine {
  KitFrameEngine({
    this.maxWidth = 640,
    this.maxHeight = 360,
    this.timeout = const Duration(seconds: 10),
  });

  final int maxWidth;
  final int maxHeight;

  /// Tyle czeka na pierwszą klatkę (sieć, duży plik).
  final Duration timeout;

  Player? _player;

  Future<Player> _create() async {
    forgetMediaKitReferences();
    MediaKit.ensureInitialized();
    final player = Player(
      configuration: const PlayerConfiguration(muted: true),
    );
    await configurePlayer(player);
    for (final MapEntry(:key, :value) in frameEngineOptions.entries) {
      await setPlayerOption(player, key, value);
    }
    return player;
  }

  @override
  Future<VideoFrame?> grab(String url, Map<String, String> headers) async {
    final player = _player ??= await _create();
    final stream = player.stream;
    try {
      final shown = stream.videoParams.firstWhere(
        (p) => (p.dw ?? 0) > 0 && (p.dh ?? 0) > 0,
      );
      final failed = stream.error.first.then((_) => null);
      await player.open(Media(url, httpHeaders: headers), play: false);
      final params = await Future.any<VideoParams?>([shown, failed])
          .timeout(timeout, onTimeout: () => null);
      final image = params == null ? null : await _image(player, params);
      // Długość także bez klatki (np. plik bez obrazu): kafelek pokazuje ją pod zaślepką.
      var duration = player.state.duration;
      if (duration <= Duration.zero && params != null) {
        duration = await stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(
              const Duration(seconds: 1),
              onTimeout: () => Duration.zero,
            );
      }
      if (image == null && duration <= Duration.zero) return null;
      return VideoFrame(image: image ?? Uint8List(0), duration: duration);
    } finally {
      await player.stop();
    }
  }

  Future<Uint8List?> _image(Player player, VideoParams params) async {
    // Obraz trafia do wyjścia chwilę po parametrach.
    Uint8List? raw;
    for (var i = 0; i < 40 && raw == null; i++) {
      raw = await player.screenshot(format: null);
      if (raw == null) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    if (raw == null) return null;
    // Obraz po filtrach mpv: tam, gdzie jest filtr obrotu (Linux), już obrócony
    // (`rotate` 0), a bez niego (Android) jeszcze nie.
    Future<int?> out(String name) async => switch (player.platform) {
      final NativePlayer native => int.tryParse(
        await native.getProperty('video-out-params/$name'),
      ),
      _ => null,
    };
    final width = await out('dw') ?? params.dw!;
    final height = await out('dh') ?? params.dh!;
    final rotate = await out('rotate');
    if (raw.length < width * height * 4) return null;
    return _png(raw, width, height, rotate ?? 0, (maxWidth, maxHeight));
  }

  /// [framePng] w osobnym izolacie (w zasięgu tylko to, co tam trafia).
  static Future<Uint8List?> _png(
    Uint8List raw,
    int width,
    int height,
    int rotate,
    (int, int) max,
  ) => Isolate.run(
    () => framePng(
      raw,
      width: width,
      height: height,
      // `screenshot-raw` daje obraz w rozmiarze wyświetlania, wiersze wyrównane.
      stride: raw.length ~/ height,
      rotate: rotate,
      maxWidth: max.$1,
      maxHeight: max.$2,
    ),
  );

  @override
  Future<void> dispose() async {
    final player = _player;
    if (player == null) return;
    _player = null;
    await player.dispose();
    // media_kit niszczy rdzeń mpv 5 s po `dispose` (w tym izolacie).
    await Future<void>.delayed(const Duration(seconds: 6));
  }
}

/// [FrameEngine] z media_kit.
FrameEngine kitFrameEngine() => KitFrameEngine();

/// Chwytacz w izolacie głównym (Android, iOS, macOS: tam odtwarzacze też są w izolacie
/// głównym). Odtwarzacz zwalniany po [idle] bez próśb. Klatka, która nie przyjdzie
/// w [timeout] (np. rdzeń mpv utknął), kończy się błędem, a następna prośba dostaje nowy
/// odtwarzacz: inaczej wspólna kolejka klatek stałaby do końca działania aplikacji.
final class LocalFrameGrabber implements VideoFrameGrabber {
  LocalFrameGrabber({
    FrameEngineFactory engine = kitFrameEngine,
    this.idle = const Duration(seconds: 30),
    this.timeout = const Duration(seconds: 30),
  }) : _create = engine;

  final FrameEngineFactory _create;
  final Duration idle;
  final Duration timeout;
  FrameEngine? _engine;
  Timer? _idle;

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    _idle?.cancel();
    final engine = _engine ??= _create();
    try {
      return await engine.grab(url.toString(), headers).timeout(timeout);
    } on TimeoutException {
      if (identical(_engine, engine)) _engine = null;
      unawaited(engine.dispose());
      rethrow;
    } finally {
      if (identical(_engine, engine)) {
        _idle = Timer(idle, () {
          _engine = null;
          unawaited(engine.dispose());
        });
      }
    }
  }
}

/// Uruchamia izolat chwytacza, który odpowiada na [replies]. Zwraca izolat albo null, gdy
/// chwytacz działa w bieżącym izolacie (testy).
typedef FrameWorkerSpawner = Future<Isolate?> Function(
  FrameEngineFactory engine,
  SendPort replies,
);

/// Chwytacz w osobnym izolacie (Linux), jak odtwarzacze (`IsolatedPlayback`): rdzeń mpv
/// potrafi utknąć w serwerze dźwięku, a wtedy stoi tylko ten izolat. Izolat powstaje przy
/// pierwszej prośbie i kończy się po [idle] bez próśb.
///
/// Gdy odpowiedź nie przyjdzie w [timeout], chwytacz przestaje robić klatki (prośby kończą
/// się błędem [TimeoutException], kafelki pokazują zaślepkę), dopóki izolat nie odpowie: nowy
/// izolat utknąłby tak samo.
final class IsolatedFrameGrabber implements VideoFrameGrabber {
  IsolatedFrameGrabber({
    this._engine = kitFrameEngine,
    this.timeout = const Duration(seconds: 30),
    this.idle = const Duration(seconds: 30),
    this._spawn = spawnFrameIsolate,
  });

  final FrameEngineFactory _engine;
  final FrameWorkerSpawner _spawn;
  final Duration timeout;
  final Duration idle;

  _FrameWorker? _worker;
  Timer? _idle;
  int _next = 0;

  /// Czy izolat nie odpowiedział w [timeout] i jeszcze nie wrócił.
  @visibleForTesting
  bool get stuck => _worker?.stuck ?? false;

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    _idle?.cancel();
    final worker = _worker ??= _FrameWorker(_spawn, _engine);
    if (worker.stuck) throw TimeoutException('izolat klatek nie odpowiada');
    final id = _next++;
    try {
      return await worker.grab(id, url.toString(), headers, timeout);
    } finally {
      if (identical(_worker, worker) && !worker.stuck && !worker.busy) {
        _idle = Timer(idle, () {
          if (!identical(_worker, worker) || worker.busy) return;
          _worker = null;
          worker.close();
        });
      }
    }
  }
}

final class _FrameWorker {
  _FrameWorker(FrameWorkerSpawner spawn, FrameEngineFactory engine) {
    _replies.handler = _onMessage;
    unawaited(_start(spawn, engine));
  }

  final _replies = RawReceivePort(null, 'klatki: odpowiedzi');
  final _port = Completer<SendPort?>();
  final _waiting = <int, Completer<VideoFrame?>>{};
  bool stuck = false;
  bool _closed = false;

  bool get busy => _waiting.isNotEmpty;

  Future<void> _start(
    FrameWorkerSpawner spawn,
    FrameEngineFactory engine,
  ) async {
    try {
      await spawn(engine, _replies.sendPort);
    } on Object catch (error) {
      debugPrint('Klatki filmów: bez izolatu (${error.runtimeType})');
      if (!_port.isCompleted) _port.complete(null);
    }
  }

  void _onMessage(Object? message) {
    switch (message) {
      case final SendPort port:
        if (!_port.isCompleted) _port.complete(port);
        if (_closed) port.send(const ('dispose',));
      case ('frame', final int id, final Uint8List? image, final int micros):
        stuck = false;
        _waiting
            .remove(id)
            ?.complete(
              image == null
                  ? null
                  : VideoFrame(
                      image: image,
                      duration: Duration(microseconds: micros),
                    ),
            );
        if (_closed && _waiting.isEmpty) _replies.close();
      case _:
        // Nieobsłużony błąd w izolacie (onError).
        debugPrint('Klatki filmów: błąd w izolacie');
    }
  }

  Future<VideoFrame?> grab(
    int id,
    String url,
    Map<String, String> headers,
    Duration timeout,
  ) async {
    final port = await _port.future;
    if (port == null || _closed) return null;
    final done = _waiting[id] = Completer<VideoFrame?>();
    port.send(('grab', id, url, headers));
    return done.future.timeout(
      timeout,
      onTimeout: () {
        debugPrint('Klatki filmów: brak odpowiedzi w ${timeout.inSeconds} s');
        stuck = true;
        _waiting.remove(id);
        throw TimeoutException('izolat klatek nie odpowiada', timeout);
      },
    );
  }

  void close() {
    _closed = true;
    if (_port.isCompleted) {
      unawaited(_port.future.then((port) => port?.send(const ('dispose',))));
    }
    if (_waiting.isEmpty) _replies.close();
  }
}

/// Domyślny [FrameWorkerSpawner]: osobny izolat.
Future<Isolate?> spawnFrameIsolate(
  FrameEngineFactory engine,
  SendPort replies,
) => Isolate.spawn(
  _frameIsolateMain,
  (engine, replies),
  onError: replies,
  debugName: 'klatki filmów',
);

void _frameIsolateMain((FrameEngineFactory, SendPort) args) {
  final (engine, replies) = args;
  runFrameWorker(engine, replies, onDone: Isolate.exit);
}

/// Strona izolatu chwytacza: wysyła port poleceń i robi klatki po kolei. Po „dispose”
/// zwalnia odtwarzacz i woła [onDone].
@visibleForTesting
void runFrameWorker(
  FrameEngineFactory createEngine,
  SendPort replies, {
  void Function()? onDone,
}) {
  final commands = ReceivePort('klatki: polecenia');
  replies.send(commands.sendPort);
  final engine = createEngine();
  Future<void> chain = Future.value();
  var closed = false;
  commands.listen((message) {
    if (closed) return;
    if (message == const ('dispose',)) closed = true;
    chain = chain.then((_) async {
      switch (message) {
        case (
          'grab',
          final int id,
          final String url,
          final Map<String, String> headers,
        ):
          VideoFrame? frame;
          try {
            frame = await engine.grab(url, headers);
          } on Object catch (error) {
            debugPrint('Klatka filmu: ${error.runtimeType}');
          }
          replies.send((
            'frame',
            id,
            frame?.image,
            frame?.duration.inMicroseconds ?? 0,
          ));
        case ('dispose',):
          commands.close();
          try {
            await engine.dispose();
          } on Object catch (error) {
            debugPrint('Klatki filmów: ${error.runtimeType} przy zamykaniu');
          }
          onDone?.call();
      }
    });
  });
}
