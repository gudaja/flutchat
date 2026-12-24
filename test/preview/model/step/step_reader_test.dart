// Siatka gotowa AP242 i siatkowanie prostych brył B-rep, próba MED-21 (f55).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/step/step_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'step_samples.dart';

final class _Read {
  _Read(this.mesh, this.info, this.builder);

  final ModelMesh mesh;
  final StepInfo info;
  final MeshBuilder builder;
}

_Read _read(Uint8List bytes, {StepMode mode = StepMode.withBrep}) {
  final out = MeshBuilder(maxTriangles: 1 << 22);
  final info = StepInfo();
  for (final _ in readStep(
    bytes,
    out,
    info,
    mode: mode,
    relativeChord: 1e-4,
  )) {}
  return _Read(out.build(), info, out);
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

void main() {
  group('siatka gotowa (AP242)', () {
    test('TRIANGULATED_FACE w TESSELLATED_SOLID', () {
      final r = _read(unitCubeFile(2));
      expect(r.mesh.triangleCount, 12);
      expect(r.mesh.vertexCount, 8);
      expect(_volume(r.mesh), closeTo(8, 1e-9));
      expect(_openEdges(r.mesh), 0);
      expect(r.info.unit, ModelUnit.millimeter);
      expect(r.info.tessellatedShapes, 1);
      expect(r.info.brepShapes, 0);
    });

    test('pasy, wachlarze i pnindex w COMPLEX_TRIANGULATED_SURFACE_SET', () {
      final r = _read(complexCubeFile(3));
      expect(r.mesh.triangleCount, 12);
      expect(_volume(r.mesh), closeTo(27, 1e-9));
      expect(_openEdges(r.mesh), 0);
    });

    test('jednostki: cal, metr i jednostka spoza listy (decymetr → mm)', () {
      expect(_read(unitCubeFile(1, inch: true)).info.unit, ModelUnit.inch);
      expect(_read(unitCubeFile(1, prefix: r'$')).info.unit, ModelUnit.meter);
      final dm = _read(unitCubeFile(1, prefix: '.DECI.'));
      expect(dm.info.unit, isNull);
      final b = dm.mesh.bounds();
      expect(b[3] - b[0], closeTo(100, 1e-4));
    });

    test('złożenie: dwa wystąpienia, kierunek z NAUO, obrót i kolor', () {
      final r = _read(assemblyFile(1));
      expect(r.mesh.triangleCount, 24);
      expect(_volume(r.mesh), closeTo(2, 1e-9));
      final b = r.mesh.bounds();
      // Pierwsze: x 10–11, y 0–1. Drugie: obrót o 90° (x → y), więc x -1–0, y 20–21.
      expect(b[0], closeTo(-1, 1e-6));
      expect(b[3], closeTo(11, 1e-6));
      expect(b[1], closeTo(0, 1e-6));
      expect(b[4], closeTo(21, 1e-6));
      expect(r.mesh.faceColors, isNotNull);
      expect(r.mesh.faceColors!.toSet(), {0xFFFF0000});
    });

    test('odbicie lustrzane (skala -1) zachowuje orientację ścian', () {
      final r = _read(mirroredFile(1));
      expect(_volume(r.mesh), closeTo(1, 1e-9));
      expect(r.mesh.bounds()[0], closeTo(-1, 1e-6));
    });

    test('cykl złożenia daje osobny błąd', () {
      expect(
        () => _read(cycleFile()),
        throwsA(
          isA<ModelReadException>().having(
            (e) => e.problem,
            'problem',
            ModelProblem.componentCycle,
          ),
        ),
      );
    });

    test('nie STEP, pusty i obcięty plik', () {
      expect(
        () => _read(Uint8List.fromList('solid x'.codeUnits)),
        throwsA(isA<ModelReadException>()),
      );
      final bytes = unitCubeFile(1);
      final cut = Uint8List.sublistView(bytes, 0, bytes.length - 40);
      final r = _read(cut);
      expect(r.builder.truncated, isTrue);
      expect(r.mesh.triangleCount, 12);
    });
  });

  group('bryły B-rep (prototyp)', () {
    test('prostopadłościan z płaszczyzn: szczelny, objętość, kolor ściany', () {
      final r = _read(brepBoxFile(2, 3, 4));
      expect(r.info.brepShapes, 1);
      expect(r.mesh.triangleCount, 12);
      expect(_openEdges(r.mesh), 0);
      expect(_volume(r.mesh), closeTo(24, 1e-6));
      expect(r.mesh.faceColors!.where((c) => c == 0xFF0000FF).length, 2);
      expect(r.info.brep!.failed, isEmpty);
    });

    test('walec ze szwem: szczelny, objętość bliska πr²h', () {
      final r = _read(brepCylinderFile(1, 2));
      expect(r.info.brep!.meshedFaces, 3);
      expect(_openEdges(r.mesh), 0);
      expect(_volume(r.mesh), closeTo(2 * math.pi, 2 * math.pi * 0.01));
      final b = r.mesh.bounds();
      expect(b[5] - b[2], closeTo(2, 1e-6));
    });

    test(
      'kula z szwem między biegunami: szczelna, objętość bliska 4/3·πr³',
      () {
        final r = _read(brepSphereFile(1));
        expect(r.info.brep!.failed, isEmpty);
        expect(_openEdges(r.mesh), 0);
        expect(
          _volume(r.mesh),
          closeTo(4 / 3 * math.pi, 4 / 3 * math.pi * 0.02),
        );
      },
    );

    test('tryb tylko siatki gotowej pomija bryły i to liczy', () {
      final r = _read(brepBoxFile(1, 1, 1), mode: StepMode.tessellatedOnly);
      expect(r.mesh.triangleCount, 0);
      expect(r.info.brepShapes, 1);
      expect(r.info.brep, isNull);
    });
  });
}
