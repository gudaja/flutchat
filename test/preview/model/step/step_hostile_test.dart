// Pliki STEP uszkodzone i złośliwe (f57, MED-21): każdy kończy się komunikatem albo
// częścią modelu w limicie czasu, bez zawieszenia i bez wyjątku spoza czytnika.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'step_samples.dart';

const _limits = ModelLimits(
  maxTriangles: 200000,
  maxUnpacked: 1 << 20,
  step: StepLimits(
    maxEntities: 2000000,
    time: Duration(seconds: 5),
    maxRefinePoints: 200000,
  ),
);

/// Granica szczytowej pamięci procesu testów (RSS): odczyt złośliwego pliku nie może
/// zająć więcej, niezależnie od wyniku.
const _memory = 1536 << 20;

/// Wynik albo problem (czas mierzony, żeby limit czasu był widać w teście). Po każdym
/// odczycie sprawdza szczytową pamięć procesu.
(ModelReadResult?, ModelProblem?, Duration) _read(
  Uint8List bytes, {
  ModelLimits limits = _limits,
}) {
  final watch = Stopwatch()..start();
  try {
    final r = readModel(bytes, ModelFormat.step, limits);
    return (r, null, watch.elapsed);
  } on ModelReadException catch (e) {
    return (null, e.problem, watch.elapsed);
  } finally {
    // Pomiar (f57): najwięcej ok. 1 GB po pliku z milionem punktów B-spline.
    expect(ProcessInfo.maxRss, lessThan(_memory));
  }
}

const _timeout = Timeout(Duration(seconds: 60));

/// Okrąg (B-spline stopnia 1) z [n] punktów kontrolnych o promieniu 10.
List<List<double>> _ring(int n) => [
  for (var i = 0; i <= n; i++)
    [
      10 * math.cos(2 * math.pi * (i % n) / n),
      10 * math.sin(2 * math.pi * (i % n) / n),
      0,
    ],
];

void main() {
  test(
    'rejestr: .step, .stp i typy z serwera; .stpZ i STEP-XML bez podglądu',
    () {
      expect(modelFormatFor('step', null), ModelFormat.step);
      expect(modelFormatFor('stp', null), ModelFormat.step);
      expect(modelFormatFor('', 'model/step'), ModelFormat.step);
      expect(modelFormatFor('', 'application/step'), ModelFormat.step);
      expect(modelFormatFor('stpz', null), isNull);
      expect(modelFormatFor('stpx', null), isNull);
      expect(modelFormatFor('', 'model/step+zip'), isNull);
      expect(modelFormatFor('', 'model/step+xml'), isNull);
      // Inne formaty bez zmian.
      expect(modelFormatFor('stl', null), ModelFormat.stl);
      expect(modelFormatFor('3mf', null), ModelFormat.threeMf);
      expect(modelFormatFor('obj', null), ModelFormat.obj);
      expect(modelFormatFor('ply', null), ModelFormat.ply);
    },
  );

  test('model z bryłami: krawędzie brył, jednostka mm, ściany policzone', () {
    final (r, problem, _) = _read(brepShowcaseFile());
    expect(problem, isNull);
    expect(r!.unit, ModelUnit.millimeter);
    expect(r.faces, 13);
    expect(r.skippedFaces, 0);
    expect(r.interrupted, isFalse);
    expect(r.limited, isFalse);
    // Krawędzie z brył: pary wierzchołków, bez szwów (walec ma dwa okręgi, nie szew).
    expect(r.edges, isNotNull);
    expect(r.edges!.length.isEven, isTrue);
    expect(r.edges!.length, greaterThan(100));
    expect(r.mesh.faceColors, isNotNull);
  }, timeout: _timeout);

  test('plik obcięty w połowie: część albo komunikat, bez wyjątku', () {
    final full = brepShowcaseFile();
    for (final cut in [0.3, 0.5, 0.9]) {
      final (r, problem, _) = _read(
        Uint8List.sublistView(full, 0, (full.length * cut).round()),
      );
      expect(r != null || problem != null, isTrue);
    }
  }, timeout: _timeout);

  test('cykl odwołań w geometrii i w złożeniu', () {
    // Krzywa złożona, której odcinek wskazuje na nią samą.
    final w = StepWriter();
    w.context();
    final (_, problem1, _) = _read(
      brepSingleFaceFile((w) {
        final id = w.reserve();
        final seg = w.add('COMPOSITE_CURVE_SEGMENT(.CONTINUOUS.,.T.,#$id)');
        w.put(id, "COMPOSITE_CURVE('',(#$seg),.F.)");
        return id;
      }, [10, 0, 0]),
    );
    expect(problem1, ModelProblem.unsupportedGeometry);
    final (_, problem2, _) = _read(cycleFile());
    expect(problem2, ModelProblem.componentCycle);
  }, timeout: _timeout);

  test('milion encji: indeks w limicie; ponad limit encji komunikat', () {
    final b = StringBuffer()
      ..writeln('ISO-10303-21;')
      ..writeln('HEADER;')
      ..writeln("FILE_SCHEMA(('AUTOMOTIVE_DESIGN'));")
      ..writeln('ENDSEC;')
      ..writeln('DATA;');
    for (var i = 1; i <= 1000000; i++) {
      b.writeln("#$i=CARTESIAN_POINT('',(0.,0.,$i.));");
    }
    b
      ..writeln('ENDSEC;')
      ..writeln('END-ISO-10303-21;');
    final bytes = Uint8List.fromList(utf8.encode(b.toString()));
    final (_, problem, took) = _read(bytes);
    // Same punkty: nic do pokazania.
    expect(problem, ModelProblem.noSolids);
    expect(took, lessThan(const Duration(seconds: 30)));
    final (_, tooMany, _) = _read(
      bytes,
      limits: const ModelLimits(
        maxTriangles: 1000,
        maxUnpacked: 1,
        step: StepLimits(maxEntities: 100000),
      ),
    );
    expect(tooMany, ModelProblem.tooComplex);
  }, timeout: _timeout);

  test('B-spline stopnia 1000: ściana pominięta z komunikatem', () {
    final points = _ring(1001);
    final (_, problem, _) = _read(
      brepSingleFaceFile(
        (w) => bsplineCurve(w, 1000, points, [1001, 1001], [0, 1]),
        points.first,
      ),
    );
    expect(problem, ModelProblem.unsupportedGeometry);
  }, timeout: _timeout);

  test('B-spline z milionem punktów: ściana w limicie czasu', () {
    const n = 1000000;
    final points = _ring(n);
    final (r, problem, took) = _read(
      brepSingleFaceFile(
        (w) => bsplineCurve(
          w,
          1,
          points,
          [2, for (var i = 1; i < n; i++) 1, 2],
          [for (var i = 0; i <= n; i++) i.toDouble()],
        ),
        points.first,
      ),
    );
    expect(problem, isNull);
    expect(r!.mesh.triangleCount, greaterThan(0));
    expect(took, lessThan(const Duration(seconds: 30)));
  }, timeout: _timeout);

  test('węzły malejące, NaN i nieskończoność, promień zero', () {
    final points = _ring(4);
    final cases = <Uint8List>[
      // Węzły malejące.
      brepSingleFaceFile(
        (w) => bsplineCurve(w, 1, points, [2, 1, 1, 2], [0, 2, 1, 3]),
        points.first,
      ),
      // Wierzchołek w nieskończoności (liczba poza zakresem double).
      brepSingleFaceFile(
        (w) => w.add("CIRCLE('',#${w.placement([0, 0, 0])},10.)"),
        [1e400, 0, 0],
      ),
      // Okrąg o promieniu zero.
      brepSingleFaceFile(
        (w) => w.add("CIRCLE('',#${w.placement([0, 0, 0])},0.)"),
        [0, 0, 0],
      ),
      // Walec o promieniu zero jako powierzchnia ściany.
      brepSingleFaceFile(
        (w) => w.add("CIRCLE('',#${w.placement([0, 0, 0])},10.)"),
        [10, 0, 0],
        surface: (w) =>
            w.add("CYLINDRICAL_SURFACE('',#${w.placement([0, 0, 0])},0.)"),
      ),
    ];
    for (final bytes in cases) {
      final (r, problem, took) = _read(bytes);
      expect(r != null || problem != null, isTrue);
      if (r != null) {
        for (final x in r.mesh.positions) {
          expect(x.isFinite, isTrue);
        }
      }
      expect(took, lessThan(const Duration(seconds: 10)));
    }
  }, timeout: _timeout);

  for (final (from, to) in [
    ('0.', '1.E300'),
    ('1.E300', '0.'),
    ('0.', '1.E15'),
    ('-1.E15', '1.E15'),
  ]) {
    for (final kind in ['okrąg', 'łamana']) {
      test('krzywa przycięta parametrem $from do $to: $kind bez zapętlenia', () {
        final bytes = brepSingleFaceFile((w) {
          final base = kind == 'okrąg'
              ? w.add("CIRCLE('',#${w.placement([0, 0, 0])},10.)")
              : w.add(
                  "POLYLINE('',(${[for (final p in _ring(4)) '#${w.point(p[0], p[1], p[2])}'].join(',')}))",
                );
          final trimmed = w.add(
            "TRIMMED_CURVE('',#$base,(PARAMETER_VALUE($from)),"
            '(PARAMETER_VALUE($to)),.T.,.PARAMETER.)',
          );
          final segment = w.add(
            'COMPOSITE_CURVE_SEGMENT(.CONTINUOUS.,.T.,#$trimmed)',
          );
          return w.add("COMPOSITE_CURVE('',(#$segment),.F.)");
        }, _ring(4).first);
        final (r, problem, took) = _read(bytes);
        expect(r != null || problem != null, isTrue);
        expect(took, lessThan(const Duration(seconds: 5)));
      }, timeout: _timeout);
    }
  }

  test('złożenie zagnieżdżone 2^40 kopii: komunikat zamiast liczenia', () {
    final (_, problem, took) = _read(nestedAssemblyFile(40));
    expect(problem, ModelProblem.tooComplex);
    expect(took, lessThan(const Duration(seconds: 10)));
  }, timeout: _timeout);

  test('limit czasu: część modelu z uwagą', () {
    final (r, problem, _) = _read(
      brepShowcaseFile(),
      limits: const ModelLimits(
        maxTriangles: 200000,
        maxUnpacked: 1,
        step: StepLimits(time: Duration.zero),
      ),
    );
    expect(problem, isNull);
    expect(r!.interrupted, isTrue);
    expect(r.mesh.triangleCount, greaterThan(0));
  }, timeout: _timeout);

  test('limit trójkątów: część modelu z uwagą', () {
    final (r, problem, _) = _read(
      brepShowcaseFile(),
      limits: const ModelLimits(maxTriangles: 3000, maxUnpacked: 1),
    );
    expect(problem, isNull);
    expect(r!.limited, isTrue);
    expect(r.mesh.triangleCount, inInclusiveRange(1, 3000));
  }, timeout: _timeout);

  test('sam rysunek 2D (krzywe bez brył): komunikat', () {
    final w = StepWriter();
    final ctx = w.context();
    final c = w.add("CIRCLE('',#${w.placement([0, 0, 0])},5.)");
    final set = w.add("GEOMETRIC_CURVE_SET('',(#$c))");
    w.add(
      "GEOMETRICALLY_BOUNDED_WIREFRAME_SHAPE_REPRESENTATION('',(#$set),#$ctx)",
    );
    final (_, problem, _) = _read(w.bytes());
    expect(problem, ModelProblem.noSolids);
  }, timeout: _timeout);
}
