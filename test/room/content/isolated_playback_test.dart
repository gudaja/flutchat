import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutchat/src/room/content/isolated_playback.dart';
import 'package:flutchat/src/room/content/kit_playback_engine.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/playback_factory_io.dart';
import 'package:flutchat/src/room/content/video_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Jak libmpv z rdzeniem utkniętym w PipeWire: tworzenie odtwarzacza blokuje wątek
/// (synchroniczne `mpv_hook_add`), a nie zwraca Future.
PlaybackEngine _blockingEngine() => _BlockingEngine();

class _BlockingEngine extends _Engine {
  _BlockingEngine() : super([]);

  @override
  Future<int?> prepare({required bool video}) async {
    sleep(const Duration(seconds: 2));
    return 7;
  }
}

/// Silnik w pamięci: zapisuje wywołania do wspólnego [log].
class _Engine implements PlaybackEngine {
  _Engine(this.log);

  final List<String> log;
  final _status = ValueNotifier(const PlaybackStatus());
  final _size = StreamController<(int, int, int)>.broadcast();
  final prepared = Completer<int?>();
  Completer<void>? stopGate;

  void set(PlaybackStatus status) => _status.value = status;
  void size(int w, int h, {int turns = 0}) => _size.add((w, h, turns));

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Stream<(int, int, int)> get videoSize => _size.stream;

  @override
  Future<int?> prepare({required bool video}) {
    log.add('prepare${video ? ' wideo' : ''}');
    return prepared.future;
  }

  @override
  Future<void> open(
    String url,
    Map<String, String> headers, {
    required bool play,
  }) async => log.add('open $url ${headers['Cookie']} $play');

  @override
  Future<void> play() async => log.add('play');

  @override
  Future<void> pause() async => log.add('pause');

  @override
  Future<void> seek(Duration position) async =>
      log.add('seek ${position.inSeconds}');

  @override
  Future<void> setRate(double rate) async => log.add('rate $rate');

  @override
  Future<void> stop() async {
    log.add('stop');
    await stopGate?.future;
  }

  @override
  Future<void> dispose() async => log.add('engine dispose');
}

class _Surfaces implements VideoSurfaces {
  _Surfaces(this.log);

  final List<String> log;

  _Surface? last;

  @override
  Future<VideoSurface> create(int handle) async {
    log.add('surface create $handle');
    return last = _Surface(log);
  }
}

class _Surface implements VideoSurface {
  _Surface(this.log);

  final List<String> log;

  @override
  final ValueNotifier<VideoTexture?> texture = ValueNotifier(null);

  @override
  Future<void> setSize(int width, int height) async =>
      log.add('surface size ${width}x$height');

  @override
  Future<void> dispose() async => log.add('surface dispose');
}

/// Izolat odtwarzacza w bieżącym izolacie: silnik z testu, wspólny dziennik.
PlaybackWorkerSpawner _inProcess(_Engine engine) =>
    (_, replies, {required video}) async {
      runPlaybackWorker(() => engine, replies, video: video);
      return null;
    };

Future<void> _until(bool Function() condition, {Duration? timeout}) async {
  final end = DateTime.now().add(timeout ?? const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('warunek niespełniony w czasie');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(IsolatedPlayback.resetStuckWorkers);

  test('na Linuksie odtwarzacze w osobnych izolatach, gdzie indziej nie', () {
    final linux = isolatedPlaybackFactory(TargetPlatform.linux);
    expect(linux, isNotNull);
    final playback = linux!(video: false);
    addTearDown(playback.dispose);
    expect(playback, isA<IsolatedPlayback>());
    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      expect(isolatedPlaybackFactory(platform), isNull, reason: '$platform');
    }
  });

  test('odtwarzacz zablokowany w wywołaniu natywnym nie zatrzymuje izolatu głównego', () async {
    final playback = IsolatedPlayback(
      isVideo: true,
      engine: _blockingEngine,
      readyTimeout: const Duration(milliseconds: 500),
    );
    var ticks = 0;
    final timer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => ticks++,
    );
    addTearDown(timer.cancel);
    unawaited(playback.open(Uri.parse('http://serwer/film.mp4')));

    // Izolat odtwarzacza stoi 2 s; po limicie błąd zamiast czekania.
    await _until(() => playback.status.value.failed);
    expect(playback.status.value.loading, isFalse);
    expect(IsolatedPlayback.stuckWorkers, 1);
    final failedAt = ticks;
    // Zatrzymany izolat główny dałby najwyżej jedno tyknięcie (zegar pomija zaległe);
    // próg z zapasem na obciążony komputer, na wolnym wychodzi 10.
    expect(failedAt, greaterThanOrEqualTo(4));

    // Gdy izolat wróci, przyjmuje „dispose” i się zamyka.
    await _until(() => IsolatedPlayback.stuckWorkers == 0);
    expect(ticks, greaterThan(12));
    await playback.dispose();
  });

  test(
    'kilka utkniętych odtwarzaczy: nowe od razu z błędem, bez izolatu',
    () async {
      final stuck = [
        for (var i = 0; i < IsolatedPlayback.maxStuckWorkers; i++)
          IsolatedPlayback(
            isVideo: false,
            engine: _blockingEngine,
            readyTimeout: const Duration(milliseconds: 200),
          ),
      ];
      await _until(
        () => IsolatedPlayback.stuckWorkers == IsolatedPlayback.maxStuckWorkers,
      );
      var spawned = false;
      final next = IsolatedPlayback(
        isVideo: false,
        engine: _blockingEngine,
        spawn: (_, _, {required video}) async {
          spawned = true;
          return null;
        },
      );
      expect(next.status.value.failed, isTrue);
      expect(spawned, isFalse);
      await _until(() => IsolatedPlayback.stuckWorkers == 0);
      for (final playback in [...stuck, next]) {
        await playback.dispose();
      }
    },
  );

  test('polecenia przed gotowością czekają i idą po kolei', () async {
    final log = <String>[];
    final engine = _Engine(log);
    final playback = IsolatedPlayback(
      isVideo: false,
      engine: _blockingEngine,
      spawn: _inProcess(engine),
    );
    await playback.open(
      Uri.parse('http://serwer/a.ogg'),
      headers: {'Cookie': 'c'},
    );
    expect(playback.status.value.loading, isTrue);
    await playback.play();
    await playback.seek(const Duration(seconds: 3));
    await playback.setRate(1.5);
    await _until(() => log.isNotEmpty);
    expect(log, ['prepare']);

    engine.prepared.complete(null);
    await _until(() => log.length == 5);
    expect(log, [
      'prepare',
      'open http://serwer/a.ogg c true',
      'play',
      'seek 3',
      'rate 1.5',
    ]);

    engine.set(
      const PlaybackStatus(playing: true, duration: Duration(seconds: 9)),
    );
    await _until(() => playback.status.value.playing);
    expect(playback.status.value.duration, const Duration(seconds: 9));

    await playback.dispose();
    await _until(() => log.last == 'engine dispose');
    // Bez obrazu nie ma czego zatrzymywać przed zwolnieniem.
    expect(log, isNot(contains('stop')));
  });

  test('wideo: tekstura po gotowości, a przed otwarciem pliku', () async {
    final log = <String>[];
    final engine = _Engine(log);
    final playback = IsolatedPlayback(
      isVideo: true,
      engine: _blockingEngine,
      surfaces: _Surfaces(log),
      spawn: _inProcess(engine),
    );
    await playback.open(Uri.parse('http://serwer/f.mp4'), play: false);
    engine.prepared.complete(42);
    await _until(() => log.length == 3);
    expect(log, [
      'prepare wideo',
      'surface create 42',
      'open http://serwer/f.mp4 null false',
    ]);

    engine.size(1280, 720);
    await _until(() => log.length == 4);
    expect(log.last, 'surface size 1280x720');

    await playback.dispose();
    await _until(() => log.last == 'engine dispose');
    // Teksturę zwalnia się dopiero, gdy rdzeń potwierdził zatrzymanie.
    expect(log.sublist(4), ['stop', 'surface dispose', 'engine dispose']);
  });

  testWidgets('wideo obrócone w metadanych: tekstura bez obrotu, obraz obraca '
      'Flutter (libmpv bez GL pada na obróconym filmie)', (tester) async {
    final log = <String>[];
    final surfaces = _Surfaces(log);
    // Porty, zegary i futures odtwarzacza w prawdziwym czasie.
    final playback = (await tester.runAsync(() async {
      final engine = _Engine(log);
      final playback = IsolatedPlayback(
        isVideo: true,
        engine: _blockingEngine,
        surfaces: surfaces,
        spawn: _inProcess(engine),
      );
      await playback.open(Uri.parse('http://serwer/f.mp4'), play: false);
      engine.prepared.complete(7);
      await _until(() => log.contains('surface create 7'));
      engine.size(1280, 720, turns: 1);
      await _until(() => log.contains('surface size 1280x720'));
      return playback;
    }))!;
    surfaces.last!.texture.value = const VideoTexture(
      id: 1,
      width: 1280,
      height: 720,
    );
    await tester.pumpWidget(app(Builder(builder: playback.video)));
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);
    await tester.runAsync(playback.dispose);
  });

  test(
    'wideo: rdzeń nie odpowiada przy zwalnianiu, tekstura zostaje',
    () async {
      final log = <String>[];
      final engine = _Engine(log)..stopGate = Completer<void>();
      final playback = IsolatedPlayback(
        isVideo: true,
        engine: _blockingEngine,
        surfaces: _Surfaces(log),
        stopTimeout: const Duration(milliseconds: 200),
        spawn: _inProcess(engine),
      );
      engine.prepared.complete(5);
      await _until(() => log.contains('surface create 5'));

      final clock = Stopwatch()..start();
      await playback.dispose();
      expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
      expect(log, contains('stop'));
      expect(log, isNot(contains('surface dispose')));
      // Zwolnienie odtwarzacza czeka za zatrzymaniem, które nie wróciło.
      expect(log, isNot(contains('engine dispose')));
    },
  );

  test('błąd przy tworzeniu odtwarzacza: stan błędu', () async {
    final engine = _Engine([]);
    final playback = IsolatedPlayback(
      isVideo: false,
      engine: _blockingEngine,
      spawn: _inProcess(engine),
    );
    engine.prepared.completeError(StateError('brak libmpv'));
    await _until(() => playback.status.value.failed);
    await playback.dispose();
  });

  test(
    'wyjście dźwięku: serwer dźwięku, potem ALSA, bez urządzeń bez dźwięku',
    () {
      expect(
        audioOutputFor(['auto', 'pipewire', 'pipewire/f18-null', 'alsa']),
        'pipewire',
      );
      expect(audioOutputFor(['auto', 'pulse/sink', 'alsa/default']), 'pulse');
      // Bez serwera dźwięku mpv widzi tylko ALSA (także wtyczki ALSA do PipeWire).
      expect(audioOutputFor(['auto', 'alsa', 'alsa/pipewire']), 'alsa');
      expect(audioOutputFor(['auto']), 'null');
      expect(audioOutputFor([]), 'null');
    },
  );

  test('rozmiar tekstury: proporcje filmu, najwyżej 1920x1080', () {
    expect(textureSize(320, 240, (1920, 1080)), (320, 240));
    expect(textureSize(3840, 2160, (1920, 1080)), (1920, 1080));
    expect(textureSize(1080, 1920, (1920, 1080)), (608, 1080));
  });

  test('debug: izolat odtwarzacza nie dostaje uchwytów innych izolatów', () {
    final file = File(
      '${Directory.systemTemp.path}/'
      'com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
    );
    final existed = file.existsSync();
    final previous = existed ? file.readAsStringSync() : null;
    addTearDown(() {
      if (previous != null) file.writeAsStringSync(previous);
    });
    file.writeAsStringSync('123');
    forgetMediaKitReferences();
    expect(file.existsSync(), isFalse);
    // Bez pliku też bez błędu.
    forgetMediaKitReferences();
  });

  test('izolat odtwarzacza ma nazwę w narzędziach', () async {
    final replies = ReceivePort();
    addTearDown(replies.close);
    final isolate = await spawnPlaybackIsolate(
      _blockingEngine,
      replies.sendPort,
      video: false,
    );
    expect(isolate!.debugName, 'odtwarzacz');
    isolate.kill(priority: Isolate.immediate);
  });
}
