// Porównanie dwóch rysunków (DWG i jego bliźniak DXF) po zbudowaniu: warstwy, przestrzenie,
// liczby elementów, granice i geometria z tolerancją. Używane przez test
// test/preview/drawing/dwg_adapter_test.dart i narzędzie tool/dwg_dxf_compare.dart.
//
// Czysty Dart (bez Fluttera), żeby narzędzie działało przez `dart run`.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_model.dart';

/// Rodzaj prymitywu po zbudowaniu.
enum PrimitiveKind { segment, curve, fill, text, point, viewport }

/// Prymityw jako etykieta (warstwa, kolor, grubość, rodzaj linii, treść tekstu) i wektor
/// liczb (współrzędne bezwzględne przestrzeni).
final class Primitive {
  Primitive(this.kind, this.label, this.values);
  final PrimitiveKind kind;
  final String label;
  final List<double> values;

  @override
  String toString() {
    final shown = values
        .take(8)
        .map((v) => v.toStringAsPrecision(8))
        .join(', ');
    return '${kind.name} [${label.replaceAll('\n', '⏎')}] ($shown${values.length > 8 ? ', …' : ''})';
  }
}

/// Wynik porównania jednej przestrzeni.
final class SpaceComparison {
  SpaceComparison(this.name);
  final String name;
  final matched = <PrimitiveKind, int>{};
  final onlyA = <Primitive>[];
  final onlyB = <Primitive>[];
  int entitiesA = 0, entitiesB = 0;
  Float64List? boundsA, boundsB;
  bool boundsEqual = false;
}

/// Wynik porównania rysunków `a` (DWG) i `b` (DXF).
final class DrawingComparison {
  final notes = <String>[];
  final spaces = <SpaceComparison>[];

  /// Warstwa → (liczba elementów w a, w b) dla warstw, które się różnią.
  final layerCounts = <String, (int, int)>{};

  bool get identical =>
      notes.isEmpty &&
      layerCounts.isEmpty &&
      spaces.every(
        (s) =>
            s.onlyA.isEmpty &&
            s.onlyB.isEmpty &&
            s.entitiesA == s.entitiesB &&
            s.boundsEqual,
      );

  String report({int examples = 6}) {
    final out = StringBuffer();
    for (final n in notes) {
      out.writeln('! $n');
    }
    layerCounts.forEach((name, c) {
      out.writeln('! warstwa $name: elementów ${c.$1} ≠ ${c.$2}');
    });
    for (final s in spaces) {
      final matched = s.matched.entries
          .map((e) => '${e.key.name} ${e.value}')
          .join(', ');
      out.writeln(
        '${s.name}: elementy ${s.entitiesA}/${s.entitiesB}, '
        'granice ${s.boundsEqual ? 'zgodne' : 'RÓŻNE ${_box(s.boundsA)} ≠ ${_box(s.boundsB)}'}, '
        'zgodne: $matched, tylko a: ${s.onlyA.length}, tylko b: ${s.onlyB.length}',
      );
      for (final (side, list) in [('a', s.onlyA), ('b', s.onlyB)]) {
        final byKind = <String, int>{};
        for (final p in list) {
          final k = '${p.kind.name} ${p.label.split('|').first}';
          byKind[k] = (byKind[k] ?? 0) + 1;
        }
        if (byKind.isNotEmpty) {
          out.writeln('  tylko $side według rodzaju: $byKind');
        }
      }
      for (final p in s.onlyA.take(examples)) {
        out.writeln('  a: $p');
      }
      if (s.onlyA.length > examples) {
        out.writeln('  a: … i ${s.onlyA.length - examples} więcej');
      }
      for (final p in s.onlyB.take(examples)) {
        out.writeln('  b: $p');
      }
      if (s.onlyB.length > examples) {
        out.writeln('  b: … i ${s.onlyB.length - examples} więcej');
      }
    }
    return out.toString();
  }
}

String _box(Float64List? b) =>
    b == null ? '-' : '(${b.map((v) => v.toStringAsPrecision(7)).join(', ')})';

/// Odcisk rysunku: na przestrzeń liczba elementów i na rodzaj prymitywu liczba i suma
/// wartości. Ten sam plik w przeglądarce (JavaScript) i natywnie ma dać ten sam odcisk
/// z dokładnością do zaokrągleń float32.
String fingerprint(Drawing d) {
  final out = StringBuffer();
  for (final s in d.spaces) {
    final byKind = <PrimitiveKind, (int, double)>{};
    for (final p in primitives(d, s)) {
      final (n, sum) = byKind[p.kind] ?? (0, 0.0);
      byKind[p.kind] = (n + 1, sum + p.values.fold(0.0, (a, b) => a + b));
    }
    out.write('${_spaceKey(s)}: ${s.entityCount} el.');
    for (final MapEntry(key: k, value: (n, sum)) in byKind.entries) {
      out.write(', ${k.name} $n Σ${sum.toStringAsFixed(2)}');
    }
    out.writeln();
  }
  return out.toString();
}

/// Porównuje rysunki. Tolerancja współrzędnych: [relative] rozmiaru przestrzeni.
DrawingComparison compareDrawings(
  Drawing a,
  Drawing b, {
  double relative = 1e-6,
}) {
  final result = DrawingComparison();
  // Warstwy: nazwy, kolory, stan i liczba elementów.
  final la = {for (final l in a.layers) l.name.toUpperCase(): l};
  final lb = {for (final l in b.layers) l.name.toUpperCase(): l};
  for (final name in {...la.keys, ...lb.keys}) {
    final x = la[name], y = lb[name];
    if (x == null || y == null) {
      result.notes.add('warstwa $name tylko w ${x == null ? 'b' : 'a'}');
      continue;
    }
    if (x.color != y.color || x.off != y.off || x.frozen != y.frozen) {
      result.notes.add(
        'warstwa $name: kolor/stan ${x.color}/${x.off}/${x.frozen} ≠ '
        '${y.color}/${y.off}/${y.frozen}',
      );
    }
    if (x.count != y.count) result.layerCounts[name] = (x.count, y.count);
  }
  // Przestrzenie: nazwy i kolejność.
  final na = [for (final s in a.spaces) _spaceKey(s)];
  final nb = [for (final s in b.spaces) _spaceKey(s)];
  if (na.join('|') != nb.join('|')) {
    result.notes.add('przestrzenie ${na.join(', ')} ≠ ${nb.join(', ')}');
  }
  if (a.units != b.units) result.notes.add('jednostki ${a.units} ≠ ${b.units}');
  for (final key in {...na, ...nb}) {
    final sa = a.spaces.where((s) => _spaceKey(s) == key).firstOrNull;
    final sb = b.spaces.where((s) => _spaceKey(s) == key).firstOrNull;
    if (sa == null || sb == null) continue;
    result.spaces.add(_compareSpace(key, a, sa, b, sb, relative));
  }
  return result;
}

String _spaceKey(DrawingSpace s) => s.model ? 'Model' : 'Arkusz „${s.name}”';

SpaceComparison _compareSpace(
  String name,
  Drawing a,
  DrawingSpace sa,
  Drawing b,
  DrawingSpace sb,
  double relative,
) {
  final c = SpaceComparison(name)
    ..entitiesA = sa.entityCount
    ..entitiesB = sb.entityCount;
  final extent = math.max(
    math.max(sa.width, sa.height),
    math.max(sb.width, sb.height),
  );
  final tol = math.max(extent * relative, 1e-9);
  c
    ..boundsA = _absolute(sa)
    ..boundsB = _absolute(sb);
  c.boundsEqual =
      sa.isEmpty == sb.isEmpty &&
      (sa.isEmpty ||
          List.generate(
            4,
            (i) => (c.boundsA![i] - c.boundsB![i]).abs() <= tol,
          ).every((x) => x));
  // Wagi krzywych (rzędu 1) pomnożone przez rozmiar: ta sama tolerancja względna.
  final pa = primitives(a, sa, weightScale: math.max(extent, 1));
  final pb = primitives(b, sb, weightScale: math.max(extent, 1));
  _match(pa, pb, tol, c);
  return c;
}

Float64List _absolute(DrawingSpace s) => Float64List.fromList([
  s.bounds[0] + s.originX,
  s.bounds[1] + s.originY,
  s.bounds[2] + s.originX,
  s.bounds[3] + s.originY,
]);

String _styleLabel(Drawing d, int style, [int linetype = -1]) {
  final s = d.styles[style];
  final pattern = linetype < 0
      ? ''
      : '|${d.linetypes[linetype].map((v) => v.toStringAsFixed(4)).join(' ')}';
  return '${d.layers[s.layer].name.toUpperCase()}|${s.color}|${s.weight}$pattern';
}

/// Prymitywy przestrzeni [s] we współrzędnych bezwzględnych; wagi krzywych razy
/// [weightScale].
List<Primitive> primitives(
  Drawing d,
  DrawingSpace s, {
  double weightScale = 1,
}) {
  final out = <Primitive>[];
  for (final t in s.tiles) {
    final ox = t.ox + s.originX, oy = t.oy + s.originY;
    void segment(String label, double x0, double y0, double x1, double y1) {
      // Odcinek bez kierunku: mniejszy koniec pierwszy.
      final swap = x1 < x0 || (x1 == x0 && y1 < y0);
      out.add(
        Primitive(
          PrimitiveKind.segment,
          label,
          swap ? [x1, y1, x0, y0] : [x0, y0, x1, y1],
        ),
      );
    }

    for (final batch in t.lines) {
      final label = _styleLabel(d, batch.style);
      final g = batch.segments;
      for (var i = 0; i + 3 < g.length; i += 4) {
        segment(label, g[i] + ox, g[i + 1] + oy, g[i + 2] + ox, g[i + 3] + oy);
      }
    }
    for (final p in t.paths) {
      final label = _styleLabel(d, p.style, p.linetype);
      final g = p.points;
      final n = g.length ~/ 2;
      final segs = p.closed ? n : n - 1;
      for (var i = 0; i < segs; i++) {
        final j = (i + 1) % n;
        segment(
          label,
          g[i * 2] + ox,
          g[i * 2 + 1] + oy,
          g[j * 2] + ox,
          g[j * 2 + 1] + oy,
        );
      }
    }
    for (final curve in t.curves) {
      final n = curve.curve;
      final values = <double>[];
      for (var i = 0; i < n.count; i++) {
        values
          ..add(n.points[i * 3] + ox)
          ..add(n.points[i * 3 + 1] + oy)
          ..add(n.points[i * 3 + 2] * weightScale);
      }
      out.add(
        Primitive(
          PrimitiveKind.curve,
          '${_styleLabel(d, curve.style, curve.linetype)}|'
          'st. ${n.degree}, ${n.count} p.',
          values,
        ),
      );
    }
    for (final f in t.fills) {
      out.add(
        Primitive(
          PrimitiveKind.fill,
          '${_styleLabel(d, f.style)}|${f.rings.join(',')}',
          [
            for (var i = 0; i + 1 < f.points.length; i += 2) ...[
              f.points[i] + ox,
              f.points[i + 1] + oy,
            ],
          ],
        ),
      );
    }
    for (final batch in t.points) {
      final label = _styleLabel(d, batch.style);
      for (var i = 0; i + 1 < batch.points.length; i += 2) {
        out.add(
          Primitive(PrimitiveKind.point, label, [
            batch.points[i] + ox,
            batch.points[i + 1] + oy,
          ]),
        );
      }
    }
    for (final text in t.texts) {
      final m = text.matrix;
      out.add(
        Primitive(
          PrimitiveKind.text,
          '${_styleLabel(d, text.style)}|${text.plain}|'
          '${text.multiline ? 'm${text.attachment}' : 'h${text.hAlign}v${text.vAlign}'}'
          '|${text.drafting ? 'shx' : 'ttf'}',
          [
            m[4] + ox,
            m[5] + oy,
            m[0],
            m[1],
            m[2],
            m[3],
            text.fitLength * text.height,
            text.boxWidth * text.height,
          ],
        ),
      );
    }
  }
  // Rzutnie arkusza: prostokąt na papierze i środek widoku w modelu (bezwzględnie).
  final model = d.spaces.firstWhere((x) => x.model);
  for (final v in s.viewports) {
    out.add(
      Primitive(PrimitiveKind.viewport, 'rzutnia', [
        v.cx + s.originX,
        v.cy + s.originY,
        v.width,
        v.height,
        v.modelX + model.originX,
        v.modelY + model.originY,
        v.scale * weightScale,
        v.twist * weightScale,
      ]),
    );
  }
  return out;
}

void _match(
  List<Primitive> a,
  List<Primitive> b,
  double tol,
  SpaceComparison c,
) {
  // Grupy po rodzaju, etykiecie i długości wektora; w grupie dopasowanie zachłanne po
  // pierwszej współrzędnej (posortowane) w oknie tolerancji.
  final groups = <String, (List<Primitive>, List<Primitive>)>{};
  String key(Primitive p) => '${p.kind.name}|${p.label}|${p.values.length}';
  for (final p in a) {
    groups.putIfAbsent(key(p), () => ([], [])).$1.add(p);
  }
  for (final p in b) {
    groups.putIfAbsent(key(p), () => ([], [])).$2.add(p);
  }
  for (final (ga, gb) in groups.values) {
    gb.sort((x, y) => x.values.first.compareTo(y.values.first));
    final used = List.filled(gb.length, false);
    for (final p in ga) {
      final x0 = p.values.first;
      // Pierwszy kandydat w oknie (wyszukiwanie binarne).
      var lo = 0, hi = gb.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (gb[mid].values.first < x0 - tol) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      var found = -1;
      for (var i = lo; i < gb.length && gb[i].values.first <= x0 + tol; i++) {
        if (used[i]) continue;
        final q = gb[i].values;
        var ok = true;
        for (var k = 0; k < q.length && ok; k++) {
          ok = (q[k] - p.values[k]).abs() <= tol;
        }
        if (ok) {
          found = i;
          break;
        }
      }
      if (found < 0) {
        c.onlyA.add(p);
      } else {
        used[found] = true;
        c.matched[p.kind] = (c.matched[p.kind] ?? 0) + 1;
      }
    }
    for (var i = 0; i < gb.length; i++) {
      if (!used[i]) c.onlyB.add(gb[i]);
    }
  }
}
