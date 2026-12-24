// Pomiar rysownika modeli 3D (MED-17) w kodzie skompilowanym AOT, jak w wydaniu:
//
//   dart compile exe tool/model_bench.dart -o /tmp/model_bench && /tmp/model_bench
//
// Porównuje własny rysownik z buforem głębi z przygotowaniem danych dla
// `Canvas.drawVertices` (przekształcenie, sortowanie trójkątów po głębi, tablice pozycji
// i kolorów; samo rysowanie na GPU nie jest tu mierzone).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_camera.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_raster.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/model/model_scene.dart';

import 'model_samples.dart';

const _limits = ModelLimits(maxTriangles: 4 << 20, maxUnpacked: 256 << 20);
const _style = RasterStyle(
  background: 0xFFFFFFFF,
  surface: 0xFF1D74F5,
  edge: 0xFF000000,
  edges: true,
);

double _ms(Stopwatch w) => w.elapsedMicroseconds / 1000;

RasterView _view(
  ModelMesh mesh,
  Float64List b,
  double yaw,
  int w,
  int h,
  int ss,
) {
  final camera = ModelCamera(
    yaw: yaw,
    pitch: 30,
  ).fitted(b, ModelUpAxis.z, w.toDouble(), h.toDouble());
  return RasterView(
    rotation: camera.rotation(ModelUpAxis.z),
    scale: camera.zoom,
    centerX: w / 2,
    centerY: h / 2,
    pivotX: (b[0] + b[3]) / 2,
    pivotY: (b[1] + b[4]) / 2,
    pivotZ: (b[2] + b[5]) / 2,
    width: w,
    height: h,
    supersample: ss,
  );
}

/// Dane dla drawVertices: pozycje 2D i kolory na wierzchołek każdego trójkąta (indeksy są
/// 16-bitowe, więc ponad 65 535 wierzchołków bez indeksów), trójkąty od najdalszego.
int _drawVerticesPrep(ModelMesh mesh, Float64List b, double yaw, int w, int h) {
  final view = _view(mesh, b, yaw, w, h, 1);
  final r = view.rotation;
  final n = mesh.vertexCount, t = mesh.triangleCount;
  final p = mesh.positions;
  final sx = Float32List(n), sy = Float32List(n), sz = Float32List(n);
  for (var v = 0; v < n; v++) {
    final x = p[v * 3] - view.pivotX,
        y = p[v * 3 + 1] - view.pivotY,
        z = p[v * 3 + 2] - view.pivotZ;
    sx[v] = view.centerX + view.scale * (r[0] * x + r[1] * y + r[2] * z);
    sy[v] = view.centerY - view.scale * (r[3] * x + r[4] * y + r[5] * z);
    sz[v] = r[6] * x + r[7] * y + r[8] * z;
  }
  final idx = mesh.indices;
  var minZ = double.infinity, maxZ = double.negativeInfinity;
  final depth = Float32List(t);
  for (var i = 0; i < t; i++) {
    final d = sz[idx[i * 3]] + sz[idx[i * 3 + 1]] + sz[idx[i * 3 + 2]];
    depth[i] = d;
    minZ = math.min(minZ, d);
    maxZ = math.max(maxZ, d);
  }
  // Sortowanie przez zliczanie po 16-bitowym kluczu głębi.
  final keys = Uint16List(t);
  final range = maxZ - minZ;
  final counts = Uint32List(65537);
  for (var i = 0; i < t; i++) {
    final k = range > 0 ? ((depth[i] - minZ) / range * 65535).toInt() : 0;
    keys[i] = k;
    counts[k + 1]++;
  }
  for (var k = 0; k < 65536; k++) {
    counts[k + 1] += counts[k];
  }
  final order = Uint32List(t);
  for (var i = 0; i < t; i++) {
    order[counts[keys[i]]++] = i;
  }
  final positions = Float32List(t * 6);
  final colors = Int32List(t * 3);
  for (var j = 0; j < t; j++) {
    final i = order[j];
    for (var k = 0; k < 3; k++) {
      final v = idx[i * 3 + k];
      positions[j * 6 + k * 2] = sx[v];
      positions[j * 6 + k * 2 + 1] = sy[v];
    }
    final shade = (depth[i] - minZ) / (range == 0 ? 1 : range);
    final c = 0xFF000000 | ((shade * 255).toInt() & 255) * 0x010101;
    colors[j * 3] = c;
    colors[j * 3 + 1] = c;
    colors[j * 3 + 2] = c;
  }
  return positions.length + colors.length;
}

void main() {
  const w = 1000, h = 700;
  for (final (name, shape) in [
    ('kula 200k', sphere(50, rings: 224, segments: 448)),
    ('teren 200k', terrain(200000)),
    ('teren 1M', terrain(1000000)),
  ]) {
    final bytes = stlBinary(shape);
    final read = Stopwatch()..start();
    final mesh = readModel(bytes, ModelFormat.stl, _limits).mesh;
    read.stop();
    final prepare = Stopwatch()..start();
    final scene = (ScenePreparation(
      mesh,
      motionTriangles: 200000,
    )..steps().forEach((_) {})).scene!;
    prepare.stop();
    stdout.writeln(
      '$name: ${mesh.triangleCount} trójkątów, STL ${bytes.length >> 20} MB, '
      'czytanie ${_ms(read).toStringAsFixed(0)} ms, '
      'krawędzie i uproszczenie ${_ms(prepare).toStringAsFixed(0)} ms, '
      'krawędzi ${scene.edges.length ~/ 2}',
    );
    final motion = scene.motionMesh ?? mesh;
    final motionEdges = scene.motionEdges ?? scene.edges;
    if (scene.motionMesh != null) {
      stdout.writeln('  w ruchu: ${motion.triangleCount} trójkątów');
    }
    final rasterizer = ModelRasterizer();
    final motionNormals = scene.motionNormals ?? scene.normals;
    final motionCull = scene.motionMesh == null ? scene.cull : 0;
    for (final (label, ss, m, e, normals, cull) in [
      ('ruch ${w}x$h', 1, motion, motionEdges, motionNormals, motionCull),
      (
        'ruch ${w ~/ 2}x${h ~/ 2}',
        1,
        motion,
        motionEdges,
        motionNormals,
        motionCull,
      ),
      (
        'obraz nieruchomy ${w}x$h ×2',
        2,
        mesh,
        scene.edges,
        scene.normals,
        scene.cull,
      ),
    ]) {
      final half = label.contains('${w ~/ 2}');
      final ww = half ? w ~/ 2 : w, hh = half ? h ~/ 2 : h;
      final times = <double>[];
      for (var f = 0; f < (ss == 2 ? 5 : 30); f++) {
        final watch = Stopwatch()..start();
        rasterizer.render(
          m,
          e,
          _view(m, scene.bounds, f * 7.0, ww, hh, ss),
          _style,
          normals: normals,
          cull: cull,
        );
        times.add(_ms(watch));
      }
      times.sort();
      stdout.writeln(
        '  rysownik, $label: mediana ${times[times.length ~/ 2].toStringAsFixed(1)} ms, '
        'najgorsza ${times.last.toStringAsFixed(1)} ms',
      );
    }
    final times = <double>[];
    for (var f = 0; f < 30; f++) {
      final watch = Stopwatch()..start();
      _drawVerticesPrep(motion, scene.bounds, f * 7.0, w, h);
      times.add(_ms(watch));
    }
    times.sort();
    stdout.writeln(
      '  drawVertices, przygotowanie danych: mediana '
      '${times[times.length ~/ 2].toStringAsFixed(1)} ms',
    );
  }
}
