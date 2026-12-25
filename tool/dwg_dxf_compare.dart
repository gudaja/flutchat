// Porównanie rysunku DWG z jego bliźniakiem DXF po zbudowaniu tym samym rysownikiem
// (MED-23): warstwy, przestrzenie, liczby elementów, granice i geometria z tolerancją
// 1e-6 rozmiaru przestrzeni, plus czasy odczytu i budowania.
//
//   dart run tool/dwg_dxf_compare.dart rysunek.dwg rysunek.dxf [...]
//
// Pary plików podaje się po kolei. Próbki ACadSharp (sample_AC10xx.dwg
// i sample_AC10xx_ascii.dxf) są w repozytorium ACadSharp i bibliotece cad_drawing_reader.
import 'dart:io';

import 'package:cad_drawing_reader/cad_drawing_reader.dart';
import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/dwg_adapter.dart';

import '../test/preview/drawing/drawing_compare.dart';

Future<void> main(List<String> args) async {
  if (args.length.isOdd || args.isEmpty) {
    stderr.writeln(
      'użycie: dwg_dxf_compare.dart a.dwg a.dxf [b.dwg b.dxf ...]',
    );
    exit(2);
  }
  for (var i = 0; i < args.length; i += 2) {
    final dwgBytes = File(args[i]).readAsBytesSync();
    final dxfBytes = File(args[i + 1]).readAsBytesSync();
    // Rozgrzewka, potem pomiar (średnia z kilku przebiegów).
    const rounds = 5;
    await buildDwgDrawing(dwgBytes);
    await buildDrawing(dxfBytes);
    final read = Stopwatch(), build = Stopwatch(), dxf = Stopwatch();
    for (var r = 0; r < rounds; r++) {
      read.start();
      final d = readDwgSync(dwgBytes);
      read.stop();
      build.start();
      await drawingFromDwg(d);
      build.stop();
      dxf.start();
      await buildDrawing(dxfBytes);
      dxf.stop();
    }
    final a = await buildDwgDrawing(dwgBytes);
    final b = await buildDrawing(dxfBytes);
    final c = compareDrawings(a, b);
    stdout
      ..writeln(
        '== ${args[i].split('/').last} ↔ ${args[i + 1].split('/').last}',
      )
      ..writeln(
        'DWG: odczyt ${(read.elapsedMicroseconds / rounds / 1000).toStringAsFixed(1)} ms, '
        'budowa ${(build.elapsedMicroseconds / rounds / 1000).toStringAsFixed(1)} ms; '
        'DXF: ${(dxf.elapsedMicroseconds / rounds / 1000).toStringAsFixed(1)} ms',
      )
      ..writeln('pominięte DWG: ${a.skipped}')
      ..writeln('pominięte DXF: ${b.skipped}')
      ..writeln('uproszczone DWG: ${a.approximated}, DXF: ${b.approximated}')
      ..writeln('urwany DWG: ${a.truncated}, DXF: ${b.truncated}')
      ..write('odcisk DWG:\n${fingerprint(a)}')
      ..write(
        c.report(
          examples: int.tryParse(Platform.environment['EXAMPLES'] ?? '') ?? 12,
        ),
      );
  }
}
