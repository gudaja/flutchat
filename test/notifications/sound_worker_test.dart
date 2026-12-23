import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/notifications/sound_worker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Jak libmpv z rdzeniem utkniętym w PipeWire: wywołanie blokuje wątek, a nie zwraca Future.
SoundEngine _blockingEngine() => _BlockingEngine();

class _BlockingEngine implements SoundEngine {
  @override
  Future<void> play(String url, double volume) async {
    sleep(const Duration(seconds: 2));
  }
}

class _RecordingEngine implements SoundEngine {
  final calls = <(String, double)>[];
  final pending = <Completer<void>>[];
  int active = 0;
  int maxActive = 0;

  @override
  Future<void> play(String url, double volume) async {
    calls.add((url, volume));
    active++;
    if (active > maxActive) maxActive = active;
    final done = Completer<void>();
    pending.add(done);
    await done.future;
    active--;
  }
}

Future<void> _until(bool Function() condition, {Duration? timeout}) async {
  final end = DateTime.now().add(timeout ?? const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('warunek niespełniony w czasie');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  test('odtwarzacz zablokowany w wywołaniu natywnym nie zatrzymuje izolatu głównego', () async {
    final worker = SoundWorker(
      _blockingEngine,
      isolated: true,
      fallback: () {},
    );
    addTearDown(worker.dispose);
    final clock = Stopwatch()..start();
    var ticks = 0;
    final timer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => ticks++,
    );
    addTearDown(timer.cancel);

    worker.play('http://serwer/sounds/chime.mp3', 0.5);
    expect(worker.busy, isTrue);
    await _until(() => !worker.busy);

    // Odtwarzacz naprawdę stał 2 s (w izolacie dźwięków), a pętla zdarzeń tego izolatu
    // w tym czasie działała.
    expect(clock.elapsed, greaterThanOrEqualTo(const Duration(seconds: 2)));
    expect(ticks, greaterThan(20));
    expect(worker.stuck, isFalse);
  });

  test(
    'dźwięki po kolei: bez przeplotu, z czekających gra tylko najnowszy',
    () async {
      final engine = _RecordingEngine();
      final worker = SoundWorker(
        () => engine,
        isolated: false,
        fallback: () {},
      );

      worker
        ..play('a', 0.1)
        ..play('b', 0.2)
        ..play('c', 0.3);
      await pumpEventQueue();
      expect(engine.calls, [('a', 0.1)]);

      engine.pending.last.complete();
      await pumpEventQueue();
      expect(engine.calls, [('a', 0.1), ('c', 0.3)]);
      engine.pending.last.complete();
      await pumpEventQueue();

      expect(engine.maxActive, 1);
      expect(worker.busy, isFalse);
    },
  );

  test('odtwarzacz, który nie odpowiada, oddaje dźwięki systemowi', () async {
    final engine = _RecordingEngine();
    var fallbacks = 0;
    final worker = SoundWorker(
      () => engine,
      isolated: false,
      fallback: () => fallbacks++,
      stuckAfter: const Duration(milliseconds: 100),
    );

    worker.play('a', 1);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    worker.play('b', 1);
    expect(fallbacks, 0);
    expect(worker.stuck, isFalse);

    await Future<void>.delayed(const Duration(milliseconds: 150));
    worker.play('c', 1);
    expect(worker.stuck, isTrue);
    expect(fallbacks, 1);
    expect(engine.calls, [('a', 1.0)]);
  });

  test(
    'odtwarzacz, który odpowiada, nie przechodzi na dźwięk systemu',
    () async {
      final engine = _RecordingEngine();
      var fallbacks = 0;
      final worker = SoundWorker(
        () => engine,
        isolated: false,
        fallback: () => fallbacks++,
        stuckAfter: const Duration(milliseconds: 100),
      );

      for (var i = 0; i < 3; i++) {
        worker.play('$i', 1);
        await pumpEventQueue();
        engine.pending.last.complete();
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      expect(fallbacks, 0);
      expect(engine.calls, hasLength(3));
    },
  );
}
