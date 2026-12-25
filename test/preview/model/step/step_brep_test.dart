// Geometria i siatkowanie brył B-rep (f57, MED-21): przypadki z błędów znalezionych na
// modelach KiCad, odtworzone na własnych małych plikach.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/step/step_brep.dart';
import 'package:flutchat/src/preview/model/step/step_geometry.dart';
import 'package:flutchat/src/preview/model/step/step_reader.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';
import 'package:flutchat/src/preview/model/step/step_triangulate.dart';
import 'package:flutter_test/flutter_test.dart';

import 'step_samples.dart';

(ModelMesh, StepInfo) _read(Uint8List bytes, {double chord = 1e-4}) {
  final out = MeshBuilder(maxTriangles: 1 << 22);
  final info = StepInfo();
  for (final _ in readStep(bytes, out, info, relativeChord: chord)) {}
  return (out.build(), info);
}

double _volume(ModelMesh m) {
  final p = m.positions, idx = m.indices;
  var v = 0.0;
  for (var t = 0; t < idx.length; t += 3) {
    final a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
    v +=
        p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) +
        p[a + 1] * (p[b + 2] * p[c] - p[b] * p[c + 2]) +
        p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c]);
  }
  return v / 6;
}

double _area(ModelMesh m) {
  final p = m.positions, idx = m.indices;
  var a = 0.0;
  for (var t = 0; t < idx.length; t += 3) {
    final i = idx[t] * 3, j = idx[t + 1] * 3, k = idx[t + 2] * 3;
    final bx = p[j] - p[i], by = p[j + 1] - p[i + 1], bz = p[j + 2] - p[i + 2];
    final cx = p[k] - p[i], cy = p[k + 1] - p[i + 1], cz = p[k + 2] - p[i + 2];
    final nx = by * cz - bz * cy,
        ny = bz * cx - bx * cz,
        nz = bx * cy - by * cx;
    a += math.sqrt(nx * nx + ny * ny + nz * nz) / 2;
  }
  return a;
}

/// Krawędzie, które nie mają dokładnie dwóch trójkątów w przeciwnych kierunkach.
int _openEdges(ModelMesh m) {
  final idx = m.indices;
  final count = <int, int>{};
  for (var t = 0; t < idx.length; t += 3) {
    for (var k = 0; k < 3; k++) {
      final a = idx[t + k], b = idx[t + (k + 1) % 3];
      count[a * 0x4000000 + b] = (count[a * 0x4000000 + b] ?? 0) + 1;
    }
  }
  var open = 0;
  for (final e in count.entries) {
    final a = e.key ~/ 0x4000000, b = e.key % 0x4000000;
    if (e.value != 1 || count[b * 0x4000000 + a] != 1) open++;
  }
  return open;
}

/// Okrąg o promieniu 1 jako wymierna B-spline stopnia 2 z dziewięciu punktów.
BSplineCurve _circle() {
  const c = <double>[
    1,
    0,
    1,
    1,
    0,
    1,
    -1,
    1,
    -1,
    0,
    -1,
    -1,
    0,
    -1,
    1,
    -1,
    1,
    0,
  ];
  final h = math.sqrt(0.5);
  return BSplineCurve(
    2,
    Float64List.fromList([
      for (var i = 0; i < 9; i++) ...[c[i * 2], c[i * 2 + 1], 0.0],
    ]),
    Float64List.fromList([
      for (var i = 0; i < 9; i++)
        if (i.isEven) 1.0 else h,
    ]),
    Float64List.fromList([0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4]),
  );
}

/// Zagęszcza wszystko, co przekracza długość w u (jak normalne obracające się wzdłuż
/// długiej prostej krawędzi brzegu).
final class _SplitWide implements CdtRefiner {
  late Cdt cdt;

  @override
  void attach(Cdt c) => cdt = c;

  @override
  void added(int index, double u, double v) {}

  @override
  bool splitEdge(int a, int b) => (cdt.u(a) - cdt.u(b)).abs() > 0.05;
}

void main() {
  group('geometria', () {
    test('zamknięta krzywa B-spline: parametr za końcem zawija się', () {
      final c = _circle();
      expect(c.period, closeTo(4, 1e-12));
      final a = Float64List(3), b = Float64List(3);
      c.eval(0.5, a);
      c.eval(4.5, b);
      for (var k = 0; k < 3; k++) {
        expect(b[k], closeTo(a[k], 1e-12));
      }
      expect(math.sqrt(b[0] * b[0] + b[1] * b[1]), closeTo(1, 1e-12));
    });

    test(
      'powierzchnia B-spline zamknięta w s: punkt o okres dalej jest ten sam',
      () {
        // Walec r = 1, wysokość 1: okrąg w s, odcinek w t.
        const c = <double>[
          1,
          0,
          1,
          1,
          0,
          1,
          -1,
          1,
          -1,
          0,
          -1,
          -1,
          0,
          -1,
          1,
          -1,
          1,
          0,
        ];
        final h = math.sqrt(0.5);
        final ctrl = Float64List.fromList([
          for (var i = 0; i < 9; i++)
            for (var j = 0; j < 2; j++) ...[
              c[i * 2],
              c[i * 2 + 1],
              j.toDouble(),
            ],
        ]);
        final s = BSplineSurface(
          pu: 2,
          pv: 1,
          nu: 9,
          nv: 2,
          ctrl: ctrl,
          weights: Float64List.fromList([
            for (var i = 0; i < 9; i++) ...[
              if (i.isEven) 1.0 else h,
              if (i.isEven) 1.0 else h,
            ],
          ]),
          uKnots: Float64List.fromList([0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4]),
          vKnots: Float64List.fromList([0, 0, 1, 1]),
        );
        expect(s.sPeriodRaw, closeTo(4, 1e-12));
        final a = Float64List(3), b = Float64List(3);
        s.rawEval(1.3, 0.5, a);
        s.rawEval(5.3, 0.5, b);
        for (var k = 0; k < 3; k++) {
          expect(b[k], closeTo(a[k], 1e-12));
        }
        expect(math.sqrt(b[0] * b[0] + b[1] * b[1]), closeTo(1, 1e-12));
      },
    );
  });

  group('rzutowanie na powierzchnie analityczne', () {
    StepFrame frame() => StepFrame(
      Float64List.fromList([0, 0, 0]),
      Float64List.fromList([1, 0, 0]),
      Float64List.fromList([0, 1, 0]),
      Float64List.fromList([0, 0, 1]),
    );

    void roundTrip(AnalyticSurface s, List<double> q) {
      final p = Float64List.fromList(q);
      final (u, v) = s.project(p, double.nan, double.nan);
      final back = Float64List(3);
      s.eval(u, v, back);
      for (var k = 0; k < 3; k++) {
        expect(back[k], closeTo(q[k], 1e-9), reason: 'współrzędna $k');
      }
    }

    test('stożek: punkt na drugiej połowie za wierzchołkiem', () {
      // Stożek 45°, promień 4 w z = 0: wierzchołek w z = −4, dalej druga połowa.
      final s = AnalyticSurface(
        AnalyticKind.cone,
        frame(),
        r: 4,
        angle: math.pi / 4,
      );
      roundTrip(s, [1, 0, -5]); // promień 1 pod wierzchołkiem
      roundTrip(s, [0, 3.5, -7.5]);
      roundTrip(s, [2, 0, -2]); // zwykły punkt nad wierzchołkiem
    });

    test('torus wrzecionowy: punkt na rurze po drugiej stronie osi', () {
      // R = 1, r = 3: rura przechodzi przez oś.
      final s = AnalyticSurface(AnalyticKind.torus, frame(), r: 1, r2: 3);
      // Okrąg rury po stronie −x ma środek (−1, 0, 0); punkt (0,5; 0; z) na nim.
      final z = math.sqrt(9 - 1.5 * 1.5);
      roundTrip(s, [0.5, 0, z]);
      roundTrip(s, [4, 0, 0]);
    });
  });

  group('trójkątowanie', () {
    test('zagęszczanie nie dosuwa punktów do długiej krawędzi brzegu', () {
      // Prostokąt 1 × 0,2 z samymi narożnikami: dolna krawędź jest jednym odcinkiem.
      final t = triangulateRings(
        [0, 1, 1, 0],
        [0, 0, 0.2, 0.2],
        [
          [0, 1, 2, 3],
        ],
        refiner: _SplitWide(),
        budget: 5000,
      )!;
      final cdt = t.cdt;
      var closest = double.infinity;
      for (var i = cdt.inputCount + 4; i < cdt.pointCount; i++) {
        final v = cdt.v(i);
        if (v.abs() > 1e-6 && (v - 0.2).abs() > 1e-6) {
          closest = math.min(closest, math.min(v, 0.2 - v));
        }
      }
      // Bez ograniczenia punkty schodziły do 10⁻¹⁰ od brzegu i zlewały się z nim.
      expect(closest, greaterThan(1e-3));
      expect(cdt.pointCount, lessThan(2000));
    });
  });

  group('kierunki ścian', () {
    test('ściana odwrócona względem sąsiadów zostaje odwrócona', () {
      // Czworościan: cztery ściany po jednym trójkącie, jedna zapisana odwrotnie.
      final p = <List<double>>[
        [0.0, 0, 0],
        [1.0, 0, 0],
        [0.0, 1, 0],
        [0.0, 0, 1],
      ];
      const faces = [
        [0, 2, 1],
        [0, 1, 3],
        [0, 3, 2],
        [1, 3, 2], // odwrotnie (powinno być 1, 2, 3)
      ];
      final flips = orientFaces(
        [
          for (final f in faces)
            Float64List.fromList([for (final i in f) ...p[i]]),
        ],
        [
          for (final _ in faces) Int32List.fromList([0, 1, 2]),
        ],
        [for (final f in faces) Int32List.fromList(f)],
        [false, false, false, false],
        closed: true,
      );
      expect(flips, [false, false, false, true]);
    });

    test(
      'cała bryła na lewą stronę: objętość ujemna, wszystkie ściany odwrócone',
      () {
        final p = <List<double>>[
          [0.0, 0, 0],
          [1.0, 0, 0],
          [0.0, 1, 0],
          [0.0, 0, 1],
        ];
        const faces = [
          [0, 1, 2],
          [0, 3, 1],
          [0, 2, 3],
          [1, 3, 2],
        ];
        final flips = orientFaces(
          [
            for (final f in faces)
              Float64List.fromList([for (final i in f) ...p[i]]),
          ],
          [
            for (final _ in faces) Int32List.fromList([0, 1, 2]),
          ],
          [for (final f in faces) Int32List.fromList(f)],
          [false, false, false, false],
          closed: true,
        );
        expect(flips, [true, true, true, true]);
      },
    );

    test('ta sama bryła w dwóch reprezentacjach w tym samym miejscu: raz', () {
      final (mesh, info) = _read(brepBoxFile(2, 3, 4, twice: true));
      expect(mesh.triangleCount, 12);
      expect(_volume(mesh), closeTo(24, 1e-6));
    });

    test('zły znak same_sense przy dobrych pętlach: pętla rozstrzyga', () {
      final (mesh, info) = _read(brepBoxFile(2, 3, 4, wrongSense: 2));
      expect(info.brep!.reversedFaces, 1);
      expect(_openEdges(mesh), 0);
      expect(_volume(mesh), closeTo(24, 1e-6));
    });
  });

  group('powierzchnie', () {
    test('kula z biegunem: bez punktów zlepionych przy biegunie, szczelna', () {
      // Promień, przy którym w biegunie znak pochodnej zależał od zaokrągleń.
      const r = 7.3;
      final (mesh, info) = _read(brepSphereFile(r), chord: 5e-4);
      expect(info.brep!.failed, isEmpty);
      expect(_openEdges(mesh), 0);
      final p = mesh.positions;
      var near = 0;
      for (var i = 0; i < p.length ~/ 3; i++) {
        final d = math.sqrt(
          p[i * 3] * p[i * 3] +
              p[i * 3 + 1] * p[i * 3 + 1] +
              (p[i * 3 + 2] - r) * (p[i * 3 + 2] - r),
        );
        // Bez poprawki punkty zagęszczenia schodziły do ~5·10⁻⁵ r od bieguna.
        if (d > 1e-6 * r && d < 3e-4 * r) near++;
      }
      expect(near, 0);
      expect(_volume(mesh), closeTo(4 / 3 * math.pi * r * r * r, 0.01 * 1600));
    });

    test('torus z obrotu okręgu: szczelny, objętość 2π²Rr²', () {
      final (mesh, info) = _read(brepRevolvedTorusFile(3, 1), chord: 5e-4);
      expect(info.brep!.failed, isEmpty);
      expect(info.brep!.meshedFaces, 1);
      // Jeden wierzchołek w pliku: skala modelu z pozostałych punktów, nie zero.
      expect(info.brep!.imperfect, 0);
      expect(_openEdges(mesh), 0);
      const expected = 2 * math.pi * math.pi * 3;
      expect(_volume(mesh), closeTo(expected, expected * 0.01));
    });

    for (final inner in [false, true]) {
      for (final topFirst in [false, true]) {
        test('pas torusa ${inner ? 'od środka' : 'z zewnątrz'} między dwiema '
            'pętlami: właściwa strona (górna pętla '
            '${topFirst ? 'pierwsza' : 'druga'})', () {
          const angle = math.pi / 6;
          final (mesh, info) = _read(
            brepTorusBandFile(3, 1, angle, inner: inner, topFirst: topFirst),
            chord: 5e-4,
          );
          expect(info.brep!.failed, isEmpty);
          // 2π·r·(2Rθ ± 2r·sin θ)
          final expected =
              2 *
              math.pi *
              (2 * 3 * angle + (inner ? -2 : 2) * math.sin(angle));
          expect(_area(mesh), closeTo(expected, expected * 0.01));
        });
      }
    }

    test(
      'stożek z powierzchni B-spline z biegunem: szczelny, objętość πr²h/3',
      () {
        final (mesh, info) = _read(brepBSplineConeFile(2, 3));
        expect(info.brep!.failed, isEmpty);
        expect(info.brep!.unsupported, isEmpty);
        expect(_openEdges(mesh), 0);
        const expected = math.pi * 4 * 3 / 3;
        expect(_volume(mesh), closeTo(expected, expected * 0.01));
      },
    );
  });
}
