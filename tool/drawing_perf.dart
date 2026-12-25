// Pomiar płynności podglądu rysunku w wydaniu release (Linux):
//
//   flutter build linux --release -t tool/drawing_perf.dart
//   DRAWING_FILE=plik.dxf|plik.dwg [ROUNDS=2] build/linux/x64/release/bundle/flutchat
//
// Otwiera podgląd na całe okno, czeka na wczytanie (osobny wątek), potem w każdej klatce
// przesuwa rysunek (4 s), powiększa i pomniejsza względem punktu (4 s), stoi (3 s) i
// zamyka podgląd. Wypisuje czasy klatek (budowanie i rasteryzacja z FrameTiming), liczbę
// klatek w spoczynku i pamięć procesu (VmRSS) przed wczytaniem, po nim i po zamknięciu.
// Plików próbnych dostarcza tool/gen_drawing_samples.py.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/preview/drawing/drawing_painter.dart';
import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_preview.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

int _rssKb() {
  final status = File('/proc/self/status').readAsStringSync();
  final line = status.split('\n').firstWhere((l) => l.startsWith('VmRSS:'));
  return int.parse(line.replaceAll(RegExp('[^0-9]'), ''));
}

void _log(String text) => stdout.writeln('[perf] $text');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final path = Platform.environment['DRAWING_FILE'];
  if (path == null) {
    _log('brak DRAWING_FILE');
    exit(2);
  }
  final bytes = File(path).readAsBytesSync();
  _log('plik ${bytes.length} B, RSS przed ${_rssKb()} kB');
  final show = ValueNotifier(true);
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(RcThemes.light()),
      locale: const Locale('pl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: show,
          builder: (context, value, _) => value
              ? path.toLowerCase().endsWith('.dwg')
                    ? DwgPreview(bytes: bytes, fileName: 'pomiar.dwg')
                    : DrawingPreview.dxf(bytes: bytes, fileName: 'pomiar.dxf')
              : const SizedBox(),
        ),
      ),
    ),
  );
  // Dwie rundy: pamięć po drugim zamknięciu pokazuje, czy zwolnione tekstury wracają do
  // puli (bez przyrostu), czy przeciekają.
  for (
    var round = 1;
    round <= int.parse(Platform.environment['ROUNDS'] ?? '2');
    round++
  ) {
    show.value = true;
    final load = Stopwatch()..start();
    DrawingView? view;
    while (view == null) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      view = _findView();
      if (load.elapsed > const Duration(minutes: 2)) {
        _log('rysunek się nie wczytał');
        exit(1);
      }
    }
    _log(
      'runda $round: wczytany w ${load.elapsedMilliseconds} ms, RSS ${_rssKb()} kB',
    );
    // Pierwsze obrazy kafelków.
    await Future<void>.delayed(const Duration(seconds: 2));

    final timings = <FrameTiming>[];
    void collect(List<FrameTiming> list) => timings.addAll(list);

    Future<void> phase(
      String name,
      Duration length,
      void Function(DrawingView view, double t) step,
    ) async {
      timings.clear();
      final watch = Stopwatch()..start();
      final done = Completer<void>();
      void frame(Duration _) {
        final t = watch.elapsedMicroseconds / length.inMicroseconds;
        if (t >= 1) {
          done.complete();
          return;
        }
        step(view!, t);
        SchedulerBinding.instance.scheduleFrameCallback(frame);
      }

      SchedulerBinding.instance.addTimingsCallback(collect);
      SchedulerBinding.instance.scheduleFrameCallback(frame);
      await done.future;
      // Ostatnie czasy przychodzą paczką po klatce.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      SchedulerBinding.instance.removeTimingsCallback(collect);
      _report(name, timings, watch.elapsed);
    }

    final size = view.size;
    await phase('przesuwanie', const Duration(seconds: 4), (v, t) {
      v.pan(
        Offset(math.cos(t * math.pi * 4) * 12, math.sin(t * math.pi * 4) * 9),
      );
    });
    view.fit();
    final focus = Offset(size.width * 0.37, size.height * 0.61);
    await phase('powiększanie', const Duration(seconds: 4), (v, t) {
      // Do ×64 i z powrotem, względem stałego punktu.
      v.zoomAt(focus, math.pow(64, t < 0.5 ? 1 / 60 : -1 / 60).toDouble());
    });
    await phase('przesuwanie po powiększeniu', const Duration(seconds: 2), (
      v,
      t,
    ) {
      if (t < 0.02) v.zoomAt(focus, 20);
      v.pan(const Offset(-6, 3));
    });

    // Spoczynek: żadnych klatek.
    // Najpierw dokończenie tekstur w dokładnej skali, potem dwa okna po 3 s.
    var idleFrames = 0;
    void count(List<FrameTiming> list) => idleFrames += list.length;
    SchedulerBinding.instance.addTimingsCallback(count);
    for (final window in ['0–3 s', '3–6 s']) {
      idleFrames = 0;
      await Future<void>.delayed(const Duration(seconds: 3));
      _log('spoczynek $window: $idleFrames klatek');
    }
    SchedulerBinding.instance.removeTimingsCallback(count);

    _log('RSS z rysunkiem ${_rssKb()} kB');
    show.value = false;
    await Future<void>.delayed(const Duration(seconds: 3));
    _log('runda $round: RSS po zamknięciu ${_rssKb()} kB');
  }
  exit(0);
}

DrawingView? _findView() {
  DrawingView? found;
  void visit(Element e) {
    final widget = e.widget;
    if (widget is CustomPaint && widget.painter is DrawingPainter) {
      found = (widget.painter! as DrawingPainter).view;
      return;
    }
    e.visitChildElements(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildElements(visit);
  return found;
}

void _report(String name, List<FrameTiming> list, Duration length) {
  if (list.isEmpty) {
    _log('$name: brak klatek');
    return;
  }
  List<double> ms(Duration Function(FrameTiming) f) =>
      list.map((t) => f(t).inMicroseconds / 1000).toList()..sort();
  String stats(List<double> v) {
    double at(double p) => v[math.min(v.length - 1, (v.length * p).floor())];
    return 'p50 ${at(0.5).toStringAsFixed(1)}, p90 ${at(0.9).toStringAsFixed(1)}, '
        'p99 ${at(0.99).toStringAsFixed(1)}, maks ${v.last.toStringAsFixed(1)} ms';
  }

  final build = ms((t) => t.buildDuration);
  final raster = ms((t) => t.rasterDuration);
  final total = ms((t) => t.totalSpan);
  final slow = list.where(
    (t) => t.totalSpan > const Duration(microseconds: 16667),
  );
  final fps = list.length / (length.inMicroseconds / 1e6);
  _log(
    '$name: ${list.length} klatek (${fps.toStringAsFixed(0)}/s), '
    'budowanie ${stats(build)}, rasteryzacja ${stats(raster)}, '
    'całość ${stats(total)}, ponad 16,7 ms: ${slow.length}',
  );
}
