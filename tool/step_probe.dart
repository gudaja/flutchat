// Pomiary próby STEP (f55, MED-21). Skompilować: dart compile exe tool/step_probe.dart.
//
//   step_probe parse <plik>…            czas indeksu i rozbioru wszystkich encji, pamięć
//   step_probe survey <lista> <wynik>   typy encji w każdym pliku (JSON w wierszach)
//   step_probe mesh <lista> <wynik> [kąt° [cięciwa]]
//                                       siatkowanie brył: szczelność, pole, objętość, gabaryty
//
// <lista> to plik z jedną ścieżką w wierszu. Wyniki to JSON w wierszach.
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/step/step_brep.dart';
import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_reader.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';
import 'package:flutchat/src/preview/model/step/step_tessellated.dart';

void main(List<String> args) {
  BrepStats.debug = Platform.environment['STEP_DEBUG'] == '1';
  BrepStats.noRepeats = Platform.environment['STEP_NO_REPEATS'] == '1';
  BrepStats.noOrient = Platform.environment['STEP_NO_ORIENT'] == '1';
  final face = Platform.environment['STEP_FACE'];
  if (face != null) {
    BrepStats.dumpFace = int.parse(face);
    BrepStats.dump = (data) =>
        File(Platform.environment['STEP_DUMP'] ?? 'face.json')
            .writeAsStringSync(jsonEncode(data));
  }
  if (args.isEmpty) {
    stderr.writeln('step_probe parse|survey|mesh …');
    exit(2);
  }
  switch (args[0]) {
    case 'parse':
      for (final path in args.skip(1)) {
        _parse(path);
      }
    case 'survey':
      _forEach(args[1], args[2], _survey);
    case 'mesh':
      final angle = args.length > 3 ? double.parse(args[3]) : 15.0;
      final chord = args.length > 4 ? double.parse(args[4]) : 5e-4;
      _forEach(args[1], args[2], (path) => _mesh(path, angle, chord));
  }
}

void _forEach(
  String list,
  String output,
  Map<String, Object?> Function(String) run,
) {
  final out = File(output).openSync(mode: FileMode.write);
  for (final path in File(list).readAsLinesSync()) {
    if (path.isEmpty) continue;
    Map<String, Object?> row;
    try {
      row = run(path);
    } on Object catch (e) {
      row = {'error': e.toString()};
    }
    row['f'] = path;
    out.writeStringSync('${jsonEncode(row)}\n');
  }
  out.closeSync();
}

void _parse(String path) {
  final bytes = File(path).readAsBytesSync();
  final rss0 = ProcessInfo.currentRss;
  final sw = Stopwatch()..start();
  final f = StepFile.parse(bytes);
  final indexMs = sw.elapsedMilliseconds;
  final rss1 = ProcessInfo.currentRss;
  sw.reset();
  var parsed = 0, failed = 0;
  for (var i = 0; i < f.count; i++) {
    if (f.entityAt(i) == null) {
      failed++;
    } else {
      parsed++;
    }
  }
  final parseMs = sw.elapsedMilliseconds;
  // Wszystkie encje naraz w pamięci (najgorszy przypadek czytnika z pamięcią podręczną).
  sw.reset();
  final m = StepModel(f);
  for (var i = 0; i < f.count; i++) {
    m.get(StepRef(f.idAt(i)));
  }
  final cacheMs = sw.elapsedMilliseconds;
  final rss2 = ProcessInfo.currentRss;
  stdout.writeln(
    jsonEncode({
      'f': path,
      'mb': bytes.length / 1e6,
      'entities': f.count,
      'index_ms': indexMs,
      'index_mb': f.indexBytes / 1e6,
      'rss_index_mb': (rss1 - rss0) / 1e6,
      'parse_all_ms': parseMs,
      'parsed': parsed,
      'failed': failed,
      'cache_all_ms': cacheMs,
      'rss_all_cached_mb': (rss2 - rss0) / 1e6,
      'max_rss_mb': ProcessInfo.maxRss / 1e6,
      'truncated': f.truncated,
      'malformed': f.malformed,
    }),
  );
}

Map<String, Object?> _survey(String path) {
  final bytes = File(path).readAsBytesSync();
  final sw = Stopwatch()..start();
  final f = StepFile.parse(bytes);
  final counts = <String, int>{};
  for (var i = 0; i < f.count; i++) {
    final t = f.typeAt(i);
    if (t.isEmpty) {
      for (final p in f.typesAt(i)) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
    } else {
      counts[t] = (counts[t] ?? 0) + 1;
    }
  }
  final indexMs = sw.elapsedMilliseconds;
  var failed = 0;
  for (var i = 0; i < f.count; i++) {
    if (f.entityAt(i) == null) failed++;
  }
  return {
    'size': bytes.length,
    'schema': f.schemas,
    'index_ms': indexMs,
    'failed': failed,
    'ms': sw.elapsedMilliseconds,
    'truncated': f.truncated,
    'malformed': f.malformed,
    'n': counts,
  };
}

/// Siatka każdego wystąpienia osobno (dotykające się bryły nie łączą wierzchołków), potem
/// krawędzie: szczelna, gdy każda krawędź ma dokładnie dwa trójkąty w przeciwnych
/// kierunkach.
Map<String, Object?> _mesh(String path, double angleDeg, double relChord) {
  final bytes = File(path).readAsBytesSync();
  final sw = Stopwatch()..start();
  final f = StepFile.parse(bytes);
  final m = StepModel(f);
  final scene = buildScene(m);
  final size = stepModelSize(m);
  final mesher = BrepMesher(
    m,
    BrepTolerance(chord: relChord * size, maxAngle: angleDeg * math.pi / 180),
    angleUnit: scene.rootUnits.radians,
    modelSize: size,
  );
  var area = 0.0, volume = 0.0, triangles = 0, badEdges = 0, edges = 0;
  var openInstances = 0;
  final openFaces = <int, int>{};
  final openEdges = <String>[];
  final lo = [double.infinity, double.infinity, double.infinity];
  final hi = [
    double.negativeInfinity,
    double.negativeInfinity,
    double.negativeInfinity,
  ];
  var skipped = 0;
  final faceBoxes = <int, List<double>>{};
  for (final inst in scene.instances) {
    final out = MeshBuilder(maxTriangles: 1 << 26);
    if (!emitTessellated(m, inst.id, inst.transform, scene.colors, out)) {
      emitBrep(
        mesher,
        inst.id,
        inst.transform,
        BrepStats.debug ? _FaceIds() : scene.colors,
        out,
      );
    }
    skipped += out.skipped;
    if (out.triangleCount == 0) continue;
    final mesh = out.build();
    final p = mesh.positions, idx = mesh.indices;
    triangles += mesh.triangleCount;
    final directed = <int, int>{};
    for (var t = 0; t < idx.length; t += 3) {
      final a = idx[t], b = idx[t + 1], c = idx[t + 2];
      final ax = p[a * 3], ay = p[a * 3 + 1], az = p[a * 3 + 2];
      final bx = p[b * 3] - ax, by = p[b * 3 + 1] - ay, bz = p[b * 3 + 2] - az;
      final cx = p[c * 3] - ax, cy = p[c * 3 + 1] - ay, cz = p[c * 3 + 2] - az;
      final nx = by * cz - bz * cy,
          ny = bz * cx - bx * cz,
          nz = bx * cy - by * cx;
      area += math.sqrt(nx * nx + ny * ny + nz * nz) / 2;
      // Objętość z twierdzenia o dywergencji: a · (b × c) / 6.
      final bx0 = p[b * 3], by0 = p[b * 3 + 1], bz0 = p[b * 3 + 2];
      final cx0 = p[c * 3], cy0 = p[c * 3 + 1], cz0 = p[c * 3 + 2];
      volume +=
          (ax * (by0 * cz0 - bz0 * cy0) +
              ay * (bz0 * cx0 - bx0 * cz0) +
              az * (bx0 * cy0 - by0 * cx0)) /
          6;
      for (final (u, v) in [(a, b), (b, c), (c, a)]) {
        final key = u * 0x4000000 + v;
        directed[key] = (directed[key] ?? 0) + 1;
      }
    }
    var bad = 0;
    for (final entry in directed.entries) {
      final u = entry.key ~/ 0x4000000, v = entry.key % 0x4000000;
      if (u > v && directed.containsKey(v * 0x4000000 + u)) continue;
      edges++;
      if (entry.value != 1 || directed[v * 0x4000000 + u] != 1) bad++;
    }
    badEdges += bad;
    if (bad > 0) openInstances++;
    if (bad > 0 && BrepStats.debug && mesh.faceColors != null) {
      // Ściany przy otwartych krawędziach (kolor trójkąta to numer ściany).
      final edgeFace = <int, int>{};
      for (var t = 0; t < idx.length; t += 3) {
        for (var k = 0; k < 3; k++) {
          final u = idx[t + k], v = idx[t + (k + 1) % 3];
          edgeFace[u * 0x4000000 + v] = mesh.faceColors![t ~/ 3];
        }
      }
      for (final entry in directed.entries) {
        final u = entry.key ~/ 0x4000000, v = entry.key % 0x4000000;
        if (entry.value != 1 || directed[v * 0x4000000 + u] != 1) {
          final f = edgeFace[entry.key]!;
          openFaces[f] = (openFaces[f] ?? 0) + 1;
          if (openEdges.length < 16) {
            openEdges.add(
              '#$f ${entry.value}/${directed[v * 0x4000000 + u] ?? 0} '
              '(${p[u * 3]},${p[u * 3 + 1]},${p[u * 3 + 2]})→'
              '(${p[v * 3]},${p[v * 3 + 1]},${p[v * 3 + 2]})',
            );
          }
        }
      }
    }
    if (BrepStats.debug && mesh.faceColors != null) {
      // Gabaryty i pole każdej ściany (do szukania ściany wystającej poza wzorzec).
      for (var t = 0; t < idx.length; t += 3) {
        final box = faceBoxes.putIfAbsent(
          mesh.faceColors![t ~/ 3],
          () => [
            double.infinity,
            double.infinity,
            double.infinity,
            double.negativeInfinity,
            double.negativeInfinity,
            double.negativeInfinity,
          ],
        );
        for (var k = 0; k < 3; k++) {
          for (var j = 0; j < 3; j++) {
            final x = p[idx[t + k] * 3 + j];
            box[j] = math.min(box[j], x);
            box[j + 3] = math.max(box[j + 3], x);
          }
        }
      }
    }
    final b = mesh.bounds();
    for (var k = 0; k < 3; k++) {
      lo[k] = math.min(lo[k], b[k]);
      hi[k] = math.max(hi[k], b[k + 3]);
    }
  }
  final s = mesher.stats;
  return {
    'ms': sw.elapsedMilliseconds,
    'size': bytes.length,
    'instances': scene.instances.length,
    'faces': s.faces,
    'meshed': s.meshedFaces,
    'unsupported': s.unsupported,
    'failed': s.failed,
    'imperfect': s.imperfect,
    'open_edges': openEdges,
    'open_faces': {
      for (final e
          in (openFaces.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)))
              .take(12))
        '#${e.key}': e.value,
    },
    'notes': s.notes.take(20).toList(),
    'repeated': s.repeatedFaces,
    'reversed': s.reversedFaces,
    'triangles': triangles,
    'skipped': skipped,
    'edges': edges,
    'bad_edges': badEdges,
    'open_instances': openInstances,
    'area': area,
    'volume': volume,
    'bbox': [...lo, ...hi],
    if (BrepStats.debug)
      'face_boxes': {for (final e in faceBoxes.entries) '#${e.key}': e.value},
    'unit_m': scene.rootUnits.metres,
  };
}

/// Kolor każdej ściany to jej numer (do szukania ścian przy otwartych krawędziach).
final class _FaceIds extends MapBase<int, int> {
  @override
  int? operator [](Object? key) => key is int ? key : null;
  @override
  void operator []=(int key, int value) {}
  @override
  void clear() {}
  @override
  Iterable<int> get keys => const [];
  @override
  int? remove(Object? key) => null;
}
