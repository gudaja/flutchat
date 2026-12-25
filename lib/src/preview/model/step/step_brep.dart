// Własne siatkowanie brył B-rep z pliku STEP: krawędzie dzielone raz (sąsiednie ściany
// mają te same punkty, więc siatka jest szczelna), ściany trójkątowane w parametrach
// powierzchni (step_triangulate.dart) i zagęszczane do tolerancji.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/step/step_geometry.dart';
import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';
import 'package:flutchat/src/preview/model/step/step_triangulate.dart';

export 'package:flutchat/src/preview/model/step/step_geometry.dart'
    show BrepTolerance;

/// Statystyka siatkowania (do pomiarów i do uwagi dla użytkownika).
final class BrepStats {
  int faces = 0;
  int meshedFaces = 0;

  /// Ściany powtórzone (ten sam kształt w innym miejscu), policzone raz.
  int repeatedFaces = 0;

  /// Ściany na powierzchniach, których czytnik nie umie (typ → liczba).
  final Map<String, int> unsupported = {};

  /// Ściany, których nie udało się podzielić (powód → liczba).
  final Map<String, int> failed = {};

  /// Ściany, w których nie odtworzono części brzegu albo zabrakło punktów zagęszczenia.
  int imperfect = 0;
  int triangles = 0;

  /// Ściany, w których znak `same_sense` przeczył kierunkowi pętli (poprawione).
  int reversedFaces = 0;

  /// Ściany pominięte: nieobsługiwane i nieudane.
  int get skippedFaces =>
      unsupported.values.fold(0, (a, b) => a + b) +
      failed.values.fold(0, (a, b) => a + b);

  void fail(String reason) {
    failed[reason] = (failed[reason] ?? 0) + 1;
    if (debug) notes.add('#$current $reason');
  }

  /// Bez pamięci powtórzeń (tylko w pomiarach).
  static bool noRepeats = false;

  /// Bez uzgadniania kierunków ścian w bryle (tylko w pomiarach).
  static bool noOrient = false;

  /// Zrzut danych jednej ściany (tylko w pomiarach).
  static void Function(Map<String, Object?>)? dump;
  static int dumpFace = -1;

  /// Ściana w toku (do opisów w pomiarach).
  int current = 0;

  /// Opisy ścian niedokładnych (tylko w pomiarach).
  static bool debug = false;
  final List<String> notes = [];
}

/// Ściana po podziale: współrzędne (x, y, z kolejno) i trójkąty (indeksy w [positions]).
final class FaceMesh {
  FaceMesh(this.faceId, this.positions, this.triangles);

  final int faceId;
  final Float64List positions;
  final Int32List triangles;
}

/// Siatkowanie brył jednego modelu. Punkty krawędzi są liczone raz na krawędź, więc
/// sąsiednie ściany mają na wspólnej krawędzi te same punkty (siatka jest szczelna, jeśli
/// każda ściana się uda). Ściany o tym samym kształcie (np. kulki obudowy BGA) są
/// trójkątowane raz, a bryły użyte w kilku miejscach złożenia liczone raz.
final class BrepMesher {
  BrepMesher(
    this.m,
    this.tolerance, {
    double angleUnit = 1,
    this.modelSize = 1,
    this.pointBudget = 1 << 24,
  }) : geo = GeometryReader(m, angleUnit: angleUnit);

  final StepModel m;
  final BrepTolerance tolerance;
  final GeometryReader geo;

  /// Przekątna modelu: skala tolerancji łączenia punktów.
  final double modelSize;

  /// Najwięcej punktów zagęszczenia na cały model (limit pamięci i czasu).
  int pointBudget;

  final BrepStats stats = BrepStats();
  final Map<int, Float64List?> _edges = {};
  final Map<int, List<int>> _shapeEdges = {};

  /// Przerwanie (limit czasu): [shapeSteps] nie liczy dalszych ścian, tylko oddaje
  /// policzone.
  bool stop = false;
  Set<int>? _collect;

  /// Krawędzie bryły [id] do rysowania (bez szwów), po [shapeSteps].
  List<int> shapeEdges(int id) => _shapeEdges[id] ?? const [];

  /// Punkty krawędzi [id] (x, y, z kolejno), jeśli udało się ją podzielić.
  Float64List? edgePoints(int id) => _edges[id];
  final Map<int, List<(FaceMesh, bool)>> _shapes = {};
  final Map<int, _Cached> _repeats = {};

  /// Ściany bryły, powłoki albo modelu powłokowego [id]. [emit] dostaje każdą udaną ścianę
  /// i informację, czy jej trójkąty trzeba odwrócić (powłoka zorientowana odwrotnie).
  /// Kroki: jeden po każdej ścianie (dzielenie pracy na web).
  Iterable<void> shapeSteps(
    int id,
    void Function(FaceMesh face, bool flip) emit,
  ) sync* {
    final cached = _shapes[id];
    if (cached != null) {
      for (final (face, flip) in cached) {
        emit(face, flip);
      }
      return;
    }
    final faces = <(int, StepEntity, bool)>[];
    final e = m.get(StepRef(id));
    if (e == null) return;
    final solid =
        e.type == 'MANIFOLD_SOLID_BREP' ||
        e.type == 'FACETED_BREP' ||
        e.type == 'BREP_WITH_VOIDS';
    switch (e.type) {
      case 'MANIFOLD_SOLID_BREP' || 'FACETED_BREP':
        if (e.params.length >= 2) _shell(e.params[1], false, faces, 0);
      case 'BREP_WITH_VOIDS':
        if (e.params.length >= 3) {
          _shell(e.params[1], false, faces, 0);
          final voids = e.params[2];
          if (voids is List) {
            for (final v in voids) {
              _shell(v, false, faces, 0);
            }
          }
        }
      case 'SHELL_BASED_SURFACE_MODEL':
        final shells = e.params.length >= 2 ? e.params[1] : null;
        if (shells is List) {
          for (final s in shells) {
            _shell(s, false, faces, 0);
          }
        }
    }
    final meshes = <FaceMesh>[];
    final ids = <Int32List>[];
    final flips = <bool>[];
    final welder = _Welder(modelSize * 1e-9);
    final skippedBefore = stats.skippedFaces;
    final edges = <int>{};
    var complete = true;
    for (final (faceId, fe, flip) in faces) {
      if (stop) {
        complete = false;
        break;
      }
      _collect = edges;
      final mesh = face(faceId, fe);
      _collect = null;
      if (mesh != null) {
        ids.add(welder.weld(mesh.positions));
        meshes.add(mesh);
        flips.add(flip);
      }
      yield null;
    }
    // Kierunki ścian uzgadniam w całej bryle, więc ściany wychodzą dopiero na końcu.
    final fixed = BrepStats.noOrient
        ? flips
        : orientFaces(
            [for (final f in meshes) f.positions],
            [for (final f in meshes) f.triangles],
            ids,
            flips,
            closed: solid && complete && stats.skippedFaces == skippedBefore,
          );
    final out = <(FaceMesh, bool)>[
      for (var i = 0; i < meshes.length; i++) (meshes[i], fixed[i]),
    ];
    _shapeEdges[id] = edges.toList();
    for (final (mesh, flip) in out) {
      emit(mesh, flip);
    }
    _shapes[id] = out;
  }

  /// To samo co [shapeSteps], bez kroków.
  void shape(int id, void Function(FaceMesh face, bool flip) emit) {
    for (final _ in shapeSteps(id, emit)) {}
  }

  void _shell(
    Object? ref,
    bool flip,
    List<(int, StepEntity, bool)> out,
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
          var guard = 0;
          while (fe != null &&
              fe.type == 'ORIENTED_FACE' &&
              fe.params.length >= 4 &&
              guard++ < 4) {
            final inner = fe.params[2];
            faceFlip ^= fe.params[3] == const StepEnum('F');
            fe = m.get(inner);
            if (inner is StepRef) faceId = inner.id;
          }
          if (fe == null) continue;
          out.add((faceId, fe, faceFlip));
        }
      case 'ORIENTED_CLOSED_SHELL' || 'ORIENTED_OPEN_SHELL':
        if (e.params.length >= 4) {
          _shell(
            e.params[2],
            flip ^ (e.params[3] == const StepEnum('F')),
            out,
            depth + 1,
          );
        }
    }
  }

  /// Ściana `ADVANCED_FACE`/`FACE_SURFACE(name, bounds, surface, same_sense)` albo
  /// `FACE(name, bounds)` (ściana płaska z wielokątów).
  FaceMesh? face(int faceId, StepEntity e) {
    stats.faces++;
    stats.current = faceId;
    if (e.params.length < 2 || e.params[1] is! List) {
      stats.fail('zła ściana');
      return null;
    }
    final bounds = e.params[1]! as List;
    var sameSense = e.params.length < 4 || e.params[3] != const StepEnum('F');
    final loops = <_Loop>[];
    for (final b in bounds) {
      final be = m.get(b);
      if (be == null || be.params.length < 2) continue;
      geo.badCurve = null;
      final loop = _loop(be.params[1]);
      final collect = _collect;
      if (loop != null && collect != null) {
        for (final id in loop.edges) {
          if (!loop.seams.contains(id)) collect.add(id);
        }
      }
      if (loop == null) {
        stats.fail('krawędź ${geo.badCurve ?? '?'}');
        return null;
      }
      loop
        ..outer = be.type == 'FACE_OUTER_BOUND'
        ..forward = be.params.length < 3 || be.params[2] != const StepEnum('F');
      if (loop.count > 0) loops.add(loop);
    }
    if (loops.isEmpty) {
      stats.fail('ściana bez pętli');
      return null;
    }
    StepSurface? surface;
    if (e.params.length >= 3) {
      final ref = e.params[2];
      surface = geo.surface(ref);
      if (ref is StepRef && geo.flipped.contains(ref.id)) {
        sameSense = !sameSense;
      }
      if (surface == null) {
        final se = m.get(ref);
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
    } else {
      surface = _planeThrough(loops.first);
      if (surface == null) {
        stats.fail('ściana bez płaszczyzny');
        return null;
      }
    }
    if (surface is ParametricSurface) {
      final t = tolerance.chord * 0.05;
      surface.hitTolerance2 = t * t;
    }
    if (loops.length == 1) loops.first.outer = true;

    // Powtórzenie kształtu: te same pętle w układzie lokalnym tej samej powierzchni.
    final key = BrepStats.noRepeats
        ? null
        : _repeatKey(surface, loops, sameSense);
    if (key != null) {
      final hit = _repeats[key.$1];
      if (hit != null && hit.matches(key.$2)) {
        stats.meshedFaces++;
        stats.repeatedFaces++;
        stats.triangles += hit.triangles.length ~/ 3;
        return hit.apply(faceId, surface.frame!, loops);
      }
    }
    if (pointBudget <= 0) {
      stats.fail('limit punktów');
      return null;
    }
    final builder = _FaceBuilder(this, surface, loops, sameSense);
    final result = builder.build();
    if (result == null) return null;
    stats.meshedFaces++;
    stats.triangles += result.triangles.length ~/ 3;
    if (builder.imperfect) {
      stats.imperfect++;
      if (BrepStats.debug) {
        stats.notes.add(
          '#$faceId ${surface.runtimeType} ${surface.shapeKey} '
          'pętle ${loops.map((l) => l.count).join('/')} ${builder.note}',
        );
      }
    }
    final mesh = FaceMesh(faceId, result.positions, result.triangles);
    if (key != null) {
      _repeats[key.$1] = _Cached(
        key.$2,
        result.triangles,
        result.sources,
        _toLocal(surface.frame!, result.positions, result.sources),
      );
    }
    return mesh;
  }

  /// Klucz powtórzenia: (skrót, współrzędne lokalne punktów pętli).
  (int, Float64List)? _repeatKey(
    StepSurface surface,
    List<_Loop> loops,
    bool sameSense,
  ) {
    final shape = surface.shapeKey;
    final f = surface.frame;
    if (shape == null || f == null) return null;
    var total = 0;
    for (final l in loops) {
      total += l.count;
    }
    if (total < 3 || total > 100000) return null;
    final local = Float64List(total * 3);
    var at = 0;
    for (final l in loops) {
      final p = l.points;
      for (var i = 0; i < l.count; i++) {
        final dx = p[i * 3] - f.origin[0];
        final dy = p[i * 3 + 1] - f.origin[1];
        final dz = p[i * 3 + 2] - f.origin[2];
        local[at++] = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
        local[at++] = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
        local[at++] = dx * f.z[0] + dy * f.z[1] + dz * f.z[2];
      }
    }
    final q = tolerance.chord * 1e-2;
    var h = shape.hashCode ^ (sameSense ? 0x5bd1e995 : 0);
    for (final l in loops) {
      h = (h * 31 + l.count * 2 + (l.forward ? 1 : 0)) & 0x3fffffff;
    }
    for (var i = 0; i < local.length; i++) {
      h = (h * 31 + (local[i] / q).round().hashCode) & 0x3fffffff;
    }
    h = (h * 31 + shape.hashCode) & 0x3fffffff;
    return (h, local);
  }

  Float64List _toLocal(StepFrame f, Float64List p, Int32List sources) {
    final out = Float64List(p.length);
    for (var i = 0; i < p.length ~/ 3; i++) {
      final dx = p[i * 3] - f.origin[0];
      final dy = p[i * 3 + 1] - f.origin[1];
      final dz = p[i * 3 + 2] - f.origin[2];
      out[i * 3] = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
      out[i * 3 + 1] = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
      out[i * 3 + 2] = dx * f.z[0] + dy * f.z[1] + dz * f.z[2];
    }
    return out;
  }

  _Loop? _loop(Object? ref) {
    final e = m.get(ref);
    if (e == null) return null;
    final loop = _Loop();
    switch (e.type) {
      case 'EDGE_LOOP':
        final edges = e.params.length >= 2 ? e.params[1] : null;
        if (edges is! List) return null;
        final seen = <int>{};
        for (final oe in edges) {
          final o = m.get(oe);
          if (o == null || o.type != 'ORIENTED_EDGE' || o.params.length < 5) {
            return null;
          }
          final edge = o.params[3];
          if (edge is! StepRef) return null;
          if (!seen.add(edge.id)) {
            loop.seam = true;
            loop.seams.add(edge.id);
          }
          loop.edges.add(edge.id);
          final forward = o.params[4] != const StepEnum('F');
          final pts = _edgePoints(edge.id);
          if (pts == null) return null;
          final n = pts.length ~/ 3;
          // Bez ostatniego punktu: następna krawędź zaczyna się w nim.
          for (var k = 0; k < n - 1; k++) {
            final j = forward ? k : n - 1 - k;
            loop.add(pts[j * 3], pts[j * 3 + 1], pts[j * 3 + 2]);
          }
        }
      case 'POLY_LOOP':
        final pts = e.params.length >= 2 ? e.params[1] : null;
        if (pts is! List) return null;
        for (final p in pts) {
          final c = m.point(p);
          if (c == null) return null;
          loop.add(c[0], c[1], c[2]);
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
    final p = m.point(e.params[1]);
    if (p == null || !p[0].isFinite || !p[1].isFinite || !p[2].isFinite) {
      return null;
    }
    return p;
  }

  /// Punkty krawędzi `EDGE_CURVE(name, start, end, curve, same_sense)` od początku do końca
  /// (płasko x, y, z). Pierwszy i ostatni to dokładnie wierzchołki krawędzi.
  Float64List? _edgePoints(int id) {
    if (_edges.containsKey(id)) return _edges[id];
    _edges[id] = null;
    Float64List? result;
    final e = m.get(StepRef(id));
    if (e != null && e.type == 'EDGE_CURVE' && e.params.length >= 5) {
      final a = _vertex(e.params[1]), b = _vertex(e.params[2]);
      if (a != null && b != null) {
        final same = e.params[4] != const StepEnum('F');
        final closed =
            (e.params[1] is StepRef && e.params[1] == e.params[2]) ||
            (a[0] == b[0] && a[1] == b[1] && a[2] == b[2]);
        final curve = geo.curve(e.params[3]);
        if (curve != null) result = _discretize(curve, a, b, closed, same);
      }
    }
    if (result == null) geo.badCurve ??= 'EDGE_CURVE';
    return _edges[id] = result;
  }

  Float64List? _discretize(
    StepCurve c,
    Float64List a,
    Float64List b,
    bool closed,
    bool same,
  ) {
    if (c is LineCurve) {
      if (closed) return null;
      return Float64List.fromList([...a, ...b]);
    }
    var t0 = c.project(a);
    var t1 = c.project(b);
    final period = c.period;
    if (period > 0) {
      if (closed) {
        t1 = same ? t0 + period : t0 - period;
      } else if (same) {
        while (t1 <= t0) {
          t1 += period;
        }
        while (t1 - t0 > period) {
          t1 -= period;
        }
      } else {
        while (t1 >= t0) {
          t1 -= period;
        }
        while (t0 - t1 > period) {
          t1 += period;
        }
      }
    } else if (closed) {
      t0 = same ? c.tMin : c.tMax;
      t1 = same ? c.tMax : c.tMin;
    }
    if (!t0.isFinite || !t1.isFinite) return null;
    final out = <double>[...a];
    c.sample(t0, t1, tolerance, out);
    out.addAll(b);
    for (final x in out) {
      if (!x.isFinite) return null;
    }
    return Float64List.fromList(out);
  }

  /// Płaszczyzna przez pętlę (ściana `FACE` bez geometrii, np. z wielokątów).
  StepSurface? _planeThrough(_Loop loop) {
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
    return AnalyticSurface(
      AnalyticKind.plane,
      StepFrame(Float64List.fromList([p[0], p[1], p[2]]), x, y, z),
    );
  }
}

/// Łączenie punktów bliższych niż tolerancja (np. dwa wierzchołki w tym samym miejscu).
final class _Welder {
  _Welder(double tol) : _cell = tol > 0 ? tol : 1e-12;

  final double _cell;
  final Map<int, List<int>> _grid = {};
  final List<double> _points = [];

  int _key(int x, int y, int z) =>
      ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) & 0x3fffffff;

  /// Przesuwa punkty [p] na punkty już znane w promieniu tolerancji; wynik to numery
  /// punktów w spawarce (wspólne dla wszystkich ścian bryły).
  Int32List weld(Float64List p) {
    final c = _cell;
    final c2 = c * c;
    final ids = Int32List(p.length ~/ 3);
    for (var i = 0; i < p.length ~/ 3; i++) {
      final x = p[i * 3], y = p[i * 3 + 1], z = p[i * 3 + 2];
      final gx = (x / c).floor(), gy = (y / c).floor(), gz = (z / c).floor();
      var found = -1;
      for (var dx = -1; dx <= 1 && found < 0; dx++) {
        for (var dy = -1; dy <= 1 && found < 0; dy++) {
          for (var dz = -1; dz <= 1 && found < 0; dz++) {
            final list = _grid[_key(gx + dx, gy + dy, gz + dz)];
            if (list == null) continue;
            for (final j in list) {
              final ex = _points[j * 3] - x,
                  ey = _points[j * 3 + 1] - y,
                  ez = _points[j * 3 + 2] - z;
              if (ex * ex + ey * ey + ez * ez <= c2) {
                found = j;
                break;
              }
            }
          }
        }
      }
      if (found >= 0) {
        p[i * 3] = _points[found * 3];
        p[i * 3 + 1] = _points[found * 3 + 1];
        p[i * 3 + 2] = _points[found * 3 + 2];
        ids[i] = found;
      } else {
        final j = _points.length ~/ 3;
        _points
          ..add(x)
          ..add(y)
          ..add(z);
        (_grid[_key(gx, gy, gz)] ??= []).add(j);
        ids[i] = j;
      }
    }
    return ids;
  }
}

/// Uzgadnia kierunki ścian jednej bryły: ściana, której krawędzie brzegu biegną w tę samą
/// stronę co u sąsiadów (zamiast przeciwnie), ma w pliku odwrócony znak `same_sense`
/// i dostaje odwrócone trójkąty. Odwracam tylko ściany, z którymi nie zgadza się większość
/// wspólnych krawędzi; potem, jeśli cała zamknięta bryła ma ujemną objętość, odwracam
/// wszystkie jej ściany. [ids] to numery punktów ze spawarki.
List<bool> orientFaces(
  List<Float64List> positions,
  List<Int32List> triangles,
  List<Int32List> ids,
  List<bool> flips, {
  required bool closed,
}) {
  final n = flips.length;
  final flip = List<bool>.of(flips);
  // Krawędzie brzegu każdej ściany: skierowane pary numerów punktów bez pary odwrotnej
  // w tej samej ścianie.
  final owners =
      <int, List<int>>{}; // klucz krawędzi bez kierunku → ściany·2 + kierunek
  int key(int a, int b) => a < b ? a * 0x100000000 + b : b * 0x100000000 + a;
  for (var f = 0; f < n; f++) {
    final t = triangles[f], id = ids[f];
    final directed = <int, int>{};
    for (var k = 0; k < t.length; k += 3) {
      for (var e = 0; e < 3; e++) {
        final a = id[t[k + e]], b = id[t[k + (e + 1) % 3]];
        if (a == b) continue;
        final dk = a * 0x100000000 + b;
        directed[dk] = (directed[dk] ?? 0) + 1;
      }
    }
    for (final entry in directed.entries) {
      final a = entry.key ~/ 0x100000000, b = entry.key % 0x100000000;
      final back = directed[b * 0x100000000 + a] ?? 0;
      if (entry.value <= back) continue;
      (owners[key(a, b)] ??= []).add(f * 2 + (a < b ? 0 : 1));
    }
  }
  // Głosy sąsiadów: +1, gdy krawędź biegnie przeciwnie (zgodnie), −1, gdy tak samo.
  final votes = List<Map<int, int>>.generate(n, (_) => {});
  for (final list in owners.values) {
    if (list.length != 2) continue;
    final f = list[0] ~/ 2, g = list[1] ~/ 2;
    if (f == g) continue;
    final agree = (list[0] & 1) != (list[1] & 1) ? 1 : -1;
    votes[f][g] = (votes[f][g] ?? 0) + agree;
    votes[g][f] = (votes[g][f] ?? 0) + agree;
  }
  var changed = true;
  for (var pass = 0; pass < 8 && changed; pass++) {
    changed = false;
    for (var f = 0; f < n; f++) {
      var score = 0, total = 0;
      for (final MapEntry(key: g, value: v) in votes[f].entries) {
        final same = flip[f] == flip[g];
        score += same ? v : -v;
        total += v.abs();
      }
      // Odwracam tylko przy wyraźnej przewadze krawędzi niezgodnych.
      if (total >= 2 && score * 2 <= -total) {
        flip[f] = !flip[f];
        changed = true;
      }
    }
  }
  if (closed) {
    var volume = 0.0;
    for (var f = 0; f < n; f++) {
      final p = positions[f], t = triangles[f];
      var v = 0.0;
      for (var k = 0; k < t.length; k += 3) {
        final a = t[k] * 3, b = t[k + 1] * 3, c = t[k + 2] * 3;
        v +=
            p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) +
            p[a + 1] * (p[b + 2] * p[c] - p[b] * p[c + 2]) +
            p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c]);
      }
      volume += flip[f] ? -v : v;
    }
    if (volume < 0) {
      for (var f = 0; f < n; f++) {
        flip[f] = !flip[f];
      }
    }
  }
  return flip;
}

/// Ściana policzona wcześniej, do użycia w innym miejscu: trójkąty, źródła punktów
/// (numer punktu pętli albo −1) i współrzędne lokalne.
final class _Cached {
  _Cached(this.loopsLocal, this.triangles, this.sources, this.local);

  final Float64List loopsLocal;
  final Int32List triangles;
  final Int32List sources;
  final Float64List local;

  bool matches(Float64List other) {
    if (other.length != loopsLocal.length) return false;
    var scale = 0.0;
    for (final x in loopsLocal) {
      scale = math.max(scale, x.abs());
    }
    final tol = 1e-9 * (scale + 1e-300);
    for (var i = 0; i < other.length; i++) {
      if ((other[i] - loopsLocal[i]).abs() > tol) return false;
    }
    return true;
  }

  FaceMesh apply(int faceId, StepFrame f, List<_Loop> loops) {
    // Punkty pętli bieżącej ściany po kolei (dokładnie te same co sąsiednich ścian).
    final all = <double>[];
    for (final l in loops) {
      all.addAll(l.points);
    }
    final n = sources.length;
    final p = Float64List(n * 3);
    for (var i = 0; i < n; i++) {
      final s = sources[i];
      if (s >= 0) {
        p[i * 3] = all[s * 3];
        p[i * 3 + 1] = all[s * 3 + 1];
        p[i * 3 + 2] = all[s * 3 + 2];
      } else {
        final x = local[i * 3], y = local[i * 3 + 1], z = local[i * 3 + 2];
        for (var k = 0; k < 3; k++) {
          p[i * 3 + k] = f.origin[k] + x * f.x[k] + y * f.y[k] + z * f.z[k];
        }
      }
    }
    return FaceMesh(faceId, p, triangles);
  }
}

final class _Loop {
  final List<double> points = [];
  bool outer = false;
  bool forward = true;

  /// Pętla przechodzi tą samą krawędzią dwa razy (szew powierzchni okresowej).
  bool seam = false;

  /// Krawędzie pętli (`EDGE_CURVE`) i te z nich, które są szwami.
  final List<int> edges = [];
  final Set<int> seams = {};

  int get count => points.length ~/ 3;

  void add(double x, double y, double z) {
    points
      ..add(x)
      ..add(y)
      ..add(z);
  }
}

/// Wynik podziału ściany: punkty, trójkąty i źródło każdego punktu (numer punktu pętli
/// albo −1 dla punktów policzonych z powierzchni).
final class _FaceResult {
  _FaceResult(this.positions, this.triangles, this.sources);

  final Float64List positions;
  final Int32List triangles;
  final Int32List sources;
}

/// Pierścień w (u, v): numery punktów, owinięcia wokół okresów i pole ze znakiem.
final class _Ring {
  _Ring(this.points, this.wu, this.wv, this.area);

  final List<int> points;
  final int wu;
  final int wv;
  final double area;
}

/// Podział jednej ściany: punkty pętli → (u, v) z rozwinięciem okresów i biegunów →
/// obszar (pierścienie) → trójkątowanie z ograniczeniami → zagęszczanie.
final class _FaceBuilder implements CdtRefiner {
  _FaceBuilder(this.mesher, this.s, this.loops, this.sameSense);

  final BrepMesher mesher;
  final StepSurface s;
  final List<_Loop> loops;

  /// Zgodność normalnej ściany z normalną powierzchni; poprawiana według pętli.
  bool sameSense;

  /// Część brzegu nieodtworzona albo za mało punktów zagęszczenia.
  bool imperfect = false;
  String note = '';

  // Punkty obszaru: (u, v), położenie i źródło (numer punktu pętli albo −1).
  final List<double> _u = [];
  final List<double> _v = [];
  final List<double> _xyz = [];
  final List<int> _src = [];

  // Surowe (u, v) punktów pętli (NaN: biegun) i przesunięcie numeracji pętli.
  late final List<Float64List> _rawU;
  late final List<Float64List> _rawV;
  late final List<int> _offset;

  BrepStats get stats => mesher.stats;
  BrepTolerance get tol => mesher.tolerance;

  int _point(double u, double v, double x, double y, double z, int src) {
    _u.add(u);
    _v.add(v);
    _xyz
      ..add(x)
      ..add(y)
      ..add(z);
    _src.add(src);
    return _u.length - 1;
  }

  int _loopPoint(int loop, int i, double u, double v) {
    final p = loops[loop].points;
    return _point(
      u,
      v,
      p[i * 3],
      p[i * 3 + 1],
      p[i * 3 + 2],
      _offset[loop] + i,
    );
  }

  void _projectAll() {
    _rawU = [];
    _rawV = [];
    _offset = [];
    var off = 0;
    final q = Float64List(3);
    for (final l in loops) {
      _offset.add(off);
      off += l.count;
      final n = l.count;
      final ru = Float64List(n), rv = Float64List(n);
      var hu = double.nan, hv = double.nan;
      for (var i = 0; i < n; i++) {
        q[0] = l.points[i * 3];
        q[1] = l.points[i * 3 + 1];
        q[2] = l.points[i * 3 + 2];
        final (u, v) = s.project(q, hu, hv);
        ru[i] = u;
        rv[i] = v;
        if (u.isFinite && v.isFinite) {
          hu = u;
          hv = v;
        }
      }
      _rawU.add(ru);
      _rawV.add(rv);
    }
  }

  static double _near(double value, double ref, double period) {
    if (period == 0 || !ref.isFinite) return value;
    return value - period * ((value - ref) / period).roundToDouble();
  }

  /// Odstęp kopii bieguna i punktów cięcia w (u, v).
  double _spacing(int axis) {
    final period = axis == 0 ? s.uPeriod : s.vPeriod;
    final steps = math.max(8, (2 * math.pi / tol.maxAngle).ceil());
    if (period > 0) return period / steps;
    final surface = s;
    if (surface is ParametricSurface) {
      return axis == 0
          ? (surface.s1 - surface.s0) * surface.su / steps
          : (surface.t1 - surface.t0) * surface.sv / steps;
    }
    return double.infinity;
  }

  /// Kopie bieguna (punkt `src` pętli) od (u0, v0) do (u1, v1) bez końców.
  void _poleRun(
    List<int> ring,
    double u0,
    double v0,
    double u1,
    double v1,
    int loop,
    int i,
    int axis,
  ) {
    final d = axis == 0 ? (u1 - u0).abs() : (v1 - v0).abs();
    final n = (d / _spacing(axis)).ceil();
    for (var k = 1; k < n; k++) {
      ring.add(
        _loopPoint(loop, i, u0 + (u1 - u0) * k / n, v0 + (v1 - v0) * k / n),
      );
    }
  }

  /// Pierścień pętli [loop] od punktu [start]; [option] wybiera przesunięcia o okres po
  /// biegunach (cyfry trójkowe: 0 bez przesunięcia, 1 −okres, 2 +okres).
  _Ring _unwrap(int loop, int start, int option) {
    final ru = _rawU[loop], rv = _rawV[loop];
    final n = ru.length;
    final pu = s.uPeriod, pv = s.vPeriod;
    final ring = <int>[];
    var code = option;
    int shift() {
      final d = code % 3;
      code ~/= 3;
      return d == 0 ? 0 : (d == 1 ? -1 : 1);
    }

    var lastU = ru[start], lastV = rv[start];
    final firstU = lastU, firstV = lastV;
    var pending = -1;
    var pendingAxis = 0;
    for (var k = 0; k < n; k++) {
      final i = (start + k) % n;
      final a = ru[i], b = rv[i];
      if (a.isNaN || b.isNaN) {
        final cu = a.isNaN ? lastU : _near(a, lastU, pu);
        final cv = b.isNaN ? lastV : _near(b, lastV, pv);
        ring.add(_loopPoint(loop, i, cu, cv));
        lastU = cu;
        lastV = cv;
        pending = i;
        pendingAxis = a.isNaN ? 0 : 1;
        continue;
      }
      var u = _near(a, lastU, pu);
      var v = _near(b, lastV, pv);
      if (pending >= 0) {
        if (pendingAxis == 0) {
          if (pu > 0) u += shift() * pu;
          _poleRun(ring, lastU, lastV, u, lastV, loop, pending, 0);
          if (u != lastU) ring.add(_loopPoint(loop, pending, u, lastV));
        } else {
          if (pv > 0) v += shift() * pv;
          _poleRun(ring, lastU, lastV, lastU, v, loop, pending, 1);
          if (v != lastV) ring.add(_loopPoint(loop, pending, lastU, v));
        }
        pending = -1;
      }
      ring.add(_loopPoint(loop, i, u, v));
      lastU = u;
      lastV = v;
    }
    var backU = _near(firstU, lastU, pu), backV = _near(firstV, lastV, pv);
    if (pending >= 0) {
      if (pendingAxis == 0) {
        if (pu > 0) backU += shift() * pu;
        _poleRun(ring, lastU, lastV, backU, lastV, loop, pending, 0);
        if (backU != lastU) ring.add(_loopPoint(loop, pending, backU, lastV));
      } else {
        if (pv > 0) backV += shift() * pv;
        _poleRun(ring, lastU, lastV, lastU, backV, loop, pending, 1);
        if (backV != lastV) ring.add(_loopPoint(loop, pending, lastU, backV));
      }
    }
    final wu = pu == 0 ? 0 : ((backU - firstU) / pu).round();
    final wv = pv == 0 ? 0 : ((backV - firstV) / pv).round();
    return _Ring(ring, wu, wv, ringArea(_u, _v, ring));
  }

  /// Orientacja pętli w (u, v): +1, gdy wnętrze ściany jest po jej lewej stronie.
  int _sign(int loop) => (loops[loop].forward ? 1 : -1) * (sameSense ? 1 : -1);

  /// Najlepszy pierścień pętli: zamknięty, a przy niejednoznacznym biegunie zgodny
  /// z orientacją (brzeg zewnętrzny przeciwnie do wskazówek zegara, otwór zgodnie).
  _Ring? _bestRing(int loop, int start, int expected) {
    final ru = _rawU[loop], rv = _rawV[loop];
    var singular = 0;
    for (var i = 0; i < ru.length; i++) {
      if ((ru[i].isNaN && s.uPeriod > 0) || (rv[i].isNaN && s.vPeriod > 0)) {
        singular++;
      }
    }
    final options = math.pow(3, math.min(singular, 4)).toInt();
    final mark = _u.length;
    _Ring? best;
    var bestScore = -1;
    var bestOption = 0;
    for (var option = 0; option < options; option++) {
      _truncate(mark);
      final r = _unwrap(loop, start, option);
      var score = 0;
      if (r.wu == 0 && r.wv == 0) score += 4;
      if (r.wu.abs() + r.wv.abs() <= 1) score += 2;
      if (expected != 0 && r.area * _sign(loop) * expected > 0) score += 1;
      if (score > bestScore) {
        bestScore = score;
        best = r;
        bestOption = option;
      }
      if (score == 7 || (score >= 6 && expected == 0)) break;
    }
    if (best == null) return null;
    _truncate(mark);
    return _unwrap(loop, start, bestOption);
  }

  void _truncate(int length) {
    _u.length = length;
    _v.length = length;
    _xyz.length = length * 3;
    _src.length = length;
  }

  _FaceResult? build() {
    _projectAll();
    final dumpRaw = BrepStats.dump;
    if (dumpRaw != null && BrepStats.dumpFace == stats.current) {
      dumpRaw({
        'surface': '${s.runtimeType} ${s.shapeKey}',
        'periods': [s.uPeriod, s.vPeriod],
        'raw': [
          for (var k = 0; k < loops.length; k++)
            [
              for (final x in [..._rawU[k], ..._rawV[k]])
                if (x.isFinite) x else null,
            ],
        ],
        'loops': [for (final l in loops) l.points],
        'sameSense': sameSense,
        'forward': [for (final l in loops) l.forward],
      });
    }
    final n = loops.length;
    final hasOuter = loops.any((l) => l.outer);
    // Pierwszy punkt każdej pętli z obiema współrzędnymi (start rozwijania).
    final starts = <int>[];
    for (var k = 0; k < n; k++) {
      final ru = _rawU[k], rv = _rawV[k];
      var start = -1;
      for (var i = 0; i < ru.length; i++) {
        if (ru[i].isFinite && rv[i].isFinite) {
          start = i;
          break;
        }
      }
      if (start < 0) {
        stats.fail('pętla w punkcie osobliwym');
        return null;
      }
      starts.add(start);
    }
    var rings = <_Ring>[];
    for (var k = 0; k < n; k++) {
      final expected = !hasOuter ? 0 : (loops[k].outer ? 1 : -1);
      final r = _bestRing(k, starts[k], expected);
      if (r == null) {
        stats.fail('pętla');
        return null;
      }
      rings.add(r);
    }
    final wrapping = [
      for (var k = 0; k < n; k++)
        if (rings[k].wu != 0 || rings[k].wv != 0) k,
    ];
    final polygons = <List<int>>[];
    var outer = -1;
    if (wrapping.isNotEmpty) {
      final axis = rings[wrapping.first].wu != 0 ? 0 : 1;
      for (final k in wrapping) {
        final r = rings[k];
        if ((axis == 0 && r.wv != 0) || (axis == 1 && r.wu != 0)) {
          stats.fail('pętla owinięta w obu kierunkach');
          return null;
        }
      }
      // Początek cięcia z dala od otworów: pierścienie rozwijane od nowa.
      final holes = [
        for (var k = 0; k < n; k++)
          if (!wrapping.contains(k)) k,
      ];
      for (final k in wrapping) {
        final start = _cutStart(k, holes, axis);
        if (start != starts[k]) {
          final mark = _u.length;
          final r = _unwrap(k, start, 0);
          if ((axis == 0 ? r.wu : r.wv) != 0 && r.wu.abs() + r.wv.abs() == 1) {
            rings[k] = r;
          } else {
            _truncate(mark);
          }
        }
      }
      final List<int>? joined;
      if (wrapping.length == 1) {
        joined = _closeAtPole(wrapping.first, rings[wrapping.first], axis);
      } else if (wrapping.length == 2) {
        joined = _join(
          rings[wrapping[0]],
          rings[wrapping[1]],
          axis,
          _sign(wrapping[0]),
        );
      } else {
        stats.fail('więcej niż dwie pętle owinięte');
        return null;
      }
      if (joined == null) return null;
      polygons.add(joined);
      outer = 0;
      for (final k in holes) {
        polygons.add(rings[k].points);
      }
    } else {
      // Brzeg zewnętrzny: oznaczony w pliku albo o największym polu.
      var best = -1.0;
      for (var k = 0; k < n; k++) {
        final a = rings[k].area.abs();
        if (loops[k].outer && hasOuter) {
          outer = polygons.length;
          best = double.infinity;
        } else if (a > best) {
          best = a;
          outer = polygons.length;
        }
        polygons.add(rings[k].points);
      }
      // Kierunek obiegu brzegu zewnętrznego wyznacza stronę ściany (wnętrze po lewej
      // patrząc od strony normalnej). Część programów zapisuje przy tym zły znak
      // `same_sense`, a pętle mają dobre, zgodne z sąsiadami: wtedy wierzę pętli.
      // Pętla ze szwem tego nie rozstrzyga: ten sam brzeg ogranicza obszar po obu
      // stronach szwu.
      final o = rings[outer];
      if (!loops[outer].seam && o.area != 0 && o.area.isFinite) {
        final loopSense = o.area * (loops[outer].forward ? 1 : -1) > 0;
        if (loopSense != sameSense) {
          sameSense = loopSense;
          mesher.stats.reversedFaces++;
          if (BrepStats.debug) {
            mesher.stats.notes.add('#${stats.current} odwrócona');
          }
        }
      }
    }
    if (outer != 0) {
      final o = polygons.removeAt(outer);
      polygons.insert(0, o);
    }
    if (polygons.length > 1) _shiftHoles(polygons);
    rings = const [];

    final inputCount = _u.length;
    if (inputCount < 3) {
      stats.fail('ściana bez pola');
      return null;
    }
    _inputCount = inputCount;
    // Narożniki triangulacji (bez położenia).
    final budget = math.min(mesher.pointBudget, 20000 + 4 * inputCount);
    final t = triangulateRings(
      _u,
      _v,
      polygons,
      refiner: s.planar ? null : this,
      budget: budget,
    );
    if (t == null) {
      stats.fail('trójkątowanie');
      return null;
    }
    final cdt = t.cdt;
    final dump = BrepStats.dump;
    if (dump != null && BrepStats.dumpFace == stats.current) {
      dump({
        'surface': '${s.runtimeType} ${s.shapeKey}',
        'polygons': polygons,
        'u': [for (var i = 0; i < cdt.pointCount; i++) cdt.u(i)],
        'v': [for (var i = 0; i < cdt.pointCount; i++) cdt.v(i)],
        'raw': [
          for (var k = 0; k < loops.length; k++)
            [
              for (final x in [..._rawU[k], ..._rawV[k]])
                if (x.isFinite) x else null,
            ],
        ],
        'triangles': t.triangles,
        'failedSegments': cdt.failedSegments,
        'sameSense': sameSense,
        'forward': [for (final l in loops) l.forward],
      });
    }
    if (cdt.failedSegments > 0) {
      imperfect = true;
      note += 'brzeg ${cdt.failedSegments} ';
    }
    // Pole obszaru z pierścieni (parzystość) i z trójkątów: duża różnica to zły obszar.
    var expected = 0.0;
    for (var k = 0; k < polygons.length; k++) {
      final a = ringArea(_u, _v, polygons[k]).abs();
      expected += k == 0 ? a : -a;
    }
    final got = cdt.insideArea();
    if (expected > 0 && (got - expected).abs() > 0.02 * expected) {
      stats.fail('obszar');
      return null;
    }
    final steiner = cdt.pointCount - inputCount - 4;
    mesher.pointBudget -= math.max(0, steiner);
    if (steiner >= budget) {
      imperfect = true;
      note += 'budżet $budget ';
    }
    final result = _output(cdt, t.triangles);
    if (dump != null && BrepStats.dumpFace == stats.current) {
      final loopPts = <double>[];
      for (final l in loops) {
        loopPts.addAll(l.points);
      }
      dump({
        'surface': '${s.runtimeType} ${s.shapeKey}',
        'polygons': polygons,
        'u': [for (var i = 0; i < cdt.pointCount; i++) cdt.u(i)],
        'v': [for (var i = 0; i < cdt.pointCount; i++) cdt.v(i)],
        'xyz': [
          for (var i = 0; i < cdt.pointCount * 3; i++)
            if (i < _xyz.length) _xyz[i] else 0,
        ],
        'raw': [
          for (var k = 0; k < loops.length; k++)
            [
              for (final x in [..._rawU[k], ..._rawV[k]])
                if (x.isFinite) x else null,
            ],
        ],
        'loops': [for (final l in loops) l.points],
        'triangles': t.triangles,
        'failedSegments': cdt.failedSegments,
        'sameSense': sameSense,
        'forward': [for (final l in loops) l.forward],
        'positions': result.positions,
        'out': result.triangles,
      });
    }
    return result;
  }

  int _inputCount = 0;

  /// Punkt pętli [k], od którego rozwijać pierścień owinięty: najdalej (w osi [axis],
  /// modulo okres) od punktów otworów.
  int _cutStart(int k, List<int> holes, int axis) {
    final period = axis == 0 ? s.uPeriod : s.vPeriod;
    final raw = axis == 0 ? _rawU[k] : _rawV[k];
    if (holes.isEmpty || period <= 0) return _firstFinite(k);
    final hole = <double>[];
    for (final h in holes) {
      final r = axis == 0 ? _rawU[h] : _rawV[h];
      final step = math.max(1, r.length ~/ 64);
      for (var i = 0; i < r.length; i += step) {
        if (r[i].isFinite) hole.add(r[i]);
      }
    }
    if (hole.isEmpty) return _firstFinite(k);
    var best = -1, bestD = -1.0;
    final step = math.max(1, raw.length ~/ 64);
    for (var i = 0; i < raw.length; i += step) {
      if (!_rawU[k][i].isFinite || !_rawV[k][i].isFinite) continue;
      var d = double.infinity;
      for (final h in hole) {
        var x = (raw[i] - h) % period;
        if (x > period / 2) x = period - x;
        d = math.min(d, x.abs());
      }
      if (d > bestD) {
        bestD = d;
        best = i;
      }
    }
    return best < 0 ? _firstFinite(k) : best;
  }

  int _firstFinite(int k) {
    for (var i = 0; i < _rawU[k].length; i++) {
      if (_rawU[k][i].isFinite && _rawV[k][i].isFinite) return i;
    }
    return 0;
  }

  /// Punkty cięcia od punktu [a] (u, v, położenie znane) do (u1, v1) z położeniem [end]:
  /// pośrednie liczone z powierzchni, dzielone, dopóki środek odstaje od cięciwy.
  List<(double, double, double, double, double)> _cut(
    int a,
    double u1,
    double v1,
    Float64List end,
  ) {
    final out = <(double, double, double, double, double)>[];
    final tol2 = tol.chord * tol.chord;
    final mid = Float64List(3);
    final spacingU = _spacing(0), spacingV = _spacing(1);
    void rec(
      double ua,
      double va,
      double xa,
      double ya,
      double za,
      double ub,
      double vb,
      double xb,
      double yb,
      double zb,
      int depth,
    ) {
      final um = (ua + ub) / 2, vm = (va + vb) / 2;
      s.eval(um, vm, mid);
      final ex = mid[0] - (xa + xb) / 2;
      final ey = mid[1] - (ya + yb) / 2;
      final ez = mid[2] - (za + zb) / 2;
      final long =
          (ub - ua).abs() > spacingU * 2 || (vb - va).abs() > spacingV * 2;
      if (depth < 10 && (ex * ex + ey * ey + ez * ez > tol2 || long)) {
        final x = mid[0], y = mid[1], z = mid[2];
        rec(ua, va, xa, ya, za, um, vm, x, y, z, depth + 1);
        out.add((um, vm, x, y, z));
        rec(um, vm, x, y, z, ub, vb, xb, yb, zb, depth + 1);
      }
    }

    rec(
      _u[a],
      _v[a],
      _xyz[a * 3],
      _xyz[a * 3 + 1],
      _xyz[a * 3 + 2],
      u1,
      v1,
      end[0],
      end[1],
      end[2],
      0,
    );
    return out;
  }

  /// Jedna pętla owinięta wokół okresu ([axis]): obszar między nią a biegunem po
  /// stronie wnętrza (czapa kuli, stożek z wierzchołkiem, powierzchnia obrotowa).
  List<int>? _closeAtPole(int loop, _Ring r, int axis) {
    final w = axis == 0 ? r.wu : r.wv;
    final period = axis == 0 ? s.uPeriod : s.vPeriod;
    // Wnętrze po lewej: idąc w stronę +u, wnętrze jest wyżej (+v); idąc w stronę +v,
    // wnętrze jest po stronie −u.
    final towardPlus = w * _sign(loop) > 0;
    final up = axis == 0 ? towardPlus : !towardPlus;
    var pole = axis == 0 ? s.poleV(up: up) : s.poleU(right: up);
    if (pole.isNaN) {
      pole = axis == 0 ? s.poleV(up: !up) : s.poleU(right: !up);
    }
    if (pole.isNaN) {
      stats.fail('pętla owinięta bez bieguna');
      return null;
    }
    final pts = r.points;
    final first = pts.first;
    final shift = w * period;
    // Koniec pętli: kopia pierwszego punktu po pełnym okresie.
    final endCopy = axis == 0 ? _copy(first, shift, 0) : _copy(first, 0, shift);
    final ring = <int>[...pts, endCopy];
    final poleXyz = Float64List(3);
    final pu = axis == 0 ? _u[first] : pole;
    final pv = axis == 0 ? pole : _v[first];
    s.eval(pu, pv, poleXyz);
    // Cięcie od pierwszego punktu do bieguna (dwie kopie, ten sam układ punktów 3D).
    final cut = _cut(first, pu, pv, poleXyz);
    for (final (u, v, x, y, z) in cut) {
      ring.add(
        _point(
          axis == 0 ? u + shift : u,
          axis == 0 ? v : v + shift,
          x,
          y,
          z,
          -1,
        ),
      );
    }
    // Biegun od końca do początku.
    final pole0 = _point(
      axis == 0 ? pu + shift : pu,
      axis == 0 ? pv : pv + shift,
      poleXyz[0],
      poleXyz[1],
      poleXyz[2],
      -1,
    );
    ring.add(pole0);
    final sp = _spacing(axis);
    final steps = math.max(1, (shift.abs() / sp).ceil());
    for (var k = 1; k < steps; k++) {
      final f = 1 - k / steps;
      ring.add(
        _point(
          axis == 0 ? pu + shift * f : pu,
          axis == 0 ? pv : pv + shift * f,
          poleXyz[0],
          poleXyz[1],
          poleXyz[2],
          -1,
        ),
      );
    }
    ring.add(_point(pu, pv, poleXyz[0], poleXyz[1], poleXyz[2], -1));
    for (final (u, v, x, y, z) in cut.reversed) {
      ring.add(_point(u, v, x, y, z, -1));
    }
    return ring;
  }

  int _copy(int i, double du, double dv) => _point(
    _u[i] + du,
    _v[i] + dv,
    _xyz[i * 3],
    _xyz[i * 3 + 1],
    _xyz[i * 3 + 2],
    _src[i],
  );

  /// Dwie pętle owinięte (pas walca, kuli albo torusa bez szwu): jeden wielokąt z cięciem
  /// między nimi. Cięcie ma po obu stronach te same punkty 3D.
  List<int>? _join(_Ring a, _Ring b, int axis, int signA) {
    final period = axis == 0 ? s.uPeriod : s.vPeriod;
    final c = axis == 0 ? _u : _v;
    final wa = axis == 0 ? a.wu : a.wv;
    // Drugi kierunek też okresowy (torus): pas między pętlami można zamknąć z dwóch
    // stron. Ściana leży po lewej stronie pętli a (patrząc od strony normalnej).
    final otherPeriod = axis == 0 ? s.vPeriod : s.uPeriod;
    final o = axis == 0 ? _v : _u;
    var shiftB = 0.0;
    if (otherPeriod > 0) {
      // Pętla a idzie w +u: lewa strona to większe v; idzie w +v: lewa to mniejsze u.
      final above = wa * signA * (axis == 0 ? 1 : -1) > 0;
      final d = o[b.points.first] - o[a.points.first];
      var k = (d / otherPeriod).floorToDouble(); // d - k·P w [0, P)
      if (!above) k += 1; // d - k·P w [-P, 0)
      shiftB = -k * otherPeriod;
    }
    var bPts = b.points;
    var wb = axis == 0 ? b.wu : b.wv;
    if (wb == wa) {
      // Druga pętla przechodzona od tyłu, żeby obszar był pasem.
      bPts = bPts.reversed.toList();
      wb = -wb;
    }
    final a0 = a.points.first;
    final shiftA = wa * period;
    final aEnd = axis == 0 ? _copy(a0, shiftA, 0) : _copy(a0, 0, shiftA);
    final target = c[aEnd];
    // Punkt b najbliższy (modulo okres) końcowi a.
    var bs = 0;
    var bestD = double.infinity;
    for (var k = 0; k < bPts.length; k++) {
      var d = (c[bPts[k]] - target) % period;
      if (d > period / 2) d -= period;
      if (d.abs() < bestD) {
        bestD = d.abs();
        bs = k;
      }
    }
    final s0 = period * ((target - c[bPts[bs]]) / period).roundToDouble();
    final ring = <int>[...a.points, aEnd];
    // Cięcie od końca a do początku b (punkty 3D liczone raz).
    final bStart = bPts[bs];
    final bu = axis == 0 ? _u[bStart] + s0 : _u[bStart] + shiftB;
    final bv = axis == 0 ? _v[bStart] + shiftB : _v[bStart] + s0;
    final bXyz = Float64List.fromList([
      _xyz[bStart * 3],
      _xyz[bStart * 3 + 1],
      _xyz[bStart * 3 + 2],
    ]);
    final cut = _cut(aEnd, bu, bv, bXyz);
    for (final (u, v, x, y, z) in cut) {
      ring.add(_point(u, v, x, y, z, -1));
    }
    // Punkty b od bs dookoła (po zawinięciu przesunięte o owinięcie b).
    for (var k = 0; k <= bPts.length; k++) {
      final idx = bPts[(bs + k) % bPts.length];
      final extra = (bs + k) >= bPts.length ? wb * period : 0.0;
      ring.add(
        axis == 0
            ? _copy(idx, s0 + extra, shiftB)
            : _copy(idx, shiftB, s0 + extra),
      );
    }
    // Cięcie z powrotem (ta sama droga przesunięta o owinięcie a).
    for (final (u, v, x, y, z) in cut.reversed) {
      ring.add(
        _point(
          axis == 0 ? u - shiftA : u,
          axis == 0 ? v : v - shiftA,
          x,
          y,
          z,
          -1,
        ),
      );
    }
    return ring;
  }

  /// Otwory przesunięte o okres do zakresu brzegu zewnętrznego.
  void _shiftHoles(List<List<int>> polygons) {
    final outer = polygons.first;
    final pu = s.uPeriod, pv = s.vPeriod;
    if (pu == 0 && pv == 0) return;
    for (var h = 1; h < polygons.length; h++) {
      final hole = polygons[h];
      // Punkt otworu do sprawdzenia: środek jego pierwszego odcinka.
      final p0 = hole[0], p1 = hole[1 % hole.length];
      final x = (_u[p0] + _u[p1]) / 2, y = (_v[p0] + _v[p1]) / 2;
      var bestDu = 0.0, bestDv = 0.0;
      var found = false;
      for (final ku in pu > 0 ? const [0, -1, 1, -2, 2] : const [0]) {
        for (final kv in pv > 0 ? const [0, -1, 1, -2, 2] : const [0]) {
          if (_inside(outer, x + ku * pu, y + kv * pv)) {
            bestDu = ku * pu;
            bestDv = kv * pv;
            found = true;
            break;
          }
        }
        if (found) break;
      }
      if (!found || (bestDu == 0 && bestDv == 0)) continue;
      polygons[h] = [for (final i in hole) _copy(i, bestDu, bestDv)];
    }
  }

  bool _inside(List<int> ring, double x, double y) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = _u[ring[i]], yi = _v[ring[i]];
      final xj = _u[ring[j]], yj = _v[ring[j]];
      if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
    return inside;
  }

  // --- zagęszczanie (CdtRefiner) ---

  final _p = Float64List(3);
  final _d = Float64List(9);

  @override
  void attach(Cdt cdt) => _cdt = cdt;

  @override
  void added(int index, double u, double v) {
    while (_xyz.length < index * 3) {
      _xyz
        ..add(0)
        ..add(0)
        ..add(0);
      _src.add(-1);
    }
    s.eval(u, v, _p);
    _xyz
      ..add(_p[0])
      ..add(_p[1])
      ..add(_p[2]);
    _src.add(-1);
  }

  Cdt? _cdt;

  /// Normalne punktów (liczone przy pierwszym użyciu; NaN: biegun).
  final List<double> _normals = [];

  void _normal(int i, Cdt cdt) {
    while (_normals.length < (i + 1) * 3) {
      _normals.add(double.infinity);
    }
    if (_normals[i * 3] != double.infinity) return;
    s.derivs(cdt.u(i), cdt.v(i), _d);
    final sx = _d[4] * _d[8] - _d[5] * _d[7];
    final sy = _d[5] * _d[6] - _d[3] * _d[8];
    final sz = _d[3] * _d[7] - _d[4] * _d[6];
    final l = math.sqrt(sx * sx + sy * sy + sz * sz);
    // W biegunie jedna pochodna znika i znak iloczynu zależy od zaokrągleń: normalna
    // nieokreślona (kryterium kąta jej nie używa).
    final su2 = _d[3] * _d[3] + _d[4] * _d[4] + _d[5] * _d[5];
    final sv2 = _d[6] * _d[6] + _d[7] * _d[7] + _d[8] * _d[8];
    final ok =
        su2 > 1e-14 * sv2 &&
        sv2 > 1e-14 * su2 &&
        l > 1e-9 * math.sqrt(su2 * sv2);
    _normals[i * 3] = ok ? sx / l : double.nan;
    _normals[i * 3 + 1] = ok ? sy / l : double.nan;
    _normals[i * 3 + 2] = ok ? sz / l : double.nan;
  }

  /// Punkty powierzchni w (u, v) punktów triangulacji (brzeg może od niej lekko odstawać,
  /// np. krzywa przybliżona innym programem; kryterium podziału mierzy samą powierzchnię).
  final List<double> _surf = [];

  void _surfacePoint(int i, Cdt cdt) {
    while (_surf.length < (i + 1) * 3) {
      _surf.add(double.nan);
    }
    if (!_surf[i * 3].isNaN) return;
    s.eval(cdt.u(i), cdt.v(i), _p);
    _surf[i * 3] = _p[0];
    _surf[i * 3 + 1] = _p[1];
    _surf[i * 3 + 2] = _p[2];
  }

  @override
  bool splitEdge(int a, int b) {
    final cdt = _cdt;
    if (cdt == null) return false;
    _surfacePoint(a, cdt);
    _surfacePoint(b, cdt);
    final x = _surf;
    final dx = x[b * 3] - x[a * 3],
        dy = x[b * 3 + 1] - x[a * 3 + 1],
        dz = x[b * 3 + 2] - x[a * 3 + 2];
    final len2 = dx * dx + dy * dy + dz * dz;
    final tol2 = tol.chord * tol.chord;
    // Krawędź krótsza niż tolerancja nie wymaga podziału.
    if (len2 < tol2 * 1e-2) return false;
    s.eval((cdt.u(a) + cdt.u(b)) / 2, (cdt.v(a) + cdt.v(b)) / 2, _p);
    final ex = _p[0] - (x[a * 3] + x[b * 3]) / 2;
    final ey = _p[1] - (x[a * 3 + 1] + x[b * 3 + 1]) / 2;
    final ez = _p[2] - (x[a * 3 + 2] + x[b * 3 + 2]) / 2;
    if (ex * ex + ey * ey + ez * ez > tol2) return true;
    // Kąt między normalnymi powierzchni na końcach.
    _normal(a, cdt);
    _normal(b, cdt);
    final n = _normals;
    final cos =
        n[a * 3] * n[b * 3] +
        n[a * 3 + 1] * n[b * 3 + 1] +
        n[a * 3 + 2] * n[b * 3 + 2];
    return cos < _cosMax;
  }

  late final double _cosMax = math.cos(tol.maxAngle);

  _FaceResult _output(Cdt cdt, List<int> tris) {
    // Punkty o tych samych współrzędnych (kopie biegunów, szwów, cięć) łączone; trójkąty
    // zdegenerowane w 3D odrzucane.
    final count = cdt.pointCount;
    final map = Int32List(count)..fillRange(0, count, -1);
    final positions = <double>[];
    final sources = <int>[];
    final byXyz = <(double, double, double), int>{};
    // Punkty z kilku kopii w (u, v): bieguny, szwy, cięcia.
    final multi = <int>{};
    int vertex(int i) {
      final r = i < _inputCount ? cdt.vertexOf(i) : i;
      if (map[r] >= 0) return map[r];
      final x = _xyz[r * 3], y = _xyz[r * 3 + 1], z = _xyz[r * 3 + 2];
      final key = (x, y, z);
      final existing = byXyz[key];
      if (existing != null) {
        multi.add(existing);
        return map[r] = existing;
      }
      final idx = positions.length ~/ 3;
      positions
        ..add(x)
        ..add(y)
        ..add(z);
      sources.add(r < _src.length ? _src[r] : -1);
      byXyz[key] = idx;
      return map[r] = idx;
    }

    final merged = <int>[];
    for (var k = 0; k + 2 < tris.length; k += 3) {
      final a = vertex(tris[k]),
          b = vertex(tris[k + 1]),
          c = vertex(tris[k + 2]);
      if (a == b || b == c || a == c) continue;
      merged
        ..add(a)
        ..add(b)
        ..add(c);
    }
    final kept = _removeFolds(merged);
    if (multi.isNotEmpty) _fixFans(merged, kept, multi);
    final out = <int>[];
    final flip = !sameSense;
    for (var k = 0; k + 2 < merged.length; k += 3) {
      if (!kept[k ~/ 3]) continue;
      final a = merged[k], b = merged[k + 1], c = merged[k + 2];
      if (flip) {
        out
          ..add(a)
          ..add(c)
          ..add(b);
      } else {
        out
          ..add(a)
          ..add(b)
          ..add(c);
      }
    }
    return _FaceResult(
      Float64List.fromList(positions),
      Int32List.fromList(out),
      Int32List.fromList(sources),
    );
  }

  /// Pary trójkątów na tych samych trzech punktach w przeciwnych kierunkach (zakładka
  /// przy biegunie po połączeniu jego kopii) usuwane razem: pokrywają to samo miejsce
  /// i nie zmieniają szczelności.
  static List<bool> _removeFolds(List<int> t) {
    final n = t.length ~/ 3;
    final kept = List<bool>.filled(n, true, growable: true);
    final seen = <(int, int, int), List<int>>{};
    for (var i = 0; i < n; i++) {
      final a = t[i * 3], b = t[i * 3 + 1], c = t[i * 3 + 2];
      // Obrót do najmniejszego numeru na początku zachowuje orientację.
      final (int, int, int) key;
      if (a < b && a < c) {
        key = (a, b, c);
      } else if (b < c) {
        key = (b, c, a);
      } else {
        key = (c, a, b);
      }
      final reverse = (key.$1, key.$3, key.$2);
      final other = seen[reverse];
      if (other != null && other.isNotEmpty) {
        kept[other.removeLast()] = false;
        kept[i] = false;
        continue;
      }
      (seen[key] ??= []).add(i);
    }
    return kept;
  }

  /// Wachlarze wokół punktów z kilku kopii (biegun po połączeniu kopii): gdy trójkąty
  /// przy punkcie nie tworzą jednego wachlarza (punkt sąsiedni widzi biegun z dwóch
  /// stron), obszar przy punkcie jest powiększany o trójkąty przy takich sąsiadach,
  /// aż jego brzeg będzie prostą łamaną, a potem zastępowany wachlarzem z punktu.
  void _fixFans(List<int> t, List<bool> kept, Set<int> multi) {
    final byVertex = <int, List<int>>{};
    final byEdge = <int, int>{};
    const big = 0x4000000;
    void index(int i) {
      for (var k = 0; k < 3; k++) {
        (byVertex[t[i * 3 + k]] ??= []).add(i);
        byEdge[t[i * 3 + k] * big + t[i * 3 + (k + 1) % 3]] = i;
      }
    }

    for (var i = 0; i < kept.length; i++) {
      if (kept[i]) index(i);
    }
    for (final p in multi) {
      final region = <int>{
        for (final i in byVertex[p] ?? const <int>[])
          if (kept[i]) i,
      };
      if (region.isEmpty) continue;
      var changed = false;
      List<(int, int)>? link;
      for (var iter = 0; iter < 8 && region.length < 4000; iter++) {
        link = [];
        final outDeg = <int, int>{}, inDeg = <int, int>{};
        for (final i in region) {
          for (var k = 0; k < 3; k++) {
            final a = t[i * 3 + k], b = t[i * 3 + (k + 1) % 3];
            if (a == p || b == p) continue;
            final twin = byEdge[b * big + a];
            if (twin != null && region.contains(twin) && kept[twin]) continue;
            link.add((a, b));
            outDeg[a] = (outDeg[a] ?? 0) + 1;
            inDeg[b] = (inDeg[b] ?? 0) + 1;
          }
        }
        final bad = <int>{
          for (final e in outDeg.entries)
            if (e.value > 1) e.key,
          for (final e in inDeg.entries)
            if (e.value > 1) e.key,
        };
        if (bad.isEmpty) break;
        link = null;
        changed = true;
        for (final v in bad) {
          for (final i in byVertex[v] ?? const <int>[]) {
            if (kept[i]) region.add(i);
          }
        }
      }
      if (!changed || link == null) continue;
      for (final i in region) {
        kept[i] = false;
      }
      for (final (a, b) in link) {
        if (a == b) continue;
        final i = kept.length;
        t
          ..add(p)
          ..add(a)
          ..add(b);
        kept.add(true);
        index(i);
      }
    }
  }
}
