// Trójkątowanie Delaunaya z ograniczeniami (CDT) w płaszczyźnie parametrów powierzchni:
// wstawianie punktów z zamianami przekątnych (Lawson), odtwarzanie odcinków brzegu
// zamianami przekątnych przecinających odcinek, podział na wnętrze i zewnętrze przez
// parzystość przejść przez brzeg i zagęszczanie wnętrza. Pamięć i czas rosną prawie
// liniowo z liczbą punktów: punkt szukany jest marszem od ostatniego trójkąta, a sąsiedzi
// trójkątów są w tablicach, bez przeglądania wszystkich krawędzi.
import 'dart:math' as math;
import 'dart:typed_data';

/// Rosnąca tablica liczb całkowitych.
final class _Ints {
  Int32List data = Int32List(64);
  int length = 0;

  void add(int v) {
    if (length == data.length) {
      data = Int32List(data.length * 2)..setAll(0, data);
    }
    data[length++] = v;
  }

  int operator [](int i) => data[i];
  void operator []=(int i, int v) => data[i] = v;
}

final class _Doubles {
  Float64List data = Float64List(64);
  int length = 0;

  void add(double v) {
    if (length == data.length) {
      data = Float64List(data.length * 2)..setAll(0, data);
    }
    data[length++] = v;
  }

  double operator [](int i) => data[i];
}

/// Sprawdzanie trójkąta przy zagęszczaniu: czy trzeba go podzielić. Indeksy to numery
/// punktów triangulacji ([Cdt.u], [Cdt.v]); [added] jest wołane dla każdego nowego punktu
/// przed pierwszym sprawdzeniem trójkąta, który go zawiera.
abstract interface class CdtRefiner {
  /// Triangulacja, którą zagęszczamy (przed pierwszym [added]).
  void attach(Cdt cdt);

  void added(int index, double u, double v);

  /// Czy krawędź wewnętrzną (a, b) trzeba podzielić w środku.
  bool splitEdge(int a, int b);
}

/// Trójkątowanie z ograniczeniami. Punkty wejściowe mają numery 0..n-1; cztery narożniki
/// prostokąta otaczającego dostają n..n+3, a punkty dodane przy zagęszczaniu kolejne.
final class Cdt {
  Cdt(List<double> us, List<double> vs) : inputCount = us.length {
    var lo0 = double.infinity, hi0 = double.negativeInfinity;
    var lo1 = double.infinity, hi1 = double.negativeInfinity;
    for (var i = 0; i < us.length; i++) {
      lo0 = math.min(lo0, us[i]);
      hi0 = math.max(hi0, us[i]);
      lo1 = math.min(lo1, vs[i]);
      hi1 = math.max(hi1, vs[i]);
    }
    _ox = lo0;
    _oy = lo1;
    final ext = math.max(hi0 - lo0, hi1 - lo1);
    _scale = ext > 0 && ext.isFinite ? 1 / ext : 1;
    for (var i = 0; i < us.length; i++) {
      _x.add((us[i] - _ox) * _scale);
      _y.add((vs[i] - _oy) * _scale);
      _rep.add(-1);
    }
    final w = (hi0 - lo0) * _scale, h = (hi1 - lo1) * _scale;
    // Narożniki z zapasem: punkty wejściowe są ściśle wewnątrz.
    for (final (x, y) in [
      (-0.5, -0.5),
      (w + 0.5, -0.5),
      (w + 0.5, h + 0.5),
      (-0.5, h + 0.5),
    ]) {
      _x.add(x);
      _y.add(y);
      _rep.add(-1);
    }
    final n = inputCount;
    _vt.length = 0;
    for (var i = 0; i < n + 4; i++) {
      _vt.add(-1);
    }
    _newTriangle(n, n + 1, n + 2);
    _newTriangle(n, n + 2, n + 3);
    _tn[2] = 1; // (n+2 → n) w trójkącie 0 to (n → n+2) w trójkącie 1
    _tn[3] = 0;
  }

  final int inputCount;
  late final double _ox, _oy, _scale;

  final _x = _Doubles();
  final _y = _Doubles();

  /// Punkt wejściowy połączony z innym w tym samym miejscu: numer tamtego (−1: sam sobie).
  final _rep = _Ints();

  final _tv =
      _Ints(); // wierzchołki, po 3 na trójkąt (przeciwnie do wskazówek zegara)
  final _tn = _Ints(); // sąsiad przez krawędź k = (v[k], v[k+1]); −1: brak
  final _tc = _Ints(); // krotność ograniczenia krawędzi k (0: zwykła)
  final _in = _Ints(); // 1: trójkąt wewnątrz obszaru
  final _vt = _Ints(); // jakiś trójkąt zawierający punkt
  int _last = 0;

  /// Odcinki brzegu, których nie dało się odtworzyć (przecięte inne odcinki brzegu).
  int failedSegments = 0;

  /// Punkty, których nie wstawiono przy zagęszczaniu (za blisko brzegu albo punktu).
  int rejected = 0;

  int get pointCount => _x.length;
  int get triangleCount => _tv.length ~/ 3;

  double u(int i) => _x[i] / _scale + _ox;
  double v(int i) => _y[i] / _scale + _oy;

  /// Numer punktu, którym jest punkt wejściowy [i] (po połączeniu powtórzeń).
  int vertexOf(int i) {
    var r = i;
    while (_rep[r] >= 0) {
      r = _rep[r];
    }
    return r;
  }

  int _newTriangle(int a, int b, int c) {
    final t = _tv.length ~/ 3;
    _tv
      ..add(a)
      ..add(b)
      ..add(c);
    _tn
      ..add(-1)
      ..add(-1)
      ..add(-1);
    _tc
      ..add(0)
      ..add(0)
      ..add(0);
    _in.add(0);
    _vt[a] = t;
    _vt[b] = t;
    _vt[c] = t;
    return t;
  }

  double _orient(int a, int b, int c) =>
      (_x[b] - _x[a]) * (_y[c] - _y[a]) - (_y[b] - _y[a]) * (_x[c] - _x[a]);

  double _orientP(int a, int b, double px, double py) =>
      (_x[b] - _x[a]) * (py - _y[a]) - (_y[b] - _y[a]) * (px - _x[a]);

  /// Czy [d] leży wewnątrz okręgu opisanego na (a, b, c) przeciwnym do wskazówek zegara
  /// (z zapasem na zaokrąglenia: punkty na okręgu nie wywołują zamian).
  bool _inCircle(int a, int b, int c, int d) {
    final adx = _x[a] - _x[d], ady = _y[a] - _y[d];
    final bdx = _x[b] - _x[d], bdy = _y[b] - _y[d];
    final cdx = _x[c] - _x[d], cdy = _y[c] - _y[d];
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

  int _edgeIndex(int t, int a, int b) {
    for (var k = 0; k < 3; k++) {
      if (_tv[t * 3 + k] == a && _tv[t * 3 + (k + 1) % 3] == b) return k;
    }
    return -1;
  }

  void _setNeighbor(int t, int a, int b, int n) {
    if (t < 0) return;
    final k = _edgeIndex(t, a, b);
    if (k >= 0) _tn[t * 3 + k] = n;
  }

  /// Marsz od ostatniego trójkąta do trójkąta zawierającego (px, py). Wynik: trójkąt
  /// i położenie: −1 wewnątrz, k na krawędzi k, 3 + k w wierzchołku k.
  (int, int) _locate(double px, double py) {
    var t = _last;
    if (t >= triangleCount) t = 0;
    var steps = 0;
    final limit = 4 * triangleCount + 64;
    var r = 0;
    while (true) {
      if (++steps > limit) return _locateScan(px, py);
      var moved = false;
      r = (r + 1) % 3;
      for (var j = 0; j < 3; j++) {
        final k = (j + r) % 3;
        final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
        if (_orientP(a, b, px, py) < 0) {
          final n = _tn[t * 3 + k];
          if (n < 0) return _locateScan(px, py);
          t = n;
          moved = true;
          break;
        }
      }
      if (!moved) break;
    }
    _last = t;
    return (t, _where(t, px, py));
  }

  (int, int) _locateScan(double px, double py) {
    var best = 0;
    var bestScore = double.negativeInfinity;
    for (var t = 0; t < triangleCount; t++) {
      var score = double.infinity;
      for (var k = 0; k < 3; k++) {
        final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
        final len = math.sqrt(
          (_x[b] - _x[a]) * (_x[b] - _x[a]) + (_y[b] - _y[a]) * (_y[b] - _y[a]),
        );
        final o = len > 0 ? _orientP(a, b, px, py) / len : 0.0;
        score = math.min(score, o);
      }
      if (score > bestScore) {
        bestScore = score;
        best = t;
      }
    }
    _last = best;
    return (best, _where(best, px, py));
  }

  static const _eps = 1e-12;

  int _where(int t, double px, double py) {
    for (var k = 0; k < 3; k++) {
      final a = _tv[t * 3 + k];
      final dx = _x[a] - px, dy = _y[a] - py;
      if (dx * dx + dy * dy <= _eps * _eps) return 3 + k;
    }
    for (var k = 0; k < 3; k++) {
      final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
      final dx = _x[b] - _x[a], dy = _y[b] - _y[a];
      final len2 = dx * dx + dy * dy;
      final o = _orientP(a, b, px, py);
      if (o * o <= _eps * _eps * len2) {
        // Na prostej krawędzi i między jej końcami.
        final s = ((px - _x[a]) * dx + (py - _y[a]) * dy) / len2;
        if (s > 0 && s < 1) return k;
      }
    }
    return -1;
  }

  /// Wstawia punkt; wynik: jego numer albo numer istniejącego w tym samym miejscu.
  /// Na krawędzi ograniczonej nie wstawia ([allowOnConstraint] false): wynik −1.
  int _insert(
    int index,
    double px,
    double py, {
    List<int>? touched,
    bool allowOnConstraint = true,
  }) {
    final (t, where) = _locate(px, py);
    if (where >= 3) return _tv[t * 3 + where - 3];
    if (where >= 0 && !allowOnConstraint && _tc[t * 3 + where] > 0) return -1;
    final stack = <int>[];
    if (where < 0) {
      _split3(t, index, stack);
    } else {
      _split4(t, where, index, stack);
    }
    _legalize(stack, touched);
    return index;
  }

  /// Trójkąt t = (a, b, c) → (a, b, p), (b, c, p), (c, a, p).
  void _split3(int t, int p, List<int> stack) {
    final a = _tv[t * 3], b = _tv[t * 3 + 1], c = _tv[t * 3 + 2];
    final nab = _tn[t * 3], nbc = _tn[t * 3 + 1], nca = _tn[t * 3 + 2];
    final cab = _tc[t * 3], cbc = _tc[t * 3 + 1], cca = _tc[t * 3 + 2];
    final inside = _in[t];
    final t1 = _newTriangle(b, c, p);
    final t2 = _newTriangle(c, a, p);
    _tv[t * 3 + 2] = p;
    _vt[a] = t;
    _vt[p] = t;
    // t = (a, b, p): krawędzie ab, bp, pa.
    _tn[t * 3] = nab;
    _tn[t * 3 + 1] = t1;
    _tn[t * 3 + 2] = t2;
    _tc[t * 3] = cab;
    _tc[t * 3 + 1] = 0;
    _tc[t * 3 + 2] = 0;
    // t1 = (b, c, p): bc, cp, pb.
    _tn[t1 * 3] = nbc;
    _tn[t1 * 3 + 1] = t2;
    _tn[t1 * 3 + 2] = t;
    _tc[t1 * 3] = cbc;
    // t2 = (c, a, p): ca, ap, pc.
    _tn[t2 * 3] = nca;
    _tn[t2 * 3 + 1] = t;
    _tn[t2 * 3 + 2] = t1;
    _tc[t2 * 3] = cca;
    _in[t1] = inside;
    _in[t2] = inside;
    _setNeighbor(nbc, c, b, t1);
    _setNeighbor(nca, a, c, t2);
    stack
      ..add(t)
      ..add(0)
      ..add(t1)
      ..add(0)
      ..add(t2)
      ..add(0);
  }

  /// Punkt p na krawędzi k trójkąta t: oba trójkąty przy krawędzi dzielone na dwa.
  void _split4(int t, int k, int p, List<int> stack) {
    final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
    final c = _tv[t * 3 + (k + 2) % 3];
    final o = _tn[t * 3 + k];
    final cEdge = _tc[t * 3 + k];
    final nbc = _tn[t * 3 + (k + 1) % 3], nca = _tn[t * 3 + (k + 2) % 3];
    final cbc = _tc[t * 3 + (k + 1) % 3], cca = _tc[t * 3 + (k + 2) % 3];
    final inT = _in[t];
    // t: (a, b, c) → t = (a, p, c), t1 = (p, b, c).
    final t1 = _newTriangle(p, b, c);
    _tv[t * 3] = a;
    _tv[t * 3 + 1] = p;
    _tv[t * 3 + 2] = c;
    _vt[a] = t;
    _vt[c] = t;
    _vt[p] = t;
    _in[t1] = inT;
    if (o < 0) {
      _tn[t * 3] = -1;
      _tn[t * 3 + 1] = t1;
      _tn[t * 3 + 2] = nca;
      _tc[t * 3] = cEdge;
      _tc[t * 3 + 1] = 0;
      _tc[t * 3 + 2] = cca;
      _tn[t1 * 3] = -1;
      _tn[t1 * 3 + 1] = nbc;
      _tn[t1 * 3 + 2] = t;
      _tc[t1 * 3] = cEdge;
      _tc[t1 * 3 + 1] = cbc;
      _setNeighbor(nbc, c, b, t1);
      stack
        ..add(t)
        ..add(2)
        ..add(t1)
        ..add(1);
      return;
    }
    // Sąsiad o = (b, a, d) → o = (b, p, d), o1 = (p, a, d).
    final j = _edgeIndex(o, b, a);
    final d = _tv[o * 3 + (j + 2) % 3];
    final nad = _tn[o * 3 + (j + 1) % 3], ndb = _tn[o * 3 + (j + 2) % 3];
    final cad = _tc[o * 3 + (j + 1) % 3], cdb = _tc[o * 3 + (j + 2) % 3];
    final inO = _in[o];
    final o1 = _newTriangle(p, a, d);
    _tv[o * 3] = b;
    _tv[o * 3 + 1] = p;
    _tv[o * 3 + 2] = d;
    _vt[b] = o;
    _vt[d] = o;
    _in[o1] = inO;
    // t = (a, p, c): ap → o1, pc → t1, ca → nca.
    _tn[t * 3] = o1;
    _tn[t * 3 + 1] = t1;
    _tn[t * 3 + 2] = nca;
    _tc[t * 3] = cEdge;
    _tc[t * 3 + 1] = 0;
    _tc[t * 3 + 2] = cca;
    // t1 = (p, b, c): pb → o, bc → nbc, cp → t.
    _tn[t1 * 3] = o;
    _tn[t1 * 3 + 1] = nbc;
    _tn[t1 * 3 + 2] = t;
    _tc[t1 * 3] = cEdge;
    _tc[t1 * 3 + 1] = cbc;
    // o = (b, p, d): bp → t1, pd → o1, db → ndb.
    _tn[o * 3] = t1;
    _tn[o * 3 + 1] = o1;
    _tn[o * 3 + 2] = ndb;
    _tc[o * 3] = cEdge;
    _tc[o * 3 + 1] = 0;
    _tc[o * 3 + 2] = cdb;
    // o1 = (p, a, d): pa → t, ad → nad, dp → o.
    _tn[o1 * 3] = t;
    _tn[o1 * 3 + 1] = nad;
    _tn[o1 * 3 + 2] = o;
    _tc[o1 * 3] = cEdge;
    _tc[o1 * 3 + 1] = cad;
    _setNeighbor(nbc, c, b, t1);
    _setNeighbor(nad, d, a, o1);
    stack
      ..add(t)
      ..add(2)
      ..add(t1)
      ..add(1)
      ..add(o)
      ..add(2)
      ..add(o1)
      ..add(1);
  }

  /// Zamiana przekątnej: krawędź k trójkąta t = (a, b, c) z sąsiadem (b, a, d) daje
  /// (c, a, d) i (d, b, c). Wynik: sąsiad albo −1, gdy zamiana niemożliwa.
  int _flip(int t, int k) {
    final o = _tn[t * 3 + k];
    if (o < 0) return -1;
    final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
    final c = _tv[t * 3 + (k + 2) % 3];
    final j = _edgeIndex(o, b, a);
    if (j < 0) return -1;
    final d = _tv[o * 3 + (j + 2) % 3];
    final nbc = _tn[t * 3 + (k + 1) % 3], nca = _tn[t * 3 + (k + 2) % 3];
    final cbc = _tc[t * 3 + (k + 1) % 3], cca = _tc[t * 3 + (k + 2) % 3];
    final nad = _tn[o * 3 + (j + 1) % 3], ndb = _tn[o * 3 + (j + 2) % 3];
    final cad = _tc[o * 3 + (j + 1) % 3], cdb = _tc[o * 3 + (j + 2) % 3];
    // t = (c, a, d): ca, ad, dc.
    _tv[t * 3] = c;
    _tv[t * 3 + 1] = a;
    _tv[t * 3 + 2] = d;
    _tn[t * 3] = nca;
    _tn[t * 3 + 1] = nad;
    _tn[t * 3 + 2] = o;
    _tc[t * 3] = cca;
    _tc[t * 3 + 1] = cad;
    _tc[t * 3 + 2] = 0;
    // o = (d, b, c): db, bc, cd.
    _tv[o * 3] = d;
    _tv[o * 3 + 1] = b;
    _tv[o * 3 + 2] = c;
    _tn[o * 3] = ndb;
    _tn[o * 3 + 1] = nbc;
    _tn[o * 3 + 2] = t;
    _tc[o * 3] = cdb;
    _tc[o * 3 + 1] = cbc;
    _tc[o * 3 + 2] = 0;
    _setNeighbor(nad, d, a, t);
    _setNeighbor(nbc, c, b, o);
    _vt[a] = t;
    _vt[c] = t;
    _vt[d] = t;
    _vt[b] = o;
    return o;
  }

  /// Przywraca Delaunaya od krawędzi ze stosu (pary trójkąt, krawędź), bez ruszania
  /// krawędzi ograniczonych. [touched]: trójkąty zmienione.
  void _legalize(List<int> stack, List<int>? touched) {
    var guard = 0;
    while (stack.isNotEmpty && guard++ < 1000000) {
      final k = stack.removeLast(), t = stack.removeLast();
      touched?.add(t);
      if (_tc[t * 3 + k] > 0) continue;
      final o = _tn[t * 3 + k];
      if (o < 0) continue;
      final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
      final c = _tv[t * 3 + (k + 2) % 3];
      final j = _edgeIndex(o, b, a);
      if (j < 0) continue;
      final d = _tv[o * 3 + (j + 2) % 3];
      if (!_inCircle(a, b, c, d)) continue;
      // Nowe trójkąty muszą mieć dodatnie pole (czworokąt wypukły).
      if (!(_orient(c, a, d) > 0) || !(_orient(d, b, c) > 0)) continue;
      _flip(t, k);
      touched?.add(o);
      // t = (c, a, d): krawędź ad (1); o = (d, b, c): krawędź db (0).
      stack
        ..add(t)
        ..add(1)
        ..add(o)
        ..add(0);
    }
  }

  /// Wstawia wszystkie punkty wejściowe (powtórzenia w tym samym miejscu łączy).
  void insertInput() {
    for (var i = 0; i < inputCount; i++) {
      final r = _insert(i, _x[i], _y[i]);
      if (r != i) _rep[i] = r;
    }
  }

  /// Trójkąt przy punkcie [a], przez który wchodzi odcinek do (px, py), albo krawędź
  /// do punktu leżącego na odcinku. Wynik: (trójkąt, k) z wierzchołkiem a w k;
  /// (−1, w): punkt w leży na odcinku a–p (albo jest jego końcem).
  (int, int) _fanToward(int a, int p) {
    final t = _vt[a];
    if (t < 0) return (-1, -1);
    // Obrót przeciwnie do wskazówek zegara, a przy brzegu siatki zgodnie.
    for (var pass = 0; pass < 2; pass++) {
      var cur = t;
      var steps = 0;
      while (cur >= 0 && steps++ < 100000) {
        var k = 0;
        while (k < 3 && _tv[cur * 3 + k] != a) {
          k++;
        }
        if (k == 3) break;
        final b = _tv[cur * 3 + (k + 1) % 3], c = _tv[cur * 3 + (k + 2) % 3];
        if (b == p || c == p) return (-1, p);
        final ob = _orient(a, b, p), oc = _orient(a, c, p);
        // Punkt b na odcinku (współliniowy i dalej w tym samym kierunku).
        if (ob == 0 && _ahead(a, b, p)) return (-1, b);
        if (oc == 0 && _ahead(a, c, p)) return (-1, c);
        if (ob > 0 && oc < 0) return (cur, k);
        final next = pass == 0
            ? _tn[cur * 3 + (k + 2) % 3] // przez (c, a)
            : _tn[cur * 3 + k]; // przez (a, b)
        if (next == t) break;
        cur = next;
      }
    }
    return (-2, -1);
  }

  bool _ahead(int a, int b, int p) {
    final dx = _x[p] - _x[a], dy = _y[p] - _y[a];
    final bx = _x[b] - _x[a], by = _y[b] - _y[a];
    final dot = dx * bx + dy * by;
    return dot > 0 && bx * bx + by * by < dx * dx + dy * dy;
  }

  bool _hasEdge(int a, int b) => _findEdge(a, b).$1 >= 0;

  /// Trójkąt z krawędzią a → b i jej numer.
  (int, int) _findEdge(int a, int b) {
    final t0 = _vt[a];
    if (t0 < 0) return (-1, -1);
    for (var pass = 0; pass < 2; pass++) {
      var cur = t0;
      var steps = 0;
      while (cur >= 0 && steps++ < 100000) {
        var k = 0;
        while (k < 3 && _tv[cur * 3 + k] != a) {
          k++;
        }
        if (k == 3) break;
        if (_tv[cur * 3 + (k + 1) % 3] == b) return (cur, k);
        if (_tv[cur * 3 + (k + 2) % 3] == b) {
          // Krawędź b → a w tym trójkącie: a → b w sąsiedzie.
          final o = _tn[cur * 3 + (k + 2) % 3];
          if (o < 0) return (-1, -1);
          return (o, _edgeIndex(o, a, b));
        }
        final next = pass == 0 ? _tn[cur * 3 + (k + 2) % 3] : _tn[cur * 3 + k];
        if (next == t0) break;
        cur = next;
      }
    }
    return (-1, -1);
  }

  void _markConstraint(int a, int b) {
    final (t, k) = _findEdge(a, b);
    if (t < 0) return;
    _tc[t * 3 + k]++;
    final o = _tn[t * 3 + k];
    if (o >= 0) {
      final j = _edgeIndex(o, b, a);
      if (j >= 0) _tc[o * 3 + j]++;
    }
  }

  /// Odcinek brzegu między punktami wejściowymi `a0` i `b0`.
  void insertSegment(int a0, int b0) {
    final a = vertexOf(a0), b = vertexOf(b0);
    if (a == b) return;
    final pending = <(int, int)>[(a, b)];
    var guard = 0;
    while (pending.isNotEmpty && guard++ < 10000) {
      final (s, e) = pending.removeLast();
      if (s == e) continue;
      if (_hasEdge(s, e)) {
        _markConstraint(s, e);
        continue;
      }
      final (t, k) = _fanToward(s, e);
      if (t == -1) {
        // Punkt na odcinku: dwa krótsze odcinki.
        final w = k;
        pending
          ..add((w, e))
          ..add((s, w));
        continue;
      }
      if (t < 0) {
        failedSegments++;
        continue;
      }
      final cut = _crossing(s, e, t, k);
      if (cut == null) {
        failedSegments++;
        continue;
      }
      if (cut.$1 >= 0) {
        // Punkt na odcinku po drodze.
        pending
          ..add((cut.$1, e))
          ..add((s, cut.$1));
        continue;
      }
      if (!_removeCrossings(s, e, cut.$2)) {
        failedSegments++;
        continue;
      }
      _markConstraint(s, e);
    }
  }

  /// Krawędzie przecinane przez odcinek s → e, zaczynając od trójkąta t (s w k). Wynik:
  /// (w, []) gdy punkt w leży na odcinku, (−1, krawędzie) albo null, gdy odcinek przecina
  /// krawędź ograniczoną.
  (int, List<(int, int)>)? _crossing(int s, int e, int t, int k) {
    final edges = <(int, int)>[];
    var cur = t;
    // Krawędź naprzeciw s: (b, c) z k+1.
    var ek = (k + 1) % 3;
    var steps = 0;
    while (steps++ < 1000000) {
      if (_tc[cur * 3 + ek] > 0) return null;
      final p = _tv[cur * 3 + ek], q = _tv[cur * 3 + (ek + 1) % 3];
      edges.add((p, q));
      final o = _tn[cur * 3 + ek];
      if (o < 0) return null;
      final j = _edgeIndex(o, q, p);
      if (j < 0) return null;
      final w = _tv[o * 3 + (j + 2) % 3];
      if (w == e) return (-1, edges);
      final ow = _orient(s, e, w);
      if (ow == 0) return (w, edges);
      // Niezmiennik: p na prawo od s → e, q na lewo. W o = (q, p, w) krawędzie to
      // (q, p), (p, w) i (w, q). Odcinek wychodzi przez tę, której końce leżą po różnych
      // stronach: (p, w), gdy w na lewo, albo (w, q), gdy w na prawo.
      ek = ow > 0 ? (j + 1) % 3 : (j + 2) % 3;
      cur = o;
    }
    return null;
  }

  /// Usuwa przekątne przecinające odcinek s–e zamianami (kolejka jak u Sloana).
  bool _removeCrossings(int s, int e, List<(int, int)> edges) {
    final queue = List<(int, int)>.of(edges);
    var guard = 0;
    final limit = 50 * queue.length + 1000;
    var head = 0;
    while (head < queue.length) {
      if (guard++ > limit) return false;
      final (p, q) = queue[head++];
      final (t, k) = _findEdge(p, q);
      if (t < 0) continue; // już zamieniona
      final o = _tn[t * 3 + k];
      if (o < 0) return false;
      final c = _tv[t * 3 + (k + 2) % 3];
      final j = _edgeIndex(o, q, p);
      final d = _tv[o * 3 + (j + 2) % 3];
      // Czworokąt (p, d, q, c) wypukły: zamiana daje (c, d).
      if (!(_orient(c, p, d) > 0) || !(_orient(d, q, c) > 0)) {
        queue.add((p, q));
        continue;
      }
      _flip(t, k);
      if (c == s || c == e || d == s || d == e) continue;
      final oc = _orient(s, e, c), od = _orient(s, e, d);
      if ((oc > 0 && od < 0) || (oc < 0 && od > 0)) {
        // Nowa przekątna nadal przecina odcinek, o ile leży między s i e.
        if (_segmentsCross(s, e, c, d)) queue.add((c, d));
      }
    }
    return _hasEdge(s, e);
  }

  bool _segmentsCross(int a, int b, int c, int d) {
    final o1 = _orient(a, b, c), o2 = _orient(a, b, d);
    final o3 = _orient(c, d, a), o4 = _orient(c, d, b);
    return ((o1 > 0 && o2 < 0) || (o1 < 0 && o2 > 0)) &&
        ((o3 > 0 && o4 < 0) || (o3 < 0 && o4 > 0));
  }

  /// Wnętrze: parzystość przejść przez krawędzie ograniczone, od trójkątów przy
  /// narożnikach (na zewnątrz).
  void classify() {
    final n = triangleCount;
    final state = Int8List(n)..fillRange(0, n, -1);
    final queue = <int>[];
    for (var t = 0; t < n; t++) {
      for (var k = 0; k < 3; k++) {
        if (_tv[t * 3 + k] >= inputCount && _tv[t * 3 + k] < inputCount + 4) {
          if (state[t] < 0) {
            state[t] = 0;
            queue.add(t);
          }
        }
      }
    }
    var head = 0;
    while (head < queue.length) {
      final t = queue[head++];
      for (var k = 0; k < 3; k++) {
        final o = _tn[t * 3 + k];
        if (o < 0 || state[o] >= 0) continue;
        state[o] = state[t] ^ (_tc[t * 3 + k] & 1);
        queue.add(o);
      }
    }
    for (var t = 0; t < n; t++) {
      _in[t] = state[t] == 1 ? 1 : 0;
    }
  }

  /// Zamiany przekątnych do Delaunaya po odtworzeniu brzegu.
  void delaunay() {
    final stack = <int>[];
    for (var t = 0; t < triangleCount; t++) {
      for (var k = 0; k < 3; k++) {
        stack
          ..add(t)
          ..add(k);
      }
    }
    _legalize(stack, null);
  }

  /// Zagęszczanie wnętrza: krawędź wewnętrzna, którą trzeba podzielić
  /// ([CdtRefiner.splitEdge]), dostaje punkt w środku; najpierw najdłuższa z krawędzi
  /// trójkąta. Krawędzi brzegu nie dzielę (należą też do sąsiedniej ściany). Najwyżej
  /// [budget] nowych punktów.
  int refine(CdtRefiner r, int budget) {
    r.attach(this);
    final queue = <int>[];
    for (var t = 0; t < triangleCount; t++) {
      if (_in[t] == 1) queue.add(t);
    }
    var added = 0;
    final touched = <int>[];
    final stack = <int>[];
    var head = 0;
    final order = [0, 1, 2];
    final len = Float64List(3);
    while (head < queue.length && added < budget) {
      final t = queue[head++];
      if (head > 1 << 20 && head * 2 > queue.length) {
        queue.removeRange(0, head);
        head = 0;
      }
      if (_in[t] != 1) continue;
      for (var k = 0; k < 3; k++) {
        final p = _tv[t * 3 + k], q = _tv[t * 3 + (k + 1) % 3];
        final dx = _x[q] - _x[p], dy = _y[q] - _y[p];
        len[k] = dx * dx + dy * dy;
      }
      order.sort((a, b) => len[b].compareTo(len[a]));
      var split = -1;
      for (final k in order) {
        if (_tc[t * 3 + k] > 0) continue;
        final o = _tn[t * 3 + k];
        if (o < 0 || _in[o] != 1) continue;
        if (!(len[k] > 1e-24)) continue;
        // Trójkąt płaski w (u, v) (punkty brzegu prawie na jednej prostej): środek
        // krawędzi wypadłby na brzegu, więc jej nie dzielę.
        final p = _tv[t * 3 + k], q = _tv[t * 3 + (k + 1) % 3];
        final c = _tv[t * 3 + (k + 2) % 3];
        final j = _edgeIndex(o, q, p);
        final d = _tv[o * 3 + (j + 2) % 3];
        if (!(_orient(p, q, c) > 1e-9 * len[k]) ||
            !(_orient(q, p, d) > 1e-9 * len[k])) {
          continue;
        }
        // Środek tuż przy odcinku brzegu (widziany z niego pod kątem bliskim 180°):
        // kolejne podziały zbliżałyby się do brzegu bez końca, aż punkt zleje się
        // z brzegiem i zostawi szczelinę w sąsiedniej ścianie.
        final mx = (_x[p] + _x[q]) / 2, my = (_y[p] + _y[q]) / 2;
        if (_hugsConstraint(t, mx, my) || _hugsConstraint(o, mx, my)) continue;
        if (r.splitEdge(p, q)) {
          split = k;
          break;
        }
      }
      if (split < 0) continue;
      final p = _tv[t * 3 + split], q = _tv[t * 3 + (split + 1) % 3];
      final index = _x.length;
      _x.add((_x[p] + _x[q]) / 2);
      _y.add((_y[p] + _y[q]) / 2);
      _vt.add(-1);
      _rep.add(-1);
      r.added(index, u(index), v(index));
      touched.clear();
      stack.clear();
      _split4(t, split, index, stack);
      _legalize(stack, touched);
      added++;
      for (final x in touched) {
        if (_in[x] == 1) queue.add(x);
      }
    }
    return added;
  }

  /// Czy punkt (x, y) widzi któryś odcinek brzegu trójkąta [t] pod kątem ponad 150°.
  bool _hugsConstraint(int t, double x, double y) {
    for (var k = 0; k < 3; k++) {
      if (_tc[t * 3 + k] == 0) continue;
      final a = _tv[t * 3 + k], b = _tv[t * 3 + (k + 1) % 3];
      final ax = _x[a] - x, ay = _y[a] - y, bx = _x[b] - x, by = _y[b] - y;
      final dot = ax * bx + ay * by;
      final norms = math.sqrt((ax * ax + ay * ay) * (bx * bx + by * by));
      if (dot < -0.866 * norms) return true;
    }
    return false;
  }

  /// Trójkąty wnętrza (po trzy numery punktów, przeciwnie do wskazówek zegara).
  List<int> insideTriangles() {
    final out = <int>[];
    for (var t = 0; t < triangleCount; t++) {
      if (_in[t] != 1) continue;
      out
        ..add(_tv[t * 3])
        ..add(_tv[t * 3 + 1])
        ..add(_tv[t * 3 + 2]);
    }
    return out;
  }

  /// Pole wnętrza w jednostkach wejściowych (do sprawdzenia z polem wielokątów).
  double insideArea() {
    var a = 0.0;
    for (var t = 0; t < triangleCount; t++) {
      if (_in[t] != 1) continue;
      a += _orient(_tv[t * 3], _tv[t * 3 + 1], _tv[t * 3 + 2]) / 2;
    }
    return a / (_scale * _scale);
  }
}

/// Pole ze znakiem pierścienia (dodatnie: przeciwnie do ruchu wskazówek zegara).
double ringArea(List<double> xs, List<double> ys, List<int> ring) {
  var a = 0.0;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    a += (xs[ring[j]] - xs[ring[i]]) * (ys[ring[j]] + ys[ring[i]]);
  }
  return a / 2;
}

/// Wynik trójkątowania obszaru: trójkąty (numery punktów) i liczba odcinków brzegu, których
/// nie udało się odtworzyć.
final class Triangulation {
  Triangulation(this.cdt, this.triangles);

  final Cdt cdt;
  final List<int> triangles;
}

/// Trójkątuje obszar ograniczony [rings] (dowolna orientacja; wnętrze z parzystości):
/// punkty [us], [vs]. Bez [refiner] bez zagęszczania.
Triangulation? triangulateRings(
  List<double> us,
  List<double> vs,
  List<List<int>> rings, {
  CdtRefiner? refiner,
  int budget = 0,
}) {
  if (us.length < 3) return null;
  final cdt = Cdt(us, vs)..insertInput();
  for (final ring in rings) {
    for (var i = 0; i < ring.length; i++) {
      cdt.insertSegment(ring[i], ring[(i + 1) % ring.length]);
    }
  }
  cdt
    ..delaunay()
    ..classify();
  if (refiner != null && budget > 0) cdt.refine(refiner, budget);
  final tris = cdt.insideTriangles();
  if (tris.isEmpty) return null;
  return Triangulation(cdt, tris);
}
