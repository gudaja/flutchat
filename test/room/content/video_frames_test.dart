import 'dart:async';
import 'dart:isolate';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/room/content/isolated_playback.dart';
import 'package:flutchat/src/room/content/kit_frame_grabber.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/playback_factory_io.dart';
import 'package:flutchat/src/room/content/shared_playback.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Klatka [size] bajtów z początkiem pliku PNG.
VideoFrame _frame(int size, {int seconds = 9}) => VideoFrame(
  image: Uint8List(size)
    ..fillRange(0, size, 7)
    ..setAll(0, const [0x89, 0x50, 0x4E, 0x47]),
  duration: Duration(seconds: seconds),
);

/// Chwytacz w pamięci: dziennik, ile naraz, wynik według adresu.
final class _Grabber implements VideoFrameGrabber {
  final log = <String>[];
  final results = <String, VideoFrame?>{};

  /// Adresy, dla których chwytacz kończy się błędem (np. limit czasu).
  final failing = <String>{};
  Completer<void>? gate;
  int running = 0;
  int maxRunning = 0;

  @override
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers) async {
    log.add(url.path);
    running++;
    if (running > maxRunning) maxRunning = running;
    try {
      await gate?.future;
      if (failing.contains(url.path)) throw TimeoutException(url.path);
      return results.containsKey(url.path) ? results[url.path] : _frame(100);
    } finally {
      running--;
    }
  }
}

/// Pamięć podręczna z dziennikiem zapisów.
final class _Cache implements MediaCache {
  final _memory = MemoryMediaCache();
  final writes = <String>[];

  @override
  Future<CachedMedia?> read(String key) => _memory.read(key);

  @override
  Future<void> write(String key, CachedMedia media) {
    writes.add(key);
    return _memory.write(key, media);
  }

  @override
  Future<void> wipe() => _memory.wipe();

  @override
  Null get kept => null;
}

VideoFrameSource _source(String path, {List<String>? released}) => (
  url: Uri.parse('http://127.0.0.1:9$path'),
  headers: const <String, String>{},
  release: released == null ? null : () => released.add(path),
);

/// Odtwarzacz z dziennikiem (bez zatrzymania; z nim: [_Reusable]).
class _Playback implements MediaPlayback {
  _Playback(this.log, this.name);

  final List<String> log;
  final String name;
  final _status = ValueNotifier(const PlaybackStatus());

  void set(PlaybackStatus status) => _status.value = status;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    log.add('$name open ${url.path}');
    set(PlaybackStatus(playing: play, duration: const Duration(seconds: 5)));
  }

  @override
  Future<void> play() async => log.add('$name play');

  @override
  Future<void> pause() async => log.add('$name pause');

  @override
  Future<void> seek(Duration position) async => log.add('$name seek');

  @override
  Future<void> setRate(double rate) async {
    log.add('$name rate $rate');
    set(_status.value.copyWith(rate: rate));
  }

  @override
  Widget video(BuildContext context) => SizedBox(key: Key(name));

  @override
  Future<void> dispose() async => log.add('$name dispose');
}

final class _Reusable extends _Playback implements ReusablePlayback {
  _Reusable(super.log, super.name);

  @override
  Future<void> stop() async {
    log.add('$name stop');
    set(PlaybackStatus(rate: status.value.rate));
  }
}

/// Silnik klatek w pamięci.
final class _Engine implements FrameEngine {
  _Engine(this.log);

  final List<String> log;
  Completer<void>? gate;

  @override
  Future<VideoFrame?> grab(String url, Map<String, String> headers) async {
    log.add('grab $url');
    await gate?.future;
    return url.endsWith('zly.mp4') ? null : _frame(10, seconds: 3);
  }

  @override
  Future<void> dispose() async => log.add('dispose');
}

FrameWorkerSpawner _inProcess(_Engine engine) => (_, replies) async {
  runFrameWorker(() => engine, replies);
  return null;
};

Future<void> _until(bool Function() condition) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('warunek niespełniony w czasie');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VideoFrames', () {
    test('klatki po kolei, jedna naraz, i pamiętane', () async {
      final grabber = _Grabber()..gate = Completer<void>();
      final frames = VideoFrames(_Cache(), grabber: grabber);
      final a = frames.load('a', source: () async => _source('/a'));
      final b = frames.load('b', source: () async => _source('/b'));
      await pumpEventQueue();
      expect(grabber.log, ['/a']);

      grabber.gate!.complete();
      expect(await a, isNotNull);
      expect(await b, isNotNull);
      expect(grabber.log, ['/a', '/b']);
      expect(grabber.maxRunning, 1);

      // Drugi raz z pamięci, bez chwytacza i bez czekania.
      expect(frames.peek('a'), isNotNull);
      expect(
        await frames.load('a', source: () async => _source('/a')),
        isNotNull,
      );
      expect(grabber.log, hasLength(2));
    });

    test('prośba przerwana w kolejce nie otwiera pliku', () async {
      final grabber = _Grabber()..gate = Completer<void>();
      final frames = VideoFrames(_Cache(), grabber: grabber);
      var opened = 0;
      final first = frames.load('a', source: () async => _source('/a'));
      final request = VideoFrameRequest();
      final second = frames.load(
        'b',
        request: request,
        source: () async {
          opened++;
          return _source('/b');
        },
      );
      await pumpEventQueue();
      request.cancel();
      grabber.gate!.complete();
      await first;
      expect(await second, isNull);
      expect(opened, 0);
      expect(grabber.log, ['/a']);
    });

    test('plik podręczny konta: klatka z długością wraca z dysku', () async {
      final cache = _Cache();
      final released = <String>[];
      final grabber = _Grabber()..results['/a'] = _frame(50, seconds: 75);
      await VideoFrames(
        cache,
        grabber: grabber,
      ).load('a', source: () async => _source('/a', released: released));
      await pumpEventQueue();
      expect(cache.writes, ['video-frame:a']);
      expect(released, ['/a']);

      // Nowe konto w aplikacji (albo restart): z dysku, bez chwytacza.
      final again = _Grabber();
      final frame = await VideoFrames(
        cache,
        grabber: again,
      ).load('a', source: () async => _source('/a'));
      expect(frame!.duration, const Duration(seconds: 75));
      expect(frame.image, hasLength(50));
      expect(again.log, isEmpty);
    });

    test('bez zapisu (film szyfrowany): klatka tylko w pamięci', () async {
      final cache = _Cache();
      final frames = VideoFrames(cache, grabber: _Grabber());
      final frame = await frames.load(
        'tajny',
        persist: false,
        source: () async => _source('/tajny'),
      );
      await pumpEventQueue();
      expect(frame, isNotNull);
      expect(cache.writes, isEmpty);
      expect(await cache.read('video-frame:tajny'), isNull);
    });

    test('limit pamięci: najdawniej używane wypadają', () async {
      final frames = VideoFrames(
        _Cache(),
        maxMemoryBytes: 250,
        grabber: _Grabber(),
      );
      for (final key in ['a', 'b']) {
        await frames.load(key, source: () async => _source('/$key'));
      }
      frames.peek('a');
      await frames.load('c', source: () async => _source('/c'));
      expect(frames.memoryBytes, lessThanOrEqualTo(250));
      expect(frames.peek('b'), isNull);
      expect(frames.peek('a'), isNotNull);
      expect(frames.peek('c'), isNotNull);
    });

    test('bez klatki: zapamiętane, bez kolejnych prób', () async {
      final grabber = _Grabber()..results['/zly'] = null;
      final frames = VideoFrames(_Cache(), grabber: grabber);
      expect(
        await frames.load('zly', source: () async => _source('/zly')),
        isNull,
      );
      expect(frames.hasFailed('zly'), isTrue);
      expect(
        await frames.load('zly', source: () async => _source('/zly')),
        isNull,
      );
      expect(grabber.log, ['/zly']);
    });

    test('błąd chwilowy (limit czasu, sieć) nie jest pamiętany', () async {
      final grabber = _Grabber()..failing.add('/a');
      final frames = VideoFrames(_Cache(), grabber: grabber);
      expect(await frames.load('a', source: () async => _source('/a')), isNull);
      expect(frames.hasFailed('a'), isFalse);
      grabber.failing.clear();
      expect(
        await frames.load('a', source: () async => _source('/a')),
        isNotNull,
      );
      expect(grabber.log, ['/a', '/a']);
    });

    test('bez adresu (np. brak sieci) nie jest pamiętany', () async {
      final grabber = _Grabber();
      final frames = VideoFrames(_Cache(), grabber: grabber);
      expect(await frames.load('a', source: () async => null), isNull);
      expect(frames.hasFailed('a'), isFalse);
      expect(
        await frames.load('a', source: () async => _source('/a')),
        isNotNull,
      );
    });

    test('plik bez klatki: ponowna próba po czasie', () async {
      final grabber = _Grabber()..results['/zly'] = null;
      final frames = VideoFrames(
        _Cache(),
        grabber: grabber,
        retryFailedAfter: Duration.zero,
      );
      for (var i = 0; i < 2; i++) {
        await frames.load('zly', source: () async => _source('/zly'));
      }
      expect(grabber.log, ['/zly', '/zly']);
    });

    test('sama długość bez obrazu: pamiętana, bez zapisu na dysk', () async {
      final cache = _Cache();
      final grabber = _Grabber()
        ..results['/a'] = VideoFrame(
          image: Uint8List(0),
          duration: const Duration(seconds: 20),
        );
      final frames = VideoFrames(cache, grabber: grabber);
      final frame = await frames.load('a', source: () async => _source('/a'));
      await pumpEventQueue();
      expect(frame!.duration, const Duration(seconds: 20));
      expect(frame.image, isEmpty);
      expect(frames.hasFailed('a'), isFalse);
      expect(frames.peek('a'), same(frame));
      expect(cache.writes, isEmpty);
    });

    test('uszkodzona klatka w pamięci podręcznej powstaje od nowa', () async {
      final cache = _Cache();
      await cache.write(
        'video-frame:a',
        CachedMedia(
          Uint8List.fromList([1, 2, 3]),
          contentType: 'image/jpeg;duration-ms=5000',
        ),
      );
      final grabber = _Grabber();
      final frame = await VideoFrames(
        cache,
        grabber: grabber,
      ).load('a', source: () async => _source('/a'));
      expect(grabber.log, ['/a']);
      expect(frame!.image, hasLength(100));
    });

    test(
      'izolat, który nie odpowiadał, nie zostawia filmów bez klatki',
      () async {
        final log = <String>[];
        final engine = _Engine(log)..gate = Completer<void>();
        final isolated = IsolatedFrameGrabber(
          spawn: _inProcess(engine),
          timeout: const Duration(milliseconds: 100),
        );
        final frames = VideoFrames(_Cache(), grabber: isolated);
        expect(
          await frames.load('a', source: () async => _source('/a')),
          isNull,
        );
        expect(
          await frames.load('b', source: () async => _source('/b')),
          isNull,
        );
        engine.gate!.complete();
        await _until(() => !isolated.stuck);
        expect(
          await frames.load('b', source: () async => _source('/b')),
          isNotNull,
        );
      },
    );

    test('bez chwytacza (web) nic nie robi', () async {
      final frames = VideoFrames(_Cache());
      expect(await frames.load('a', source: () async => _source('/a')), isNull);
    });
  });

  group('SharedVideoPlayback', () {
    test(
      'jeden odtwarzacz dla kolejnych filmów, zwolnienie tylko zatrzymuje',
      () async {
        final log = <String>[];
        var created = 0;
        final shared = SharedVideoPlayback(
          () => _Reusable(log, 'p${created++}'),
        );

        final first = shared.lease();
        await first.open(Uri.parse('http://127.0.0.1:9/a.mp4'));
        expect(first.status.value.playing, isTrue);
        await first.dispose();

        final second = shared.lease();
        await second.open(Uri.parse('http://127.0.0.1:9/b.mp4'));
        await second.dispose();
        expect(created, 1);
        expect(log, ['p0 open /a.mp4', 'p0 stop', 'p0 open /b.mp4', 'p0 stop']);
      },
    );

    test('nowy widok odbiera odtwarzacz poprzedniemu', () async {
      final log = <String>[];
      final shared = SharedVideoPlayback(() => _Reusable(log, 'p'));
      final first = shared.lease();
      await first.open(Uri.parse('http://127.0.0.1:9/a.mp4'));
      final second = shared.lease();
      expect(first.status.value.playing, isFalse);

      await first.play();
      await first.dispose();
      // Zwolnienie starego widoku nie zatrzymuje filmu nowego.
      expect(log, ['p open /a.mp4']);
      await second.open(Uri.parse('http://127.0.0.1:9/b.mp4'));
      expect(log.last, 'p open /b.mp4');
    });

    test('prędkość poprzedniego filmu nie przechodzi na następny', () async {
      final log = <String>[];
      final shared = SharedVideoPlayback(() => _Reusable(log, 'p'));
      final first = shared.lease();
      await first.open(Uri.parse('http://127.0.0.1:9/a.mp4'));
      await first.setRate(2);
      await first.dispose();
      await shared.lease().open(Uri.parse('http://127.0.0.1:9/b.mp4'));
      expect(log.sublist(log.length - 2), ['p rate 1.0', 'p open /b.mp4']);
    });

    test(
      'odtwarzacz z błędem albo bez zatrzymania nie jest używany ponownie',
      () async {
        final log = <String>[];
        var created = 0;
        final shared = SharedVideoPlayback(
          () => _Reusable(log, 'p${created++}'),
        );
        final first = shared.lease();
        (shared.player! as _Playback).set(const PlaybackStatus(failed: true));
        await first.dispose();
        shared.lease();
        expect(created, 2);
        expect(log, ['p0 dispose']);

        final plain = SharedVideoPlayback(() => _Playback(log, 'zwykly'));
        await plain.lease().dispose();
        expect(log.last, 'zwykly dispose');
      },
    );

    test('po czasie bez widoku odtwarzacz zwolniony', () async {
      final log = <String>[];
      final shared = SharedVideoPlayback(
        () => _Reusable(log, 'p'),
        idle: const Duration(milliseconds: 100),
      );
      await shared.lease().dispose();
      expect(log, ['p stop']);
      await _until(() => log.length == 2);
      expect(log, ['p stop', 'p dispose']);
      expect(shared.player, isNull);
    });

    test('obraz widoku dopiero po wczytaniu jego pliku', () async {
      final log = <String>[];
      final shared = SharedVideoPlayback(() => _Reusable(log, 'p'));
      final lease = shared.lease();
      // Długość z poprzedniego filmu w odtwarzaczu nie pokazuje jego klatki.
      (shared.player! as _Playback).set(
        const PlaybackStatus(duration: Duration(seconds: 3)),
      );
      expect(lease.status.value.duration, Duration.zero);
      await lease.open(Uri.parse('http://127.0.0.1:9/a.mp4'));
      expect(lease.status.value.duration, const Duration(seconds: 5));
    });

    test('fabryka: wideo wspólne tylko z klatkami, dźwięk zawsze osobno', () {
      final log = <String>[];
      var created = 0;
      MediaPlayback create({required bool video}) =>
          _Reusable(log, '${video ? 'v' : 'a'}${created++}');
      final web = sharedVideoFactory(create, stills: false);
      expect(identical(web, create), isTrue);

      final factory = sharedVideoFactory(create, stills: true);
      factory(video: true);
      factory(video: true);
      factory(video: false);
      factory(video: false);
      expect(created, 3);
    });
  });

  group('chwytacz w izolacie', () {
    test(
      'klatki z izolatu chwytacza, po bezczynności izolat się zamyka',
      () async {
        final log = <String>[];
        final grabber = IsolatedFrameGrabber(
          spawn: _inProcess(_Engine(log)),
          idle: const Duration(milliseconds: 100),
        );
        final frame = await grabber.grab(
          Uri.parse('http://127.0.0.1:9/a.mp4'),
          const {},
        );
        expect(frame!.duration, const Duration(seconds: 3));
        expect(frame.image, hasLength(10));
        expect(
          await grabber.grab(Uri.parse('http://127.0.0.1:9/zly.mp4'), const {}),
          isNull,
        );
        await _until(() => log.contains('dispose'));
        expect(log, [
          'grab http://127.0.0.1:9/a.mp4',
          'grab http://127.0.0.1:9/zly.mp4',
          'dispose',
        ]);
      },
    );

    test('izolat nie odpowiada: zaślepki zamiast czekania, aż wróci', () async {
      final log = <String>[];
      final engine = _Engine(log)..gate = Completer<void>();
      final grabber = IsolatedFrameGrabber(
        spawn: _inProcess(engine),
        timeout: const Duration(milliseconds: 100),
      );
      await expectLater(
        grabber.grab(Uri.parse('http://127.0.0.1:9/a.mp4'), const {}),
        throwsA(isA<TimeoutException>()),
      );
      expect(grabber.stuck, isTrue);
      // Kolejne prośby nie trafiają do izolatu, który stoi.
      await expectLater(
        grabber.grab(Uri.parse('http://127.0.0.1:9/b.mp4'), const {}),
        throwsA(isA<TimeoutException>()),
      );
      expect(log, ['grab http://127.0.0.1:9/a.mp4']);

      engine.gate!.complete();
      await _until(() => !grabber.stuck);
      expect(
        await grabber.grab(Uri.parse('http://127.0.0.1:9/c.mp4'), const {}),
        isNotNull,
      );
    });

    test('opcje mpv: bez obrazu na ekranie, bez dźwięku i dekodowania sprzętowego, '
        'bez filtrów (libmpv na Androidzie nie ma filtrów FFmpeg)', () {
      const options = frameEngineOptions;
      expect(options['vid'], 'auto');
      expect(options['hwdec'], 'no');
      expect(options['ao'], 'null');
      expect(options['aid'], 'no');
      expect(options['cache'], 'no');
      expect(options.containsKey('vf'), isFalse);
    });

    test(
      'na Linuksie chwytacz w izolacie, gdzie indziej w izolacie głównym',
      () {
        expect(
          platformFrameGrabber(TargetPlatform.linux),
          isA<IsolatedFrameGrabber>(),
        );
        for (final platform in [
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        ]) {
          expect(platformFrameGrabber(platform), isA<LocalFrameGrabber>());
        }
        // `Player.screenshot` w media_kit 1.2.6 na Windows czyta poza przydziałem.
        expect(platformFrameGrabber(TargetPlatform.windows), isNull);
      },
    );

    test(
      'chwytacz w izolacie głównym: klatka, która nie przychodzi, kończy się '
      'błędem, a następna dostaje nowy odtwarzacz',
      () async {
        final log = <String>[];
        final engines = <_Engine>[];
        final grabber = LocalFrameGrabber(
          engine: () {
            final engine = _Engine(log);
            if (engines.isEmpty) engine.gate = Completer<void>();
            engines.add(engine);
            return engine;
          },
          timeout: const Duration(milliseconds: 100),
          idle: const Duration(milliseconds: 50),
        );
        await expectLater(
          grabber.grab(Uri.parse('http://127.0.0.1:9/a.mp4'), const {}),
          throwsA(isA<TimeoutException>()),
        );
        expect(
          await grabber.grab(Uri.parse('http://127.0.0.1:9/b.mp4'), const {}),
          isNotNull,
        );
        expect(engines, hasLength(2));
        await _until(() => log.where((e) => e == 'dispose').length == 2);
      },
    );

    test('izolat chwytacza ma nazwę w narzędziach', () async {
      final replies = ReceivePort();
      addTearDown(replies.close);
      final isolate = await spawnFrameIsolate(
        () => _Engine([]),
        replies.sendPort,
      );
      expect(isolate!.debugName, 'klatki filmów');
      isolate.kill(priority: Isolate.immediate);
    });
  });

  group('IsolatedPlayback', () {
    tearDown(IsolatedPlayback.resetStuckWorkers);

    test(
      'f37 6.2: limit liczy też odtwarzacze, które właśnie powstają',
      () async {
        // Izolaty, które jeszcze nie odpowiedziały (np. rdzeń szuka urządzeń dźwięku).
        Future<Isolate?> silent(
          PlaybackEngineFactory engine,
          SendPort replies, {
          required bool video,
        }) async => null;
        final starting = [
          for (var i = 0; i < IsolatedPlayback.maxStuckWorkers; i++)
            IsolatedPlayback(
              isVideo: false,
              engine: () => throw UnimplementedError(),
              readyTimeout: const Duration(minutes: 1),
              spawn: silent,
            ),
        ];
        expect(
          IsolatedPlayback.startingWorkers,
          IsolatedPlayback.maxStuckWorkers,
        );
        var spawned = false;
        final next = IsolatedPlayback(
          isVideo: false,
          engine: () => throw UnimplementedError(),
          spawn: (_, _, {required video}) async {
            spawned = true;
            return null;
          },
        );
        expect(next.status.value.failed, isTrue);
        expect(spawned, isFalse);
        for (final playback in [...starting, next]) {
          await playback.dispose();
        }
      },
    );
  });
}
