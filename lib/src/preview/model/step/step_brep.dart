// Próba MED-21 (f55): własne siatkowanie brył B-rep z prostych powierzchni (płaszczyzna,
// walec, stożek, kula, torus) z krawędziami prostymi, łukami, elipsami i B-splajnami.
// Ocena w docs/raporty/f55-proba-step.md.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';
import 'package:flutchat/src/preview/model/step/step_triangulate.dart';

/// Dokładność siatkowania: największy kąt łuku na odcinek i największe odchylenie cięciwy
/// od krzywej albo powierzchni (w jednostkach modelu).
final class BrepTolerance {
  const BrepTolerance({required this.chord, this.maxAngle = math.pi / 12});

  final double chord;
  final double maxAngle;
}

/// Statystyka siatkowania (do pomiarów i do uwagi dla użytkownika).
final class BrepStats {
  int faces = 0;
  int meshedFaces = 0;

  /// Ściany na powierzchniach, których prototyp nie umie (typ → liczba).
  final Map<String, int> unsupported = {};

  /// Ściany, których nie udało się podzielić (powód → liczba).
  final Map<String, int> failed = {};

  /// Ściany, w których trzeba było obciąć ucho na siłę.
  int forced = 0;
  int triangles = 0;

  void fail(String reason) => failed[reason] = (failed[reason] ?? 0) + 1;
}

/// Ściana po podziale: współrzędne (x, y, z kolejno) i trójkąty (indeksy w [positions]).
final class FaceMesh {
  FaceMesh(this.faceId, this.positions, this.triangles);

  final int faceId;
  final Float64List positions;
  final List<int> triangles;
}

/// Siatkowanie brył jednego modelu. Punkty krawędzi są liczone raz na krawędź, więc
/// sąsiednie ściany mają na wspólnej krawędzi te same punkty (siatka jest szczelna, jeśli
/// każda ściana się uda).
final class BrepMesher {
  BrepMesher(this.m, this.tolerance, {this.angleUnit = 1});

  final StepModel m;
  final BrepTolerance tolerance;

  /// Radiany na jednostkę kąta płaskiego z kontekstu (półkąt stożka).
  final double angleUnit;
  final BrepStats stats = BrepStats();
  final Map<int, Float64List?> _edges = {};

  /// Typ krzywej ostatniej krawędzi, której nie dało się podzielić (do statystyki).
  String? _badCurve;

  /// Ściany bryły, powłoki albo modelu powłokowego [id]. [emit] dostaje każdą udaną ścianę
  /// i informację, czy jej trójkąty trzeba odwrócić (powłoka zorientowana odwrotnie).
  void shape(int id, void Function(FaceMesh face, bool flip) emit) {
    final e = m.get(StepRef(id));
    if (e == null) return;
    switch (e.type) {
      case 'MANIFOLD_SOLID_BREP' || 'FACETED_BREP':
        if (e.params.length >= 2) _shell(e.params[1], false, emit, 0);
      case 'BREP_WITH_VOIDS':
        if (e.params.length >= 3) {
          _shell(e.params[1], false, emit, 0);
          final voids = e.params[2];
          if (voids is List) {
            for (final v in voids) {
              _shell(v, false, emit, 0);
            }
          }
        }
      case 'SHELL_BASED_SURFACE_MODEL':
        final shells = e.params.length >= 2 ? e.params[1] : null;
        if (shells is List) {
          for (final s in shells) {
            _shell(s, false, emit, 0);
          }
        }
    }
  }

  void _shell(
    Object? ref,
    bool flip,
    void Function(FaceMesh face, bool flip) emit,
    int depth,
  ) {
    final e = m.get(ref);
    if (e == null || depth > 4) return;
    switch (e.type) {
      case 'CLOSED_SHELL' || 'OPEN_SHELL':
        final faces = e.params.length >= 2 ? e.params[1] : null;
        if (faces is! List) return;
        for (final f in faces) {
          var fe = m.get(f);
          var faceFlip = flip;
          var faceId = f is StepRef ? f.id : 0;
          if (fe != null &&
              fe.type == 'ORIENTED_FACE' &&
              fe.params.length >= 4) {
            final inner = fe.params[2];
            faceFlip ^= fe.params[3] == const StepEnum('F');
            fe = m.get(inner);
            if (inner is StepRef) faceId = inner.id;
          }
          if (fe == null) continue;
          final mesh = face(faceId, fe);
          if (mesh != null) emit(mesh, faceFlip);
        }
      case 'ORIENTED_CLOSED_SHELL' || 'ORIENTED_OPEN_SHELL':
        if (e.params.length >= 4) {
          _shell(
            e.params[2],
            flip ^ (e.params[3] == const StepEnum('F')),
            emit,
            depth + 1,
          );
        }
    }
  }

  /// Ściana `ADVANCED_FACE`/`FACE_SURFACE(name, bounds, surface, same_sense)` albo
  /// `FACE(name, bounds)` (ściana płaska z wielokątów).
  FaceMesh? face(int faceId, StepEntity e) {
    stats.faces++;
    if (e.params.length < 2 || e.params[1] is! List) {
      stats.fail('zła ściana');
      return null;
    }
    final bounds = e.params[1]! as List;
    final sameSense = e.params.length < 4 || e.params[3] != const StepEnum('F');
    // Pętle jako ciągi punktów 3D wraz z numerem krawędzi (do wykrycia szwów).
    final loops = <_Loop>[];
    for (final b in bounds) {
      final be = m.get(b);
      if (be == null || be.params.length < 2) continue;
      _badCurve = null;
      final loop = _loop(be.params[1]);
      if (loop == null) {
        stats.fail('krawędź ${_badCurve ?? '?'}');
        return null;
      }
      if (loop.count > 0) loops.add(loop);
    }
    if (loops.isEmpty) {
      stats.fail('ściana bez pętli');
      return null;
    }
    final surface = e.params.length >= 3
        ? _surface(e.params[2])
        : _planeThrough(loops.first);
    if (surface == null) {
      final se = m.get(e.params.length >= 3 ? e.params[2] : null);
      final name = se == null
          ? '?'
          : se.type.isEmpty
          ? se.types.firstWhere(
              (t) => t.contains('SURFACE'),
              orElse: () => se.types.first,
            )
          : se.type;
      stats.unsupported[name] = (stats.unsupported[name] ?? 0) + 1;
      return null;
    }
    final mesh = _FaceBuilder(this, surface, loops).build();
    if (mesh == null) return null;
    final tris = mesh.$2;
    if (!sameSense) {
      for (var k = 0; k < tris.length; k += 3) {
        final t = tris[k + 1];
        tris[k + 1] = tris[k + 2];
        tris[k + 2] = t;
      }
    }
    stats.meshedFaces++;
    stats.triangles += tris.length ~/ 3;
    return FaceMesh(faceId, mesh.$1, tris);
  }

  _Loop? _loop(Object? ref) {
    final e = m.get(ref);
    if (e == null) return null;
    final loop = _Loop();
    switch (e.type) {
      case 'EDGE_LOOP':
        final edges = e.params.length >= 2 ? e.params[1] : null;
        if (edges is! List) return null;
        for (final oe in edges) {
          final o = m.get(oe);
          if (o == null || o.type != 'ORIENTED_EDGE' || o.params.length < 5) {
            return null;
          }
          final edge = o.params[3];
          if (edge is! StepRef) return null;
          final forward = o.params[4] != const StepEnum('F');
          final pts = _edgePoints(edge.id);
          if (pts == null) return null;
          final n = pts.length ~/ 3;
          // Bez ostatniego punktu: następna krawędź zaczyna się w nim.
          for (var k = 0; k < n - 1; k++) {
            final j = forward ? k : n - 1 - k;
            loop.add(pts[j * 3], pts[j * 3 + 1], pts[j * 3 + 2], edge.id);
          }
        }
      case 'POLY_LOOP':
        final pts = e.params.length >= 2 ? e.params[1] : null;
        if (pts is! List) return null;
        for (final p in pts) {
          final c = m.point(p);
          if (c == null) return null;
          loop.add(c[0], c[1], c[2], -1);
        }
      case 'VERTEX_LOOP':
        // Pętla z jednego wierzchołka (np. wierzchołek stożka): nie ogranicza obszaru.
        return loop;
      default:
        return null;
    }
    return loop;
  }

  Float64List? _vertex(Object? ref) {
    final e = m.get(ref);
    if (e == null || e.type != 'VERTEX_POINT' || e.params.length < 2) {
      return null;
    }
    return m.point(e.params[1]);
  }

  /// Punkty krawędzi `EDGE_CURVE(name, start, end, curve, same_sense)` od początku do końca
  /// (płasko x, y, z). Pierwszy i ostatni to dokładnie wierzchołki krawędzi.
  Float64List? _edgePoints(int id) {
    if (_edges.containsKey(id)) return _edges[id];
    Float64List? result;
    final e = m.get(StepRef(id));
    if (e != null && e.type == 'EDGE_CURVE' && e.params.length >= 5) {
      final a = _vertex(e.params[1]), b = _vertex(e.params[2]);
      if (a != null && b != null) {
        final closed =
            (e.params[1] is StepRef && e.params[1] == e.params[2]) ||
            (a[0] == b[0] && a[1] == b[1] && a[2] == b[2]);
        final same = e.params[4] != const StepEnum('F');
        result = _curvePoints(e.params[3], a, b, closed, same, 0);
      }
    }
    if (result == null) _badCurve ??= 'EDGE_CURVE';
    return _edges[id] = result;
  }

  Float64List? _curvePoints(
    Object? ref,
    Float64List a,
    Float64List b,
    bool closed,
    bool same,
    int depth,
  ) {
    final e = m.get(ref);
    if (e == null || depth > 4) return null;
    final out = <double>[...a];
    void end() => out.addAll(b);
    switch (e.type) {
      case 'LINE':
        if (closed) return null;
        end();
        return Float64List.fromList(out);
      case 'SURFACE_CURVE' || 'SEAM_CURVE' || 'INTERSECTION_CURVE':
        if (e.params.length < 2) return null;
        return _curvePoints(e.params[1], a, b, closed, same, depth + 1);
      case 'TRIMMED_CURVE':
        if (e.params.length < 2) return null;
        return _curvePoints(e.params[1], a, b, closed, same, depth + 1);
      case 'CIRCLE' || 'ELLIPSE':
        final f = m.frame(e.params.length >= 2 ? e.params[1] : null);
        if (f == null || e.params.length < 3 || e.params[2] is! num) {
          return null;
        }
        final r1 = (e.params[2]! as num).toDouble();
        final r2 = e.type == 'ELLIPSE' && e.params.length >= 4
            ? (e.params[3]! as num).toDouble()
            : r1;
        if (!(r1 > 0) || !(r2 > 0)) return null;
        double angle(Float64List p) {
          final dx = p[0] - f.origin[0],
              dy = p[1] - f.origin[1],
              dz = p[2] - f.origin[2];
          final x = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
          final y = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
          return math.atan2(y / r2, x / r1);
        }
        final t0 = angle(a);
        var t1 = angle(b);
        if (closed) {
          t1 = same ? t0 + 2 * math.pi : t0 - 2 * math.pi;
        } else if (same) {
          while (t1 <= t0) {
            t1 += 2 * math.pi;
          }
        } else {
          while (t1 >= t0) {
            t1 -= 2 * math.pi;
          }
        }
        final r = math.max(r1, r2);
        final step = _angleStep(r);
        final n = math.max(closed ? 3 : 1, ((t1 - t0).abs() / step).ceil());
        for (var k = 1; k < n; k++) {
          final t = t0 + (t1 - t0) * k / n;
          final c = math.cos(t) * r1, s = math.sin(t) * r2;
          for (var i = 0; i < 3; i++) {
            out.add(f.origin[i] + c * f.x[i] + s * f.y[i]);
          }
        }
        end();
        return Float64List.fromList(out);
      case 'POLYLINE':
        final pts = e.params.length >= 2 ? e.params[1] : null;
        if (pts is! List || pts.length < 2) return null;
        for (var k = 1; k < pts.length - 1; k++) {
          final p = m.point(pts[k]);
          if (p == null) return null;
          out.addAll(p);
        }
        end();
        return Float64List.fromList(out);
    }
    final spline = _BSpline.from(m, e);
    if (spline == null) {
      _badCurve = e.type.isEmpty ? e.types.join('+') : e.type;
      return null;
    }
    return spline.points(a, b, closed, same, tolerance);
  }

  double _angleStep(double r) {
    final c = tolerance.chord;
    var step = tolerance.maxAngle;
    if (r > c) {
      final byChord = 2 * math.acos(1 - c / r);
      if (byChord < step) step = byChord;
    }
    return math.max(step, 0.01);
  }

  _Surface? _surface(Object? ref) {
    final e = m.get(ref);
    if (e == null || e.params.length < 2) return null;
    final f = m.frame(e.params[1]);
    if (f == null) return null;
    double? number(int i) => e.params.length > i && e.params[i] is num
        ? (e.params[i]! as num).toDouble()
        : null;
    switch (e.type) {
      case 'PLANE':
        return _Surface.plane(f);
      case 'CYLINDRICAL_SURFACE':
        final r = number(2);
        return r != null && r > 0 ? _Surface.cylinder(f, r) : null;
      case 'CONICAL_SURFACE':
        final r = number(2), a = number(3);
        return r != null && a != null && r >= 0
            ? _Surface.cone(f, r, a * angleUnit)
            : null;
      case 'SPHERICAL_SURFACE':
        final r = number(2);
        return r != null && r > 0 ? _Surface.sphere(f, r) : null;
      case 'TOROIDAL_SURFACE' || 'DEGENERATE_TOROIDAL_SURFACE':
        final r1 = number(2), r2 = number(3);
        return r1 != null && r2 != null && r2 > 0
            ? _Surface.torus(f, r1, r2)
            : null;
    }
    return null;
  }

  /// Płaszczyzna przez pętlę (ściana `FACE` bez geometrii, np. z wielokątów).
  _Surface? _planeThrough(_Loop loop) {
    final p = loop.points;
    var nx = 0.0, ny = 0.0, nz = 0.0;
    final n = loop.count;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      nx += (p[i * 3 + 1] - p[j * 3 + 1]) * (p[i * 3 + 2] + p[j * 3 + 2]);
      ny += (p[i * 3 + 2] - p[j * 3 + 2]) * (p[i * 3] + p[j * 3]);
      nz += (p[i * 3] - p[j * 3]) * (p[i * 3 + 1] + p[j * 3 + 1]);
    }
    final z = normalized(nx, ny, nz);
    if (z == null) return null;
    final helper = z[0].abs() < 0.9
        ? Float64List.fromList([1, 0, 0])
        : Float64List.fromList([0, 1, 0]);
    final d = helper[0] * z[0] + helper[1] * z[1] + helper[2] * z[2];
    final x = normalized(
      helper[0] - d * z[0],
      helper[1] - d * z[1],
      helper[2] - d * z[2],
    )!;
    final y = Float64List.fromList([
      z[1] * x[2] - z[2] * x[1],
      z[2] * x[0] - z[0] * x[2],
      z[0] * x[1] - z[1] * x[0],
    ]);
    return _Surface.plane(
      StepFrame(Float64List.fromList([p[0], p[1], p[2]]), x, y, z),
    );
  }
}

final class _Loop {
  final List<double> _p = [];
  final List<int> edges = [];

  int get count => edges.length;
  List<double> get points => _p;

  void add(double x, double y, double z, int edge) {
    _p
      ..add(x)
      ..add(y)
      ..add(z);
    edges.add(edge);
  }
}

enum _Kind { plane, cylinder, cone, sphere, torus }

/// Powierzchnia z własną parametryzacją (u, v). Normalna S_u × S_v jest zgodna z normalną
/// powierzchni według ISO 10303-42, więc trójkąty przeciwne do wskazówek zegara w (u, v)
/// mają normalną powierzchni. u (i v torusa) to kąt pomnożony przez promień, żeby obie osie
/// miały podobną skalę.
final class _Surface {
  _Surface.plane(this.f) : kind = _Kind.plane, r = 0, r2 = 0, angle = 0;
  _Surface.cylinder(this.f, this.r) : kind = _Kind.cylinder, r2 = 0, angle = 0;
  _Surface.cone(this.f, this.r, this.angle) : kind = _Kind.cone, r2 = 0;
  _Surface.sphere(this.f, this.r) : kind = _Kind.sphere, r2 = 0, angle = 0;
  _Surface.torus(this.f, this.r, this.r2) : kind = _Kind.torus, angle = 0;

  final _Kind kind;
  final StepFrame f;
  final double r;
  final double r2;
  final double angle;

  bool get curved => kind != _Kind.plane;

  /// Skala u (promień odniesienia).
  double get uScale => switch (kind) {
    _Kind.plane => 1,
    _Kind.cylinder || _Kind.sphere => r,
    _Kind.cone => r > 1e-9 ? r : 1,
    _Kind.torus => r + r2,
  };

  double get vScale => kind == _Kind.torus ? r2 : 1;

  /// Promień okręgu u w miejscu v względem [uScale] (1 dla walca).
  double uFactor(double v) => switch (kind) {
    _Kind.plane || _Kind.cylinder => 1,
    _Kind.cone => ((r + v * math.tan(angle)) / uScale).abs(),
    _Kind.sphere => math.cos(v / r).abs(),
    _Kind.torus => ((r + r2 * math.cos(v / r2)) / uScale).abs(),
  };

  /// Okres u (0: bez okresu) i v.
  double get uPeriod => kind == _Kind.plane ? 0 : 2 * math.pi * uScale;
  double get vPeriod => kind == _Kind.torus ? 2 * math.pi * vScale : 0;

  /// Wysokość bieguna (v) dla kuli i wierzchołka stożka; NaN: brak.
  double get poleV => kind == _Kind.sphere ? math.pi / 2 * r : double.nan;

  /// (u, v) punktu; u = NaN w punkcie osobliwym (biegun kuli, wierzchołek stożka).
  (double, double) project(double x, double y, double z, double tiny) {
    final dx = x - f.origin[0], dy = y - f.origin[1], dz = z - f.origin[2];
    final lx = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
    final ly = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
    final lz = dx * f.z[0] + dy * f.z[1] + dz * f.z[2];
    if (kind == _Kind.plane) return (lx, ly);
    final rho = math.sqrt(lx * lx + ly * ly);
    final u = rho <= tiny ? double.nan : math.atan2(ly, lx) * uScale;
    return switch (kind) {
      _Kind.cylinder || _Kind.cone => (u, lz),
      _Kind.sphere => (u, math.atan2(lz, rho) * r),
      _ => (u, math.atan2(lz, rho - r) * r2),
    };
  }

  void eval(double u, double v, Float64List out, int at) {
    double cx, cy, cz;
    switch (kind) {
      case _Kind.plane:
        cx = u;
        cy = v;
        cz = 0;
      case _Kind.cylinder:
        final a = u / uScale;
        cx = r * math.cos(a);
        cy = r * math.sin(a);
        cz = v;
      case _Kind.cone:
        final a = u / uScale;
        final rr = r + v * math.tan(angle);
        cx = rr * math.cos(a);
        cy = rr * math.sin(a);
        cz = v;
      case _Kind.sphere:
        final a = u / uScale, b = v / r;
        cx = r * math.cos(b) * math.cos(a);
        cy = r * math.cos(b) * math.sin(a);
        cz = r * math.sin(b);
      case _Kind.torus:
        final a = u / uScale, b = v / r2;
        final rr = r + r2 * math.cos(b);
        cx = rr * math.cos(a);
        cy = rr * math.sin(a);
        cz = r2 * math.sin(b);
    }
    for (var i = 0; i < 3; i++) {
      out[at + i] = f.origin[i] + cx * f.x[i] + cy * f.y[i] + cz * f.z[i];
    }
  }
}

/// Podział jednej ściany: pętle → (u, v) z rozwinięciem okresów → trójkąty → zagęszczenie
/// krawędzi wewnętrznych tam, gdzie cięciwa odstaje od powierzchni.
final class _FaceBuilder {
  _FaceBuilder(this.mesher, this.s, this.loops);

  final BrepMesher mesher;
  final _Surface s;
  final List<_Loop> loops;

  final List<double> _u = [];
  final List<double> _v = [];
  final List<double> _xyz = [];

  int _point(double u, double v, double x, double y, double z) {
    _u.add(u);
    _v.add(v);
    _xyz
      ..add(x)
      ..add(y)
      ..add(z);
    return _u.length - 1;
  }

  (Float64List, List<int>)? build() {
    final stats = mesher.stats;
    final tiny = mesher.tolerance.chord * 1e-3;
    final rings = <List<int>>[];
    final wraps = <int>[];
    for (final loop in loops) {
      final r = _unwrap(loop, tiny);
      if (r == null) {
        stats.fail('pętla w punkcie osobliwym');
        return null;
      }
      rings.add(r.$1);
      wraps.add(r.$2);
    }
    final period = s.uPeriod;
    final wrapping = [
      for (var i = 0; i < rings.length; i++)
        if (wraps[i] != 0) i,
    ];
    List<List<int>> polygons;
    if (wrapping.isEmpty) {
      polygons = rings;
    } else if (wrapping.length == 2 && period > 0) {
      polygons = _joinWrapping(rings, wrapping, wraps);
    } else if (wrapping.length == 1 && s.kind == _Kind.sphere) {
      stats.fail('czapa kuli bez szwu');
      return null;
    } else {
      stats.fail('pętle owinięte bez szwu');
      return null;
    }
    // Brzeg zewnętrzny: pierścień o największym polu; otwory przesunięte o okres do jego
    // zakresu.
    var outer = 0;
    var best = -1.0;
    for (var i = 0; i < polygons.length; i++) {
      final a = ringArea(_u, _v, polygons[i]).abs();
      if (a > best) {
        best = a;
        outer = i;
      }
    }
    if (outer != 0) {
      final o = polygons.removeAt(outer);
      polygons.insert(0, o);
    }
    if (polygons.length > 1) _shiftHoles(polygons);
    final us = Float64List.fromList(_u), vs = Float64List.fromList(_v);
    final t = triangulateRings(us, vs, polygons);
    if (t == null || t.triangles.isEmpty) {
      stats.fail('trójkątowanie');
      return null;
    }
    if (t.forced > 0) stats.forced++;
    final tris = t.triangles;
    _refine(tris, split: s.curved);
    return (Float64List.fromList(_xyz), tris);
  }

  /// Punkty pętli w (u, v): każdy następny u (i v torusa) najbliższy poprzedniemu. Punkt
  /// osobliwy (biegun) dostaje dwie kopie: z u poprzedniego i następnego punktu, a gdy
  /// pętla przez niego przechodzi, przesunięcie następnych o okres wybieram tak, żeby pętla
  /// się zamknęła. Wynik: indeksy punktów i liczba owinięć (0: pętla zamknięta w (u, v)).
  (List<int>, int)? _unwrap(_Loop loop, double tiny) {
    final n = loop.count;
    final p = loop.points;
    final rawU = Float64List(n), rawV = Float64List(n);
    var start = -1;
    var singular = 0;
    for (var i = 0; i < n; i++) {
      final (u, v) = s.project(p[i * 3], p[i * 3 + 1], p[i * 3 + 2], tiny);
      rawU[i] = u;
      rawV[i] = v;
      if (u.isNaN) {
        singular++;
      } else if (start < 0) {
        start = i;
      }
    }
    if (start < 0) return null;
    final pu = s.uPeriod, pv = s.vPeriod;
    double near(double value, double ref, double period) {
      if (period == 0) return value;
      return value - period * ((value - ref) / period).roundToDouble();
    }

    // Przesunięcia po punktach osobliwych: próbuję -1, 0, +1 okres dla każdego (do 3).
    final options = singular == 0
        ? 1
        : math.pow(3, math.min(singular, 3)).toInt();
    final mark = _u.length;
    (List<int>, int, int) attempt(int option) {
      _truncate(mark);
      final ring = <int>[];
      var code = option;
      var lastU = rawU[start], lastV = rawV[start];
      final firstU = lastU, firstV = lastV;
      var pendingSingular = -1;
      for (var k = 0; k < n; k++) {
        final i = (start + k) % n;
        if (rawU[i].isNaN) {
          ring.add(
            _point(lastU, rawV[i], p[i * 3], p[i * 3 + 1], p[i * 3 + 2]),
          );
          pendingSingular = i;
          continue;
        }
        var u = near(rawU[i], lastU, pu);
        final v = near(rawV[i], lastV, pv);
        if (pendingSingular >= 0) {
          final shift = (code % 3) - 1;
          code ~/= 3;
          u += shift * pu;
          if (u != lastU) {
            final j = pendingSingular;
            ring.add(_point(u, rawV[j], p[j * 3], p[j * 3 + 1], p[j * 3 + 2]));
          }
          pendingSingular = -1;
        }
        ring.add(_point(u, v, p[i * 3], p[i * 3 + 1], p[i * 3 + 2]));
        lastU = u;
        lastV = v;
      }
      if (pendingSingular >= 0) {
        // Ostatni punkt osobliwy przed powrotem do początku.
        final shift = (code % 3) - 1;
        final u = near(firstU, lastU, pu) + shift * pu;
        final j = pendingSingular;
        if (u != lastU) {
          ring.add(_point(u, rawV[j], p[j * 3], p[j * 3 + 1], p[j * 3 + 2]));
        }
        lastU = u;
      }
      final backU = near(firstU, lastU, pu), backV = near(firstV, lastV, pv);
      final wu = pu == 0 ? 0 : ((backU - firstU) / pu).round();
      final wv = pv == 0 ? 0 : ((backV - firstV) / pv).round();
      return (ring, wu, wv);
    }

    var best = -1;
    var bestWrap = 1 << 30;
    (List<int>, int, int)? last;
    for (var option = 0; option < options; option++) {
      last = attempt(option);
      final (_, wu, wv) = last;
      if (wv != 0) continue; // owinięcie w v torusa: nieobsługiwane
      if (wu.abs() < bestWrap.abs()) {
        bestWrap = wu;
        best = option;
      }
      if (wu == 0) break;
    }
    if (best < 0) return null;
    if (best != options - 1 && bestWrap != 0) last = attempt(best);
    if (last!.$3 != 0) return null;
    return (last.$1, last.$2);
  }

  void _truncate(int length) {
    _u.length = length;
    _v.length = length;
    _xyz.length = length * 3;
  }

  /// Dwie pętle owinięte dookoła (pas walca bez szwu): jeden wielokąt z cięciem między
  /// nimi. Cięcie przechodzi dwa razy przez te same punkty 3D, więc siatka zostaje szczelna.
  List<List<int>> _joinWrapping(
    List<List<int>> rings,
    List<int> wrapping,
    List<int> wraps,
  ) {
    final period = s.uPeriod;
    final a = rings[wrapping[0]];
    var b = rings[wrapping[1]];
    final wa = wraps[wrapping[0]];
    // Pętla a: od a0 do a0 + wa·okres (kopia a0 na końcu).
    final a0 = a.first;
    final ring = <int>[...a];
    final aEndU = _u[a0] + wa * period;
    ring.add(_copy(a0, aEndU - _u[a0]));
    // Pętla b od punktu najbliższego (w u) końcowi a, przesunięta w okolice aEndU.
    var bs = 0;
    var bestD = double.infinity;
    for (var k = 0; k < b.length; k++) {
      final d = _modDist(_u[b[k]] - aEndU, period);
      if (d < bestD) {
        bestD = d;
        bs = k;
      }
    }
    final shift0 = aEndU - _u[b[bs]];
    final shift = period * (shift0 / period).roundToDouble();
    var wb = wraps[wrapping[1]];
    if (wb == wa) {
      // Obie pętle owinięte w tę samą stronę: drugą przechodzę od tyłu.
      b = b.reversed.toList();
      bs = b.length - 1 - bs;
      wb = -wb;
    }
    for (var k = 0; k < b.length; k++) {
      final idx = b[(bs + k) % b.length];
      // Punkty b za zawinięciem pętli dostają przesunięcie o jej owinięcie.
      final extra = (bs + k) >= b.length ? wb * period : 0.0;
      ring.add(_copy(idx, shift + extra));
    }
    ring.add(_copy(b[bs], shift + wb * period));
    final result = <List<int>>[ring];
    for (var i = 0; i < rings.length; i++) {
      if (!wrapping.contains(i)) result.add(rings[i]);
    }
    return result;
  }

  int _copy(int i, double du) =>
      _point(_u[i] + du, _v[i], _xyz[i * 3], _xyz[i * 3 + 1], _xyz[i * 3 + 2]);

  double _modDist(double d, double period) {
    final r = d - period * (d / period).roundToDouble();
    return r.abs();
  }

  void _shiftHoles(List<List<int>> polygons) {
    final outer = polygons.first;
    for (final (period, isU) in [(s.uPeriod, true), (s.vPeriod, false)]) {
      if (period == 0) continue;
      final values = isU ? _u : _v;
      var lo = double.infinity, hi = double.negativeInfinity;
      for (final i in outer) {
        lo = math.min(lo, values[i]);
        hi = math.max(hi, values[i]);
      }
      for (final hole in polygons.skip(1)) {
        var mid = 0.0;
        for (final i in hole) {
          mid += values[i];
        }
        mid /= hole.length;
        var shift = 0.0;
        while (mid + shift < lo && shift < 10 * period) {
          shift += period;
        }
        while (mid + shift > hi && shift > -10 * period) {
          shift -= period;
        }
        if (shift == 0) continue;
        for (var k = 0; k < hole.length; k++) {
          final i = hole[k];
          hole[k] = _point(
            _u[i] + (isU ? shift : 0),
            _v[i] + (isU ? 0 : shift),
            _xyz[i * 3],
            _xyz[i * 3 + 1],
            _xyz[i * 3 + 2],
          );
        }
      }
    }
  }

  /// Zagęszczanie: najpierw zamiany przekątnych do trójkątowania Delaunaya w (u, v)
  /// (brzeg zostaje), potem rundy dzielenia krawędzi wewnętrznych od najdłuższej, gdy
  /// środek na powierzchni odstaje od cięciwy o więcej niż tolerancja albo krawędź obejmuje
  /// większy kąt niż dopuszczalny, i znów zamiany. Krawędzi brzegowych nie dzielę (należą też
  /// do sąsiedniej ściany), więc szczelność się nie zmienia.
  void _refine(List<int> tris, {required bool split}) {
    final tol = mesher.tolerance.chord;
    final maxU = mesher.tolerance.maxAngle * s.uScale;
    final maxV = s.kind == _Kind.torus || s.kind == _Kind.sphere
        ? mesher.tolerance.maxAngle * (s.kind == _Kind.torus ? s.r2 : s.r)
        : double.infinity;
    final owner = <int, int>{}; // krawędź skierowana a→b → trójkąt
    int key(int a, int b) => a * 0x4000000 + b;
    void own(int t) {
      for (var k = 0; k < 3; k++) {
        owner[key(tris[t * 3 + k], tris[t * 3 + (k + 1) % 3])] = t;
      }
    }

    for (var t = 0; t < tris.length ~/ 3; t++) {
      own(t);
    }
    final stack = <int>[];
    void flipAll() {
      var guard = 0;
      while (stack.isNotEmpty && guard++ < 200000) {
        final b = stack.removeLast(), a = stack.removeLast();
        final t1 = owner[key(a, b)], t2 = owner[key(b, a)];
        if (t1 == null || t2 == null) continue;
        final c = _third(tris, t1, a, b), d = _third(tris, t2, b, a);
        if (c == d) continue;
        if (!_inCircle(a, b, c, d)) continue;
        // Nowe trójkąty (a, d, c) i (d, b, c) muszą mieć dodatnie pole (czworokąt wypukły).
        if (!(_orient(a, d, c) > 0) || !(_orient(d, b, c) > 0)) continue;
        owner
          ..remove(key(a, b))
          ..remove(key(b, a));
        _set(tris, t1, a, d, c);
        _set(tris, t2, d, b, c);
        own(t1);
        own(t2);
        stack.addAll([a, d, d, b, b, c, c, a]);
      }
      stack.clear();
    }

    for (final k in owner.keys) {
      stack
        ..add(k ~/ 0x4000000)
        ..add(k % 0x4000000);
    }
    flipAll();
    // Płaszczyzna: same zamiany (usuwają trójkąty o zerowym polu z punktów współliniowych).
    if (!split) return;

    final mid = Float64List(3);
    final budget = 20000 + _u.length * 4;
    var added = 0;
    bool needsSplit(int a, int b) {
      // Kąt w u liczę na rzeczywistym promieniu w tym miejscu (przy biegunie kuli maleje
      // do zera), inaczej podział przy biegunie nigdy się nie kończy.
      final du = (_u[a] - _u[b]).abs() * s.uFactor((_v[a] + _v[b]) / 2);
      final dv = (_v[a] - _v[b]).abs();
      if (du > maxU * 1.0001 || dv > maxV * 1.0001) return true;
      s.eval((_u[a] + _u[b]) / 2, (_v[a] + _v[b]) / 2, mid, 0);
      final ex = mid[0] - (_xyz[a * 3] + _xyz[b * 3]) / 2;
      final ey = mid[1] - (_xyz[a * 3 + 1] + _xyz[b * 3 + 1]) / 2;
      final ez = mid[2] - (_xyz[a * 3 + 2] + _xyz[b * 3 + 2]) / 2;
      return ex * ex + ey * ey + ez * ez > tol * tol;
    }

    while (added < budget) {
      final candidates = <(double, int, int)>[];
      for (final k in owner.keys) {
        final a = k ~/ 0x4000000, b = k % 0x4000000;
        if (a > b || !owner.containsKey(key(b, a))) continue;
        if (!needsSplit(a, b)) continue;
        final du = _u[a] - _u[b], dv = _v[a] - _v[b];
        candidates.add((du * du + dv * dv, a, b));
      }
      if (candidates.isEmpty) break;
      candidates.sort((x, y) => y.$1.compareTo(x.$1));
      for (final (_, a, b) in candidates) {
        if (added >= budget) break;
        final t1 = owner[key(a, b)], t2 = owner[key(b, a)];
        if (t1 == null || t2 == null) continue;
        final mu = (_u[a] + _u[b]) / 2, mv = (_v[a] + _v[b]) / 2;
        s.eval(mu, mv, mid, 0);
        final c = _third(tris, t1, a, b), d = _third(tris, t2, b, a);
        final mIdx = _point(mu, mv, mid[0], mid[1], mid[2]);
        added++;
        owner
          ..remove(key(a, b))
          ..remove(key(b, a));
        // t1 = (a, b, c) → (a, m, c) i (m, b, c); t2 = (b, a, d) → (b, m, d) i (m, a, d).
        _set(tris, t1, a, mIdx, c);
        final t3 = tris.length ~/ 3;
        tris.addAll([mIdx, b, c]);
        _set(tris, t2, b, mIdx, d);
        final t4 = tris.length ~/ 3;
        tris.addAll([mIdx, a, d]);
        own(t1);
        own(t3);
        own(t2);
        own(t4);
        stack.addAll([a, c, c, b, b, d, d, a, mIdx, c, mIdx, d]);
      }
      flipAll();
    }
  }

  double _orient(int a, int b, int c) =>
      (_u[b] - _u[a]) * (_v[c] - _v[a]) - (_v[b] - _v[a]) * (_u[c] - _u[a]);

  /// Czy [d] leży wewnątrz okręgu opisanego na trójkącie (a, b, c) przeciwnym do wskazówek
  /// zegara (z zapasem na zaokrąglenia, żeby zamiany się nie zapętlały).
  bool _inCircle(int a, int b, int c, int d) {
    final adx = _u[a] - _u[d], ady = _v[a] - _v[d];
    final bdx = _u[b] - _u[d], bdy = _v[b] - _v[d];
    final cdx = _u[c] - _u[d], cdy = _v[c] - _v[d];
    final ad = adx * adx + ady * ady;
    final bd = bdx * bdx + bdy * bdy;
    final cd = cdx * cdx + cdy * cdy;
    final det =
        adx * (bdy * cd - bd * cdy) -
        ady * (bdx * cd - bd * cdx) +
        ad * (bdx * cdy - bdy * cdx);
    final scale = (ad + bd + cd) * (ad + bd + cd);
    return det > 1e-12 * scale;
  }

  int _third(List<int> tris, int t, int a, int b) {
    for (var k = 0; k < 3; k++) {
      final x = tris[t * 3 + k];
      if (x != a && x != b) return x;
    }
    return a;
  }

  void _set(List<int> tris, int t, int a, int b, int c) {
    tris[t * 3] = a;
    tris[t * 3 + 1] = b;
    tris[t * 3 + 2] = c;
  }
}

/// Krzywa B-spline (także wymierna) z `B_SPLINE_CURVE_WITH_KNOTS` albo encji złożonej.
final class _BSpline {
  _BSpline(this.degree, this.ctrl, this.weights, this.knots);

  final int degree;
  final Float64List ctrl; // x, y, z
  final Float64List? weights;
  final Float64List knots; // rozwinięte krotnościami

  static _BSpline? from(StepModel m, StepEntity e) {
    StepEntity? curve, withKnots;
    if (e.type == 'B_SPLINE_CURVE_WITH_KNOTS') {
      curve = e;
      withKnots = e;
    } else if (e.type.isEmpty) {
      curve = e.part('B_SPLINE_CURVE');
      withKnots = e.part('B_SPLINE_CURVE_WITH_KNOTS');
    }
    if (curve == null || withKnots == null) return null;
    // Prosta: (name, degree, ctrl, form, closed, self, mults, knots, spec);
    // w złożonej B_SPLINE_CURVE(degree, ctrl, form, closed, self) i
    // B_SPLINE_CURVE_WITH_KNOTS(mults, knots, spec).
    final simple = identical(curve, withKnots);
    final dIdx = simple ? 1 : 0;
    final kIdx = simple ? 6 : 0;
    if (curve.params.length < dIdx + 2 || withKnots.params.length < kIdx + 2) {
      return null;
    }
    final degree = curve.params[dIdx];
    final pts = curve.params[dIdx + 1];
    final mults = withKnots.params[kIdx];
    final ks = withKnots.params[kIdx + 1];
    if (degree is! int || pts is! List || mults is! List || ks is! List) {
      return null;
    }
    if (degree < 1 ||
        degree > 25 ||
        pts.length < 2 ||
        mults.length != ks.length) {
      return null;
    }
    final ctrl = Float64List(pts.length * 3);
    for (var i = 0; i < pts.length; i++) {
      final p = m.point(pts[i]);
      if (p == null) return null;
      ctrl.setAll(i * 3, p);
    }
    final knots = <double>[];
    for (var i = 0; i < ks.length; i++) {
      final mult = mults[i], k = ks[i];
      if (mult is! num || k is! num || mult < 1 || mult > degree + 1) {
        return null;
      }
      for (var j = 0; j < mult; j++) {
        knots.add(k.toDouble());
      }
    }
    if (knots.length != pts.length + degree + 1) return null;
    Float64List? weights;
    final rational = e.part('RATIONAL_B_SPLINE_CURVE');
    if (rational != null && rational.params.isNotEmpty) {
      final w = rational.params[0];
      if (w is! List || w.length != pts.length) return null;
      weights = Float64List.fromList([
        for (final x in w)
          if (x is num) x.toDouble() else 1.0,
      ]);
    }
    return _BSpline(degree, ctrl, weights, Float64List.fromList(knots));
  }

  double get tMin => knots[degree];
  double get tMax => knots[knots.length - degree - 1];

  /// Punkt w [t] (de Boor, we współrzędnych jednorodnych dla wymiernej).
  void eval(double t, Float64List out) {
    final p = degree;
    final n = ctrl.length ~/ 3;
    var span = p;
    while (span < n - 1 && t >= knots[span + 1]) {
      span++;
    }
    final d = Float64List((p + 1) * 4);
    for (var j = 0; j <= p; j++) {
      final i = span - p + j;
      final w = weights?[i] ?? 1.0;
      d[j * 4] = ctrl[i * 3] * w;
      d[j * 4 + 1] = ctrl[i * 3 + 1] * w;
      d[j * 4 + 2] = ctrl[i * 3 + 2] * w;
      d[j * 4 + 3] = w;
    }
    for (var r = 1; r <= p; r++) {
      for (var j = p; j >= r; j--) {
        final i = span - p + j;
        final den = knots[i + p - r + 1] - knots[i];
        final alpha = den == 0 ? 0.0 : (t - knots[i]) / den;
        for (var c = 0; c < 4; c++) {
          d[j * 4 + c] =
              (1 - alpha) * d[(j - 1) * 4 + c] + alpha * d[j * 4 + c];
        }
      }
    }
    final w = d[p * 4 + 3];
    out[0] = d[p * 4] / w;
    out[1] = d[p * 4 + 1] / w;
    out[2] = d[p * 4 + 2] / w;
  }

  /// Parametr punktu najbliższego [q]: próbki, potem zawężanie przedziału.
  double project(Float64List q) {
    final samples = math.max(64, ctrl.length ~/ 3 * 8);
    final pt = Float64List(3);
    double dist(double t) {
      eval(t, pt);
      final dx = pt[0] - q[0], dy = pt[1] - q[1], dz = pt[2] - q[2];
      return dx * dx + dy * dy + dz * dz;
    }

    var best = tMin;
    var bestD = double.infinity;
    for (var i = 0; i <= samples; i++) {
      final t = tMin + (tMax - tMin) * i / samples;
      final dd = dist(t);
      if (dd < bestD) {
        bestD = dd;
        best = t;
      }
    }
    var lo = math.max(tMin, best - (tMax - tMin) / samples);
    var hi = math.min(tMax, best + (tMax - tMin) / samples);
    for (var it = 0; it < 60; it++) {
      final m1 = lo + (hi - lo) / 3, m2 = hi - (hi - lo) / 3;
      if (dist(m1) < dist(m2)) {
        hi = m2;
      } else {
        lo = m1;
      }
    }
    return (lo + hi) / 2;
  }

  Float64List points(
    Float64List a,
    Float64List b,
    bool closed,
    bool same,
    BrepTolerance tol,
  ) {
    double t0, t1;
    if (closed) {
      t0 = same ? tMin : tMax;
      t1 = same ? tMax : tMin;
    } else {
      t0 = project(a);
      t1 = project(b);
    }
    final spans = knots.length - 2 * degree - 1;
    final fraction = ((t1 - t0) / (tMax - tMin)).abs();
    final n = math.max(
      2,
      math.min(2000, (math.max(spans, 1) * (degree + 1) * 4 * fraction).ceil()),
    );
    final out = Float64List(3 * (n + 1));
    out.setAll(0, a);
    final pt = Float64List(3);
    for (var k = 1; k < n; k++) {
      eval(t0 + (t1 - t0) * k / n, pt);
      out.setAll(k * 3, pt);
    }
    out.setAll(n * 3, b);
    return out;
  }
}
