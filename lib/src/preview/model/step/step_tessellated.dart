// Próba MED-21 (f55): siatka gotowa z AP242 (ISO 10303-42, geometria teselowana):
// TESSELLATED_SOLID/SHELL, TRIANGULATED_FACE, COMPLEX_TRIANGULATED_FACE,
// TRIANGULATED_SURFACE_SET i COMPLEX_TRIANGULATED_SURFACE_SET.
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';

/// Dodaje do [out] siatkę elementu [id] w układzie [t]. [color] to kolor nadrzędny (bryły),
/// a kolor samego elementu z [colors] ma pierwszeństwo. Zwraca false, gdy encja nie jest
/// elementem teselowanym.
bool emitTessellated(
  StepModel m,
  int id,
  StepMatrix t,
  Map<int, int> colors,
  MeshBuilder out, {
  int color = 0,
  int depth = 0,
}) {
  final e = m.get(StepRef(id));
  if (e == null || depth > 4) return false;
  final own = colors[id] ?? color;
  switch (e.type) {
    case 'TESSELLATED_SOLID' || 'TESSELLATED_SHELL':
      final items = e.params.length >= 2 ? e.params[1] : null;
      if (items is! List) return false;
      final cache = <int, Int32List>{};
      for (final item in items) {
        if (item is! StepRef) continue;
        _face(m, item.id, t, colors, out, own, cache);
      }
      return true;
    case 'TRIANGULATED_FACE' ||
        'COMPLEX_TRIANGULATED_FACE' ||
        'TRIANGULATED_SURFACE_SET' ||
        'COMPLEX_TRIANGULATED_SURFACE_SET':
      _face(m, id, t, colors, out, own, {});
      return true;
  }
  return false;
}

void _face(
  StepModel m,
  int id,
  StepMatrix t,
  Map<int, int> colors,
  MeshBuilder out,
  int parentColor,
  Map<int, Int32List> cache,
) {
  final e = m.get(StepRef(id));
  if (e == null) return;
  final color = colors[id] ?? parentColor;
  // Wspólne: (name, coordinates, pnmax, normals, …). Ściana ma jeszcze geometric_link.
  final isFace = e.type.endsWith('_FACE');
  final complex = e.type.startsWith('COMPLEX_');
  final pnIdx = isFace ? 5 : 4;
  if (e.params.length < pnIdx + (complex ? 3 : 2)) {
    m.problems++;
    return;
  }
  final coordsRef = e.params[1];
  if (coordsRef is! StepRef) return;
  final vertices = cache[coordsRef.id] ??= _coordinates(m, coordsRef, t, out);
  final pnindex = e.params[pnIdx];
  int vertex(num local) {
    // Indeksy w pliku liczą się od 1; pnindex (jeśli niepusty) mapuje je na punkty listy.
    var i = local.toInt() - 1;
    if (pnindex is List && pnindex.isNotEmpty) {
      if (i < 0 || i >= pnindex.length) return -1;
      final mapped = pnindex[i];
      if (mapped is! num) return -1;
      i = mapped.toInt() - 1;
    }
    if (i < 0 || i >= vertices.length) return -1;
    return vertices[i];
  }

  final mirror = isMirror(t);
  void triangle(num a, num b, num c) {
    final va = vertex(a), vb = vertex(b), vc = vertex(c);
    if (va < 0 || vb < 0 || vc < 0) {
      out.skipped++;
      return;
    }
    if (mirror) {
      out.addTriangle(va, vc, vb, color);
    } else {
      out.addTriangle(va, vb, vc, color);
    }
  }

  if (!complex) {
    final tris = e.params[pnIdx + 1];
    if (tris is StepRows && tris.width == 3) {
      final f = tris.flat;
      for (var k = 0; k + 2 < f.length; k += 3) {
        triangle(f[k], f[k + 1], f[k + 2]);
      }
    } else if (tris is List) {
      for (final tri in tris) {
        if (tri is List && tri.length == 3) {
          final a = tri[0], b = tri[1], c = tri[2];
          if (a is num && b is num && c is num) triangle(a, b, c);
        }
      }
    }
    return;
  }
  // Pasy: trójkąt k z punktów k, k+1, k+2, co drugi odwrócony. Wachlarze: (f0, fk, fk+1).
  final strips = e.params[pnIdx + 1], fans = e.params[pnIdx + 2];
  for (final strip in _rows(strips)) {
    for (var k = 0; k + 2 < strip.length; k++) {
      if (k.isEven) {
        triangle(strip[k], strip[k + 1], strip[k + 2]);
      } else {
        triangle(strip[k + 1], strip[k], strip[k + 2]);
      }
    }
  }
  for (final fan in _rows(fans)) {
    for (var k = 1; k + 1 < fan.length; k++) {
      triangle(fan[0], fan[k], fan[k + 1]);
    }
  }
}

Iterable<List<double>> _rows(Object? v) sync* {
  if (v is StepRows) {
    for (var i = 0; i < v.length; i++) {
      yield v[i];
    }
  } else if (v is List) {
    for (final row in v) {
      if (row is Float64List) yield row;
    }
  }
}

/// Punkty `COORDINATES_LIST(name, npoints, ((x, y, z), …))` przekształcone i dodane do
/// siatki; wynik to indeksy wierzchołków w [out] (-1: punkt uszkodzony).
Int32List _coordinates(
  StepModel m,
  StepRef ref,
  StepMatrix t,
  MeshBuilder out,
) {
  final e = m.get(ref);
  if (e == null || e.type != 'COORDINATES_LIST' || e.params.length < 3) {
    m.problems++;
    return Int32List(0);
  }
  final list = e.params[2];
  final rows = list is StepRows && list.width == 3
      ? list
      : list is List
      ? list
      : const <Object?>[];
  final result = Int32List(rows.length);
  for (var i = 0; i < rows.length; i++) {
    final p = rows[i];
    if (p is! Float64List || p.length != 3) {
      result[i] = -1;
      continue;
    }
    final x = p[0], y = p[1], z = p[2];
    result[i] = out.addVertex(
      t[0] * x + t[1] * y + t[2] * z + t[3],
      t[4] * x + t[5] * y + t[6] * z + t[7],
      t[8] * x + t[9] * y + t[10] * z + t[11],
    );
  }
  return result;
}
