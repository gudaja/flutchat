// Próba MED-21 (f55): struktura modelu STEP — reprezentacje, złożenia z przekształceniami,
// jednostki i kolory. Wspólna dla siatki gotowej (AP242) i siatkowania brył.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_text.dart';
import 'package:flutchat/src/preview/model/step/step_parser.dart';

/// Najgłębsze zagnieżdżenie złożeń, po którym plik uznajemy za uszkodzony.
const stepMaxDepth = 64;

/// Najwięcej wystąpień brył po rozwinięciu złożeń.
const stepMaxInstances = 1 << 16;

/// Przekształcenie afiniczne 3×4 (wierszami: r00 r01 r02 tx, r10 …).
typedef StepMatrix = Float64List;

StepMatrix identityMatrix() =>
    Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]);

/// a · b (najpierw b, potem a).
StepMatrix multiply(StepMatrix a, StepMatrix b) {
  final r = Float64List(12);
  for (var i = 0; i < 3; i++) {
    for (var j = 0; j < 4; j++) {
      var v =
          a[i * 4] * b[j] + a[i * 4 + 1] * b[4 + j] + a[i * 4 + 2] * b[8 + j];
      if (j == 3) v += a[i * 4 + 3];
      r[i * 4 + j] = v;
    }
  }
  return r;
}

/// Odwrotność (null: macierz osobliwa).
StepMatrix? invert(StepMatrix m) {
  final a = m[0], b = m[1], c = m[2], d = m[4], e = m[5], f = m[6];
  final g = m[8], h = m[9], k = m[10];
  final det = a * (e * k - f * h) - b * (d * k - f * g) + c * (d * h - e * g);
  if (!(det.abs() > 1e-300) || !det.isFinite) return null;
  final r = Float64List(12);
  r[0] = (e * k - f * h) / det;
  r[1] = (c * h - b * k) / det;
  r[2] = (b * f - c * e) / det;
  r[4] = (f * g - d * k) / det;
  r[5] = (a * k - c * g) / det;
  r[6] = (c * d - a * f) / det;
  r[8] = (d * h - e * g) / det;
  r[9] = (b * g - a * h) / det;
  r[10] = (a * e - b * d) / det;
  for (var i = 0; i < 3; i++) {
    r[i * 4 + 3] =
        -(r[i * 4] * m[3] + r[i * 4 + 1] * m[7] + r[i * 4 + 2] * m[11]);
  }
  return r;
}

StepMatrix scaleMatrix(double s) =>
    Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, s, 0]);

/// Czy przekształcenie odwraca orientację (wyznacznik ujemny).
bool isMirror(StepMatrix m) =>
    m[0] * (m[5] * m[10] - m[6] * m[9]) -
        m[1] * (m[4] * m[10] - m[6] * m[8]) +
        m[2] * (m[4] * m[9] - m[5] * m[8]) <
    0;

/// Układ lokalny: początek i trzy osy jednostkowe (x, y, z).
final class StepFrame {
  StepFrame(this.origin, this.x, this.y, this.z);

  final Float64List origin;
  final Float64List x;
  final Float64List y;
  final Float64List z;

  /// Macierz z układu lokalnego do układu nadrzędnego.
  StepMatrix get matrix => Float64List.fromList([
    x[0], y[0], z[0], origin[0], //
    x[1], y[1], z[1], origin[1],
    x[2], y[2], z[2], origin[2],
  ]);
}

/// Model STEP z pamięcią encji już rozebranych.
final class StepModel {
  StepModel(this.file);

  final StepFile file;
  final Map<int, StepEntity?> _cache = {};

  /// Encje, których nie dało się użyć (brak, zły typ, złe parametry).
  int problems = 0;

  StepEntity? get(Object? ref) {
    if (ref is! StepRef) return null;
    return _cache.putIfAbsent(ref.id, () => file.entity(ref.id));
  }

  /// Liczba encji w pamięci podręcznej (do pomiarów).
  int get cached => _cache.length;

  void clearCache() => _cache.clear();

  /// Współrzędne punktu `CARTESIAN_POINT('', (x, y, z))` (brakujące osie to 0).
  Float64List? point(Object? ref) {
    final e = get(ref);
    if (e == null || e.type != 'CARTESIAN_POINT' || e.params.length < 2) {
      return null;
    }
    final c = e.params[1];
    if (c is! Float64List || c.isEmpty) return null;
    return Float64List.fromList([
      c[0],
      if (c.length > 1) c[1] else 0,
      if (c.length > 2) c[2] else 0,
    ]);
  }

  /// Kierunek `DIRECTION('', (x, y, z))` znormalizowany.
  Float64List? direction(Object? ref) {
    final e = get(ref);
    if (e == null || e.type != 'DIRECTION' || e.params.length < 2) return null;
    final c = e.params[1];
    if (c is! Float64List || c.isEmpty) return null;
    return normalized(c[0], c.length > 1 ? c[1] : 0, c.length > 2 ? c[2] : 0);
  }

  /// `AXIS2_PLACEMENT_3D(name, location, axis, ref_direction)` z domyślnymi osiami według
  /// normy (ISO 10303-42, build_axes).
  StepFrame? frame(Object? ref) {
    final e = get(ref);
    if (e == null) return null;
    if (e.type != 'AXIS2_PLACEMENT_3D' || e.params.length < 4) return null;
    final origin = point(e.params[1]);
    if (origin == null) return null;
    final z = direction(e.params[2]) ?? Float64List.fromList([0, 0, 1]);
    // Bez kierunku odniesienia: oś x, a gdy oś z to x, oś y (ISO 10303-42).
    final zIsX =
        (z[0] - 1).abs() < 1e-12 && z[1].abs() < 1e-12 && z[2].abs() < 1e-12;
    final ref0 =
        direction(e.params[3]) ??
        Float64List.fromList(zIsX ? [0, 1, 0] : [1, 0, 0]);
    final d = ref0[0] * z[0] + ref0[1] * z[1] + ref0[2] * z[2];
    final x = normalized(
      ref0[0] - d * z[0],
      ref0[1] - d * z[1],
      ref0[2] - d * z[2],
    );
    if (x == null) return null;
    final y = Float64List.fromList([
      z[1] * x[2] - z[2] * x[1],
      z[2] * x[0] - z[0] * x[2],
      z[0] * x[1] - z[1] * x[0],
    ]);
    return StepFrame(origin, x, y, z);
  }

  /// Macierz położenia: `AXIS2_PLACEMENT_3D` albo `CARTESIAN_TRANSFORMATION_OPERATOR_3D`.
  StepMatrix? placement(Object? ref) {
    final e = get(ref);
    if (e == null) return null;
    if (e.type == 'AXIS2_PLACEMENT_3D') return frame(ref)?.matrix;
    final op =
        e.part('CARTESIAN_TRANSFORMATION_OPERATOR_3D') ??
        e.part('CARTESIAN_TRANSFORMATION_OPERATOR');
    if (op != null && op.params.length >= 6) {
      // (name, description, axis1, axis2, local_origin, scale[, axis3])
      final o = point(op.params[4]);
      if (o == null) return null;
      final s = op.params[5] is num ? (op.params[5]! as num).toDouble() : 1.0;
      final x = direction(op.params[2]) ?? Float64List.fromList([1, 0, 0]);
      final y0 = direction(op.params[3]) ?? Float64List.fromList([0, 1, 0]);
      final z = op.params.length > 6
          ? direction(op.params[6]) ?? _cross(x, y0)
          : _cross(x, y0);
      final y = _cross(z, x);
      return Float64List.fromList([
        s * x[0], s * y[0], s * z[0], o[0], //
        s * x[1], s * y[1], s * z[1], o[1],
        s * x[2], s * y[2], s * z[2], o[2],
      ]);
    }
    return null;
  }
}

Float64List _cross(Float64List a, Float64List b) =>
    normalized(
      a[1] * b[2] - a[2] * b[1],
      a[2] * b[0] - a[0] * b[2],
      a[0] * b[1] - a[1] * b[0],
    ) ??
    Float64List.fromList([0, 0, 1]);

Float64List? normalized(double x, double y, double z) {
  final l = math.sqrt(x * x + y * y + z * z);
  if (!(l > 0) || !l.isFinite) return null;
  return Float64List.fromList([x / l, y / l, z / l]);
}

/// Jednostki kontekstu reprezentacji: metry na jednostkę długości i radiany na jednostkę
/// kąta płaskiego.
final class StepUnits {
  const StepUnits(this.metres, this.radians);

  final double metres;
  final double radians;

  static const millimetre = StepUnits(0.001, 1);
}

const _siPrefix = <String, double>{
  'EXA': 1e18, 'PETA': 1e15, 'TERA': 1e12, 'GIGA': 1e9, 'MEGA': 1e6, //
  'KILO': 1e3, 'HECTO': 1e2, 'DECA': 1e1, 'DECI': 1e-1, 'CENTI': 1e-2,
  'MILLI': 1e-3, 'MICRO': 1e-6, 'NANO': 1e-9, 'PICO': 1e-12,
  'FEMTO': 1e-15, 'ATTO': 1e-18,
};

/// Jednostki z `GLOBAL_UNIT_ASSIGNED_CONTEXT` kontekstu [contextRef]. Bez jednostki długości
/// zakładam milimetry (tak robi większość programów CAD).
StepUnits contextUnits(StepModel m, Object? contextRef, [int depth = 0]) {
  final ctx = m.get(contextRef);
  final assigned = ctx?.part('GLOBAL_UNIT_ASSIGNED_CONTEXT');
  var metres = 0.001;
  var radians = 1.0;
  if (assigned == null || assigned.params.isEmpty) {
    return StepUnits.millimetre;
  }
  final units = assigned.params[0];
  if (units is! List) return StepUnits.millimetre;
  for (final u in units) {
    final e = m.get(u);
    if (e == null) continue;
    final (kind, factor) = _unitFactor(m, e, depth);
    if (factor == null) continue;
    if (kind == 'LENGTH_UNIT') metres = factor;
    if (kind == 'PLANE_ANGLE_UNIT') radians = factor;
  }
  return StepUnits(metres, radians);
}

/// (rodzaj, mnożnik do metra albo radiana) dla encji jednostki.
(String?, double?) _unitFactor(StepModel m, StepEntity e, int depth) {
  if (depth > 8) return (null, null);
  final kind = e.isA('LENGTH_UNIT')
      ? 'LENGTH_UNIT'
      : e.isA('PLANE_ANGLE_UNIT')
      ? 'PLANE_ANGLE_UNIT'
      : null;
  if (kind == null) return (null, null);
  final si = e.part('SI_UNIT');
  if (si != null && si.params.length >= 2) {
    final prefix = si.params[0];
    final name = si.params[1];
    final f = prefix is StepEnum ? (_siPrefix[prefix.name] ?? 1.0) : 1.0;
    if (name is StepEnum && name.name == 'METRE') return (kind, f);
    if (name is StepEnum && name.name == 'RADIAN') return (kind, f);
    return (kind, null);
  }
  final conv = e.part('CONVERSION_BASED_UNIT');
  if (conv != null && conv.params.length >= 2) {
    // (name, conversion_factor: *_MEASURE_WITH_UNIT(wartość, jednostka bazowa))
    final measure = m.get(conv.params[1]);
    if (measure == null || measure.params.length < 2) return (kind, null);
    var value = measure.params[0];
    if (value is StepTyped) value = value.value;
    if (value is! num) return (kind, null);
    final base = m.get(measure.params[1]);
    if (base == null) return (kind, null);
    final (_, baseFactor) = _unitFactor(m, base, depth + 1);
    if (baseFactor == null) return (kind, null);
    return (kind, value * baseFactor);
  }
  return (kind, null);
}

/// Jednostka modelu dla opisu wymiarów, gdy plik ją podaje dokładnie; inaczej null
/// i współrzędne przeliczone na milimetry.
ModelUnit? modelUnitFor(double metres) {
  bool near(double a) => (metres - a).abs() <= a * 1e-9;
  if (near(1e-6)) return ModelUnit.micron;
  if (near(1e-3)) return ModelUnit.millimeter;
  if (near(1e-2)) return ModelUnit.centimeter;
  if (near(1)) return ModelUnit.meter;
  if (near(0.0254)) return ModelUnit.inch;
  if (near(0.3048)) return ModelUnit.foot;
  return null;
}

/// Reprezentacja: (items, context) z encji prostej albo części `REPRESENTATION` złożonej.
(List<Object?>, Object?)? representationOf(StepEntity e) {
  StepEntity? r;
  if (e.parts == null) {
    if (e.type.endsWith('REPRESENTATION') && e.params.length >= 3) r = e;
  } else {
    for (final p in e.parts!) {
      if (p.type.endsWith('REPRESENTATION') && p.params.length >= 3) r = p;
    }
  }
  if (r == null) return null;
  final items = r.params[1];
  if (items is! List) return null;
  return (items, r.params[2]);
}

/// Bryła albo powierzchnia do pokazania: encja [id] w układzie głównym ([transform]).
final class StepInstance {
  StepInstance(this.id, this.transform, this.units);

  final int id;
  final StepMatrix transform;

  /// Jednostki reprezentacji, z której pochodzi (kąty, tolerancje).
  final StepUnits units;
}

/// Typy encji geometrycznych, które czytniki umieją zamienić na siatkę.
const stepShapeTypes = {
  'MANIFOLD_SOLID_BREP',
  'BREP_WITH_VOIDS',
  'FACETED_BREP',
  'SHELL_BASED_SURFACE_MODEL',
  'TESSELLATED_SOLID',
  'TESSELLATED_SHELL',
  'TRIANGULATED_FACE',
  'COMPLEX_TRIANGULATED_FACE',
  'TRIANGULATED_SURFACE_SET',
  'COMPLEX_TRIANGULATED_SURFACE_SET',
};

/// Wynik przejścia po strukturze: wystąpienia brył i jednostka modelu.
final class StepScene {
  StepScene(this.instances, this.rootUnits);

  final List<StepInstance> instances;
  final StepUnits rootUnits;

  /// Kolory (0xAARRGGBB) encji: ścian, powłok, brył, elementów siatki.
  final Map<int, int> colors = {};
}

/// Przejście po złożeniach. Reprezentacje połączone `SHAPE_REPRESENTATION_RELATIONSHIP` bez
/// przekształcenia tworzą jedną grupę (część). Grupy łączą relacje z przekształceniem
/// (`REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION`, kierunek z
/// `NEXT_ASSEMBLY_USAGE_OCCURRENCE`, a bez niej rep_1 to składnik) oraz `MAPPED_ITEM`.
/// Korzenie to grupy, które nie są niczyim składnikiem. Cykl i zbyt głębokie złożenie dają
/// [FormatException], a liczba wystąpień jest ograniczona.
StepScene buildScene(StepModel m) {
  final f = m.file;
  final reps = <int>[];
  final relations = <int>[];
  final styled = <int>[];
  final sdr = <int>[];
  final nauo = <int>[];
  final cdsr = <int>[];
  final looseShapes = <int>[];
  for (var i = 0; i < f.count; i++) {
    final t = f.typeAt(i);
    switch (t) {
      case 'SHAPE_REPRESENTATION_RELATIONSHIP' || 'REPRESENTATION_RELATIONSHIP':
        relations.add(i);
      case 'STYLED_ITEM' || 'OVER_RIDING_STYLED_ITEM':
        styled.add(i);
      case 'SHAPE_DEFINITION_REPRESENTATION':
        sdr.add(i);
      case 'NEXT_ASSEMBLY_USAGE_OCCURRENCE':
        nauo.add(i);
      case 'CONTEXT_DEPENDENT_SHAPE_REPRESENTATION':
        cdsr.add(i);
      case '':
        final types = f.typesAt(i);
        if (types.contains('REPRESENTATION_RELATIONSHIP')) {
          relations.add(i);
        } else if (types.any((x) => x.endsWith('REPRESENTATION'))) {
          reps.add(i);
        }
      default:
        if (t.endsWith('REPRESENTATION')) reps.add(i);
        if (stepShapeTypes.contains(t)) looseShapes.add(i);
    }
  }

  // Grupy części (union-find po numerach encji reprezentacji).
  final parent = <int, int>{};
  int find(int x) {
    var r = x;
    while (parent[r] != null && parent[r] != r) {
      r = parent[r]!;
    }
    var y = x;
    while (parent[y] != null && parent[y] != r) {
      final next = parent[y]!;
      parent[y] = r;
      y = next;
    }
    return r;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra != rb) parent[ra] = rb;
  }

  final repIds = <int>{for (final i in reps) f.idAt(i)};
  for (final id in repIds) {
    parent[id] = id;
  }

  // Dziecko i rodzic z NAUO: reprezentacja produktu (SDR) składnika i złożenia.
  final repOfDefinition = <int, int>{};
  for (final i in sdr) {
    final e = f.entityAt(i);
    if (e == null || e.params.length < 2) continue;
    final pds = m.get(e.params[0]);
    final rep = e.params[1];
    if (pds == null || pds.params.length < 3 || rep is! StepRef) continue;
    final def = pds.params[2];
    if (def is StepRef) repOfDefinition[def.id] = rep.id;
  }

  final transformed =
      <(int, int, StepMatrix)>[]; // (rodzic, dziecko, dziecko → rodzic)
  final childOfRelation =
      <int, int>{}; // relacja → reprezentacja dziecka z NAUO
  for (final i in cdsr) {
    final e = f.entityAt(i);
    if (e == null || e.params.length < 2) continue;
    final rel = e.params[0];
    final pds = m.get(e.params[1]);
    if (rel is! StepRef || pds == null || pds.params.length < 3) continue;
    final usage = m.get(pds.params[2]);
    if (usage == null || usage.params.length < 5) continue;
    final related = usage.params[4];
    if (related is! StepRef) continue;
    final rep = repOfDefinition[related.id];
    if (rep != null) childOfRelation[rel.id] = rep;
  }

  // Najpierw relacje bez przekształcenia (grupy), potem z przekształceniem: kierunek
  // z NAUO porównuję po grupach, bo SDR może wskazywać inną reprezentację tej samej części.
  final withTransform = <(int, StepEntity, StepRef, StepRef, StepEntity)>[];
  for (final i in relations) {
    final e = f.entityAt(i);
    if (e == null) continue;
    final rr =
        e.part('REPRESENTATION_RELATIONSHIP') ??
        e.part('SHAPE_REPRESENTATION_RELATIONSHIP');
    if (rr == null || rr.params.length < 4) continue;
    final r1 = rr.params[2], r2 = rr.params[3];
    if (r1 is! StepRef || r2 is! StepRef) continue;
    if (!repIds.contains(r1.id) || !repIds.contains(r2.id)) continue;
    final withT = e.part('REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION');
    if (withT == null || withT.params.isEmpty) {
      union(r1.id, r2.id);
    } else {
      withTransform.add((f.idAt(i), e, r1, r2, withT));
    }
  }
  for (final (relId, _, r1, r2, withT) in withTransform) {
    final op = m.get(withT.params[0]);
    StepMatrix? t;
    var child = r1.id, par = r2.id;
    final fromNauo = childOfRelation[relId];
    final reversed =
        fromNauo != null &&
        repIds.contains(fromNauo) &&
        find(fromNauo) == find(r2.id) &&
        find(fromNauo) != find(r1.id);
    if (reversed) {
      child = r2.id;
      par = r1.id;
    }
    if (op != null && op.type == 'ITEM_DEFINED_TRANSFORMATION') {
      if (op.params.length < 4) continue;
      final p1 = m.placement(op.params[2]), p2 = m.placement(op.params[3]);
      if (p1 == null || p2 == null) {
        m.problems++;
        continue;
      }
      // Położenie item_1 (w rep_1) przechodzi w item_2 (w rep_2).
      final inv1 = invert(p1), inv2 = invert(p2);
      if (inv1 == null || inv2 == null) continue;
      t = reversed ? multiply(p1, inv2) : multiply(p2, inv1);
    } else {
      t = m.placement(withT.params[0]);
    }
    if (t == null) {
      m.problems++;
      continue;
    }
    transformed.add((par, child, t));
  }

  // Elementy i jednostki grup.
  final groupItems = <int, List<int>>{};
  final groupUnits = <int, StepUnits>{};
  final mapped =
      <
        int,
        List<(int, StepMatrix)>
      >{}; // grupa → (grupa dziecka, przekształcenie)
  final groupEdges = <int, List<(int, StepMatrix)>>{};
  final children = <int>{};
  for (final i in reps) {
    final e = f.entityAt(i);
    if (e == null) continue;
    final rep = representationOf(e);
    if (rep == null) continue;
    final g = find(f.idAt(i));
    final (items, ctx) = rep;
    groupUnits.putIfAbsent(g, () => contextUnits(m, ctx));
    for (final item in items) {
      if (item is! StepRef) continue;
      final ie = m.get(item);
      if (ie == null) continue;
      if (ie.types.any(stepShapeTypes.contains)) {
        (groupItems[g] ??= []).add(item.id);
      } else if (ie.type == 'MAPPED_ITEM' && ie.params.length >= 3) {
        final map = m.get(ie.params[1]);
        if (map == null || map.params.length < 2) continue;
        final origin = m.placement(map.params[0]);
        final target = m.placement(ie.params[2]);
        final mappedRep = map.params[1];
        if (origin == null || target == null || mappedRep is! StepRef) continue;
        if (!repIds.contains(mappedRep.id)) continue;
        final inv = invert(origin);
        if (inv == null) continue;
        final child = find(mappedRep.id);
        (mapped[g] ??= []).add((child, multiply(target, inv)));
        children.add(child);
      }
    }
  }
  for (final (par, child, t) in transformed) {
    final gp = find(par), gc = find(child);
    (groupEdges[gp] ??= []).add((gc, t));
    children.add(gc);
  }
  for (final entry in mapped.entries) {
    (groupEdges[entry.key] ??= []).addAll(entry.value);
  }

  final groups = <int>{for (final id in repIds) find(id)};
  final roots = [
    for (final g in groups)
      if (!children.contains(g)) g,
  ];
  // Jednostka modelu: pierwszego korzenia z bryłami (zwykle jedyny korzeń).
  final rootUnits = roots.isEmpty
      ? StepUnits.millimetre
      : groupUnits[roots.firstWhere(
              (g) => _hasShapes(g, groupItems, groupEdges),
              orElse: () => roots.first,
            )] ??
            StepUnits.millimetre;

  final instances = <StepInstance>[];
  // Ten sam element w tym samym miejscu drugi raz (np. reprezentacja podpięta i do
  // produktu, i do złożenia): pokazany raz.
  final placed = <int, List<StepMatrix>>{};
  var steps = 0;
  final path = <int>{};
  void visit(int g, StepMatrix t, int depth) {
    if (depth > stepMaxDepth) {
      throw const FormatException('za głębokie złożenie');
    }
    if (!path.add(g)) throw const FormatException('cykl złożenia');
    final units = groupUnits[g] ?? rootUnits;
    // Inna jednostka składnika niż modelu: skala do jednostki modelu.
    final scaled = units.metres == rootUnits.metres
        ? t
        : multiply(t, scaleMatrix(units.metres / rootUnits.metres));
    for (final id in groupItems[g] ?? const <int>[]) {
      if (instances.length >= stepMaxInstances ||
          ++steps > 4 * stepMaxInstances) {
        throw const FormatException('za dużo wystąpień');
      }
      final same = placed[id] ??= [];
      if (same.any((m) => _sameMatrix(m, scaled))) continue;
      same.add(scaled);
      instances.add(StepInstance(id, scaled, units));
    }
    for (final (child, ct) in groupEdges[g] ?? const <(int, StepMatrix)>[]) {
      if (++steps > 4 * stepMaxInstances) {
        throw const FormatException('za dużo wystąpień');
      }
      visit(child, multiply(t, ct), depth + 1);
    }
    path.remove(g);
  }

  for (final g in roots) {
    visit(g, identityMatrix(), 0);
  }
  if (instances.isEmpty && roots.isEmpty && groups.isNotEmpty) {
    // Same cykle, bez korzenia.
    throw const FormatException('cykl złożenia');
  }
  if (instances.isEmpty) {
    // Bryły bez reprezentacji (pliki niezgodne z normą): pokazujemy je bez przekształceń.
    // Same bryły, a bez nich elementy (ściana teselowana należąca do bryły pojawiłaby się
    // dwa razy).
    const parts = {
      'TRIANGULATED_FACE',
      'COMPLEX_TRIANGULATED_FACE',
      'TRIANGULATED_SURFACE_SET',
      'COMPLEX_TRIANGULATED_SURFACE_SET',
    };
    final solids = [
      for (final i in looseShapes)
        if (!parts.contains(f.typeAt(i))) i,
    ];
    for (final i in solids.isEmpty ? looseShapes : solids) {
      instances.add(StepInstance(f.idAt(i), identityMatrix(), rootUnits));
    }
  }

  final scene = StepScene(instances, rootUnits);
  _readColors(m, styled, scene.colors);
  return scene;
}

bool _hasShapes(
  int g,
  Map<int, List<int>> items,
  Map<int, List<(int, StepMatrix)>> edges,
) => (items[g]?.isNotEmpty ?? false) || (edges[g]?.isNotEmpty ?? false);

/// Kolory z `STYLED_ITEM(name, styles, item)`: pierwszy kolor wypełnienia powierzchni
/// (`SURFACE_STYLE_FILL_AREA` → … → `COLOUR_RGB` albo `DRAUGHTING_PRE_DEFINED_COLOUR`).
/// Style krzywych są pomijane.
void _readColors(StepModel m, List<int> styled, Map<int, int> colors) {
  final f = m.file;
  final byStyle = <int, int>{};
  for (final i in styled) {
    final e = f.entityAt(i);
    if (e == null || e.params.length < 3) continue;
    final item = e.params[2];
    if (item is! StepRef) continue;
    final styles = e.params[1];
    if (styles is! List) continue;
    for (final s in styles) {
      if (s is! StepRef) continue;
      final c = byStyle[s.id] ??= _findColour(m, s, 0) ?? 0;
      if (c != 0) {
        colors[item.id] = c;
        break;
      }
    }
  }
}

int? _findColour(StepModel m, Object? ref, int depth) {
  if (depth > 12) return null;
  final e = m.get(ref);
  if (e == null) return null;
  switch (e.type) {
    case 'COLOUR_RGB':
      if (e.params.length < 4) return null;
      final r = e.params[1], g = e.params[2], b = e.params[3];
      if (r is! num || g is! num || b is! num) return null;
      return rgbColor(r.toDouble(), g.toDouble(), b.toDouble());
    case 'DRAUGHTING_PRE_DEFINED_COLOUR':
      final name = e.params.firstOrNull;
      return switch (name) {
        'red' => 0xFFFF0000,
        'green' => 0xFF00FF00,
        'blue' => 0xFF0000FF,
        'yellow' => 0xFFFFFF00,
        'magenta' => 0xFFFF00FF,
        'cyan' => 0xFF00FFFF,
        'black' => 0xFF000000,
        'white' => 0xFFFFFFFF,
        _ => null,
      };
    case 'CURVE_STYLE' || 'POINT_STYLE' || 'SURFACE_STYLE_BOUNDARY':
      return null;
  }
  for (final p in e.params) {
    final found = _findIn(m, p, depth + 1);
    if (found != null) return found;
  }
  return null;
}

int? _findIn(StepModel m, Object? v, int depth) {
  if (v is StepRef) return _findColour(m, v, depth);
  if (v is StepTyped) return _findIn(m, v.value, depth);
  if (v is List && v is! Float64List && v is! StepRows) {
    for (final x in v) {
      final found = _findIn(m, x, depth);
      if (found != null) return found;
    }
  }
  return null;
}

bool _sameMatrix(StepMatrix a, StepMatrix b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
