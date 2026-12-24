import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_text.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/dxf_writer.dart';
import 'samples.dart';

/// Wszystkie liczby wyniku są skończone, ramki uporządkowane.
void expectSane(Drawing d) {
  for (final s in d.spaces) {
    expect(s.originX.isFinite && s.originY.isFinite, isTrue);
    for (final t in s.tiles) {
      expect(t.ox.isFinite && t.oy.isFinite, isTrue);
      expect(t.bounds.every((v) => v.isFinite), isTrue);
      expect(t.bounds[0] <= t.bounds[2] && t.bounds[1] <= t.bounds[3], isTrue);
      for (final b in t.lines) {
        expect(b.segments.every((v) => v.isFinite), isTrue);
      }
      for (final c in t.curves) {
        expect(c.curve.points.every((v) => v.isFinite), isTrue);
        expect(c.curve.knots.every((v) => v.isFinite), isTrue);
      }
      for (final f in t.fills) {
        expect(f.points.every((v) => v.isFinite), isTrue);
      }
      for (final x in t.texts) {
        expect(x.matrix.every((v) => v.isFinite), isTrue);
      }
    }
  }
}

/// Wczytuje albo kończy się [DxfFormatError]; nic innego nie wolno.
Future<Drawing?> tryLoad(
  Uint8List bytes, {
  DrawingLimits limits = const DrawingLimits(),
}) async {
  try {
    final d = await buildDrawing(bytes, limits: limits);
    expectSane(d);
    return d;
  } on DxfFormatError {
    return null;
  }
}

Future<Drawing> timed(
  DxfWriter w, {
  Duration max = const Duration(seconds: 10),
  DrawingLimits? limits,
}) async {
  final watch = Stopwatch()..start();
  final d = await buildDrawing(
    w.text(encoding: utf8),
    limits: limits ?? const DrawingLimits(),
  );
  expect(
    watch.elapsed,
    lessThan(max),
    reason: 'wczytywanie trwało ${watch.elapsed}',
  );
  expectSane(d);
  return d;
}

void main() {
  group('uszkodzone pliki', () {
    test('ucięty w każdym miejscu: wczytuje początek i mówi o tym', () async {
      for (final binary in [false, true]) {
        final full = binary ? samplePlate().binary() : samplePlate().text();
        final step = math.max(1, full.length ~/ 400);
        var truncatedSeen = 0;
        for (var cut = 0; cut < full.length; cut += step) {
          final d = await tryLoad(Uint8List.sublistView(full, 0, cut));
          if (d != null && d.truncated) truncatedSeen++;
          if (d != null) {
            expect(
              d.truncated,
              isTrue,
              reason: 'ucięty na $cut z ${full.length} (binarny: $binary)',
            );
          }
        }
        expect(truncatedSeen, greaterThan(300), reason: 'binarny: $binary');
      }
    });

    test('losowe bajty i losowe zmiany w poprawnym pliku', () async {
      final random = math.Random(50);
      for (var i = 0; i < 200; i++) {
        final bytes = Uint8List.fromList(
          List.generate(random.nextInt(4000), (_) => random.nextInt(256)),
        );
        await tryLoad(bytes);
      }
      final text = samplePlate().text(encoding: utf8);
      final binary = samplePlate().binary(encoding: utf8);
      for (final base in [text, binary]) {
        for (var i = 0; i < 150; i++) {
          final bytes = Uint8List.fromList(base);
          final changes = 1 + random.nextInt(20);
          for (var k = 0; k < changes; k++) {
            bytes[random.nextInt(bytes.length)] = random.nextInt(256);
          }
          await tryLoad(bytes);
        }
      }
    });

    test(
      'losowo podmienione wartości liczbowe: NaN, nieskończoność, 1e300, -0',
      () async {
        final random = math.Random(7);
        final lines = utf8
            .decode(samplePlate().text(encoding: utf8))
            .split('\r\n');
        const bad = [
          'nan',
          'inf',
          '-inf',
          '1e300',
          '-1e300',
          '1e-320',
          '-0',
          '99999999999999999999',
          '',
        ];
        for (var i = 0; i < 150; i++) {
          final copy = [...lines];
          for (var k = 0; k < 10; k++) {
            final at = random.nextInt(copy.length ~/ 2) * 2 + 1;
            copy[at] = bad[random.nextInt(bad.length)];
          }
          await tryLoad(Uint8List.fromList(utf8.encode(copy.join('\r\n'))));
        }
      },
    );

    test(
      'NaN i 1e300 we współrzędnych: element pominięty jako błędny',
      () async {
        final w = DxfWriter()
          ..entity(dxfLine(0, 0, 10, 10))
          ..entity(dxfLine(double.nan, 0, 1, 1))
          ..entity(dxfCircle(1e300, 0, 5))
          ..entity(dxfCircle(0, 0, double.infinity))
          ..entity([...dxfInsert('B', 0, 0, scale: 1e300)])
          ..block('B', dxfLine(0, 0, 1, 1));
        final d = await timed(w);
        expect(d.skipped[DrawingSkip.invalid], greaterThanOrEqualTo(4));
        final s = d.spaces.first;
        expect(s.width, closeTo(10, 1e-9));
      },
    );

    test('nie DXF: błąd formatu', () async {
      await expectLater(
        buildDrawing(Uint8List.fromList(utf8.encode('to nie jest rysunek'))),
        throwsA(isA<DxfFormatError>()),
      );
      await expectLater(
        buildDrawing(Uint8List(0)),
        throwsA(isA<DxfFormatError>()),
      );
    });
  });

  group('bloki', () {
    test('blok wstawiający sam siebie', () async {
      final w = DxfWriter()
        ..block('A', [...dxfLine(0, 0, 1, 0), ...dxfInsert('A', 1, 1)])
        ..entity(dxfInsert('A', 0, 0));
      final d = await timed(w);
      expect(d.skipped[DrawingSkip.selfInsert], 1);
      expect(d.spaces.first.tiles.single.lines.single.segments, hasLength(4));
    });

    test('bloki wstawiające się nawzajem', () async {
      final w = DxfWriter()
        ..block('A', [...dxfLine(0, 0, 1, 0), ...dxfInsert('B', 0, 1)])
        ..block('B', [...dxfLine(0, 0, 1, 0), ...dxfInsert('A', 0, 1)])
        ..entity(dxfInsert('A', 0, 0));
      final d = await timed(w);
      expect(d.skipped[DrawingSkip.selfInsert], 1);
    });

    test(
      'zagnieżdżenie wykładnicze (10^20 wstawień) kończy się limitem',
      () async {
        final w = DxfWriter()
          ..block('B0', [
            for (var i = 0; i < 10; i++)
              ...dxfLine(i.toDouble(), 0, i.toDouble(), 1),
          ]);
        for (var level = 1; level <= 20; level++) {
          w.block(
            'B$level',
            dxfInsert('B${level - 1}', 0, 0, columns: 10, columnSpacing: 0.5),
          );
        }
        w.entity(dxfInsert('B20', 0, 0));
        final d = await timed(w);
        expect(d.limited, isTrue);
        expect(d.skipped[DrawingSkip.limit], greaterThan(0));
      },
    );

    test('ogromny szyk MINSERT', () async {
      final w = DxfWriter()
        ..block('K', dxfLine(0, 0, 1, 0))
        ..entity(
          dxfInsert(
            'K',
            0,
            0,
            columns: 30000,
            rows: 30000,
            columnSpacing: 2,
            rowSpacing: 2,
          ),
        );
      final d = await timed(w);
      expect(d.limited, isTrue);
    });

    test('wąski, regularny szyk dzieli się na kafelki szybko', () async {
      // Łamane i krzywe to dwa posortowane ciągi jeden za drugim: środkowa oś wyboru
      // mediany degenerowała tu do czasu kwadratowego (dziesiątki sekund).
      final w = DxfWriter()
        ..block('S', [...dxfCircle(0, 0, 4), ...dxfLine(-5, 0, 5, 0)])
        ..entity(dxfInsert('S', 70, 12, columns: 300000, columnSpacing: 30));
      final d = await timed(w, max: const Duration(seconds: 8));
      expect(d.spaces.first.tiles.length, greaterThan(100));
    });

    test('głębokość ponad 64 poziomy', () async {
      final w = DxfWriter()..block('L0', dxfLine(0, 0, 1, 0));
      for (var i = 1; i <= 80; i++) {
        w.block('L$i', dxfInsert('L${i - 1}', 0, 0));
      }
      w.entity(dxfInsert('L80', 0, 0));
      final d = await timed(w);
      expect(d.skipped[DrawingSkip.depth], 1);
    });

    test('brakujący blok i zewnętrzne odniesienie', () async {
      final w = DxfWriter()
        ..block('XR', [], flags: 4)
        ..entity(dxfInsert('NIEMA', 0, 0))
        ..entity(dxfInsert('XR', 0, 0))
        ..entity(dxfLine(0, 0, 1, 1));
      final d = await timed(w);
      expect(d.skipped[DrawingSkip.missingBlock], 1);
      expect(d.skipped[DrawingSkip.xref], 1);
    });
  });

  group('limity', () {
    test('splajn z milionem węzłów: pominięty od razu', () async {
      const n = 1000000;
      final tags = <(int, Object)>[
        (0, 'SPLINE'), (8, '0'), (70, 8), (71, 3), (72, n + 4), (73, n), //
        for (var i = 0; i < n + 4; i++)
          (40, math.max(0, math.min(n - 3, i - 3)).toDouble()),
        for (var i = 0; i < n; i++) ...[
          (10, i.toDouble()),
          (20, (i % 7).toDouble()),
          (30, 0.0),
        ],
      ];
      final w = DxfWriter()
        ..entity(tags)
        ..entity(dxfLine(0, 0, 1, 1));
      final d = await timed(w, max: const Duration(seconds: 20));
      expect(d.skipped[DrawingSkip.splineTooLarge], 1);
    });

    test('limit wierzchołków: reszta pominięta, rysunek oznaczony', () async {
      final w = DxfWriter();
      for (var i = 0; i < 2000; i++) {
        w.entity(dxfLine(i.toDouble(), 0, i.toDouble(), 1));
      }
      final d = await timed(w, limits: const DrawingLimits(maxVertices: 1000));
      expect(d.limited, isTrue);
      expect(d.skipped[DrawingSkip.limit], 1500);
      expect(d.spaces.first.tiles.fold<int>(0, (a, t) => a + t.vertices), 1000);
    });

    test('kreskowanie z gęstym wzorem nie przekracza limitu linii', () async {
      final w = DxfWriter()
        ..entity([
          (0, 'HATCH'), (8, '0'), (2, 'G'), (70, 0), (91, 1), //
          (92, 2), (72, 0), (73, 1), (93, 4),
          (10, 0.0),
          (20, 0.0),
          (10, 1e6),
          (20, 0.0),
          (10, 1e6),
          (20, 1e6),
          (10, 0.0),
          (20, 1e6),
          (97, 0),
          (75, 0), (76, 1), (52, 0.0), (41, 1.0), (77, 0), (78, 2),
          (53, 0.0),
          (43, 0.0),
          (44, 0.0),
          (45, 0.0),
          (46, 1.0),
          (79, 2),
          (49, 0.5),
          (49, -0.5),
          (53, 90.0), (43, 0.0), (44, 0.0), (45, 0.0), (46, 1.0), (79, 0),
        ]);
      final d = await timed(w);
      expect(d.approximated[DrawingApprox.patternOutline], 1);
    });

    test('kreskowanie z tysiącami pełnych łuków: obrys liczony tylko do limitu', () async {
      // Każdy pełny okrąg to kilkadziesiąt punktów obrysu; wcześniej powstawały
      // wszystkie (setki tysięcy krawędzi: gigabajty), zanim limit je odrzucił.
      const arcs = 200000;
      final w = DxfWriter()
        ..entity([
          (0, 'HATCH'), (8, '0'), (2, 'SOLID'), (70, 1), (91, 1), //
          (92, 1), (93, arcs),
          for (var i = 0; i < arcs; i++) ...[
            (72, 2), (10, (i % 7).toDouble()), (20, 0.0), (40, 1000.0), //
            (50, 0.0), (51, 360.0), (73, 1),
          ],
          (97, 0), (75, 0), (76, 1), (98, 0),
        ])
        ..entity(dxfLine(0, 0, 1, 1));
      final d = await timed(
        w,
        max: const Duration(seconds: 3),
        limits: const DrawingLimits(maxVertices: 1000),
      );
      expect(d.limited, isTrue);
      // Kreskowanie i linia po nim.
      expect(d.skipped[DrawingSkip.limit], 2);
    });

    test(
      'kreskowanie wzorem: zygzak przez tysiące linii wzoru to obrys',
      () async {
        // 4000 krawędzi przecina po 10 000 linii wzoru: 40 mln wpisów, zanim policzono,
        // że odcinków jest ponad limit.
        const n = 4000;
        final w = DxfWriter()
          ..entity([
            (0, 'HATCH'), (8, '0'), (2, 'ANSI31'), (70, 0), (91, 1), //
            (92, 2), (72, 0), (73, 1), (93, n),
            for (var i = 0; i < n; i++) ...[
              (10, (i % 2) * 1000.0),
              (20, i * 1000.0 / n),
            ],
            (97, 0), (75, 0), (76, 1), (52, 0.0), (41, 1.0), (77, 0), (78, 1),
            (53, 90.0), (43, 0.0), (44, 0.0), (45, -0.1), (46, 0.0), (79, 0),
            (98, 0),
          ]);
        final d = await timed(w, max: const Duration(seconds: 3));
        expect(d.approximated[DrawingApprox.patternOutline], 1);
      },
    );

    test('tysiące napisów z kodami %%nnn: czas liniowy', () async {
      final w = DxfWriter();
      for (var i = 0; i < 1000; i++) {
        w.entity(dxfTextEntity('%%1' * 3333, 0, i.toDouble(), 1));
      }
      await timed(w, max: const Duration(seconds: 3));
      expect(parseTextValue('%%0659%%1x%%').single.text, 'A9\u0001x%%');
    });

    test('bardzo długi tekst jest skracany', () async {
      final w = DxfWriter()..entity(dxfTextEntity('x' * 100000, 0, 0, 1));
      final d = await timed(w);
      final text = d.spaces.first.tiles.single.texts.single;
      expect(text.plain.length, lessThanOrEqualTo(10001));
    });

    test('przerwanie wczytywania przez zamknięcie', () async {
      final w = DxfWriter();
      for (var i = 0; i < 50000; i++) {
        w.entity(dxfLine(i.toDouble(), 0, i.toDouble(), 1));
      }
      final pacer = DrawingPacer(slice: Duration.zero)..cancelled = true;
      await expectLater(
        buildDrawing(w.text(), pacer: pacer),
        throwsA(isA<DrawingCancelled>()),
      );
    });
  });

  group('współrzędne', () {
    test('rysunek daleko od zera z elementem przy zerze: szczegóły zostają', () async {
      // Mapa 2 km w układzie PL-2000 i zabłąkana linia w (0, 0). Punkty kafelka są w
      // float32: jeden kafelek na oba miejsca to dokładność pół metra, odcinki
      // 0,25 m stawały się punktami.
      for (final (x0, y0, step) in [(5.5e6, 7.5e6, 40.0), (1e8, 1e8, 0.5)]) {
        final w = DxfWriter();
        for (var i = 0; i < 50; i++) {
          final x = x0 + i * step;
          w.entity(dxfLine(x, y0, x + 0.25, y0 + 0.25));
        }
        w.entity(dxfLine(0, 0, 1, 1));
        final d = await timed(w);
        final lengths = <double>[];
        for (final t in d.spaces.first.tiles) {
          for (final b in t.lines) {
            final s = b.segments;
            for (var i = 0; i + 3 < s.length; i += 4) {
              lengths.add(
                math.sqrt(
                  math.pow(s[i + 2] - s[i], 2) +
                      math.pow(s[i + 3] - s[i + 1], 2),
                ),
              );
            }
          }
        }
        expect(lengths, hasLength(51));
        expect(
          lengths.where((l) => (l - 0.25 * math.sqrt2).abs() < 1e-3),
          hasLength(50),
          reason: 'początek $x0, $y0',
        );
      }
    });

    test('zwykły rysunek: tyle kafelków co przedtem', () async {
      final w = DxfWriter();
      for (var i = 0; i < 3000; i++) {
        w.entity(dxfLine(i % 100.0, i / 100, i % 100 + 0.5, i / 100 + 0.5));
      }
      final d = await timed(w);
      expect(d.spaces.first.tiles, hasLength(2));
    });
  });
}
