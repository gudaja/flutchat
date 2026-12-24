// Próba MED-21 (f55): trójkątowanie wielokąta z otworami w płaszczyźnie parametrów
// powierzchni (obcinanie uszu, otwory dołączone mostami).
import 'dart:typed_data';

/// Wynik trójkątowania: trójkąty (po trzy indeksy punktów) i ile razy trzeba było obciąć
/// ucho mimo punktu w środku (wielokąt samoprzecinający się albo zdegenerowany).
final class Triangulation {
  Triangulation(this.triangles, this.forced);

  final List<int> triangles;
  final int forced;
}

double _area(List<double> xs, List<double> ys, List<int> ring) {
  var a = 0.0;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    a += (xs[ring[j]] - xs[ring[i]]) * (ys[ring[j]] + ys[ring[i]]);
  }
  return a / 2;
}

/// Pole ze znakiem (dodatnie: przeciwnie do ruchu wskazówek zegara).
double ringArea(List<double> xs, List<double> ys, List<int> ring) =>
    _area(xs, ys, ring);

/// Trójkątuje obszar ograniczony [rings]: pierwszy to brzeg zewnętrzny, pozostałe to
/// otwory. Orientację pierścieni ustala sam (zewnętrzny przeciwnie do wskazówek zegara),
/// więc trójkąty wyniku są zawsze przeciwnie do wskazówek zegara. Null: nie da się (brzeg
/// zewnętrzny bez pola).
Triangulation? triangulateRings(
  Float64List xs,
  Float64List ys,
  List<List<int>> rings,
) {
  final cleaned = <List<int>>[];
  for (var r = 0; r < rings.length; r++) {
    final ring = <int>[];
    for (final p in rings[r]) {
      if (ring.isNotEmpty && _same(xs, ys, ring.last, p)) continue;
      ring.add(p);
    }
    while (ring.length > 1 && _same(xs, ys, ring.first, ring.last)) {
      ring.removeLast();
    }
    if (ring.length < 3) {
      if (r == 0) return null;
      continue;
    }
    final a = _area(xs, ys, ring);
    if (r == 0 && a == 0) return null;
    if ((r == 0) != (a > 0)) {
      cleaned.add(ring.reversed.toList());
    } else {
      cleaned.add(ring);
    }
  }
  if (cleaned.isEmpty) return null;
  var outer = cleaned.first;
  final holes = cleaned.skip(1).toList()
    ..sort((a, b) => _maxX(xs, b).compareTo(_maxX(xs, a)));
  for (var h = 0; h < holes.length; h++) {
    final bridged = _bridge(xs, ys, outer, holes[h], holes.sublist(h + 1));
    if (bridged != null) outer = bridged;
  }
  return _earClip(xs, ys, outer);
}

bool _same(Float64List xs, Float64List ys, int a, int b) =>
    xs[a] == xs[b] && ys[a] == ys[b];

double _maxX(Float64List xs, List<int> ring) {
  var m = double.negativeInfinity;
  for (final p in ring) {
    if (xs[p] > m) m = xs[p];
  }
  return m;
}

double _cross(Float64List xs, Float64List ys, int a, int b, int c) =>
    (xs[b] - xs[a]) * (ys[c] - ys[a]) - (ys[b] - ys[a]) * (xs[c] - xs[a]);

/// Otwór dołączony do brzegu mostem: z jego skrajnego prawego punktu M do najbliższego
/// wierzchołka P brzegu, z którego odcinek M–P wchodzi do wnętrza (kąt przy P) i nie
/// przecina żadnej krawędzi brzegu ani pozostałych otworów. Wierzchołki M i P są potem
/// zdublowane w pierścieniu.
List<int>? _bridge(
  Float64List xs,
  Float64List ys,
  List<int> outer,
  List<int> hole,
  List<List<int>> pending,
) {
  var hi = 0;
  for (var i = 1; i < hole.length; i++) {
    if (xs[hole[i]] > xs[hole[hi]]) hi = i;
  }
  final m = hole[hi];
  final mx = xs[m], my = ys[m];
  final n = outer.length;
  final order = List<int>.generate(n, (k) => k);
  double dist(int k) {
    final dx = xs[outer[k]] - mx, dy = ys[outer[k]] - my;
    return dx * dx + dy * dy;
  }

  final d = [for (var k = 0; k < n; k++) dist(k)];
  order.sort((a, b) => d[a].compareTo(d[b]));
  bool blocked(List<int> ring, double px, double py) {
    final r = ring.length;
    for (var i = 0; i < r; i++) {
      final a = ring[i], b = ring[(i + 1) % r];
      if (_segmentsTouch(xs, ys, mx, my, px, py, a, b)) return true;
    }
    return false;
  }

  for (final k in order) {
    final p = outer[k];
    final px = xs[p], py = ys[p];
    if (!(px == mx && py == my)) {
      final a = outer[(k + n - 1) % n], b = outer[(k + 1) % n];
      if (!_locallyInside(xs, ys, a, p, b, mx, my)) continue;
      if (blocked(outer, px, py) || blocked(hole, px, py)) continue;
      if (pending.any((h) => blocked(h, px, py))) continue;
    }
    return <int>[
      ...outer.sublist(0, k + 1),
      for (var j = 0; j <= hole.length; j++) hole[(hi + j) % hole.length],
      outer[k],
      ...outer.sublist(k + 1),
    ];
  }
  return null;
}

/// Czy kierunek z P do (mx, my) leży w kącie wewnętrznym wielokąta (przeciwnego do
/// wskazówek zegara) przy P, między krawędziami A→P i P→B.
bool _locallyInside(
  Float64List xs,
  Float64List ys,
  int a,
  int p,
  int b,
  double mx,
  double my,
) {
  final ax = xs[a] - xs[p], ay = ys[a] - ys[p];
  final bx = xs[b] - xs[p], by = ys[b] - ys[p];
  final dx = mx - xs[p], dy = my - ys[p];
  final convex =
      bx * ay - by * ax >= 0; // obrót od P→B do P→A przeciwnie do wskazówek
  final fromB = bx * dy - by * dx; // > 0: D na lewo od P→B
  final toA = dx * ay - dy * ax; // > 0: A na lewo od D
  return convex ? fromB > 0 && toA > 0 : fromB > 0 || toA > 0;
}

/// Czy odcinek (mx, my)–(px, py) styka się z krawędzią a–b w punkcie innym niż własne końce.
bool _segmentsTouch(
  Float64List xs,
  Float64List ys,
  double mx,
  double my,
  double px,
  double py,
  int a,
  int b,
) {
  final ax = xs[a], ay = ys[a], bx = xs[b], by = ys[b];
  bool isEnd(double x, double y) =>
      (x == mx && y == my) || (x == px && y == py);
  if (isEnd(ax, ay) && isEnd(bx, by)) return false;
  double orient(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1);
  final d1 = orient(mx, my, px, py, ax, ay);
  final d2 = orient(mx, my, px, py, bx, by);
  final d3 = orient(ax, ay, bx, by, mx, my);
  final d4 = orient(ax, ay, bx, by, px, py);
  if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
      ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
    return true;
  }
  bool onSegment(
    double x,
    double y,
    double x1,
    double y1,
    double x2,
    double y2,
  ) =>
      x >= (x1 < x2 ? x1 : x2) &&
      x <= (x1 > x2 ? x1 : x2) &&
      y >= (y1 < y2 ? y1 : y2) &&
      y <= (y1 > y2 ? y1 : y2);
  // Dotknięcie: koniec krawędzi na moście (poza końcami mostu) albo odwrotnie.
  if (d1 == 0 && !isEnd(ax, ay) && onSegment(ax, ay, mx, my, px, py)) {
    return true;
  }
  if (d2 == 0 && !isEnd(bx, by) && onSegment(bx, by, mx, my, px, py)) {
    return true;
  }
  if (d3 == 0 &&
      !(mx == ax && my == ay) &&
      !(mx == bx && my == by) &&
      onSegment(mx, my, ax, ay, bx, by)) {
    return true;
  }
  if (d4 == 0 &&
      !(px == ax && py == ay) &&
      !(px == bx && py == by) &&
      onSegment(px, py, ax, ay, bx, by)) {
    return true;
  }
  return false;
}

bool _inTriangleXY(
  double ax,
  double ay,
  double bx,
  double by,
  double cx,
  double cy,
  double px,
  double py,
) {
  final d1 = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
  final d2 = (cx - bx) * (py - by) - (cy - by) * (px - bx);
  final d3 = (ax - cx) * (py - cy) - (ay - cy) * (px - cx);
  final neg = d1 < 0 || d2 < 0 || d3 < 0;
  final pos = d1 > 0 || d2 > 0 || d3 > 0;
  return !(neg && pos);
}

Triangulation _earClip(Float64List xs, Float64List ys, List<int> ring) {
  final n = ring.length;
  final out = <int>[];
  if (n < 3) return Triangulation(out, 0);
  final prev = Int32List(n), next = Int32List(n);
  for (var i = 0; i < n; i++) {
    prev[i] = (i + n - 1) % n;
    next[i] = (i + 1) % n;
  }
  var remaining = n;
  var forced = 0;
  var i = 0;
  var stuck = 0;
  var pass = 0;

  bool isEar(int b, {required bool strict}) {
    final a = prev[b], c = next[b];
    final pa = ring[a], pb = ring[b], pc = ring[c];
    final turn = _cross(xs, ys, pa, pb, pc);
    final ax = xs[pa], ay = ys[pa], bx = xs[pb], by = ys[pb];
    final cx = xs[pc], cy = ys[pc];
    // Prawie współliniowe ucho (szum zaokrągleń) w pierwszym przebiegu odrzucam: w (u, v)
    // ma zerowe pole, ale w przestrzeni to płetwa między punktami łuku.
    final scale =
        ((bx - ax).abs() + (by - ay).abs()) *
        ((cx - bx).abs() + (cy - by).abs());
    if (strict ? !(turn > 1e-9 * scale) : turn < 0) return false;
    final minX = _min3(ax, bx, cx), maxX = _max3(ax, bx, cx);
    final minY = _min3(ay, by, cy), maxY = _max3(ay, by, cy);
    var k = next[c];
    while (k != a) {
      final q = ring[k];
      final qx = xs[q], qy = ys[q];
      if (qx >= minX && qx <= maxX && qy >= minY && qy <= maxY) {
        final sameCorner =
            (qx == ax && qy == ay) ||
            (qx == bx && qy == by) ||
            (qx == cx && qy == cy);
        if (!sameCorner &&
            _inTriangleXY(ax, ay, bx, by, cx, cy, qx, qy) &&
            // Wierzchołek wypukły na brzegu trójkąta nie przeszkadza.
            _cross(xs, ys, ring[prev[k]], q, ring[next[k]]) <= 0) {
          return false;
        }
      }
      k = next[k];
    }
    return true;
  }

  while (remaining > 3) {
    final strict = pass == 0;
    final ear = pass < 2 ? isEar(i, strict: strict) : true;
    if (ear) {
      if (pass == 2) forced++;
      out
        ..add(ring[prev[i]])
        ..add(ring[i])
        ..add(ring[next[i]]);
      final a = prev[i], c = next[i];
      next[a] = c;
      prev[c] = a;
      remaining--;
      i = c;
      stuck = 0;
      pass = 0;
      continue;
    }
    i = next[i];
    if (++stuck >= remaining) {
      stuck = 0;
      pass++;
      if (pass > 2) break;
    }
  }
  if (remaining == 3) {
    out
      ..add(ring[prev[i]])
      ..add(ring[i])
      ..add(ring[next[i]]);
  }
  return Triangulation(out, forced);
}

double _min3(double a, double b, double c) =>
    a < b ? (a < c ? a : c) : (b < c ? b : c);

double _max3(double a, double b, double c) =>
    a > b ? (a > c ? a : c) : (b > c ? b : c);
