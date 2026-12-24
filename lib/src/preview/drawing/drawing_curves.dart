import 'dart:math' as math;
import 'dart:typed_data';

/// Odbiorca łamanej: [moveTo] zaczyna nowy kawałek, [lineTo] go przedłuża.
abstract interface class PolylineSink {
  void moveTo(double x, double y);
  void lineTo(double x, double y);
}

/// Zbiera łamane jako listy punktów (np. obrysy wypełnień).
final class PointsSink implements PolylineSink {
  final parts = <List<double>>[];

  @override
  void moveTo(double x, double y) => parts.add([x, y]);

  @override
  void lineTo(double x, double y) {
    if (parts.isEmpty) parts.add([]);
    parts.last.addAll([x, y]);
  }
}

/// Krzywa NURBS w 2D: stopień, węzły i punkty kontrolne `x, y, w` (współrzędne zwykłe,
/// nie jednorodne). Łuki, elipsy i polilinie z łukami są tu stożkowymi wymiernymi
/// stopnia 2, więc rysowanie jednej krzywej obsługuje wszystkie rodzaje.
final class Nurbs {
  Nurbs(this.degree, this.knots, this.points)
    : assert(knots.length == points.length ~/ 3 + degree + 1);

  final int degree;
  final Float64List knots;
  final Float64List points;

  int get count => points.length ~/ 3;
  double get start => knots[degree];
  double get end => knots[count];

  /// Punkt krzywej dla parametru [u] (algorytm de Boora w układzie jednorodnym).
  (double, double) evaluate(double u) {
    final p = degree;
    final k = span(u);
    return _deBoor(k, u, Float64List(3 * (p + 1)));
  }

  /// Przedział węzłów `k` z `knots[k] <= u < knots[k+1]`, `p <= k < count`.
  int span(double u) {
    final p = degree;
    final n = count;
    if (u >= knots[n]) {
      var k = n - 1;
      while (k > p && knots[k] >= knots[n]) {
        k--;
      }
      return k;
    }
    if (u <= knots[p]) {
      var k = p;
      while (k < n - 1 && knots[k + 1] <= knots[p]) {
        k++;
      }
      return k;
    }
    var lo = p, hi = n;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (u < knots[mid]) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return lo;
  }

  (double, double) _deBoor(int k, double u, Float64List d) {
    final p = degree;
    for (var j = 0; j <= p; j++) {
      final i = (j + k - p) * 3;
      final w = points[i + 2];
      d[j * 3] = points[i] * w;
      d[j * 3 + 1] = points[i + 1] * w;
      d[j * 3 + 2] = w;
    }
    for (var r = 1; r <= p; r++) {
      for (var j = p; j >= r; j--) {
        final left = knots[j + k - p];
        final right = knots[j + 1 + k - r];
        final denom = right - left;
        final a = denom == 0 ? 0.0 : (u - left) / denom;
        final b = 1 - a;
        d[j * 3] = b * d[(j - 1) * 3] + a * d[j * 3];
        d[j * 3 + 1] = b * d[(j - 1) * 3 + 1] + a * d[j * 3 + 1];
        d[j * 3 + 2] = b * d[(j - 1) * 3 + 2] + a * d[j * 3 + 2];
      }
    }
    final w = d[p * 3 + 2];
    return (d[p * 3] / w, d[p * 3 + 1] / w);
  }

  /// Ramka wszystkich punktów kontrolnych (krzywa leży w niej przy dodatnich wagach).
  (double, double, double, double) bounds() {
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (var i = 0; i < points.length; i += 3) {
      final x = points[i], y = points[i + 1];
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
    return (x0, y0, x1, y1);
  }

  /// Łamana przybliżająca krzywą z błędem około [tolerance] (w jednostkach punktów):
  /// liczba odcinków każdego przedziału węzłów z drugich różnic jego punktów kontrolnych
  /// (oszacowanie Wanga), najwyżej [maxPerSpan]. Przedziały, których punkty kontrolne
  /// leżą poza [clip] (x0, y0, x1, y1), są pomijane. Zwraca liczbę punktów.
  int tessellate(
    PolylineSink sink,
    double tolerance, {
    (double, double, double, double)? clip,
    int maxPerSpan = 4096,
  }) {
    final p = degree;
    final n = count;
    final d = Float64List(3 * (p + 1));
    var penDown = false;
    var emitted = 0;
    final factor = p * (p - 1) / 8 * 2;
    for (var k = p; k < n; k++) {
      final u0 = knots[k], u1 = knots[k + 1];
      if (!(u1 > u0)) continue;
      // Ramka i drugie różnice punktów kontrolnych przedziału.
      var x0 = double.infinity, y0 = double.infinity;
      var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
      var wMin = double.infinity, wMax = 0.0;
      var m = 0.0;
      for (var j = k - p; j <= k; j++) {
        final i = j * 3;
        final x = points[i], y = points[i + 1], w = points[i + 2];
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
        if (w < wMin) wMin = w;
        if (w > wMax) wMax = w;
        if (j >= k - p + 2) {
          final ax = points[i - 6] - 2 * points[i - 3] + x;
          final ay = points[i - 5] - 2 * points[i - 2] + y;
          final v = math.sqrt(ax * ax + ay * ay);
          if (v > m) m = v;
        }
      }
      if (clip != null &&
          (x1 < clip.$1 || x0 > clip.$3 || y1 < clip.$2 || y0 > clip.$4)) {
        penDown = false;
        continue;
      }
      var segments = 1;
      if (p > 1) {
        // Wagi różne od 1 (stożkowe) zginają krzywą mocniej niż wielomian.
        final ratio = wMin > 0 ? wMax / wMin : 1.0;
        final value = math.sqrt(factor * m * ratio * ratio / tolerance);
        segments = value.isFinite
            ? value.ceil().clamp(1, maxPerSpan)
            : maxPerSpan;
      }
      if (!penDown) {
        final (sx, sy) = _deBoor(k, u0, d);
        sink.moveTo(sx, sy);
        emitted++;
        penDown = true;
      }
      for (var s = 1; s <= segments; s++) {
        final u = s == segments ? u1 : u0 + (u1 - u0) * s / segments;
        // Koniec przedziału liczymy w tym samym przedziale (bez skoku przy węźle wielokrotnym).
        final (x, y) = _deBoor(k, u, d);
        sink.lineTo(x, y);
        emitted++;
      }
    }
    return emitted;
  }
}

/// Krzywa NURBS w 3D przed przekształceniem do widoku: punkty `x, y, z, w`.
final class Nurbs3 {
  Nurbs3(this.degree, this.knots, this.points);
  final int degree;
  final Float64List knots;
  final Float64List points;
  int get count => points.length ~/ 4;
}

/// Węzły jednostajne zaczepione na końcach (`p+1` razy pierwszy i ostatni).
Float64List clampedUniformKnots(int count, int degree) {
  final knots = Float64List(count + degree + 1);
  final inner = count - degree;
  for (var i = 0; i < knots.length; i++) {
    if (i <= degree) {
      knots[i] = 0;
    } else if (i >= count) {
      knots[i] = inner.toDouble();
    } else {
      knots[i] = (i - degree).toDouble();
    }
  }
  return knots;
}

/// Czy dane splajnu nadają się do rysowania: stopień, liczba węzłów, kolejność, wartości.
bool validNurbs(
  int degree,
  Float64List knots,
  int count,
  Float64List? weights,
) {
  if (degree < 1 || degree > 11 || count < degree + 1) return false;
  if (knots.length != count + degree + 1) return false;
  for (var i = 0; i < knots.length; i++) {
    if (!knots[i].isFinite) return false;
    if (i > 0 && knots[i] < knots[i - 1]) return false;
  }
  if (!(knots[count] > knots[degree])) return false;
  if (weights != null) {
    for (final w in weights) {
      if (!(w.isFinite && w > 0)) return false;
    }
  }
  return true;
}

/// Łuk okręgu jako stożkowe wymierne stopnia 2 (najwyżej 90° na kawałek): środek
/// ([cx], [cy]), promień [r], kąt początkowy [a0] i rozwarcie [sweep] w radianach
/// (ujemne: zgodnie z zegarem). Punkty `x, y, z, w` na wysokości [z].
Nurbs3 arcNurbs(
  double cx,
  double cy,
  double z,
  double r,
  double a0,
  double sweep,
) {
  final parts = math.max(1, (sweep.abs() / (math.pi / 2) - 1e-9).ceil());
  final phi = sweep / parts;
  final w = math.cos(phi / 2);
  final points = Float64List((2 * parts + 1) * 4);
  final knots = Float64List(2 * parts + 1 + 3);
  void put(int i, double x, double y, double weight) {
    points[i * 4] = x;
    points[i * 4 + 1] = y;
    points[i * 4 + 2] = z;
    points[i * 4 + 3] = weight;
  }

  put(0, cx + r * math.cos(a0), cy + r * math.sin(a0), 1);
  for (var k = 0; k < parts; k++) {
    final a = a0 + phi * k;
    final mid = a + phi / 2;
    final rm = r / w;
    put(2 * k + 1, cx + rm * math.cos(mid), cy + rm * math.sin(mid), w);
    put(2 * k + 2, cx + r * math.cos(a + phi), cy + r * math.sin(a + phi), 1);
  }
  // Węzły: 0,0,0, 1,1, 2,2, …, n,n,n: każdy kawałek to osobny łuk Béziera.
  for (var i = 0; i < 3; i++) {
    knots[i] = 0;
    knots[knots.length - 1 - i] = parts.toDouble();
  }
  for (var k = 1; k < parts; k++) {
    knots[1 + 2 * k] = k.toDouble();
    knots[2 + 2 * k] = k.toDouble();
  }
  return Nurbs3(2, knots, points);
}

/// Łamana z łukami (`bulge` = tan(kąt/4) między wierzchołkiem i a i+1) jako jedna krzywa
/// stopnia 2: odcinki proste to stożkowe z punktem środkowym na cięciwie.
Nurbs3 bulgeNurbs(Float64List xyz, Float64List bulges, bool closed) {
  final n = xyz.length ~/ 3;
  final segments = closed ? n : n - 1;
  final pts = <double>[];
  final knotValues = <double>[0, 0, 0];
  var k = 0;
  void add(double x, double y, double z, double w) => pts.addAll([x, y, z, w]);
  add(xyz[0], xyz[1], xyz[2], 1);
  for (var i = 0; i < segments; i++) {
    final j = (i + 1) % n;
    final x0 = xyz[i * 3], y0 = xyz[i * 3 + 1], z0 = xyz[i * 3 + 2];
    final x1 = xyz[j * 3], y1 = xyz[j * 3 + 1], z1 = xyz[j * 3 + 2];
    final b = bulges[i];
    final dx = x1 - x0, dy = y1 - y0;
    final chord = math.sqrt(dx * dx + dy * dy);
    if (b == 0 || !b.isFinite || chord == 0 || b.abs() > 1e6) {
      add((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, 1);
      add(x1, y1, z1, 1);
      k++;
      knotValues.addAll([k.toDouble(), k.toDouble()]);
      continue;
    }
    final theta = 4 * math.atan(b);
    final t = math.tan(theta / 2);
    // Środek po lewej stronie cięciwy dla łuku przeciwnie do zegara.
    final lx = -dy / chord, ly = dx / chord;
    final offset = chord / 2 / t;
    final cx = (x0 + x1) / 2 + lx * offset;
    final cy = (y0 + y1) / 2 + ly * offset;
    final r = math.sqrt((x0 - cx) * (x0 - cx) + (y0 - cy) * (y0 - cy));
    final a0 = math.atan2(y0 - cy, x0 - cx);
    final arc = arcNurbs(cx, cy, z0, r, a0, theta);
    // Pierwszy punkt łuku to bieżący wierzchołek; ostatni ustawiamy dokładnie na następny.
    final ap = arc.points;
    final count = arc.count;
    for (var q = 1; q < count; q++) {
      if (q == count - 1) {
        add(x1, y1, z1, 1);
      } else {
        add(ap[q * 4], ap[q * 4 + 1], z0, ap[q * 4 + 3]);
      }
      if (q.isEven) {
        k++;
        knotValues.addAll([k.toDouble(), k.toDouble()]);
      }
    }
  }
  // Ostatnia para węzłów to koniec: zaczepienie potrójne.
  knotValues.add(k.toDouble());
  return Nurbs3(2, Float64List.fromList(knotValues), Float64List.fromList(pts));
}

/// Kubiczny splajn interpolujący przez [fit] (x, y, z) z parametryzacją długością cięciw
/// i ciągłą drugą pochodną; na końcach styczne [startTangent] i [endTangent] (kierunek),
/// a bez nich warunek naturalny. Wynik: kawałki Béziera jako NURBS stopnia 3.
Nurbs3? fitNurbs(
  Float64List fit, {
  Float64List? startTangent,
  Float64List? endTangent,
  bool closed = false,
}) {
  final raw = fit.length ~/ 3;
  // Bez powtórzonych sąsiednich punktów (dzielenie przez zero w parametryzacji).
  final px = <double>[], py = <double>[], pz = <double>[];
  for (var i = 0; i < raw; i++) {
    final x = fit[i * 3], y = fit[i * 3 + 1], z = fit[i * 3 + 2];
    if (px.isNotEmpty &&
        (x - px.last).abs() + (y - py.last).abs() + (z - pz.last).abs() <
            1e-12) {
      continue;
    }
    px.add(x);
    py.add(y);
    pz.add(z);
  }
  if (closed && px.length > 2) {
    final dx = px.first - px.last, dy = py.first - py.last;
    if (dx.abs() + dy.abs() > 1e-12) {
      px.add(px.first);
      py.add(py.first);
      pz.add(pz.first);
    }
  }
  final n = px.length;
  if (n < 2) return null;
  final h = Float64List(n - 1);
  for (var i = 0; i < n - 1; i++) {
    final dx = px[i + 1] - px[i],
        dy = py[i + 1] - py[i],
        dz = pz[i + 1] - pz[i];
    h[i] = math.sqrt(dx * dx + dy * dy + dz * dz);
  }
  final dX = _splineDerivatives(
    px,
    h,
    startTangent?[0],
    endTangent?[0],
    closed,
  );
  final dY = _splineDerivatives(
    py,
    h,
    startTangent?[1],
    endTangent?[1],
    closed,
  );
  final dZ = _splineDerivatives(
    pz,
    h,
    startTangent?[2],
    endTangent?[2],
    closed,
  );
  final points = Float64List((3 * (n - 1) + 1) * 4);
  void put(int i, double x, double y, double z) {
    points[i * 4] = x;
    points[i * 4 + 1] = y;
    points[i * 4 + 2] = z;
    points[i * 4 + 3] = 1;
  }

  put(0, px[0], py[0], pz[0]);
  for (var i = 0; i < n - 1; i++) {
    final t = h[i] / 3;
    put(3 * i + 1, px[i] + dX[i] * t, py[i] + dY[i] * t, pz[i] + dZ[i] * t);
    put(
      3 * i + 2,
      px[i + 1] - dX[i + 1] * t,
      py[i + 1] - dY[i + 1] * t,
      pz[i + 1] - dZ[i + 1] * t,
    );
    put(3 * i + 3, px[i + 1], py[i + 1], pz[i + 1]);
  }
  final knots = Float64List(points.length ~/ 4 + 4);
  for (var i = 0; i < 4; i++) {
    knots[i] = 0;
    knots[knots.length - 1 - i] = (n - 1).toDouble();
  }
  for (var k = 1; k < n - 1; k++) {
    for (var j = 0; j < 3; j++) {
      knots[1 + 3 * k + j] = k.toDouble();
    }
  }
  return Nurbs3(3, knots, points);
}

/// Pochodne splajnu kubicznego C2 w węzłach (układ trójprzekątniowy, algorytm Thomasa).
/// Pochodna jest względem parametru = długości cięciwy, więc styczna jednostkowa to
/// pochodna na końcu.
Float64List _splineDerivatives(
  List<double> p,
  Float64List h,
  double? startTangent,
  double? endTangent,
  bool closed,
) {
  final n = p.length;
  final d = Float64List(n);
  if (n == 2) {
    final slope = h[0] == 0 ? 0.0 : (p[1] - p[0]) / h[0];
    d[0] = startTangent ?? slope;
    d[1] = endTangent ?? slope;
    return d;
  }
  final a = Float64List(n), b = Float64List(n), c = Float64List(n);
  final r = Float64List(n);
  for (var i = 1; i < n - 1; i++) {
    a[i] = h[i];
    b[i] = 2 * (h[i - 1] + h[i]);
    c[i] = h[i - 1];
    r[i] =
        3 *
        (h[i] * (p[i] - p[i - 1]) / h[i - 1] +
            h[i - 1] * (p[i + 1] - p[i]) / h[i]);
  }
  // Zamknięty bez stycznych: kierunek w punkcie startu z sąsiadów po obu stronach.
  var s = startTangent, e = endTangent;
  if (closed && s == null && e == null) {
    final total = h[0] + h[n - 2];
    s = total == 0 ? 0 : (p[1] - p[n - 2]) / total;
    e = s;
  }
  if (s != null) {
    b[0] = 1;
    r[0] = s;
  } else {
    b[0] = 2;
    c[0] = 1;
    r[0] = 3 * (p[1] - p[0]) / h[0];
  }
  if (e != null) {
    b[n - 1] = 1;
    r[n - 1] = e;
  } else {
    a[n - 1] = 1;
    b[n - 1] = 2;
    r[n - 1] = 3 * (p[n - 1] - p[n - 2]) / h[n - 2];
  }
  // Eliminacja w przód.
  for (var i = 1; i < n; i++) {
    final m = a[i] / b[i - 1];
    b[i] -= m * c[i - 1];
    r[i] -= m * r[i - 1];
  }
  d[n - 1] = r[n - 1] / b[n - 1];
  for (var i = n - 2; i >= 0; i--) {
    d[i] = (r[i] - c[i] * d[i + 1]) / b[i];
  }
  for (var i = 0; i < n; i++) {
    if (!d[i].isFinite) d[i] = 0;
  }
  return d;
}
