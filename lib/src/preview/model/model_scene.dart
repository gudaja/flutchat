import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_text.dart';

/// Kąt między ścianami, od którego krawędź jest rysowana (30°).
final _featureCos = math.cos(30 * math.pi / 180);

/// Model gotowy do rysowania: siatka, krawędzie (pary wierzchołków: brzegi, ostre załamania,
/// krawędzie wielu ścian) i dla dużych modeli uproszczona wersja na czas obracania.
final class ModelScene {
  ModelScene({
    required this.mesh,
    required this.edges,
    required this.bounds,
    required this.normals,
    this.cull = 0,
    this.motionMesh,
    this.motionEdges,
    this.motionNormals,
  });

  final ModelMesh mesh;
  final Uint32List edges;

  /// [minX, minY, minZ, maxX, maxY, maxZ].
  final Float64List bounds;

  /// Normalne ścian (jednostkowe, w układzie pliku).
  final Float32List normals;

  /// Odrzucanie ścian tyłem do patrzącego (`rasterize`): 1 dla zamkniętej bryły o spójnie
  /// skierowanych ścianach na zewnątrz, −1 dla takiej samej wywróconej, 0: rysować wszystkie.
  final int cull;

  /// Uproszczona siatka na czas ruchu; null: model jest dość mały.
  final ModelMesh? motionMesh;
  final Uint32List? motionEdges;
  final Float32List? motionNormals;
}

/// Czy siatka jest zamknięta i ściany są skierowane spójnie ([featureEdges]).
final class EdgeStats {
  bool closed = true;
}

/// Przygotowanie sceny krokami (na web między krokami interfejs dostaje klatkę).
final class ScenePreparation {
  ScenePreparation(this.mesh, {required this.motionTriangles, this.edges});

  final ModelMesh mesh;

  /// Krawędzie z pliku (bryły STEP); null: liczone z kątów między trójkątami.
  final Uint32List? edges;

  /// Ile trójkątów rysujemy w ruchu; większe modele dostają wersję uproszczoną.
  final int motionTriangles;
  ModelScene? scene;

  Iterable<double> steps() sync* {
    final bounds = mesh.bounds();
    final normals = faceNormals(mesh);
    final edges = GrowableUint32();
    final stats = EdgeStats();
    // Krawędzie z pliku zastępują wyliczone, ale przejście po krawędziach i tak sprawdza,
    // czy bryła jest zamknięta (odrzucanie tylnych ścian).
    yield* featureEdges(mesh, normals, edges, stats);
    final given = this.edges;
    var cull = 0;
    if (stats.closed) {
      final volume = signedVolume(mesh);
      cull = volume > 0 ? 1 : (volume < 0 ? -1 : 0);
    }
    ModelMesh? motion;
    Uint32List? motionEdges;
    Float32List? motionNormals;
    if (mesh.triangleCount > motionTriangles) {
      motion = simplifyMesh(mesh, bounds, motionTriangles);
      motionNormals = faceNormals(motion);
      final simplified = GrowableUint32();
      for (final _ in featureEdges(motion, motionNormals, simplified)) {}
      motionEdges = simplified.toList();
    }
    scene = ModelScene(
      mesh: mesh,
      edges: given ?? edges.toList(),
      bounds: bounds,
      normals: normals,
      // Uproszczona siatka bywa dziurawa: tylne ściany tylko w pełnej.
      cull: cull,
      motionMesh: motion,
      motionEdges: motionEdges,
      motionNormals: motionNormals,
    );
  }
}

/// Jednostkowe normalne ścian (zero dla ściany bez pola).
Float32List faceNormals(ModelMesh mesh) {
  final p = mesh.positions;
  final idx = mesh.indices;
  final triangles = mesh.triangleCount;
  final normals = Float32List(triangles * 3);
  for (var t = 0; t < triangles; t++) {
    final a = idx[t * 3] * 3, b = idx[t * 3 + 1] * 3, c = idx[t * 3 + 2] * 3;
    final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
    final wx = p[c] - p[a], wy = p[c + 1] - p[a + 1], wz = p[c + 2] - p[a + 2];
    final nx = uy * wz - uz * wy,
        ny = uz * wx - ux * wz,
        nz = ux * wy - uy * wx;
    final l = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (l > 0) {
      normals[t * 3] = nx / l;
      normals[t * 3 + 1] = ny / l;
      normals[t * 3 + 2] = nz / l;
    }
  }
  return normals;
}

/// Objętość ze znakiem (dodatnia dla ścian skierowanych na zewnątrz).
double signedVolume(ModelMesh mesh) {
  final p = mesh.positions;
  final idx = mesh.indices;
  var sum = 0.0;
  for (var t = 0; t < mesh.triangleCount; t++) {
    final a = idx[t * 3] * 3, b = idx[t * 3 + 1] * 3, c = idx[t * 3 + 2] * 3;
    sum +=
        p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) -
        p[a + 1] * (p[b] * p[c + 2] - p[b + 2] * p[c]) +
        p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c]);
  }
  return sum / 6;
}

/// Krawędzie do narysowania: brzeg (jedna ściana), ostre załamanie (kąt między normalnymi
/// ponad 30°, bez względu na kierunek ścian, bo pliki często mają je pomieszane) i krawędź
/// wielu ścian. Sąsiedztwo z listy trójkątów każdego wierzchołka, bez mapy krawędzi.
Iterable<double> featureEdges(
  ModelMesh mesh,
  Float32List normals,
  GrowableUint32 out, [
  EdgeStats? stats,
]) sync* {
  final idx = mesh.indices;
  final vertices = mesh.vertexCount;
  final triangles = mesh.triangleCount;
  final offsets = Uint32List(vertices + 1);
  for (final v in idx) {
    offsets[v + 1]++;
  }
  for (var v = 0; v < vertices; v++) {
    offsets[v + 1] += offsets[v];
  }
  final cursor = Uint32List.fromList(offsets);
  final incident = Uint32List(idx.length);
  for (var i = 0; i < idx.length; i++) {
    incident[cursor[idx[i]]++] = i ~/ 3;
  }
  for (var t = 0; t < triangles; t++) {
    for (var e = 0; e < 3; e++) {
      final a = idx[t * 3 + e], b = idx[t * 3 + (e + 1) % 3];
      var others = 0;
      var neighbour = -1;
      var earlier = false;
      for (var k = offsets[a]; k < offsets[a + 1]; k++) {
        final u = incident[k];
        if (u == t) continue;
        if (idx[u * 3] != b && idx[u * 3 + 1] != b && idx[u * 3 + 2] != b) {
          continue;
        }
        if (u < t) {
          // Krawędź należy do ściany o mniejszym numerze, już rozpatrzonej.
          earlier = true;
          break;
        }
        others++;
        neighbour = u;
      }
      if (earlier) continue;
      if (stats != null && stats.closed) {
        if (others != 1) {
          stats.closed = false;
        } else {
          // Sąsiad o spójnym kierunku ma tę krawędź w odwrotnej kolejności (b → a).
          final o = neighbour * 3;
          final same =
              (idx[o] == a && idx[o + 1] == b) ||
              (idx[o + 1] == a && idx[o + 2] == b) ||
              (idx[o + 2] == a && idx[o] == b);
          if (same) stats.closed = false;
        }
      }
      var sharp = others != 1;
      if (!sharp) {
        final dot =
            normals[t * 3] * normals[neighbour * 3] +
            normals[t * 3 + 1] * normals[neighbour * 3 + 1] +
            normals[t * 3 + 2] * normals[neighbour * 3 + 2];
        sharp = dot.abs() < _featureCos;
      }
      if (sharp) {
        out
          ..add(a)
          ..add(b);
      }
    }
    if (t % readerStep == readerStep - 1) yield t / triangles;
  }
}

/// Uproszczenie przez skupianie wierzchołków w siatce sześciennych komórek (każda komórka to
/// jeden wierzchołek w średnim położeniu); trójkąty, których wierzchołki wpadły do mniej niż
/// trzech komórek, znikają. Gęstość siatki dobierana tak, żeby zostało najwyżej [target]
/// trójkątów.
ModelMesh simplifyMesh(ModelMesh mesh, Float64List bounds, int target) {
  final extent = math.max(
    bounds[3] - bounds[0],
    math.max(bounds[4] - bounds[1], bounds[5] - bounds[2]),
  );
  var resolution = math.sqrt(target / 4).clamp(4, 1000).toDouble();
  ModelMesh? best;
  for (var attempt = 0; attempt < 6; attempt++) {
    final result = _cluster(mesh, bounds, extent / resolution);
    best = result;
    if (result.triangleCount <= target) break;
    resolution *= math.sqrt(target / result.triangleCount) * 0.95;
    if (resolution < 2) break;
  }
  return best!;
}

ModelMesh _cluster(ModelMesh mesh, Float64List bounds, double cell) {
  final p = mesh.positions;
  final n = mesh.vertexCount;
  final size = cell > 0 ? cell : 1.0;
  final nx = ((bounds[3] - bounds[0]) / size).floor() + 1;
  final ny = ((bounds[4] - bounds[1]) / size).floor() + 1;
  var capacity = 1024;
  while (capacity < n * 2) {
    capacity *= 2;
  }
  final keys = Int32List(capacity)..fillRange(0, capacity, -1);
  final values = Int32List(capacity);
  final cluster = Int32List(n);
  final sums = Float64List(n * 3);
  final counts = Int32List(n);
  var clusters = 0;
  for (var v = 0; v < n; v++) {
    final ix = ((p[v * 3] - bounds[0]) / size).floor();
    final iy = ((p[v * 3 + 1] - bounds[1]) / size).floor();
    final iz = ((p[v * 3 + 2] - bounds[2]) / size).floor();
    final key = ix + nx * (iy + ny * iz);
    // Iloczyny poniżej 2^53, żeby na web wynik był taki sam.
    var slot =
        ((key & 0xFFFFF) * 0x9E37 + (key >> 20) * 0x79B9) & (capacity - 1);
    while (keys[slot] != -1 && keys[slot] != key) {
      slot = (slot + 1) & (capacity - 1);
    }
    if (keys[slot] == -1) {
      keys[slot] = key;
      values[slot] = clusters++;
    }
    final c = values[slot];
    cluster[v] = c;
    sums[c * 3] += p[v * 3];
    sums[c * 3 + 1] += p[v * 3 + 1];
    sums[c * 3 + 2] += p[v * 3 + 2];
    counts[c]++;
  }
  final positions = Float32List(clusters * 3);
  for (var c = 0; c < clusters; c++) {
    positions[c * 3] = sums[c * 3] / counts[c];
    positions[c * 3 + 1] = sums[c * 3 + 1] / counts[c];
    positions[c * 3 + 2] = sums[c * 3 + 2] / counts[c];
  }
  final idx = mesh.indices;
  final colors = mesh.faceColors;
  final indices = GrowableUint32();
  final faceColors = colors == null ? null : GrowableUint32();
  for (var t = 0; t < mesh.triangleCount; t++) {
    final a = cluster[idx[t * 3]];
    final b = cluster[idx[t * 3 + 1]];
    final c = cluster[idx[t * 3 + 2]];
    if (a == b || b == c || a == c) continue;
    indices
      ..add(a)
      ..add(b)
      ..add(c);
    faceColors?.add(colors![t]);
  }
  return ModelMesh(
    positions: positions,
    indices: indices.toList(),
    faceColors: faceColors?.toList(),
  );
}
