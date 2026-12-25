// Czytnik STEP (ISO 10303-21) do podglądu modeli 3D (MED-21): siatka gotowa AP242
// i bryły B-rep dzielone własnym kodem (step_brep.dart). Opis: docs/raporty/f55-proba-step.md
// i f57-podglad-step.md.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/step/step_brep.dart';
import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';
import 'package:flutchat/src/preview/model/step/step_tessellated.dart';

/// Co czytnik wie o pliku poza siatką.
final class StepInfo {
  /// Jednostka modelu (null: inna niż znane, współrzędne przeliczone na milimetry).
  ModelUnit? unit;
  List<String> schemas = const [];

  /// Bryły i powierzchnie B-rep, które pominął czytnik siatki gotowej.
  int brepShapes = 0;
  int tessellatedShapes = 0;
  BrepStats? brep;

  /// Liczenie przerwane po limicie czasu: siatka ma tylko część modelu.
  bool interrupted = false;

  /// Zabrakło miejsca na trójkąty (limit podglądu): siatka ma tylko część modelu.
  bool limited = false;
}

/// Czy pokazywać bryły B-rep, czy tylko siatkę gotową (pomiary).
enum StepMode { tessellatedOnly, withBrep }

/// Rozpoznanie treści: plik zaczyna się od `ISO-10303-21;` (po białych znakach).
bool looksLikeStep(Uint8List bytes) {
  var i = 0;
  while (i < bytes.length && i < 1024 && bytes[i] <= 0x20) {
    i++;
  }
  const magic = 'ISO-10303-21';
  if (bytes.length < i + magic.length) return false;
  for (var k = 0; k < magic.length; k++) {
    if (bytes[i + k] != magic.codeUnitAt(k)) return false;
  }
  return true;
}

/// Czyta STEP do [out]: indeks pliku, struktura złożeń, potem siatka gotowa i (w trybie
/// [StepMode.withBrep]) bryły. Krawędzie brył (bez szwów) trafiają do [edges] jako pary
/// numerów wierzchołków [out]. Oddaje postęp 0–1 często (co ścianę), żeby na web
/// interfejs dostawał klatki, a zamknięcie podglądu mogło przerwać czytanie.
Iterable<double> readStep(
  Uint8List bytes,
  MeshBuilder out,
  StepInfo info, {
  StepMode mode = StepMode.withBrep,
  double relativeChord = 5e-4,
  StepLimits limits = const StepLimits(),
  GrowableUint32? edges,
}) sync* {
  final watch = Stopwatch()..start();
  if (!looksLikeStep(bytes)) {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  StepFile? file;
  for (final p in StepFile.indexing(bytes, (f) => file = f)) {
    yield 0.3 * p;
  }
  final f = file!;
  if (f.count > limits.maxEntities) {
    throw ModelReadException(
      ModelProblem.tooComplex,
      limit: limits.maxEntities,
    );
  }
  if (f.truncated) out.truncated = true;
  info.schemas = f.schemas;
  final m = StepModel(f);
  final StepScene scene;
  try {
    scene = buildScene(m);
  } on FormatException catch (e) {
    throw ModelReadException(switch (e.message) {
      final String s when s.startsWith('cykl') => ModelProblem.componentCycle,
      final String s
          when s.startsWith('za dużo') || s.startsWith('za głębokie') =>
        ModelProblem.tooComplex,
      _ => ModelProblem.corrupted,
    });
  }
  info.unit = modelUnitFor(scene.rootUnits.metres);
  final toMm = info.unit == null ? scene.rootUnits.metres / 0.001 : 1.0;
  yield 0.35;

  BrepMesher? mesher;
  final size = stepModelSize(m);
  yield 0.4;
  final instances = scene.instances;
  final time = limits.time.inMicroseconds;
  instances:
  for (var k = 0; k < instances.length; k++) {
    final inst = instances[k];
    final t = toMm == 1
        ? inst.transform
        : multiply(scaleMatrix(toMm), inst.transform);
    bool tessellated;
    try {
      tessellated = emitTessellated(m, inst.id, t, scene.colors, out);
    } on ModelReadException catch (e) {
      if (e.problem != ModelProblem.tooManyTriangles) rethrow;
      info.limited = true;
      break;
    }
    if (tessellated) {
      info.tessellatedShapes++;
    } else {
      info.brepShapes++;
      if (mode == StepMode.withBrep) {
        final brep = mesher ??= BrepMesher(
          m,
          BrepTolerance(chord: relativeChord * size),
          angleUnit: scene.rootUnits.radians,
          modelSize: size,
          pointBudget: limits.maxRefinePoints,
        );
        info.brep = brep.stats;
        for (final _ in emitBrepSteps(brep, inst.id, t, scene.colors, out)) {
          if (out.limitReached) {
            info.limited = true;
            break instances;
          }
          if (watch.elapsedMicroseconds > time && !brep.stop) {
            // Ściany policzone w tej bryle jeszcze wychodzą (koniec kroków).
            info.interrupted = true;
            brep.stop = true;
          }
          yield 0.4 +
              0.6 *
                  (k + brep.stats.faces / (brep.stats.faces + 8)) /
                  instances.length;
        }
        if (out.limitReached) {
          info.limited = true;
          break;
        }
        if (edges != null) _emitEdges(brep, inst.id, t, out, edges);
        if (brep.stop) break;
      }
    }
    yield 0.4 + 0.6 * (k + 1) / instances.length;
  }
  info.brep = mesher?.stats;
}

/// Ściany bryły [id] do [out] w układzie [t], z kolorem ściany albo bryły; krok po
/// każdej ścianie. Ściana, która nie zmieściłaby się w limicie trójkątów [out], kończy
/// dodawanie (bez wyjątku: zostaje to, co już jest).
Iterable<void> emitBrepSteps(
  BrepMesher mesher,
  int id,
  StepMatrix t,
  Map<int, int> colors,
  MeshBuilder out,
) {
  final solidColor = colors[id] ?? 0;
  final mirror = isMirror(t);
  return mesher.shapeSteps(id, (face, flip) {
    final tris = face.triangles;
    if (out.triangleCount + tris.length ~/ 3 > out.maxTriangles) {
      out.limitReached = true;
      return;
    }
    final color = colors[face.faceId] ?? solidColor;
    final p = face.positions;
    final local = Int32List(p.length ~/ 3);
    for (var i = 0; i < local.length; i++) {
      final x = p[i * 3], y = p[i * 3 + 1], z = p[i * 3 + 2];
      local[i] = out.addVertex(
        t[0] * x + t[1] * y + t[2] * z + t[3],
        t[4] * x + t[5] * y + t[6] * z + t[7],
        t[8] * x + t[9] * y + t[10] * z + t[11],
      );
    }
    final reverse = flip != mirror;
    for (var k = 0; k + 2 < tris.length; k += 3) {
      final a = local[tris[k]], b = local[tris[k + 1]], c = local[tris[k + 2]];
      if (reverse) {
        out.addTriangle(a, c, b, color);
      } else {
        out.addTriangle(a, b, c, color);
      }
    }
  });
}

/// To samo co [emitBrepSteps] naraz (pomiary).
void emitBrep(
  BrepMesher mesher,
  int id,
  StepMatrix t,
  Map<int, int> colors,
  MeshBuilder out,
) {
  for (final _ in emitBrepSteps(mesher, id, t, colors, out)) {}
}

/// Krawędzie bryły (odcinki łamanych krawędzi B-rep) jako pary wierzchołków [out].
void _emitEdges(
  BrepMesher mesher,
  int id,
  StepMatrix t,
  MeshBuilder out,
  GrowableUint32 edges,
) {
  for (final e in mesher.shapeEdges(id)) {
    final p = mesher.edgePoints(e);
    if (p == null) continue;
    var last = -1;
    for (var i = 0; i < p.length ~/ 3; i++) {
      final x = p[i * 3], y = p[i * 3 + 1], z = p[i * 3 + 2];
      final v = out.addVertex(
        t[0] * x + t[1] * y + t[2] * z + t[3],
        t[4] * x + t[5] * y + t[6] * z + t[7],
        t[8] * x + t[9] * y + t[10] * z + t[11],
      );
      if (last >= 0 && last != v && out.isFiniteVertex(v)) {
        edges
          ..add(last)
          ..add(v);
      }
      last = v;
    }
  }
}

/// Przekątna prostopadłościanu wszystkich wierzchołków (`VERTEX_POINT`) w jednostkach
/// pliku: skala tolerancji siatkowania. Gdy wierzchołki leżą w jednym punkcie (np. torus
/// z jednym wierzchołkiem na szwach), liczą się wszystkie punkty trójwymiarowe.
double stepModelSize(StepModel m) {
  final f = m.file;
  double diagonal(bool vertices) {
    var lx = double.infinity, ly = double.infinity, lz = double.infinity;
    var hx = double.negativeInfinity, hy = double.negativeInfinity;
    var hz = double.negativeInfinity;
    for (var i = 0; i < f.count; i++) {
      final type = f.typeAt(i);
      Float64List? p;
      if (vertices) {
        if (type != 'VERTEX_POINT') continue;
        final e = f.entityAt(i);
        if (e == null || e.params.length < 2) continue;
        p = m.point(e.params[1]);
      } else {
        if (type != 'CARTESIAN_POINT') continue;
        final e = f.entityAt(i);
        if (e == null || e.params.length < 2) continue;
        final c = e.params[1];
        // Punkty dwuwymiarowe to parametry krzywych na powierzchni, nie położenie.
        if (c is! Float64List || c.length != 3) continue;
        p = c;
      }
      if (p == null || !p[0].isFinite || !p[1].isFinite || !p[2].isFinite) {
        continue;
      }
      lx = math.min(lx, p[0]);
      ly = math.min(ly, p[1]);
      lz = math.min(lz, p[2]);
      hx = math.max(hx, p[0]);
      hy = math.max(hy, p[1]);
      hz = math.max(hz, p[2]);
    }
    if (!lx.isFinite) return 0;
    final dx = hx - lx, dy = hy - ly, dz = hz - lz;
    final d = math.sqrt(dx * dx + dy * dy + dz * dz);
    return d.isFinite ? d : 0;
  }

  var d = diagonal(true);
  if (!(d > 0)) d = diagonal(false);
  return d > 0 ? d : 1;
}
