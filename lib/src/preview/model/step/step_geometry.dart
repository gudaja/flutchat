// Geometria STEP (ISO 10303-42): krzywe i powierzchnie z obliczaniem punktów, pochodnych
// i rzutowaniem punktu na krzywą albo powierzchnię. Algorytmy napisane od podstaw
// (de Boor, Cox–de Boor z pochodnymi, Gauss–Newton z tłumieniem).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutchat/src/preview/model/step/step_scene.dart';

/// Najwyższy stopień B-splajnu, który liczymy (plik z wyższym jest uszkodzony albo wrogi).
const stepMaxDegree = 25;

/// Najwięcej punktów kontrolnych jednej krzywej albo powierzchni.
const stepMaxControlPoints = 1 << 20;

/// Najwięcej punktów jednej krawędzi po podziale.
const stepMaxEdgePoints = 4096;

/// Dokładność siatkowania: największy kąt łuku na odcinek i największe odchylenie cięciwy
/// od krzywej albo powierzchni (w jednostkach modelu).
final class BrepTolerance {
  const BrepTolerance({required this.chord, this.maxAngle = math.pi / 12});

  final double chord;
  final double maxAngle;
}

bool _finite3(Float64List p) => p[0].isFinite && p[1].isFinite && p[2].isFinite;

double _dist2(Float64List a, Float64List b) {
  final dx = a[0] - b[0], dy = a[1] - b[1], dz = a[2] - b[2];
  return dx * dx + dy * dy + dz * dz;
}

// ---------------------------------------------------------------------------------------
// B-splajny: węzły i funkcje bazowe
// ---------------------------------------------------------------------------------------

/// Rozwinięty ciąg węzłów (krotności wpisane) i stopień. Null: dane niespójne (węzły
/// malejące, NaN, zła długość).
Float64List? expandKnots(Object? mults, Object? knots, int degree, int count) {
  if (mults is! List || knots is! List || mults.length != knots.length) {
    return null;
  }
  final out = <double>[];
  for (var i = 0; i < knots.length; i++) {
    final m = mults[i], k = knots[i];
    if (m is! num || k is! num) return null;
    final mult = m.toInt();
    final value = k.toDouble();
    if (mult < 1 || mult > degree + 1 || !value.isFinite) return null;
    if (out.isNotEmpty && value < out.last) return null;
    if (out.length + mult > count + degree + 1) return null;
    for (var j = 0; j < mult; j++) {
      out.add(value);
    }
  }
  if (out.length != count + degree + 1) return null;
  return Float64List.fromList(out);
}

/// Węzły postaci bez jawnych węzłów (ISO 10303-42): `UNIFORM_*`, `QUASI_UNIFORM_*`,
/// `BEZIER_*` i `PIECEWISE_BEZIER_*`.
Float64List? implicitKnots(String form, int degree, int count) {
  final n = count + degree + 1;
  final k = Float64List(n);
  switch (form) {
    case 'UNIFORM':
      for (var i = 0; i < n; i++) {
        k[i] = (i - degree).toDouble();
      }
    case 'QUASI_UNIFORM':
      final last = (count - degree).toDouble();
      for (var i = 0; i < n; i++) {
        k[i] = (i - degree).clamp(0, last).toDouble();
      }
    case 'BEZIER':
      if (degree < 1 || (count - 1) % degree != 0) return null;
      // Końce z krotnością stopień + 1, środek ze stopniem.
      var i = 0;
      final segments = (count - 1) ~/ degree;
      for (var s = 0; s <= segments; s++) {
        final mult = s == 0 || s == segments ? degree + 1 : degree;
        for (var j = 0; j < mult; j++) {
          k[i++] = s.toDouble();
        }
      }
      if (i != n) return null;
    default:
      return null;
  }
  return k;
}

/// Przedział węzłów, w którym leży [t] (A2.1 z książki o NURBS, wyszukiwanie binarne).
int findSpan(Float64List knots, int degree, int count, double t) {
  final n = count - 1;
  if (t >= knots[n + 1]) {
    var s = n;
    // Na końcu dziedziny ostatni niepusty przedział.
    while (s > degree && knots[s] >= knots[s + 1]) {
      s--;
    }
    return s;
  }
  if (t <= knots[degree]) {
    var s = degree;
    while (s < n && knots[s + 1] <= knots[degree]) {
      s++;
    }
    return s;
  }
  var lo = degree, hi = n + 1;
  var mid = (lo + hi) >> 1;
  while (t < knots[mid] || t >= knots[mid + 1]) {
    if (t < knots[mid]) {
      hi = mid;
    } else {
      lo = mid;
    }
    mid = (lo + hi) >> 1;
  }
  return mid;
}

/// Funkcje bazowe i ich pierwsze pochodne w [t]: `n[0..p]` i `d[0..p]`.
void basisDerivs(
  Float64List knots,
  int span,
  double t,
  int p,
  Float64List n,
  Float64List d,
  Float64List left,
  Float64List right,
  Float64List ndu,
) {
  // ndu: (p+1)×(p+1), górny trójkąt funkcje, dolny różnice węzłów.
  final w = p + 1;
  ndu[0] = 1;
  for (var j = 1; j <= p; j++) {
    left[j] = t - knots[span + 1 - j];
    right[j] = knots[span + j] - t;
    var saved = 0.0;
    for (var r = 0; r < j; r++) {
      ndu[j * w + r] = right[r + 1] + left[j - r];
      final den = ndu[j * w + r];
      final temp = den == 0 ? 0.0 : ndu[r * w + j - 1] / den;
      ndu[r * w + j] = saved + right[r + 1] * temp;
      saved = left[j - r] * temp;
    }
    ndu[j * w + j] = saved;
  }
  for (var j = 0; j <= p; j++) {
    n[j] = ndu[j * w + p];
  }
  if (p == 0) {
    d[0] = 0;
    return;
  }
  for (var r = 0; r <= p; r++) {
    var value = 0.0;
    if (r >= 1) {
      final den = ndu[p * w + r - 1];
      if (den != 0) value += ndu[(r - 1) * w + p - 1] / den;
    }
    if (r <= p - 1) {
      final den = ndu[p * w + r];
      if (den != 0) value -= ndu[r * w + p - 1] / den;
    }
    d[r] = value * p;
  }
}

// ---------------------------------------------------------------------------------------
// Krzywe
// ---------------------------------------------------------------------------------------

/// Krzywa 3D o parametrze t w [tMin, tMax]; [period] > 0 dla krzywych zamkniętych
/// okresowo (okrąg, elipsa, zamknięty B-splajn).
abstract class StepCurve {
  double get tMin;
  double get tMax;
  double get period;

  /// Punkt w [t] do `out[at..at+2]`.
  void eval(double t, Float64List out, [int at = 0]);

  /// Parametr punktu krzywej najbliższego [q].
  double project(Float64List q);

  /// Promień krzywizny do podziału łuków (nieskończoność: odcinek; null: zmienna,
  /// podział adaptacyjny).
  double? get radius => null;

  /// Liczba przedziałów, od których zaczyna się podział adaptacyjny.
  int get initialSegments => 8;

  /// Punkty pośrednie od [t0] do [t1] (bez końców), dopisane do [out] jako x, y, z.
  void sample(double t0, double t1, BrepTolerance tol, List<double> out) {
    final r = radius;
    if (r == double.infinity) return;
    if (r != null) {
      final step = angleStep(r, tol);
      final span = (t1 - t0).abs();
      if (!span.isFinite) return;
      final n = math.max(1, math.min(span / step, stepMaxEdgePoints).ceil());
      final pt = Float64List(3);
      for (var k = 1; k < n; k++) {
        eval(t0 + (t1 - t0) * k / n, pt);
        out.addAll(pt);
      }
      return;
    }
    _adaptive(this, t0, t1, tol, out);
  }
}

/// Parametr [t] przesunięty o całe okresy tak, żeby leżał za [from], najwyżej o [period]
/// dalej. Liczony wprost: przy liczbach rzędu 1e300 z pliku dodawanie okresu w pętli nigdy
/// by się nie skończyło.
double parameterAfter(double t, double from, double period) {
  if (!t.isFinite || !from.isFinite) return t;
  if (t > from && t - from <= period) return t;
  final d = (t - from) % period;
  return from + (d > 0 ? d : period);
}

/// Jak [parameterAfter], ale przed [from].
double parameterBefore(double t, double from, double period) =>
    -parameterAfter(-t, -from, period);

/// Krok kąta łuku o promieniu [r]: z tolerancji cięciwy i kąta, najmniej 0,01 rad.
double angleStep(double r, BrepTolerance tol) {
  var step = tol.maxAngle;
  if (r > tol.chord) {
    final byChord = 2 * math.acos(1 - tol.chord / r);
    if (byChord < step) step = byChord;
  }
  return math.max(step, 0.01);
}

/// Podział adaptacyjny: przedziały startowe, potem dzielenie, dopóki środek odstaje od
/// cięciwy o więcej niż tolerancja albo kąt między połówkami jest za duży.
void _adaptive(
  StepCurve c,
  double t0,
  double t1,
  BrepTolerance tol,
  List<double> out,
) {
  final n0 = math.max(2, c.initialSegments);
  final ts = <double>[];
  final ps = <double>[];
  final pt = Float64List(3);
  for (var k = 0; k <= n0; k++) {
    final t = t0 + (t1 - t0) * k / n0;
    c.eval(t, pt);
    ts.add(t);
    ps.addAll(pt);
  }
  // Stos przedziałów (indeksy w wynikowej liście budowanej od końca).
  final resultT = <double>[t0];
  final resultP = <double>[ps[0], ps[1], ps[2]];
  final tol2 = tol.chord * tol.chord;
  final cosMax = math.cos(tol.maxAngle);
  final mid = Float64List(3);
  for (var k = 0; k < n0; k++) {
    // Rekurencja przez jawny stos: (ta, tb, pa, pb, głębokość).
    final stack = <(double, double, Float64List, Float64List, int)>[
      (
        ts[k],
        ts[k + 1],
        Float64List.fromList(ps.sublist(k * 3, k * 3 + 3)),
        Float64List.fromList(ps.sublist(k * 3 + 3, k * 3 + 6)),
        0,
      ),
    ];
    while (stack.isNotEmpty) {
      final (ta, tb, pa, pb, depth) = stack.removeLast();
      final tm = (ta + tb) / 2;
      c.eval(tm, mid);
      var split = false;
      if (depth < 12 && resultT.length < stepMaxEdgePoints) {
        final ex = mid[0] - (pa[0] + pb[0]) / 2;
        final ey = mid[1] - (pa[1] + pb[1]) / 2;
        final ez = mid[2] - (pa[2] + pb[2]) / 2;
        if (ex * ex + ey * ey + ez * ez > tol2) {
          split = true;
        } else {
          final ax = mid[0] - pa[0], ay = mid[1] - pa[1], az = mid[2] - pa[2];
          final bx = pb[0] - mid[0], by = pb[1] - mid[1], bz = pb[2] - mid[2];
          final la = math.sqrt(ax * ax + ay * ay + az * az);
          final lb = math.sqrt(bx * bx + by * by + bz * bz);
          if (la > 0 && lb > 0) {
            final cos = (ax * bx + ay * by + az * bz) / (la * lb);
            if (cos < cosMax && la + lb > tol.chord) split = true;
          }
        }
      }
      if (split) {
        final pm = Float64List.fromList(mid);
        // Najpierw lewa połowa: na stos odwrotnie.
        stack
          ..add((tm, tb, pm, pb, depth + 1))
          ..add((ta, tm, pa, pm, depth + 1));
      } else {
        resultT.add(tb);
        resultP.addAll(pb);
      }
    }
  }
  // Bez końców.
  for (var i = 1; i < resultT.length - 1; i++) {
    out
      ..add(resultP[i * 3])
      ..add(resultP[i * 3 + 1])
      ..add(resultP[i * 3 + 2]);
  }
}

/// Rzut na krzywą: najbliższa z próbek, potem złoty podział w sąsiednich przedziałach.
double projectBySamples(StepCurve c, Float64List q, int samples) {
  final pt = Float64List(3);
  final lo0 = c.tMin, hi0 = c.tMax;
  double dist(double t) {
    c.eval(t, pt);
    return _dist2(pt, q);
  }

  var best = lo0;
  var bestD = double.infinity;
  for (var i = 0; i <= samples; i++) {
    final t = lo0 + (hi0 - lo0) * i / samples;
    final d = dist(t);
    if (d < bestD) {
      bestD = d;
      best = t;
    }
  }
  final h = (hi0 - lo0) / samples;
  var lo = math.max(lo0, best - h), hi = math.min(hi0, best + h);
  const g = 0.6180339887498949;
  var x1 = hi - g * (hi - lo), x2 = lo + g * (hi - lo);
  var f1 = dist(x1), f2 = dist(x2);
  for (var it = 0; it < 80 && hi - lo > 1e-15 * (hi0 - lo0).abs(); it++) {
    if (f1 < f2) {
      hi = x2;
      x2 = x1;
      f2 = f1;
      x1 = hi - g * (hi - lo);
      f1 = dist(x1);
    } else {
      lo = x1;
      x1 = x2;
      f1 = f2;
      x2 = lo + g * (hi - lo);
      f2 = dist(x2);
    }
  }
  final t = (lo + hi) / 2;
  // Koniec przedziału, jeśli lepszy (rzut na końcu krzywej).
  final dt = dist(t);
  if (dist(lo0) < dt && best == lo0) return lo0;
  if (dist(hi0) < dt && best == hi0) return hi0;
  return t;
}

final class LineCurve extends StepCurve {
  LineCurve(this.origin, this.dir);

  final Float64List origin;
  final Float64List dir; // z długością (VECTOR.magnitude)

  @override
  double get tMin => -1e300;
  @override
  double get tMax => 1e300;
  @override
  double get period => 0;
  @override
  double get radius => double.infinity;

  @override
  void eval(double t, Float64List out, [int at = 0]) {
    for (var i = 0; i < 3; i++) {
      out[at + i] = origin[i] + t * dir[i];
    }
  }

  @override
  double project(Float64List q) {
    final l2 = dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2];
    if (!(l2 > 0)) return 0;
    return ((q[0] - origin[0]) * dir[0] +
            (q[1] - origin[1]) * dir[1] +
            (q[2] - origin[2]) * dir[2]) /
        l2;
  }
}

/// Okrąg i elipsa: c + r1·cos t·x + r2·sin t·y.
final class ConicCurve extends StepCurve {
  ConicCurve(this.f, this.r1, this.r2);

  final StepFrame f;
  final double r1;
  final double r2;

  @override
  double get tMin => 0;
  @override
  double get tMax => 2 * math.pi;
  @override
  double get period => 2 * math.pi;
  @override
  double? get radius => r1 == r2 ? r1 : null;
  @override
  int get initialSegments => 16;

  @override
  void eval(double t, Float64List out, [int at = 0]) {
    final c = math.cos(t) * r1, s = math.sin(t) * r2;
    for (var i = 0; i < 3; i++) {
      out[at + i] = f.origin[i] + c * f.x[i] + s * f.y[i];
    }
  }

  @override
  double project(Float64List q) {
    final dx = q[0] - f.origin[0],
        dy = q[1] - f.origin[1],
        dz = q[2] - f.origin[2];
    final x = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
    final y = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
    var t = math.atan2(y / r2, x / r1);
    if (r1 != r2) {
      // Elipsa: kąt parametryczny poprawiony metodą Newtona dla odległości.
      for (var it = 0; it < 8; it++) {
        final c = math.cos(t), s = math.sin(t);
        final ex = r1 * c - x, ey = r2 * s - y;
        final g = -ex * r1 * s + ey * r2 * c;
        final h = r1 * r1 * s * s + r2 * r2 * c * c - ex * r1 * c - ey * r2 * s;
        if (!(h.abs() > 1e-300)) break;
        final step = g / h;
        t -= step;
        if (step.abs() < 1e-14) break;
      }
    }
    if (t < 0) t += 2 * math.pi;
    return t;
  }
}

/// Hiperbola c + a·cosh t·x + b·sinh t·y i parabola c + f·t²·x + 2f·t·y.
final class OpenConicCurve extends StepCurve {
  OpenConicCurve.hyperbola(this.f, this.a, this.b) : parabola = false;
  OpenConicCurve.parabola(this.f, this.a) : b = 0, parabola = true;

  final StepFrame f;
  final double a;
  final double b;
  final bool parabola;

  @override
  double get tMin => parabola ? -1e6 : -30;
  @override
  double get tMax => -tMin;
  @override
  double get period => 0;

  @override
  void eval(double t, Float64List out, [int at = 0]) {
    final double x, y;
    if (parabola) {
      x = a * t * t;
      y = 2 * a * t;
    } else {
      x = a * _cosh(t);
      y = b * _sinh(t);
    }
    for (var i = 0; i < 3; i++) {
      out[at + i] = f.origin[i] + x * f.x[i] + y * f.y[i];
    }
  }

  @override
  double project(Float64List q) {
    final dx = q[0] - f.origin[0],
        dy = q[1] - f.origin[1],
        dz = q[2] - f.origin[2];
    final y = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
    // Punkt leży na krzywej (wierzchołek krawędzi): parametr wprost z y.
    if (parabola) return a == 0 ? 0 : y / (2 * a);
    return b == 0 ? 0 : _asinh(y / b);
  }
}

double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
double _asinh(double x) => math.log(x + math.sqrt(x * x + 1));

/// Łamana `POLYLINE`: parametr i od punktu i do i + 1.
final class PolylineCurve extends StepCurve {
  PolylineCurve(this.points);

  final Float64List points;

  int get _n => points.length ~/ 3;
  @override
  double get tMin => 0;
  @override
  double get tMax => (_n - 1).toDouble();
  @override
  double get period => 0;

  @override
  void eval(double t, Float64List out, [int at = 0]) {
    final i = t.floor().clamp(0, _n - 2);
    final s = t - i;
    for (var k = 0; k < 3; k++) {
      out[at + k] = points[i * 3 + k] * (1 - s) + points[(i + 1) * 3 + k] * s;
    }
  }

  @override
  double project(Float64List q) {
    var best = 0.0, bestD = double.infinity;
    final pt = Float64List(3);
    for (var i = 0; i < _n - 1; i++) {
      final ax = points[i * 3], ay = points[i * 3 + 1], az = points[i * 3 + 2];
      final dx = points[i * 3 + 3] - ax,
          dy = points[i * 3 + 4] - ay,
          dz = points[i * 3 + 5] - az;
      final l2 = dx * dx + dy * dy + dz * dz;
      var s = l2 > 0
          ? ((q[0] - ax) * dx + (q[1] - ay) * dy + (q[2] - az) * dz) / l2
          : 0.0;
      s = s.clamp(0, 1);
      eval(i + s, pt);
      final d = _dist2(pt, q);
      if (d < bestD) {
        bestD = d;
        best = i + s;
      }
    }
    return best;
  }

  @override
  void sample(double t0, double t1, BrepTolerance tol, List<double> out) {
    // Wierzchołki łamanej między t0 i t1.
    // Parametry przycięcia są z pliku: poza łamaną nie ma wierzchołków.
    final lo = math.max(math.min(t0, t1), -1.0);
    final hi = math.min(math.max(t0, t1), points.length / 3);
    if (!(lo < hi)) return;
    final ids = [
      for (var i = lo.floor() + 1; i < hi; i++)
        if (i > lo) i,
    ];
    final ordered = t0 <= t1 ? ids : ids.reversed;
    for (final i in ordered) {
      out
        ..add(points[i * 3])
        ..add(points[i * 3 + 1])
        ..add(points[i * 3 + 2]);
    }
  }
}

/// Krzywa B-spline (także wymierna).
final class BSplineCurve extends StepCurve {
  BSplineCurve(this.degree, this.ctrl, this.weights, this.knots)
    : count = ctrl.length ~/ 3 {
    _closed = _checkClosed();
  }

  final int degree;
  final int count;
  final Float64List ctrl; // x, y, z
  final Float64List? weights;
  final Float64List knots;
  var _closed = false;

  late final _n = Float64List(degree + 1);
  late final _d = Float64List(degree + 1);
  late final _left = Float64List(degree + 1);
  late final _right = Float64List(degree + 1);
  late final _ndu = Float64List((degree + 1) * (degree + 1));

  @override
  double get tMin => knots[degree];
  @override
  double get tMax => knots[count];
  @override
  double get period => _closed ? tMax - tMin : 0;

  @override
  int get initialSegments {
    var spans = 0;
    for (var i = degree; i < count; i++) {
      if (knots[i + 1] > knots[i]) spans++;
    }
    return math.min(512, math.max(2, spans) * math.max(2, degree));
  }

  bool _checkClosed() {
    final a = Float64List(3), b = Float64List(3);
    eval(tMin, a);
    eval(tMax, b);
    var size = 0.0;
    for (var i = 0; i < 3; i++) {
      var lo = double.infinity, hi = double.negativeInfinity;
      for (var k = 0; k < count; k++) {
        lo = math.min(lo, ctrl[k * 3 + i]);
        hi = math.max(hi, ctrl[k * 3 + i]);
      }
      size = math.max(size, hi - lo);
    }
    return math.sqrt(_dist2(a, b)) <= size * 1e-9;
  }

  @override
  void eval(double t0, Float64List out, [int at = 0]) {
    final p = degree;
    // Krzywa zamknięta: parametr spoza zakresu zawijamy, bo krawędź może zaczynać się
    // w dowolnym miejscu pętli i przechodzić przez szew.
    final t = _closed && (t0 < tMin || t0 > tMax)
        ? tMin + (t0 - tMin) % (tMax - tMin)
        : t0;
    final span = findSpan(knots, p, count, t);
    basisDerivs(knots, span, t, p, _n, _d, _left, _right, _ndu);
    var x = 0.0, y = 0.0, z = 0.0, w = 0.0;
    final ws = weights;
    for (var j = 0; j <= p; j++) {
      final i = span - p + j;
      final nw = _n[j] * (ws == null ? 1.0 : ws[i]);
      x += nw * ctrl[i * 3];
      y += nw * ctrl[i * 3 + 1];
      z += nw * ctrl[i * 3 + 2];
      w += nw;
    }
    if (w == 0) w = 1;
    out[at] = x / w;
    out[at + 1] = y / w;
    out[at + 2] = z / w;
  }

  @override
  double project(Float64List q) =>
      projectBySamples(this, q, math.min(2000, initialSegments * 4));
}

/// Krzywa złożona z kilku odcinków parametru (`COMPOSITE_CURVE`): parametr i + s dla
/// odcinka i.
final class CompositeCurve extends StepCurve {
  CompositeCurve(this.segments, this.ranges);

  final List<StepCurve> segments;

  /// (t0, t1) każdego odcinka w jego parametrze (z kierunkiem).
  final List<(double, double)> ranges;

  @override
  double get tMin => 0;
  @override
  double get tMax => segments.length.toDouble();
  @override
  double get period => 0;
  @override
  int get initialSegments => segments.length * 8;

  @override
  void eval(double t, Float64List out, [int at = 0]) {
    final i = t.floor().clamp(0, segments.length - 1);
    final s = t - i;
    final (a, b) = ranges[i];
    segments[i].eval(a + (b - a) * s, out, at);
  }

  @override
  double project(Float64List q) =>
      projectBySamples(this, q, math.min(2000, segments.length * 32));
}

// ---------------------------------------------------------------------------------------
// Powierzchnie
// ---------------------------------------------------------------------------------------

/// Powierzchnia w parametrach przeskalowanych (u, v) tak, żeby jednostka parametru
/// odpowiadała mniej więcej jednostce długości. Normalna S_u × S_v jest zgodna z normalną
/// powierzchni według ISO 10303-42, więc trójkąty przeciwne do wskazówek zegara w (u, v)
/// mają normalną powierzchni.
abstract class StepSurface {
  bool get planar => false;

  /// Okresy (0: bez okresu).
  double get uPeriod => 0;
  double get vPeriod => 0;

  /// Punkt do `out[at..at+2]`.
  void eval(double u, double v, Float64List out, [int at = 0]);

  /// Punkt, S_u i S_v do `out[0..8]`.
  void derivs(double u, double v, Float64List out);

  /// (u, v) punktu powierzchni najbliższego [q]; [hu], [hv]: podpowiedź (NaN: brak).
  /// u albo v NaN: punkt osobliwy (biegun), parametr nieokreślony.
  (double, double) project(Float64List q, double hu, double hv);

  /// v bieguna, w którym zbiegają się linie u (strona większych v przy [up]); NaN: brak.
  double poleV({required bool up}) => double.nan;

  /// u bieguna dla linii v (strona większych u przy [right]); NaN: brak.
  double poleU({required bool right}) => double.nan;

  /// Klucz kształtu do pamięci powtórzeń: parametry wewnętrzne bez położenia (null:
  /// powierzchnia bez pamięci powtórzeń) i układ lokalny.
  String? get shapeKey => null;
  StepFrame? get frame => null;
}

/// Powierzchnie analityczne z układem lokalnym (płaszczyzna, walec, stożek, kula, torus).
enum AnalyticKind { plane, cylinder, cone, sphere, torus }

final class AnalyticSurface extends StepSurface {
  AnalyticSurface(this.kind, this.f, {this.r = 0, this.r2 = 0, this.angle = 0})
    : _tan = math.tan(angle);

  final AnalyticKind kind;
  final StepFrame f;
  final double r;
  final double r2;
  final double angle;
  final double _tan;

  @override
  StepFrame get frame => f;

  @override
  String get shapeKey => '${kind.index}:$r:$r2:$angle';

  @override
  bool get planar => kind == AnalyticKind.plane;

  /// Skala u (promień odniesienia).
  double get uScale => switch (kind) {
    AnalyticKind.plane => 1,
    AnalyticKind.cylinder || AnalyticKind.sphere => r,
    AnalyticKind.cone => r > 1e-9 ? r : 1,
    AnalyticKind.torus => r + r2 > 0 ? r + r2 : r2,
  };

  double get vScale => kind == AnalyticKind.torus ? r2 : 1;

  @override
  double get uPeriod => kind == AnalyticKind.plane ? 0 : 2 * math.pi * uScale;
  @override
  double get vPeriod => kind == AnalyticKind.torus ? 2 * math.pi * vScale : 0;

  @override
  double poleV({required bool up}) => switch (kind) {
    AnalyticKind.sphere => (up ? 1 : -1) * math.pi / 2 * r,
    AnalyticKind.cone when _tan != 0 =>
      // Wierzchołek: r + v·tg α = 0. Leży po stronie [up], jeśli tam jest.
      (-r / _tan) > 0 == up || r == 0 ? -r / _tan : double.nan,
    _ => double.nan,
  };

  void _local(double u, double v, Float64List out) {
    switch (kind) {
      case AnalyticKind.plane:
        out[0] = u;
        out[1] = v;
        out[2] = 0;
      case AnalyticKind.cylinder:
        final a = u / uScale;
        out[0] = r * math.cos(a);
        out[1] = r * math.sin(a);
        out[2] = v;
      case AnalyticKind.cone:
        final a = u / uScale;
        final rr = r + v * _tan;
        out[0] = rr * math.cos(a);
        out[1] = rr * math.sin(a);
        out[2] = v;
      case AnalyticKind.sphere:
        final a = u / uScale, b = v / r;
        out[0] = r * math.cos(b) * math.cos(a);
        out[1] = r * math.cos(b) * math.sin(a);
        out[2] = r * math.sin(b);
      case AnalyticKind.torus:
        final a = u / uScale, b = v / r2;
        final rr = r + r2 * math.cos(b);
        out[0] = rr * math.cos(a);
        out[1] = rr * math.sin(a);
        out[2] = r2 * math.sin(b);
    }
  }

  final _l = Float64List(3);

  @override
  void eval(double u, double v, Float64List out, [int at = 0]) {
    _local(u, v, _l);
    final cx = _l[0], cy = _l[1], cz = _l[2];
    for (var i = 0; i < 3; i++) {
      out[at + i] = f.origin[i] + cx * f.x[i] + cy * f.y[i] + cz * f.z[i];
    }
  }

  @override
  void derivs(double u, double v, Float64List out) {
    eval(u, v, out);
    double sux, suy, suz, svx, svy, svz;
    switch (kind) {
      case AnalyticKind.plane:
        sux = 1;
        suy = 0;
        suz = 0;
        svx = 0;
        svy = 1;
        svz = 0;
      case AnalyticKind.cylinder:
        final a = u / uScale;
        sux = -math.sin(a) * r / uScale;
        suy = math.cos(a) * r / uScale;
        suz = 0;
        svx = 0;
        svy = 0;
        svz = 1;
      case AnalyticKind.cone:
        final a = u / uScale;
        final rr = r + v * _tan;
        sux = -math.sin(a) * rr / uScale;
        suy = math.cos(a) * rr / uScale;
        suz = 0;
        svx = _tan * math.cos(a);
        svy = _tan * math.sin(a);
        svz = 1;
      case AnalyticKind.sphere:
        final a = u / uScale, b = v / r;
        sux = -r * math.cos(b) * math.sin(a) / uScale;
        suy = r * math.cos(b) * math.cos(a) / uScale;
        suz = 0;
        svx = -math.sin(b) * math.cos(a);
        svy = -math.sin(b) * math.sin(a);
        svz = math.cos(b);
      case AnalyticKind.torus:
        final a = u / uScale, b = v / r2;
        final rr = r + r2 * math.cos(b);
        sux = -rr * math.sin(a) / uScale;
        suy = rr * math.cos(a) / uScale;
        suz = 0;
        svx = -math.sin(b) * math.cos(a);
        svy = -math.sin(b) * math.sin(a);
        svz = math.cos(b);
    }
    for (var i = 0; i < 3; i++) {
      out[3 + i] = sux * f.x[i] + suy * f.y[i] + suz * f.z[i];
      out[6 + i] = svx * f.x[i] + svy * f.y[i] + svz * f.z[i];
    }
  }

  @override
  (double, double) project(Float64List q, double hu, double hv) {
    final dx = q[0] - f.origin[0], dy = q[1] - f.origin[1];
    final dz = q[2] - f.origin[2];
    final lx = dx * f.x[0] + dy * f.x[1] + dz * f.x[2];
    final ly = dx * f.y[0] + dy * f.y[1] + dz * f.y[2];
    final lz = dx * f.z[0] + dy * f.z[1] + dz * f.z[2];
    if (kind == AnalyticKind.plane) return (lx, ly);
    final rho = math.sqrt(lx * lx + ly * ly);
    final tiny = 1e-9 * (r + r2 + 1e-300);
    switch (kind) {
      case AnalyticKind.cylinder:
        return (math.atan2(ly, lx) * uScale, lz);
      case AnalyticKind.cone:
        // Rzut na tworzącą: v z odległości od osi i wysokości. Część stożka za
        // wierzchołkiem (r + v·tg α < 0) ma kąt przesunięty o π.
        final c = math.cos(angle), s = math.sin(angle);
        // Tworząca: (r + v·tg α, v) = (r, 0) + v/cos α · (sin α, cos α).
        // W półpłaszczyźnie przez oś stożek to dwie proste: (r + v·tg α, v) i odbita
        // (−(r + v·tg α), v), czyli druga połowa stożka za wierzchołkiem (kąt + π).
        // Rzut na obie, bliższy wygrywa.
        var v = ((rho - r) * s + lz * c) * c;
        var rr = r + v * _tan;
        var a = math.atan2(ly, lx);
        final v2 = ((-rho - r) * s + lz * c) * c;
        final rr2 = r + v2 * _tan;
        final d1 = (rr - rho) * (rr - rho) + (v - lz) * (v - lz);
        final d2 = (rr2 + rho) * (rr2 + rho) + (v2 - lz) * (v2 - lz);
        if (d2 < d1) {
          v = v2;
          rr = rr2;
          a += math.pi;
        }
        if (rho <= tiny || rr.abs() <= tiny) return (double.nan, v);
        return (a * uScale, v);
      case AnalyticKind.sphere:
        final v = math.atan2(lz, rho) * r;
        if (rho <= tiny) return (double.nan, v);
        return (math.atan2(ly, lx) * uScale, v);
      case AnalyticKind.torus:
        // Torus wrzecionowy (promień rury większy od promienia osi) przechodzi przez oś:
        // punkt może leżeć na okręgu rury po drugiej stronie osi (kąt + π).
        final d1 = math.sqrt((rho - r) * (rho - r) + lz * lz) - r2;
        final d2 = math.sqrt((rho + r) * (rho + r) + lz * lz) - r2;
        if (r2 > r && d2.abs() < d1.abs()) {
          final v = math.atan2(lz, -rho - r) * r2;
          if (rho <= tiny) return (double.nan, v);
          return ((math.atan2(ly, lx) + math.pi) * uScale, v);
        }
        final v = math.atan2(lz, rho - r) * r2;
        if (rho <= tiny) return (double.nan, v);
        return (math.atan2(ly, lx) * uScale, v);
      case AnalyticKind.plane:
        return (lx, ly);
    }
  }
}

/// Powierzchnia ogólna liczona w parametrach własnych (s, t), z przeskalowaniem do (u, v):
/// u = s·su, v = t·sv. Rzutowanie metodą Gaussa–Newtona z tłumieniem, start z podpowiedzi
/// albo z najbliższej próbki siatki.
abstract class ParametricSurface extends StepSurface {
  double get s0;
  double get s1;
  double get t0;
  double get t1;

  /// Punkt i pochodne w parametrach własnych: out[0..8] = S, S_s, S_t.
  void rawDerivs(double s, double t, Float64List out);

  void rawEval(double s, double t, Float64List out, [int at = 0]);

  /// Okresy w parametrach własnych (0: bez okresu).
  double get sPeriodRaw => 0;
  double get tPeriodRaw => 0;

  /// Czy linia s = const (t = const) w danym końcu zbiega się do punktu.
  bool sPole(bool high) => false;
  bool tPole(bool high) => false;

  late final (double, double) _scale = _computeScale();
  double get su => _scale.$1;
  double get sv => _scale.$2;

  (double, double) _computeScale() {
    final d = Float64List(9);
    var a = 0.0, b = 0.0;
    var na = 0, nb = 0;
    const n = 6;
    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= n; j++) {
        rawDerivs(s0 + (s1 - s0) * i / n, t0 + (t1 - t0) * j / n, d);
        final la = math.sqrt(d[3] * d[3] + d[4] * d[4] + d[5] * d[5]);
        final lb = math.sqrt(d[6] * d[6] + d[7] * d[7] + d[8] * d[8]);
        if (la.isFinite) {
          a += la;
          na++;
        }
        if (lb.isFinite) {
          b += lb;
          nb++;
        }
      }
    }
    a = na > 0 ? a / na : 1;
    b = nb > 0 ? b / nb : 1;
    return (a > 1e-300 ? a : 1.0, b > 1e-300 ? b : 1.0);
  }

  @override
  double get uPeriod => sPeriodRaw * su;
  @override
  double get vPeriod => tPeriodRaw * sv;

  @override
  double poleV({required bool up}) =>
      tPole(up) ? (up ? t1 : t0) * sv : double.nan;

  @override
  double poleU({required bool right}) =>
      sPole(right) ? (right ? s1 : s0) * su : double.nan;

  @override
  void eval(double u, double v, Float64List out, [int at = 0]) =>
      rawEval(u / su, v / sv, out, at);

  @override
  void derivs(double u, double v, Float64List out) {
    rawDerivs(u / su, v / sv, out);
    for (var i = 3; i < 6; i++) {
      out[i] /= su;
    }
    for (var i = 6; i < 9; i++) {
      out[i] /= sv;
    }
  }

  /// Siatka próbek do startu rzutowania.
  late final Float64List _grid = _buildGrid();
  int get _gn => 24;

  Float64List _buildGrid() {
    final n = _gn;
    final g = Float64List((n + 1) * (n + 1) * 3);
    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= n; j++) {
        rawEval(
          s0 + (s1 - s0) * i / n,
          t0 + (t1 - t0) * j / n,
          g,
          (i * (n + 1) + j) * 3,
        );
      }
    }
    return g;
  }

  final _d = Float64List(9);

  /// Gauss–Newton z tłumieniem od (s, t); wynik (s, t, odległość²).
  (double, double, double) _newton(Float64List q, double s0_, double t0_) {
    var s = s0_, t = t0_;
    final d = _d;
    var lambda = 1e-9;
    rawDerivs(s, t, d);
    var rx = d[0] - q[0], ry = d[1] - q[1], rz = d[2] - q[2];
    var err = rx * rx + ry * ry + rz * rz;
    final sp = sPeriodRaw, tp = tPeriodRaw;
    for (var it = 0; it < 30; it++) {
      final a = d[3] * d[3] + d[4] * d[4] + d[5] * d[5];
      final b = d[3] * d[6] + d[4] * d[7] + d[5] * d[8];
      final c = d[6] * d[6] + d[7] * d[7] + d[8] * d[8];
      final gs = d[3] * rx + d[4] * ry + d[5] * rz;
      final gt = d[6] * rx + d[7] * ry + d[8] * rz;
      var improved = false;
      for (var tries = 0; tries < 8; tries++) {
        final aa = a * (1 + lambda) + 1e-300, cc = c * (1 + lambda) + 1e-300;
        final det = aa * cc - b * b;
        if (!(det.abs() > 0)) {
          lambda *= 10;
          continue;
        }
        var ds = -(cc * gs - b * gt) / det;
        var dt = -(aa * gt - b * gs) / det;
        if (!ds.isFinite || !dt.isFinite) {
          lambda *= 10;
          continue;
        }
        var ns = s + ds, nt = t + dt;
        if (sp == 0) ns = ns.clamp(s0, s1);
        if (tp == 0) nt = nt.clamp(t0, t1);
        ds = ns - s;
        dt = nt - t;
        rawDerivs(ns, nt, d);
        final nx = d[0] - q[0], ny = d[1] - q[1], nz = d[2] - q[2];
        final ne = nx * nx + ny * ny + nz * nz;
        if (ne <= err) {
          s = ns;
          t = nt;
          rx = nx;
          ry = ny;
          rz = nz;
          final gain = err - ne;
          err = ne;
          lambda = math.max(lambda / 10, 1e-12);
          improved = true;
          if (gain <= 1e-28 * (1 + err) &&
              ds.abs() <= 1e-14 * (s1 - s0).abs() &&
              dt.abs() <= 1e-14 * (t1 - t0).abs()) {
            return (s, t, err);
          }
          break;
        }
        lambda *= 10;
        rawDerivs(s, t, d);
      }
      if (!improved) break;
    }
    return (s, t, err);
  }

  /// Tolerancja trafienia przy rzutowaniu (kwadrat odległości).
  double hitTolerance2 = 0;

  @override
  (double, double) project(Float64List q, double hu, double hv) {
    var bestS = double.nan, bestT = double.nan, bestE = double.infinity;
    if (hu.isFinite && hv.isFinite) {
      final (s, t, e) = _newton(q, hu / su, hv / sv);
      bestS = s;
      bestT = t;
      bestE = e;
      if (e <= hitTolerance2) return _finish(s, t);
    }
    // Najbliższe próbki siatki (kilka, bo powierzchnia może się zbliżać do siebie).
    final g = _grid;
    final n = _gn;
    final order = <(double, int)>[];
    for (var k = 0; k < g.length ~/ 3; k++) {
      final dx = g[k * 3] - q[0], dy = g[k * 3 + 1] - q[1];
      final dz = g[k * 3 + 2] - q[2];
      order.add((dx * dx + dy * dy + dz * dz, k));
    }
    order.sort((a, b) => a.$1.compareTo(b.$1));
    for (var c = 0; c < math.min(4, order.length); c++) {
      final k = order[c].$2;
      final i = k ~/ (n + 1), j = k % (n + 1);
      final (s, t, e) = _newton(
        q,
        s0 + (s1 - s0) * i / n,
        t0 + (t1 - t0) * j / n,
      );
      if (e < bestE) {
        bestE = e;
        bestS = s;
        bestT = t;
      }
      if (e <= hitTolerance2) break;
    }
    return _finish(bestS, bestT);
  }

  (double, double) _finish(double s, double t) {
    // Biegun: pochodna wzdłuż jednego parametru znika (cała linia w jednym punkcie).
    rawDerivs(s, t, _d);
    final ls =
        math.sqrt(_d[3] * _d[3] + _d[4] * _d[4] + _d[5] * _d[5]) * (s1 - s0);
    final lt =
        math.sqrt(_d[6] * _d[6] + _d[7] * _d[7] + _d[8] * _d[8]) * (t1 - t0);
    final scale = su * (s1 - s0) + sv * (t1 - t0);
    final tiny = 1e-7 * scale;
    final u = ls <= tiny ? double.nan : s * su;
    final v = lt <= tiny ? double.nan : t * sv;
    return (u, v);
  }
}

/// Powierzchnia B-spline (także wymierna) z punktami kontrolnymi [ctrl] (s × t, wierszami
/// po s).
final class BSplineSurface extends ParametricSurface {
  BSplineSurface({
    required this.pu,
    required this.pv,
    required this.nu,
    required this.nv,
    required this.ctrl,
    required this.weights,
    required this.uKnots,
    required this.vKnots,
  }) {
    _sClosed = _closedIn(true);
    _tClosed = _closedIn(false);
  }

  final int pu;
  final int pv;
  final int nu;
  final int nv;
  final Float64List ctrl; // (i·nv + j)·3
  final Float64List? weights;
  final Float64List uKnots;
  final Float64List vKnots;
  var _sClosed = false;
  var _tClosed = false;

  /// Parametr zamkniętego kierunku sprowadzony do zakresu węzłów: siatka ściany może
  /// leżeć o okres dalej, a poza zakresem B-spline się rozjeżdża.
  static double _wrap(double x, double lo, double hi) =>
      x < lo || x > hi ? lo + (x - lo) % (hi - lo) : x;

  late final _nu = Float64List(pu + 1);
  late final _du = Float64List(pu + 1);
  late final _nv = Float64List(pv + 1);
  late final _dv = Float64List(pv + 1);
  late final _lu = Float64List(pu + 1);
  late final _ru = Float64List(pu + 1);
  late final _lv = Float64List(pv + 1);
  late final _rv = Float64List(pv + 1);
  late final _nduU = Float64List((pu + 1) * (pu + 1));
  late final _nduV = Float64List((pv + 1) * (pv + 1));

  @override
  double get s0 => uKnots[pu];
  @override
  double get s1 => uKnots[nu];
  @override
  double get t0 => vKnots[pv];
  @override
  double get t1 => vKnots[nv];

  @override
  double get sPeriodRaw => _sClosed ? s1 - s0 : 0;
  @override
  double get tPeriodRaw => _tClosed ? t1 - t0 : 0;

  late final double _size = () {
    var size = 0.0;
    for (var k = 0; k < 3; k++) {
      var lo = double.infinity, hi = double.negativeInfinity;
      for (var i = 0; i < nu * nv; i++) {
        lo = math.min(lo, ctrl[i * 3 + k]);
        hi = math.max(hi, ctrl[i * 3 + k]);
      }
      size = math.max(size, hi - lo);
    }
    return size;
  }();

  bool _closedIn(bool s) {
    final a = Float64List(3), b = Float64List(3);
    for (var k = 0; k <= 4; k++) {
      final x = k / 4;
      if (s) {
        rawEval(s0, t0 + (t1 - t0) * x, a);
        rawEval(s1, t0 + (t1 - t0) * x, b);
      } else {
        rawEval(s0 + (s1 - s0) * x, t0, a);
        rawEval(s0 + (s1 - s0) * x, t1, b);
      }
      if (math.sqrt(_dist2(a, b)) > _size * 1e-7) return false;
    }
    // Zamknięta w s, ale nie zdegenerowana do punktu (ta sama linia na obu końcach).
    return true;
  }

  /// Czy wiersz punktów kontrolnych (i stały albo j stały) leży w jednym punkcie.
  bool _rowCollapsed(bool sRow, bool high) {
    final tiny = _size * 1e-9;
    if (sRow) {
      final i = high ? nu - 1 : 0;
      for (var j = 1; j < nv; j++) {
        for (var k = 0; k < 3; k++) {
          if ((ctrl[(i * nv + j) * 3 + k] - ctrl[(i * nv) * 3 + k]).abs() >
              tiny) {
            return false;
          }
        }
      }
    } else {
      final j = high ? nv - 1 : 0;
      for (var i = 1; i < nu; i++) {
        for (var k = 0; k < 3; k++) {
          if ((ctrl[(i * nv + j) * 3 + k] - ctrl[j * 3 + k]).abs() > tiny) {
            return false;
          }
        }
      }
    }
    return true;
  }

  // Biegun dla linii u (zmienne s przy stałym t): wiersz t = t0 albo t1 w jednym punkcie.
  @override
  bool tPole(bool high) => _rowCollapsed(false, high);
  @override
  bool sPole(bool high) => _rowCollapsed(true, high);

  @override
  void rawEval(double s0_, double t0_, Float64List out, [int at = 0]) {
    final s = _sClosed ? _wrap(s0_, s0, s1) : s0_;
    final t = _tClosed ? _wrap(t0_, t0, t1) : t0_;
    final su = findSpan(uKnots, pu, nu, s);
    final sv = findSpan(vKnots, pv, nv, t);
    basisDerivs(uKnots, su, s, pu, _nu, _du, _lu, _ru, _nduU);
    basisDerivs(vKnots, sv, t, pv, _nv, _dv, _lv, _rv, _nduV);
    var x = 0.0, y = 0.0, z = 0.0, w = 0.0;
    final ws = weights;
    for (var a = 0; a <= pu; a++) {
      final i = su - pu + a;
      for (var b = 0; b <= pv; b++) {
        final j = sv - pv + b;
        final idx = i * nv + j;
        final f = _nu[a] * _nv[b] * (ws == null ? 1.0 : ws[idx]);
        x += f * ctrl[idx * 3];
        y += f * ctrl[idx * 3 + 1];
        z += f * ctrl[idx * 3 + 2];
        w += f;
      }
    }
    if (w == 0) w = 1;
    out[at] = x / w;
    out[at + 1] = y / w;
    out[at + 2] = z / w;
  }

  @override
  void rawDerivs(double s0_, double t0_, Float64List out) {
    final s = _sClosed ? _wrap(s0_, s0, s1) : s0_;
    final t = _tClosed ? _wrap(t0_, t0, t1) : t0_;
    final spu = findSpan(uKnots, pu, nu, s);
    final spv = findSpan(vKnots, pv, nv, t);
    basisDerivs(uKnots, spu, s, pu, _nu, _du, _lu, _ru, _nduU);
    basisDerivs(vKnots, spv, t, pv, _nv, _dv, _lv, _rv, _nduV);
    // Współrzędne jednorodne: A = Σ N w P, A_s, A_t, w, w_s, w_t.
    var ax = 0.0, ay = 0.0, az = 0.0, w = 0.0;
    var asx = 0.0, asy = 0.0, asz = 0.0, ws = 0.0;
    var atx = 0.0, aty = 0.0, atz = 0.0, wt = 0.0;
    final wts = weights;
    for (var a = 0; a <= pu; a++) {
      final i = spu - pu + a;
      for (var b = 0; b <= pv; b++) {
        final j = spv - pv + b;
        final idx = i * nv + j;
        final cw = wts == null ? 1.0 : wts[idx];
        final px = ctrl[idx * 3] * cw,
            py = ctrl[idx * 3 + 1] * cw,
            pz = ctrl[idx * 3 + 2] * cw;
        final f = _nu[a] * _nv[b];
        final fs = _du[a] * _nv[b];
        final ft = _nu[a] * _dv[b];
        ax += f * px;
        ay += f * py;
        az += f * pz;
        w += f * cw;
        asx += fs * px;
        asy += fs * py;
        asz += fs * pz;
        ws += fs * cw;
        atx += ft * px;
        aty += ft * py;
        atz += ft * pz;
        wt += ft * cw;
      }
    }
    if (w == 0) w = 1;
    final x = ax / w, y = ay / w, z = az / w;
    out[0] = x;
    out[1] = y;
    out[2] = z;
    out[3] = (asx - ws * x) / w;
    out[4] = (asy - ws * y) / w;
    out[5] = (asz - ws * z) / w;
    out[6] = (atx - wt * x) / w;
    out[7] = (aty - wt * y) / w;
    out[8] = (atz - wt * z) / w;
  }
}

/// Powierzchnia obrotowa: krzywa obrócona wokół osi o kąt s (ISO: u to kąt, v parametr
/// krzywej).
final class RevolutionSurface extends ParametricSurface {
  RevolutionSurface(this.curve, this.origin, this.axis) {
    _prepare();
  }

  final StepCurve curve;
  final Float64List origin;
  final Float64List axis; // jednostkowa

  late double _t0, _t1;
  late bool _poleLo, _poleHi;
  late double _profileSize;

  void _prepare() {
    _t0 = curve.tMin;
    _t1 = curve.tMax;
    if (!_t0.isFinite || _t0.abs() > 1e100) _t0 = 0;
    if (!_t1.isFinite || _t1.abs() > 1e100) _t1 = 1;
    final p = Float64List(3);
    var size = 0.0;
    for (var k = 0; k <= 8; k++) {
      curve.eval(_t0 + (_t1 - _t0) * k / 8, p);
      final (rho, _) = _rh(p);
      size = math.max(size, rho);
    }
    _profileSize = size > 0 ? size : 1;
    curve.eval(_t0, p);
    _poleLo = _rh(p).$1 <= 1e-9 * _profileSize;
    curve.eval(_t1, p);
    _poleHi = _rh(p).$1 <= 1e-9 * _profileSize;
  }

  /// Odległość od osi i wysokość wzdłuż osi.
  (double, double) _rh(Float64List p) {
    final dx = p[0] - origin[0], dy = p[1] - origin[1], dz = p[2] - origin[2];
    final h = dx * axis[0] + dy * axis[1] + dz * axis[2];
    final rx = dx - h * axis[0], ry = dy - h * axis[1], rz = dz - h * axis[2];
    return (math.sqrt(rx * rx + ry * ry + rz * rz), h);
  }

  /// Linia na prostej (pierwszy krok dla krzywych z nieskończonym parametrem): ustawiane
  /// z zewnątrz, gdy profil to `LINE` ograniczony krawędziami ściany.
  void limitProfile(double a, double b) {
    _t0 = math.min(a, b);
    _t1 = math.max(a, b);
  }

  @override
  double get s0 => 0;
  @override
  double get s1 => 2 * math.pi;
  @override
  double get t0 => _t0;
  @override
  double get t1 => _t1;
  @override
  double get sPeriodRaw => 2 * math.pi;
  @override
  double get tPeriodRaw => curve.period;
  @override
  bool tPole(bool high) => high ? _poleHi : _poleLo;

  final _c = Float64List(3);
  final _cd = Float64List(3);

  @override
  void rawEval(double s, double t, Float64List out, [int at = 0]) {
    curve.eval(t, _c);
    _rotate(_c, s, out, at);
  }

  void _rotate(Float64List p, double s, Float64List out, int at) {
    final dx = p[0] - origin[0], dy = p[1] - origin[1], dz = p[2] - origin[2];
    final h = dx * axis[0] + dy * axis[1] + dz * axis[2];
    final rx = dx - h * axis[0], ry = dy - h * axis[1], rz = dz - h * axis[2];
    // axis × r
    final cx = axis[1] * rz - axis[2] * ry;
    final cy = axis[2] * rx - axis[0] * rz;
    final cz = axis[0] * ry - axis[1] * rx;
    final c = math.cos(s), sn = math.sin(s);
    out[at] = origin[0] + h * axis[0] + rx * c + cx * sn;
    out[at + 1] = origin[1] + h * axis[1] + ry * c + cy * sn;
    out[at + 2] = origin[2] + h * axis[2] + rz * c + cz * sn;
  }

  @override
  void rawDerivs(double s, double t, Float64List out) {
    rawEval(s, t, out);
    // S_s = axis × (S - origin) (obrót), S_t = obrócona pochodna krzywej.
    final dx = out[0] - origin[0], dy = out[1] - origin[1];
    final dz = out[2] - origin[2];
    out[3] = axis[1] * dz - axis[2] * dy;
    out[4] = axis[2] * dx - axis[0] * dz;
    out[5] = axis[0] * dy - axis[1] * dx;
    // Pochodna krzywej różnicą centralną.
    final h = 1e-6 * (_t1 - _t0).abs() + 1e-12;
    curve.eval(t + h, _c);
    curve.eval(t - h, _cd);
    final tx = (_c[0] - _cd[0]) / (2 * h);
    final ty = (_c[1] - _cd[1]) / (2 * h);
    final tz = (_c[2] - _cd[2]) / (2 * h);
    // Obrót wektora (bez przesunięcia).
    final hh = tx * axis[0] + ty * axis[1] + tz * axis[2];
    final rx = tx - hh * axis[0],
        ry = ty - hh * axis[1],
        rz = tz - hh * axis[2];
    final cx = axis[1] * rz - axis[2] * ry;
    final cy = axis[2] * rx - axis[0] * rz;
    final cz = axis[0] * ry - axis[1] * rx;
    final c = math.cos(s), sn = math.sin(s);
    out[6] = hh * axis[0] + rx * c + cx * sn;
    out[7] = hh * axis[1] + ry * c + cy * sn;
    out[8] = hh * axis[2] + rz * c + cz * sn;
  }

  /// Profil w (odległość od osi, wysokość) do szybkiego rzutowania.
  late final Float64List _profile = () {
    const n = 256;
    final out = Float64List((n + 1) * 2);
    final p = Float64List(3);
    for (var k = 0; k <= n; k++) {
      curve.eval(_t0 + (_t1 - _t0) * k / n, p);
      final (rho, h) = _rh(p);
      out[k * 2] = rho;
      out[k * 2 + 1] = h;
    }
    return out;
  }();

  @override
  (double, double) project(Float64List q, double hu, double hv) {
    // Z podpowiedzią: Gauss–Newton od sąsiedniego punktu (zostaje na tym samym arkuszu,
    // gdy profil przecina oś i powierzchnia jest pokryta dwa razy).
    if (hu.isFinite && hv.isFinite && hitTolerance2 > 0) {
      final (s, t, e) = _newton(q, hu / su, hv / sv);
      if (e <= hitTolerance2) return _finish(s, t);
    }
    final (rho, h) = _rh(q);
    // t: najbliższy punkt profilu w półpłaszczyźnie (rho, h). Profil przecinający oś
    // daje dwa punkty w tym samym miejscu (powierzchnia pokryta dwa razy): wybieram
    // ten bliższy podpowiedzi, żeby sąsiednie punkty pętli były na tym samym arkuszu.
    final prof = _profile;
    final n = prof.length ~/ 2 - 1;
    final ds = Float64List(n + 1);
    var bestD = double.infinity;
    for (var k = 0; k <= n; k++) {
      final dr = prof[k * 2] - rho, dh = prof[k * 2 + 1] - h;
      final d = dr * dr + dh * dh;
      ds[k] = d;
      if (d < bestD) bestD = d;
    }
    final p = Float64List(3);
    double dist(double t) {
      curve.eval(t, p);
      final (r, hh) = _rh(p);
      return (r - rho) * (r - rho) + (hh - h) * (hh - h);
    }

    final step = (_t1 - _t0) / n;
    double refine(int k) {
      // Gęstsze próbki w przedziale (profil może zbliżać się do punktu dwa razy
      // w jednym odstępie próbek, np. przy przecięciu osi), potem złoty podział.
      final a = _t0 + step * math.max(0, k - 1);
      final b = _t0 + step * math.min(n, k + 1);
      const sub = 32;
      var bestJ = 0;
      var bestSub = double.infinity;
      for (var j = 0; j <= sub; j++) {
        final d = dist(a + (b - a) * j / sub);
        if (d < bestSub) {
          bestSub = d;
          bestJ = j;
        }
      }
      var lo = a + (b - a) * math.max(0, bestJ - 1) / sub;
      var hi = a + (b - a) * math.min(sub, bestJ + 1) / sub;
      const g = 0.6180339887498949;
      var x1 = hi - g * (hi - lo), x2 = lo + g * (hi - lo);
      var f1 = dist(x1), f2 = dist(x2);
      for (var it = 0; it < 70; it++) {
        if (f1 < f2) {
          hi = x2;
          x2 = x1;
          f2 = f1;
          x1 = hi - g * (hi - lo);
          f1 = dist(x1);
        } else {
          lo = x1;
          x1 = x2;
          f1 = f2;
          x2 = lo + g * (hi - lo);
          f2 = dist(x2);
        }
      }
      var t = (lo + hi) / 2;
      if (k == 0 && dist(_t0) <= dist(t)) t = _t0;
      if (k == n && dist(_t1) <= dist(t)) t = _t1;
      return t;
    }

    // Minima lokalne próbek bliskie najlepszemu.
    final limit = bestD * 4 + 1e-12 * _profileSize * _profileSize;
    final refined = <(double, double)>[];
    for (var k = 0; k <= n && refined.length < 8; k++) {
      if (ds[k] > limit) continue;
      if (k > 0 && ds[k - 1] < ds[k]) continue;
      if (k < n && ds[k + 1] < ds[k]) continue;
      final tk = refine(k);
      refined.add((tk, dist(tk)));
    }
    var best = double.infinity;
    for (final (_, d) in refined) {
      best = math.min(best, d);
    }
    final accept = best + 1e-12 * _profileSize * _profileSize;
    var result = (double.nan, double.nan);
    var resultGap = double.infinity;
    for (final (tk, d) in refined) {
      if (d > accept) continue;
      final uv = _angle(q, rho, tk);
      var gap = 0.0;
      if (hu.isFinite && hv.isFinite) {
        var du = uv.$1.isNaN ? 0.0 : (uv.$1 - hu).abs() % uPeriod;
        if (du > uPeriod / 2) du = uPeriod - du;
        var dv = (uv.$2 - hv).abs();
        if (vPeriod > 0) {
          dv %= vPeriod;
          if (dv > vPeriod / 2) dv = vPeriod - dv;
        }
        gap = du + dv;
      }
      if (gap < resultGap) {
        resultGap = gap;
        result = uv;
      }
    }
    if (result.$2.isNaN) result = _angle(q, rho, _t0);
    return result;
  }

  /// (u, v) punktu [q] dla parametru profilu [t]: kąt od punktu profilu do q wokół osi.
  (double, double) _angle(Float64List q, double rho, double t) {
    final p = _c;
    curve.eval(t, p);
    final ax = p[0] - origin[0], ay = p[1] - origin[1], az = p[2] - origin[2];
    final ha = ax * axis[0] + ay * axis[1] + az * axis[2];
    final rx = ax - ha * axis[0],
        ry = ay - ha * axis[1],
        rz = az - ha * axis[2];
    final qx = q[0] - origin[0], qy = q[1] - origin[1], qz = q[2] - origin[2];
    final hq = qx * axis[0] + qy * axis[1] + qz * axis[2];
    final bx = qx - hq * axis[0],
        by = qy - hq * axis[1],
        bz = qz - hq * axis[2];
    final cos = rx * bx + ry * by + rz * bz;
    // axis · (r × b)
    final sin =
        axis[0] * (ry * bz - rz * by) +
        axis[1] * (rz * bx - rx * bz) +
        axis[2] * (rx * by - ry * bx);
    final lr = math.sqrt(rx * rx + ry * ry + rz * rz);
    final v = t * sv;
    if (lr <= 1e-9 * _profileSize || rho <= 1e-9 * _profileSize) {
      return (double.nan, v);
    }
    var s = math.atan2(sin, cos);
    if (s < 0) s += 2 * math.pi;
    return (s * su, v);
  }
}

/// Powierzchnia wyciągnięta: C(s) + t·V.
final class ExtrusionSurface extends ParametricSurface {
  ExtrusionSurface(this.curve, this.dir) {
    _s0 = curve.tMin;
    _s1 = curve.tMax;
    if (!_s0.isFinite || _s0.abs() > 1e100) _s0 = 0;
    if (!_s1.isFinite || _s1.abs() > 1e100) _s1 = 1;
  }

  final StepCurve curve;
  final Float64List dir; // z długością

  late double _s0, _s1;

  @override
  double get s0 => _s0;
  @override
  double get s1 => _s1;
  @override
  double get t0 => -1;
  @override
  double get t1 => 1;
  @override
  double get sPeriodRaw => curve.period;

  final _c = Float64List(3);
  final _cd = Float64List(3);

  @override
  void rawEval(double s, double t, Float64List out, [int at = 0]) {
    curve.eval(s, _c);
    for (var i = 0; i < 3; i++) {
      out[at + i] = _c[i] + t * dir[i];
    }
  }

  @override
  void rawDerivs(double s, double t, Float64List out) {
    rawEval(s, t, out);
    final h = 1e-6 * (_s1 - _s0).abs() + 1e-12;
    curve.eval(s + h, _c);
    curve.eval(s - h, _cd);
    for (var i = 0; i < 3; i++) {
      out[3 + i] = (_c[i] - _cd[i]) / (2 * h);
      out[6 + i] = dir[i];
    }
  }

  @override
  (double, double) project(Float64List q, double hu, double hv) {
    // Rzut na krzywą w płaszczyźnie prostopadłej do kierunku.
    final l2 = dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2];
    final p = Float64List(3);
    double tOf(Float64List c) =>
        ((q[0] - c[0]) * dir[0] +
            (q[1] - c[1]) * dir[1] +
            (q[2] - c[2]) * dir[2]) /
        l2;
    double dist(double s) {
      curve.eval(s, p);
      final t = tOf(p);
      final dx = p[0] + t * dir[0] - q[0];
      final dy = p[1] + t * dir[1] - q[1];
      final dz = p[2] + t * dir[2] - q[2];
      return dx * dx + dy * dy + dz * dz;
    }

    const n = 256;
    var best = _s0, bestD = double.infinity;
    for (var k = 0; k <= n; k++) {
      final s = _s0 + (_s1 - _s0) * k / n;
      final d = dist(s);
      if (d < bestD) {
        bestD = d;
        best = s;
      }
    }
    final h = (_s1 - _s0) / n;
    var lo = math.max(_s0, best - h), hi = math.min(_s1, best + h);
    const g = 0.6180339887498949;
    var x1 = hi - g * (hi - lo), x2 = lo + g * (hi - lo);
    var f1 = dist(x1), f2 = dist(x2);
    for (var it = 0; it < 70; it++) {
      if (f1 < f2) {
        hi = x2;
        x2 = x1;
        f2 = f1;
        x1 = hi - g * (hi - lo);
        f1 = dist(x1);
      } else {
        lo = x1;
        x1 = x2;
        f1 = f2;
        x2 = lo + g * (hi - lo);
        f2 = dist(x2);
      }
    }
    final s = (lo + hi) / 2;
    curve.eval(s, p);
    return (s * su, tOf(p) * sv);
  }
}

// ---------------------------------------------------------------------------------------
// Czytanie geometrii z encji
// ---------------------------------------------------------------------------------------

/// Czyta krzywe i powierzchnie z encji modelu, z pamięcią podręczną po numerze encji.
final class GeometryReader {
  GeometryReader(this.m, {this.angleUnit = 1});

  final StepModel m;

  /// Radiany na jednostkę kąta płaskiego (półkąt stożka).
  final double angleUnit;

  final Map<int, StepCurve?> _curves = {};
  final Map<int, StepSurface?> _surfaces = {};

  /// Typ ostatniej krzywej, której nie dało się odczytać.
  String? badCurve;

  double? _number(StepEntity e, int i) {
    if (e.params.length <= i) return null;
    var v = e.params[i];
    if (v is StepTyped) v = v.value;
    if (v is! num) return null;
    final d = v.toDouble();
    return d.isFinite ? d : null;
  }

  /// Wektor `VECTOR(name, orientation, magnitude)` albo kierunek.
  Float64List? _vector(Object? ref) {
    final e = m.get(ref);
    if (e == null) return null;
    if (e.type == 'DIRECTION') return m.direction(ref);
    if (e.type != 'VECTOR' || e.params.length < 3) return null;
    final d = m.direction(e.params[1]);
    final l = _number(e, 2);
    if (d == null || l == null || !(l > 0)) return null;
    return Float64List.fromList([d[0] * l, d[1] * l, d[2] * l]);
  }

  StepFrame? _frame(Object? ref) {
    final f = m.frame(ref);
    if (f == null) return null;
    if (!_finite3(f.origin) || !_finite3(f.x) || !_finite3(f.z)) return null;
    return f;
  }

  /// Krzywa 3D encji [ref]: `SURFACE_CURVE` i `SEAM_CURVE` dają swoją krzywą 3D (krzywe
  /// w parametrach powierzchni są pomijane), `TRIMMED_CURVE` krzywą bazową.
  StepCurve? curve(Object? ref, [int depth = 0]) {
    if (ref is! StepRef) return null;
    if (_curves.containsKey(ref.id)) return _curves[ref.id];
    // Znacznik przeciw cyklom odwołań.
    _curves[ref.id] = null;
    final c = depth > 8 ? null : _readCurve(ref, depth);
    if (c == null) {
      final e = m.get(ref);
      badCurve ??= e == null
          ? '?'
          : e.type.isEmpty
          ? e.types.firstWhere(
              (t) => t.contains('CURVE'),
              orElse: () => e.types.first,
            )
          : e.type;
    }
    return _curves[ref.id] = c;
  }

  StepCurve? _readCurve(StepRef ref, int depth) {
    final e = m.get(ref);
    if (e == null) return null;
    switch (e.type) {
      case 'LINE':
        if (e.params.length < 3) return null;
        final o = m.point(e.params[1]);
        final d = _vector(e.params[2]);
        if (o == null || d == null || !_finite3(o)) return null;
        return LineCurve(o, d);
      case 'CIRCLE':
        final f = _frame(e.params.length > 1 ? e.params[1] : null);
        final r = _number(e, 2);
        if (f == null || r == null || !(r > 0)) return null;
        return ConicCurve(f, r, r);
      case 'ELLIPSE':
        final f = _frame(e.params.length > 1 ? e.params[1] : null);
        final a = _number(e, 2), b = _number(e, 3);
        if (f == null || a == null || b == null || !(a > 0) || !(b > 0)) {
          return null;
        }
        return ConicCurve(f, a, b);
      case 'HYPERBOLA':
        final f = _frame(e.params.length > 1 ? e.params[1] : null);
        final a = _number(e, 2), b = _number(e, 3);
        if (f == null || a == null || b == null || !(a > 0) || !(b > 0)) {
          return null;
        }
        return OpenConicCurve.hyperbola(f, a, b);
      case 'PARABOLA':
        final f = _frame(e.params.length > 1 ? e.params[1] : null);
        final a = _number(e, 2);
        if (f == null || a == null || a == 0) return null;
        return OpenConicCurve.parabola(f, a);
      case 'SURFACE_CURVE' ||
          'SEAM_CURVE' ||
          'INTERSECTION_CURVE' ||
          'BOUNDED_SURFACE_CURVE':
        if (e.params.length < 2) return null;
        return curve(e.params[1], depth + 1);
      case 'TRIMMED_CURVE':
        if (e.params.length < 2) return null;
        return curve(e.params[1], depth + 1);
      case 'POLYLINE':
        final pts = e.params.length >= 2 ? e.params[1] : null;
        if (pts is! List || pts.length < 2 || pts.length > stepMaxEdgePoints) {
          return null;
        }
        final flat = Float64List(pts.length * 3);
        for (var k = 0; k < pts.length; k++) {
          final p = m.point(pts[k]);
          if (p == null || !_finite3(p)) return null;
          flat.setAll(k * 3, p);
        }
        return PolylineCurve(flat);
      case 'COMPOSITE_CURVE':
        final segs = e.params.length >= 2 ? e.params[1] : null;
        if (segs is! List || segs.isEmpty || segs.length > 1024) return null;
        final curves = <StepCurve>[];
        final ranges = <(double, double)>[];
        for (final s in segs) {
          final se = m.get(s);
          if (se == null || se.params.length < 3) return null;
          final c = curve(se.params[2], depth + 1);
          if (c == null) return null;
          final same = se.params[1] != const StepEnum('F');
          // Odcinek przycięty (TRIMMED_CURVE) albo cała krzywa ograniczona.
          final (a, b) = _trim(se.params[2], c);
          curves.add(c);
          ranges.add(same ? (a, b) : (b, a));
        }
        return CompositeCurve(curves, ranges);
    }
    return _bspline(e);
  }

  /// Zakres parametru krzywej przyciętej albo cały zakres.
  (double, double) _trim(Object? ref, StepCurve c) {
    final e = m.get(ref);
    if (e != null && e.type == 'TRIMMED_CURVE' && e.params.length >= 5) {
      double? value(Object? sel) {
        if (sel is! List) return null;
        for (final x in sel) {
          if (x is StepTyped && x.type == 'PARAMETER_VALUE' && x.value is num) {
            return (x.value! as num).toDouble() *
                (c is ConicCurve ? angleUnit : 1);
          }
        }
        for (final x in sel) {
          final p = m.point(x);
          if (p != null) return c.project(p);
        }
        return null;
      }

      final a = value(e.params[2]);
      var b = value(e.params[3]);
      if (a != null && b != null && a.isFinite && b.isFinite) {
        // Krzywa okresowa: zgodnie z kierunkiem parametru (sense) od a do b.
        final sense = e.params[4] != const StepEnum('F');
        final period = c.period;
        if (period > 0) {
          if (sense ? b <= a : b >= a) {
            b = sense
                ? parameterAfter(b, a, period)
                : parameterBefore(b, a, period);
          } else if ((b - a).abs() > period) {
            // Najwyżej jeden pełny obieg.
            b = sense ? a + period : a - period;
          }
        }
        return (a, b);
      }
    }
    return (c.tMin, c.tMax);
  }

  BSplineCurve? _bspline(StepEntity e) {
    StepEntity? curve;
    List<Object?>? head; // (degree, ctrl, form, closed, self)
    var form = '';
    StepEntity? withKnots;
    const knotTypes = {
      'B_SPLINE_CURVE_WITH_KNOTS': '',
      'UNIFORM_CURVE': 'UNIFORM',
      'QUASI_UNIFORM_CURVE': 'QUASI_UNIFORM',
      'BEZIER_CURVE': 'BEZIER',
      'PIECEWISE_BEZIER_CURVE': 'BEZIER',
    };
    if (knotTypes.containsKey(e.type)) {
      curve = e;
      head = e.params.length > 1 ? e.params.sublist(1) : null;
      form = knotTypes[e.type]!;
      if (form.isEmpty) withKnots = e;
    } else if (e.type.isEmpty) {
      curve = e.part('B_SPLINE_CURVE');
      head = curve?.params;
      for (final entry in knotTypes.entries) {
        final p = e.part(entry.key);
        if (p != null) {
          form = entry.value;
          if (form.isEmpty) withKnots = p;
        }
      }
    }
    if (curve == null || head == null || head.length < 2) return null;
    final degree = head[0];
    final pts = head[1];
    if (degree is! num || pts is! List) return null;
    final p = degree.toInt();
    if (p < 1 || p > stepMaxDegree) return null;
    if (pts.length < 2 || pts.length > stepMaxControlPoints) return null;
    final ctrl = Float64List(pts.length * 3);
    for (var i = 0; i < pts.length; i++) {
      final c = m.point(pts[i]);
      if (c == null || !_finite3(c)) return null;
      ctrl.setAll(i * 3, c);
    }
    Float64List? knots;
    if (form.isEmpty) {
      if (withKnots == null) return null;
      final simple = identical(withKnots, curve);
      final k = simple ? 6 : 0;
      if (withKnots.params.length < k + 2) return null;
      knots = expandKnots(
        withKnots.params[k],
        withKnots.params[k + 1],
        p,
        pts.length,
      );
    } else {
      knots = implicitKnots(form, p, pts.length);
    }
    if (knots == null) return null;
    if (!(knots[pts.length] > knots[p])) return null;
    Float64List? weights;
    final rational = e.part('RATIONAL_B_SPLINE_CURVE');
    if (rational != null && rational.params.isNotEmpty) {
      final w = rational.params[0];
      if (w is! List || w.length != pts.length) return null;
      weights = Float64List(pts.length);
      for (var i = 0; i < pts.length; i++) {
        final x = w[i];
        if (x is! num || !(x > 0) || !x.isFinite) return null;
        weights[i] = x.toDouble();
      }
    }
    return BSplineCurve(p, ctrl, weights, knots);
  }

  /// Powierzchnia encji [ref] i informacja, czy jej normalna jest odwrócona względem
  /// parametryzacji (prostokątny wycinek z odwróconym kierunkiem parametru).
  StepSurface? surface(Object? ref, [int depth = 0]) {
    if (ref is! StepRef) return null;
    if (_surfaces.containsKey(ref.id)) return _surfaces[ref.id];
    _surfaces[ref.id] = null;
    final s = depth > 8 ? null : _readSurface(ref, depth);
    return _surfaces[ref.id] = s;
  }

  /// Ściany na powierzchni z odwróconą normalną (wycinek z przeciwnym kierunkiem).
  final Set<int> flipped = {};

  StepSurface? _readSurface(StepRef ref, int depth) {
    final e = m.get(ref);
    if (e == null) return null;
    final f = e.params.length >= 2 ? _frame(e.params[1]) : null;
    switch (e.type) {
      case 'PLANE':
        return f == null ? null : AnalyticSurface(AnalyticKind.plane, f);
      case 'CYLINDRICAL_SURFACE':
        final r = _number(e, 2);
        return f != null && r != null && r > 0
            ? AnalyticSurface(AnalyticKind.cylinder, f, r: r)
            : null;
      case 'CONICAL_SURFACE':
        final r = _number(e, 2), a = _number(e, 3);
        if (f == null || r == null || a == null || r < 0) return null;
        final angle = a * angleUnit;
        if (!(angle.abs() < math.pi / 2 - 1e-9) || (r == 0 && angle == 0)) {
          return null;
        }
        return AnalyticSurface(AnalyticKind.cone, f, r: r, angle: angle);
      case 'SPHERICAL_SURFACE':
        final r = _number(e, 2);
        return f != null && r != null && r > 0
            ? AnalyticSurface(AnalyticKind.sphere, f, r: r)
            : null;
      case 'TOROIDAL_SURFACE' || 'DEGENERATE_TOROIDAL_SURFACE':
        final r1 = _number(e, 2), r2 = _number(e, 3);
        return f != null && r1 != null && r2 != null && r2 > 0 && r1 >= 0
            ? AnalyticSurface(AnalyticKind.torus, f, r: r1, r2: r2)
            : null;
      case 'SURFACE_OF_REVOLUTION':
        if (e.params.length < 3) return null;
        final c = curve(e.params[1], depth + 1);
        final axis = m.get(e.params[2]);
        if (c == null || axis == null || axis.params.length < 3) return null;
        final o = m.point(axis.params[1]);
        final d = m.direction(axis.params[2]);
        if (o == null || d == null || !_finite3(o)) return null;
        return RevolutionSurface(c, o, d);
      case 'SURFACE_OF_LINEAR_EXTRUSION':
        if (e.params.length < 3) return null;
        final c = curve(e.params[1], depth + 1);
        final v = _vector(e.params[2]);
        if (c == null || v == null) return null;
        return ExtrusionSurface(c, v);
      case 'RECTANGULAR_TRIMMED_SURFACE' || 'CURVE_BOUNDED_SURFACE':
        // Brzeg ściany i tak przycina powierzchnię: liczy się powierzchnia bazowa.
        if (e.params.length < 2) return null;
        if (e.type == 'RECTANGULAR_TRIMMED_SURFACE' && e.params.length >= 8) {
          final us = e.params[6] != const StepEnum('F');
          final vs = e.params[7] != const StepEnum('F');
          if (us != vs) flipped.add(ref.id);
        }
        return surface(e.params[1], depth + 1);
    }
    return _bsplineSurface(e);
  }

  BSplineSurface? _bsplineSurface(StepEntity e) {
    const knotTypes = {
      'B_SPLINE_SURFACE_WITH_KNOTS': '',
      'UNIFORM_SURFACE': 'UNIFORM',
      'QUASI_UNIFORM_SURFACE': 'QUASI_UNIFORM',
      'BEZIER_SURFACE': 'BEZIER',
      'PIECEWISE_BEZIER_SURFACE': 'BEZIER',
    };
    List<Object?>?
    head; // (u_degree, v_degree, ctrl, form, u_closed, v_closed, self)
    StepEntity? withKnots;
    var form = '';
    var simple = false;
    if (knotTypes.containsKey(e.type)) {
      head = e.params.length > 1 ? e.params.sublist(1) : null;
      form = knotTypes[e.type]!;
      if (form.isEmpty) withKnots = e;
      simple = true;
    } else if (e.type.isEmpty) {
      head = e.part('B_SPLINE_SURFACE')?.params;
      for (final entry in knotTypes.entries) {
        final p = e.part(entry.key);
        if (p != null) {
          form = entry.value;
          if (form.isEmpty) withKnots = p;
        }
      }
    }
    if (head == null || head.length < 3) return null;
    final du = head[0], dv = head[1], rows = head[2];
    if (du is! num || dv is! num || rows is! List || rows.isEmpty) return null;
    final pu = du.toInt(), pv = dv.toInt();
    if (pu < 1 || pv < 1 || pu > stepMaxDegree || pv > stepMaxDegree) {
      return null;
    }
    final nu = rows.length;
    final first = rows[0];
    if (first is! List) return null;
    final nv = first.length;
    if (nu < 2 || nv < 2 || nu * nv > stepMaxControlPoints) return null;
    final ctrl = Float64List(nu * nv * 3);
    for (var i = 0; i < nu; i++) {
      final row = rows[i];
      if (row is! List || row.length != nv) return null;
      for (var j = 0; j < nv; j++) {
        final c = m.point(row[j]);
        if (c == null || !_finite3(c)) return null;
        ctrl.setAll((i * nv + j) * 3, c);
      }
    }
    Float64List? uk, vk;
    if (form.isEmpty) {
      if (withKnots == null) return null;
      final k = simple ? 8 : 0;
      if (withKnots.params.length < k + 4) return null;
      uk = expandKnots(withKnots.params[k], withKnots.params[k + 2], pu, nu);
      vk = expandKnots(
        withKnots.params[k + 1],
        withKnots.params[k + 3],
        pv,
        nv,
      );
    } else {
      uk = implicitKnots(form, pu, nu);
      vk = implicitKnots(form, pv, nv);
    }
    if (uk == null || vk == null) return null;
    if (!(uk[nu] > uk[pu]) || !(vk[nv] > vk[pv])) return null;
    Float64List? weights;
    final rational = e.part('RATIONAL_B_SPLINE_SURFACE');
    if (rational != null && rational.params.isNotEmpty) {
      final w = rational.params[0];
      if (w is! List || w.length != nu) return null;
      weights = Float64List(nu * nv);
      for (var i = 0; i < nu; i++) {
        final row = w[i];
        if (row is! List || row.length != nv) return null;
        for (var j = 0; j < nv; j++) {
          final x = row[j];
          if (x is! num || !(x > 0) || !x.isFinite) return null;
          weights[i * nv + j] = x.toDouble();
        }
      }
    }
    return BSplineSurface(
      pu: pu,
      pv: pv,
      nu: nu,
      nv: nv,
      ctrl: ctrl,
      weights: weights,
      uKnots: uk,
      vKnots: vk,
    );
  }
}
