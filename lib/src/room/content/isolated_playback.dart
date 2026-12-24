import 'dart:async';
import 'dart:isolate';

import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/shared_playback.dart';
import 'package:flutchat/src/room/content/video_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Odtwarzacz jednego pliku po stronie izolatu odtwarzacza (w aplikacji media_kit).
abstract interface class PlaybackEngine {
  ValueListenable<PlaybackStatus> get status;

  /// Rozmiar obrazu (szerokość, wysokość, tak jak go rysuje mpv) i obrót do wyświetlenia
  /// (ćwierćobroty zgodnie z ruchem wskazówek zegara) po każdej zmianie.
  Stream<(int, int, int)> get videoSize;

  /// Tworzy odtwarzacz. Dla wideo zwraca uchwyt natywny dla tekstury obrazu; kończy się
  /// dopiero, gdy odtwarzacz odpowiada (rdzeń nie utknął przy szukaniu wyjścia dźwięku).
  Future<int?> prepare({required bool video});
  Future<void> open(
    String url,
    Map<String, String> headers, {
    required bool play,
  });
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);

  /// Zatrzymuje odtwarzanie; kończy się, gdy rdzeń to przyjął.
  Future<void> stop();
  Future<void> dispose();
}

/// Tworzy [PlaybackEngine] w izolacie odtwarzacza: funkcja najwyższego poziomu albo statyczna.
typedef PlaybackEngineFactory = PlaybackEngine Function();

/// Uruchamia izolat odtwarzacza, który odpowiada na [replies]. Zwraca izolat albo null, gdy
/// odtwarzacz działa w bieżącym izolacie (testy).
typedef PlaybackWorkerSpawner = Future<Isolate?> Function(
  PlaybackEngineFactory engine,
  SendPort replies, {
  required bool video,
});

/// Odtwarzacz w osobnym izolacie, po jednym na plik (Linux).
///
/// media_kit woła libmpv także synchronicznie (`mpv_hook_add` przy tworzeniu odtwarzacza,
/// ustawianie opcji). Rdzeń mpv przy tworzeniu sprawdza urządzenia dźwięku, a przy otwarciu
/// pliku otwiera wyjście dźwięku. Bez serwera dźwięku czasem, a z serwerem, który nie
/// odpowiada (SIGSTOP), zawsze utyka w PipeWire. Synchroniczne wywołanie z izolatu głównego
/// zatrzymywało wtedy wątek interfejsu. Tu utyka najwyżej izolat odtwarzacza: po
/// [readyTimeout] odtwarzacz pokazuje błąd, a okno działa dalej.
///
/// Obraz idzie przez teksturę natywnej wtyczki media_kit_video ([VideoSurfaces]), która też
/// woła libmpv synchronicznie (na wątku GTK). Dlatego teksturę tworzy się dopiero, gdy rdzeń
/// odpowiada, a przed otwarciem pliku, a zwalnia tylko, gdy rdzeń potwierdził zatrzymanie.
/// Rdzeń, który utknął, zostawia teksturę i izolat do końca działania aplikacji.
///
/// [stop] zamyka plik bez zwalniania izolatu i tekstury: kolejny [open] używa tego samego
/// rdzenia ([SharedVideoPlayback]).
final class IsolatedPlayback implements ReusablePlayback {
  IsolatedPlayback({
    required this.isVideo,
    required PlaybackEngineFactory engine,
    this.surfaces,
    this.readyTimeout = const Duration(seconds: 10),
    this.stopTimeout = const Duration(seconds: 5),
    PlaybackWorkerSpawner spawn = spawnPlaybackIsolate,
  }) {
    if (_stuckWorkers + _startingWorkers >= maxStuckWorkers) {
      // Kilka odtwarzaczy już utknęło (np. serwer dźwięku zatrzymany) albo jeszcze nie
      // odpowiedziało: nowe izolaty utknęłyby tak samo, więc bez nich, dopóki któryś nie
      // wróci. Liczą się też te, które właśnie powstają: kilka tworzonych naraz zaczęłoby,
      // zanim któremukolwiek minie [readyTimeout].
      _fail();
      return;
    }
    _startingWorkers++;
    _starting = true;
    _replies.handler = _onMessage;
    _readyTimer = Timer(readyTimeout, _onReadyTimeout);
    unawaited(_spawn(spawn, engine));
  }

  final bool isVideo;
  final VideoSurfaces? surfaces;
  final Duration readyTimeout;
  final Duration stopTimeout;

  /// Tyle izolatów może naraz czekać na rdzeń, który nie odpowiada (utknęły albo jeszcze
  /// nie odpowiedziały).
  static const maxStuckWorkers = 3;
  static int _stuckWorkers = 0;
  static int _startingWorkers = 0;

  /// Izolaty, które nie odpowiedziały w [readyTimeout] i jeszcze żyją.
  @visibleForTesting
  static int get stuckWorkers => _stuckWorkers;

  /// Izolaty, które powstają i jeszcze nie odpowiedziały (ani nie minął im [readyTimeout]).
  @visibleForTesting
  static int get startingWorkers => _startingWorkers;

  @visibleForTesting
  static void resetStuckWorkers() => _stuckWorkers = _startingWorkers = 0;

  /// Czy ten odtwarzacz jest liczony w [startingWorkers].
  bool _starting = false;

  void _started() {
    if (!_starting) return;
    _starting = false;
    _startingWorkers--;
  }

  final _status = ValueNotifier(const PlaybackStatus());
  final _replies = RawReceivePort(null, 'odtwarzacz: odpowiedzi');
  final _surface = ValueNotifier<VideoSurface?>(null);

  /// Obrót obrazu z metadanych filmu, który robi Flutter, a nie mpv.
  final _turns = ValueNotifier(0);
  Isolate? _isolate;
  SendPort? _worker;
  Timer? _readyTimer;

  /// Polecenia czekają, aż odtwarzacz będzie gotowy (i tekstura utworzona).
  final _pending = <Object>[];
  bool _ready = false;
  bool _released = false;
  bool _timedOut = false;
  bool _disposed = false;
  bool _disposeSent = false;
  Completer<void>? _stopped;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  Future<void> _spawn(
    PlaybackWorkerSpawner spawn,
    PlaybackEngineFactory engine,
  ) async {
    try {
      _isolate = await spawn(engine, _replies.sendPort, video: isVideo);
    } on Object catch (error) {
      debugPrint('Odtwarzacz: bez izolatu (${error.runtimeType})');
      _started();
      _readyTimer?.cancel();
      _fail();
      _replies.close();
    }
  }

  void _onMessage(Object? message) {
    switch (message) {
      case final SendPort port:
        _worker = port;
        if (_disposed || _timedOut) _sendDispose();
      case ('ready', final int? handle):
        unawaited(_onReady(handle));
      case final PlaybackStatus status:
        if (!_disposed) _status.value = status;
      case ('size', final int width, final int height, final int turns):
        _turns.value = turns;
        unawaited(_surface.value?.setSize(width, height));
      case ('stopped',):
        // Też odpowiedź na [stop] sprzed zwalniania.
        final stopped = _stopped;
        if (stopped != null && !stopped.isCompleted) stopped.complete();
      case _:
        // ('failed',) z izolatu albo nieobsłużony błąd (onError).
        debugPrint('Odtwarzacz: błąd w izolacie odtwarzacza');
        _started();
        _fail();
    }
  }

  Future<void> _onReady(int? handle) async {
    if (_timedOut) return;
    _started();
    _readyTimer?.cancel();
    _ready = true;
    if (_disposed) {
      // „dispose” już wysłane; izolat zamknie się sam.
      _replies.close();
      return;
    }
    final surfaces = this.surfaces;
    if (isVideo && handle != null && surfaces != null) {
      // Rdzeń odpowiada i nie ma jeszcze pliku: synchroniczne wywołania wtyczki obrazu
      // (wątek GTK) nie mogą teraz utknąć.
      final surface = await surfaces.create(handle);
      if (_disposed) {
        // Nadal bez pliku, więc teksturę można zwolnić.
        await surface.dispose();
        _sendDispose();
        _replies.close();
        return;
      }
      _surface.value = surface;
    }
    _released = true;
    final worker = _worker;
    if (worker == null) return;
    for (final command in _pending) {
      worker.send(command);
    }
    _pending.clear();
  }

  void _onReadyTimeout() {
    debugPrint(
      'Odtwarzacz: brak odpowiedzi w ${readyTimeout.inMilliseconds} ms '
      '(serwer dźwięku?)',
    );
    _timedOut = true;
    _started();
    _fail();
    _sendDispose();
    _replies.close();
    final isolate = _isolate;
    if (isolate == null) return;
    // Izolat może jeszcze wrócić (np. serwer dźwięku wznowiony): wtedy wykona „dispose”
    // i się zamknie.
    _stuckWorkers++;
    final exit = RawReceivePort(null, 'odtwarzacz: koniec');
    exit.handler = (_) {
      _stuckWorkers--;
      exit.close();
    };
    isolate.addOnExitListener(exit.sendPort);
  }

  void _fail() {
    if (_disposed) return;
    _status.value = _status.value.copyWith(failed: true, loading: false);
  }

  void _sendDispose() {
    final worker = _worker;
    if (_disposeSent || worker == null) return;
    _disposeSent = true;
    worker.send(const ('dispose',));
  }

  void _send(Object command) {
    if (_disposed || _timedOut) return;
    final worker = _worker;
    if (_released && worker != null) {
      worker.send(command);
    } else {
      _pending.add(command);
    }
  }

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    if (_disposed || _timedOut) return;
    // Nowy plik: bez długości i pozycji poprzedniego (odtwarzacz używany ponownie).
    _status.value = PlaybackStatus(loading: true, rate: _status.value.rate);
    _send(('open', url.toString(), headers, play));
  }

  @override
  Future<void> stop() async => _send(const ('stop',));

  @override
  Future<void> play() async => _send(const ('play',));

  @override
  Future<void> pause() async => _send(const ('pause',));

  @override
  Future<void> seek(Duration position) async =>
      _send(('seek', position.inMicroseconds));

  @override
  Future<void> setRate(double rate) async => _send(('rate', rate));

  @override
  Widget video(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_surface, _turns]),
    builder: (context, _) =>
        VideoSurfaceView(surface: _surface.value, quarterTurns: _turns.value),
  );

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _pending.clear();
    final worker = _worker;
    final surface = _surface.value;
    if (surface != null && worker != null) {
      // Wtyczka obrazu przy zwalnianiu czeka na rdzeń mpv (wątek GTK): tylko po
      // potwierdzeniu, że rdzeń odpowiada.
      final stopped = _stopped = Completer<void>();
      worker.send(const ('stop',));
      try {
        await stopped.future.timeout(stopTimeout);
        await surface.dispose();
      } on TimeoutException {
        debugPrint('Odtwarzacz: rdzeń nie odpowiada, tekstura zostaje');
      }
    }
    _sendDispose();
    // Bez odpowiedzi „ready” port zostaje do niej albo do [readyTimeout]: dopiero wtedy
    // wiadomo, czy izolat utknął.
    if (_ready || _timedOut) _replies.close();
  }
}

/// Domyślny [PlaybackWorkerSpawner]: osobny izolat.
Future<Isolate?> spawnPlaybackIsolate(
  PlaybackEngineFactory engine,
  SendPort replies, {
  required bool video,
}) => Isolate.spawn(
  _isolateMain,
  (engine, video, replies),
  onError: replies,
  debugName: 'odtwarzacz',
);

void _isolateMain((PlaybackEngineFactory, bool, SendPort) args) {
  final (engine, video, replies) = args;
  runPlaybackWorker(engine, replies, video: video, onDone: Isolate.exit);
}

/// Strona izolatu odtwarzacza: wysyła port poleceń, tworzy odtwarzacz i wykonuje polecenia po
/// kolei. Po „dispose” zwalnia odtwarzacz i woła [onDone].
@visibleForTesting
void runPlaybackWorker(
  PlaybackEngineFactory createEngine,
  SendPort replies, {
  required bool video,
  void Function()? onDone,
}) {
  final commands = ReceivePort('odtwarzacz: polecenia');
  replies.send(commands.sendPort);
  final engine = createEngine();
  final ready = engine
      .prepare(video: video)
      .then(
        (handle) {
          engine.status.addListener(() => replies.send(engine.status.value));
          engine.videoSize.listen(
            (size) => replies.send(('size', size.$1, size.$2, size.$3)),
          );
          replies.send(('ready', handle));
          return true;
        },
        onError: (Object error) {
          debugPrint('Odtwarzacz: ${error.runtimeType} przy tworzeniu');
          replies.send(const ('failed',));
          return false;
        },
      );
  Future<void> chain = ready;
  var closed = false;
  Future<void> handle(Object? message) async {
    if (message == const ('dispose',)) {
      closed = true;
      commands.close();
      if (await ready) await engine.dispose();
      onDone?.call();
      return;
    }
    if (!await ready) return;
    switch (message) {
      case (
        'open',
        final String url,
        final Map<String, String> headers,
        final bool play,
      ):
        await engine.open(url, headers, play: play);
      case ('play',):
        await engine.play();
      case ('pause',):
        await engine.pause();
      case ('seek', final int micros):
        await engine.seek(Duration(microseconds: micros));
      case ('rate', final double rate):
        await engine.setRate(rate);
      case ('stop',):
        await engine.stop();
        replies.send(const ('stopped',));
    }
  }

  commands.listen((message) {
    if (closed) return;
    chain = chain.then((_) => handle(message)).catchError((Object error) {
      debugPrint('Odtwarzacz: ${error.runtimeType}');
    });
  });
}
