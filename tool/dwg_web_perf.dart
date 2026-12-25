// Pomiar odczytu DWG w przeglądarce (MED-23): czas wczytania w kawałkach, najdłuższa
// przerwa w wątku interfejsu, przerwanie, odczyt w jednym kroku dla porównania, a do tego
// porównanie z bliźniakiem DXF i odcisk rysunku (ten sam co natywnie w
// tool/dwg_dxf_compare.dart: sprawdza liczby 53-bitowe i operacje bitowe 32-bitowe
// w JavaScripcie).
//
//   flutter build web --release -t tool/dwg_web_perf.dart -o <katalog>
//   cp sample_AC1018.dwg sample_AC1018_ascii.dxf <katalog>/
//   serwer HTTP z <katalog>, adres: /?dwg=sample_AC1018.dwg&dxf=sample_AC1018_ascii.dxf
//
// Wynik w konsoli i w `window.dwgPerf` (tekst).
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_adapter.dart';
import 'package:flutchat/src/preview/drawing/dwg_preview.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../test/preview/drawing/drawing_compare.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response._(JSObject _) implements JSObject {
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<Uint8List> _get(String url) async {
  final response = await _fetch(url.toJS).toDart;
  return (await response.arrayBuffer().toDart).toDart.asUint8List();
}

/// Przerwy ponad 8 ms w ostatnim pomiarze (ms).
final _gaps = <int>[];

/// Czas [work] i najdłuższa przerwa między tyknięciami zegara co 1 ms (przeglądarka
/// i tak tyka co ~4 ms): tyle najdłużej wątek interfejsu był zajęty.
Future<(T, double, double)> _measure<T>(Future<T> Function() work) async {
  final watch = Stopwatch()..start();
  var last = 0;
  var longest = 0;
  _gaps.clear();
  final timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
    final now = watch.elapsedMicroseconds;
    if (now - last > longest) longest = now - last;
    if (now - last > 8000) _gaps.add((now - last) ~/ 1000);
    last = now;
  });
  final result = await work();
  final total = watch.elapsedMicroseconds;
  if (total - last > longest) longest = total - last;
  timer.cancel();
  return (result, total / 1000, longest / 1000);
}

String _ms(double v) => v.toStringAsFixed(1);

Future<String> _run(String dwgName, String? dxfName) async {
  final out = StringBuffer();
  final bytes = await _get(dwgName);
  out.writeln(
    '$dwgName: ${bytes.length} B, limit ${DwgReadLimits.web >> 20} MiB',
  );
  // Rozgrzewka.
  await DwgDrawingSource(bytes).load(DrawingPacer());
  Drawing? drawing;
  for (var round = 1; round <= 3; round++) {
    final (d, total, longest) = await _measure(
      () => DwgDrawingSource(bytes).load(DrawingPacer()),
    );
    drawing = d;
    out.writeln(
      'w kawałkach #$round: ${_ms(total)} ms, najdłuższa przerwa ${_ms(longest)} ms '
      '(przerwy ponad 8 ms: $_gaps)',
    );
  }
  final (_, once, onceLongest) = await _measure(
    () => buildDwgDrawing(bytes, maxDecompressedBytes: DwgReadLimits.web),
  );
  out.writeln(
    'jednym krokiem: ${_ms(once)} ms (przerwa ${_ms(onceLongest)} ms)',
  );
  // Przerwanie przy pierwszej przerwie odczytu: ile do wyjątku.
  final pacer = DrawingPacer();
  final load = DwgDrawingSource(bytes).load(pacer);
  await Future<void>.delayed(Duration.zero);
  final cancelWatch = Stopwatch()..start();
  pacer.cancelled = true;
  try {
    await load;
    out.writeln('przerwanie: wczytane przed przerwaniem');
  } on DrawingCancelled {
    out.writeln(
      'przerwanie: wyjątek po ${_ms(cancelWatch.elapsedMicroseconds / 1000)} ms',
    );
  }
  final a = drawing!;
  out
    ..writeln('pominięte: ${a.skipped}, urwany: ${a.truncated}')
    ..write('odcisk DWG:\n${fingerprint(a)}');
  if (dxfName != null) {
    final dxfBytes = await _get(dxfName);
    final (b, dxfTime, dxfLongest) = await _measure(
      () => DxfDrawingSource(dxfBytes).load(DrawingPacer()),
    );
    out
      ..writeln(
        'DXF w kawałkach: ${_ms(dxfTime)} ms, najdłuższa przerwa ${_ms(dxfLongest)} ms',
      )
      ..write(compareDrawings(a, b).report(examples: 0));
  }
  return out.toString();
}

void main() {
  runApp(
    const MaterialApp(
      // Bez animacji: przerwy w wątku to sama praca, nie rysowanie klatek.
      home: Scaffold(body: Center(child: Text('Pomiar…'))),
    ),
  );
  final query = Uri.base.queryParameters;
  unawaited(() async {
    String text;
    try {
      text = await _run(query['dwg'] ?? 'sample.dwg', query['dxf']);
    } on Object catch (e) {
      text = 'błąd: $e';
    }
    debugPrint(text);
    globalContext.setProperty('dwgPerf'.toJS, text.toJS);
  }());
}
