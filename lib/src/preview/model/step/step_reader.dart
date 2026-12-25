// Próba MED-21 (f55): czytnik STEP do istniejącego modelu 3D. Nie jest zarejestrowany
// w preview_formats.dart; opis w docs/raporty/f55-proba-step.md.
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
}

/// Czy pokazywać bryły B-rep własnym siatkowaniem (prototyp), czy tylko siatkę gotową.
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
/// [StepMode.withBrep]) bryły. Oddaje postęp 0–1.
Iterable<double> readStep(
  Uint8List bytes,
  MeshBuilder out,
  StepInfo info, {
  StepMode mode = StepMode.withBrep,
  double relativeChord = 5e-4,
}) sync* {
  if (!looksLikeStep(bytes)) {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  StepFile? file;
  for (final p in StepFile.indexing(bytes, (f) => file = f)) {
    yield 0.4 * p;
  }
  final f = file!;
  if (f.truncated) out.truncated = true;
  info.schemas = f.schemas;
  final m = StepModel(f);
  final StepScene scene;
  try {
    scene = buildScene(m);
  } on FormatException catch (e) {
    throw ModelReadException(
      e.message.startsWith('cykl')
          ? ModelProblem.componentCycle
          : ModelProblem.corrupted,
    );
  }
  info.unit = modelUnitFor(scene.rootUnits.metres);
  final toMm = info.unit == null ? scene.rootUnits.metres / 0.001 : 1.0;
  yield 0.5;

  BrepMesher? mesher;
  final size = stepModelSize(m);
  final instances = scene.instances;
  for (var k = 0; k < instances.length; k++) {
    final inst = instances[k];
    final t = toMm == 1
        ? inst.transform
        : multiply(scaleMatrix(toMm), inst.transform);
    if (emitTessellated(m, inst.id, t, scene.colors, out)) {
      info.tessellatedShapes++;
    } else {
      info.brepShapes++;
      if (mode == StepMode.withBrep) {
        mesher ??= BrepMesher(
          m,
          BrepTolerance(chord: relativeChord * size),
          angleUnit: scene.rootUnits.radians,
          modelSize: size,
        );
        emitBrep(mesher, inst.id, t, scene.colors, out);
      }
    }
    yield 0.5 + 0.5 * (k + 1) / instances.length;
  }
  info.brep = mesher?.stats;
}

/// Ściany bryły [id] do [out] w układzie [t], z kolorem ściany albo bryły.
void emitBrep(
  BrepMesher mesher,
  int id,
  StepMatrix t,
  Map<int, int> colors,
  MeshBuilder out,
) {
  final solidColor = colors[id] ?? 0;
  final mirror = isMirror(t);
  mesher.shape(id, (face, flip) {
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
    final tris = face.triangles;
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
