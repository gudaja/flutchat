import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_curves.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/dxf_writer.dart';

/// Punkt NURBS z definicji (funkcje bazowe Coxa–de Boora, bez algorytmu de Boora z czytnika).
(double, double) basisPoint(
  int p,
  List<double> knots,
  List<(double, double, double)> control,
  double u,
) {
  final n = control.length;
  // Na samym końcu dziedziny bierzemy granicę z lewej strony.
  final end = knots[n];
  final t = u >= end ? end - 1e-12 * (end - knots[p]).abs() : u;
  double basis(int i, int k) {
    if (k == 0) return knots[i] <= t && t < knots[i + 1] ? 1 : 0;
    var value = 0.0;
    final d1 = knots[i + k] - knots[i];
    if (d1 > 0) value += (t - knots[i]) / d1 * basis(i, k - 1);
    final d2 = knots[i + k + 1] - knots[i + 1];
    if (d2 > 0) value += (knots[i + k + 1] - t) / d2 * basis(i + 1, k - 1);
    return value;
  }

  var x = 0.0, y = 0.0, w = 0.0;
  for (var i = 0; i < n; i++) {
    final b = basis(i, p);
    final (cx, cy, cw) = control[i];
    x += b * cw * cx;
    y += b * cw * cy;
    w += b * cw;
  }
  return (x / w, y / w);
}

Nurbs nurbs(
  int p,
  List<double> knots,
  List<(double, double, double)> control,
) => Nurbs(
  p,
  Float64List.fromList(knots),
  Float64List.fromList([
    for (final (x, y, w) in control) ...[x, y, w],
  ]),
);

Nurbs flat(Nurbs3 c) => Nurbs(
  c.degree,
  c.knots,
  Float64List.fromList([
    for (var i = 0; i < c.count; i++) ...[
      c.points[i * 4],
      c.points[i * 4 + 1],
      c.points[i * 4 + 3],
    ],
  ]),
);

List<(double, double)> polyline(Nurbs c, double tolerance) {
  final sink = PointsSink();
  c.tessellate(sink, tolerance);
  return [
    for (final part in sink.parts)
      for (var i = 0; i + 1 < part.length; i += 2) (part[i], part[i + 1]),
  ];
}

double distanceToPolyline((double, double) p, List<(double, double)> line) {
  var best = double.infinity;
  for (var i = 0; i + 1 < line.length; i++) {
    final (ax, ay) = line[i];
    final (bx, by) = line[i + 1];
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : ((p.$1 - ax) * dx + (p.$2 - ay) * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final qx = ax + dx * t - p.$1, qy = ay + dy * t - p.$2;
    best = math.min(best, math.sqrt(qx * qx + qy * qy));
  }
  return best;
}

void main() {
  group('NURBS z niezależnym liczeniem', () {
    final cases = <String, (int, List<double>, List<(double, double, double)>)>{
      'stopień 3, węzły równe': (
        3,
        [0, 0, 0, 0, 1, 2, 3, 3, 3, 3],
        [(0, 0, 1), (1, 3, 1), (3, 4, 1), (5, 1, 1), (7, 2, 1), (8, 0, 1)],
      ),
      'stopień 3, węzły nierówne i wielokrotne': (
        3,
        [0, 0, 0, 0, 0.2, 0.2, 0.7, 1, 1, 1, 1],
        [
          (0, 0, 1),
          (2, 5, 1),
          (4, -1, 1),
          (6, 4, 1),
          (8, 0, 1),
          (10, 3, 1),
          (12, 0, 1),
        ],
      ),
      'stopień 2, wymierny (wagi różne)': (
        2,
        [0, 0, 0, 1, 2, 2, 2],
        [(0, 0, 1), (2, 4, 3), (5, 4, 0.5), (8, 0, 1)],
      ),
      'stopień 5': (
        5,
        [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1],
        [(0, 0, 1), (1, 2, 1), (2, -1, 1), (3, 3, 1), (4, 0, 1), (5, 1, 1)],
      ),
      'niezaczepiony (okresowy)': (
        3,
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
        [
          (0, 0, 1),
          (4, 0, 1),
          (6, 3, 1),
          (4, 6, 1),
          (0, 6, 1),
          (-2, 3, 1),
          (0, 0, 1),
        ],
      ),
    };
    for (final MapEntry(key: name, value: (p, knots, control))
        in cases.entries) {
      test(name, () {
        final c = nurbs(p, knots, control);
        // Punkty w parametrach wewnątrz dziedziny zgadzają się z definicją.
        for (var i = 0; i <= 50; i++) {
          final u = c.start + (c.end - c.start) * i / 50;
          final (x, y) = c.evaluate(u);
          final (ex, ey) = basisPoint(p, knots, control, u);
          expect(x, closeTo(ex, 1e-9), reason: 'u=$u');
          expect(y, closeTo(ey, 1e-9), reason: 'u=$u');
        }
        // Łamana trzyma się krzywej z zadaną tolerancją (gęste próbki z definicji).
        const tolerance = 0.01;
        final line = polyline(c, tolerance);
        for (var i = 0; i <= 400; i++) {
          final u = c.start + (c.end - c.start) * i / 400;
          final d = distanceToPolyline(basisPoint(p, knots, control, u), line);
          expect(d, lessThan(tolerance * 1.5), reason: 'u=$u');
        }
      });
    }
  });

  test('większe powiększenie: więcej odcinków, krzywa dalej gładka', () {
    final c = flat(arcNurbs(0, 0, 0, 100, 0, 2 * math.pi));
    final counts = <int>[];
    for (final tolerance in [1.0, 0.1, 0.01, 0.001]) {
      final line = polyline(c, tolerance);
      counts.add(line.length);
      // Najdalszy środek cięciwy od okręgu.
      var worst = 0.0;
      for (var i = 0; i + 1 < line.length; i++) {
        final mx = (line[i].$1 + line[i + 1].$1) / 2;
        final my = (line[i].$2 + line[i + 1].$2) / 2;
        worst = math.max(worst, 100 - math.sqrt(mx * mx + my * my));
      }
      expect(
        worst,
        lessThanOrEqualTo(tolerance),
        reason: 'tolerancja $tolerance',
      );
    }
    for (var i = 1; i < counts.length; i++) {
      expect(counts[i], greaterThan(counts[i - 1]));
    }
  });

  group('łuki', () {
    test('punkty łuku na okręgu i w zakresie kątów, końce dokładne', () {
      for (final (a0, sweep) in [
        (0.0, 90.0),
        (30.0, 250.0),
        (350.0, 20.0),
        (0.0, -135.0),
        (45.0, 360.0),
      ]) {
        final c = flat(
          arcNurbs(3, -2, 0, 7, a0 * math.pi / 180, sweep * math.pi / 180),
        );
        final line = polyline(c, 1e-4);
        for (final (x, y) in line) {
          expect(
            math.sqrt((x - 3) * (x - 3) + (y + 2) * (y + 2)),
            closeTo(7, 1e-9),
          );
          // Kąt punktu leży w łuku (liczony niezależnie od czytnika).
          var a = math.atan2(y + 2, x - 3) * 180 / math.pi - a0;
          if (sweep > 0) {
            a = (a % 360 + 360) % 360;
            if (a > 359.999999) a = 0;
            expect(a, lessThanOrEqualTo(sweep + 1e-6));
          } else {
            a = ((-a) % 360 + 360) % 360;
            if (a > 359.999999) a = 0;
            expect(a, lessThanOrEqualTo(-sweep + 1e-6));
          }
        }
        final first = line.first, last = line.last;
        expect(first.$1, closeTo(3 + 7 * math.cos(a0 * math.pi / 180), 1e-9));
        expect(first.$2, closeTo(-2 + 7 * math.sin(a0 * math.pi / 180), 1e-9));
        expect(
          last.$1,
          closeTo(3 + 7 * math.cos((a0 + sweep) * math.pi / 180), 1e-9),
        );
        expect(
          last.$2,
          closeTo(-2 + 7 * math.sin((a0 + sweep) * math.pi / 180), 1e-9),
        );
      }
    });

    test('bulge: półokrąg, ćwiartka w obie strony, odcinek prosty', () {
      // bulge 1 = półokrąg przeciwnie do zegara od (0,0) do (10,0): środek (5,0), łuk pod osią.
      final semi = flat(
        bulgeNurbs(
          Float64List.fromList([0, 0, 0, 10, 0, 0]),
          Float64List.fromList([1, 0]),
          false,
        ),
      );
      final line = polyline(semi, 1e-4);
      for (final (x, y) in line) {
        expect(math.sqrt((x - 5) * (x - 5) + y * y), closeTo(5, 1e-9));
        expect(y, lessThanOrEqualTo(1e-9));
      }
      // Ćwiartka zgodnie z zegarem (bulge ujemny): środek po prawej stronie cięciwy.
      final b = -math.tan(math.pi / 8);
      final quarter = flat(
        bulgeNurbs(
          Float64List.fromList([0, 0, 0, 10, 10, 0]),
          Float64List.fromList([b, 0]),
          false,
        ),
      );
      for (final (x, y) in polyline(quarter, 1e-4)) {
        expect(math.sqrt((x - 10) * (x - 10) + y * y), closeTo(10, 1e-9));
      }
      // Zamknięta z jednym łukiem i odcinkami.
      final mixed = flat(
        bulgeNurbs(
          Float64List.fromList([0, 0, 0, 10, 0, 0, 10, 10, 0]),
          Float64List.fromList([0, 1, 0]),
          true,
        ),
      );
      final pts = polyline(mixed, 1e-3);
      expect(pts.first, (0.0, 0.0));
      expect(pts.last.$1, closeTo(0, 1e-12));
      expect(pts.last.$2, closeTo(0, 1e-12));
      // Łuk od (10,0) do (10,10) z bulge 1: środek (10,5), promień 5.
      final onArc = pts.where((p) => p.$1 > 10 + 1e-9);
      expect(onArc, isNotEmpty);
      for (final (x, y) in onArc) {
        expect(
          math.sqrt((x - 10) * (x - 10) + (y - 5) * (y - 5)),
          closeTo(5, 1e-9),
        );
      }
    });
  });

  test(
    'splajn z punktów dopasowania przechodzi przez nie i ma styczne z pliku',
    () {
      final fit = Float64List.fromList([
        0,
        0,
        0,
        3,
        4,
        0,
        7,
        3,
        0,
        9,
        8,
        0,
        14,
        6,
        0,
      ]);
      final c = fitNurbs(
        fit,
        startTangent: Float64List.fromList([0, 1, 0]),
        endTangent: Float64List.fromList([1, 0, 0]),
      )!;
      final n = flat(c);
      for (var i = 0; i < 5; i++) {
        final (x, y) = n.evaluate(i.toDouble());
        expect(x, closeTo(fit[i * 3], 1e-9));
        expect(y, closeTo(fit[i * 3 + 1], 1e-9));
      }
      // Styczna na początku pionowa, na końcu pozioma (drugi punkt kontrolny na kierunku).
      expect(c.points[4], closeTo(0, 1e-9));
      expect(c.points[5], greaterThan(0));
      final last = c.count - 2;
      expect(c.points[last * 4 + 1], closeTo(6, 1e-9));
      expect(c.points[last * 4], lessThan(14));
      // Ciągłość drugiej pochodnej w węzłach: różnice drugie z obu stron równe.
      for (var k = 1; k < 4; k++) {
        final i = 3 * k;
        (double, double) p(int j) => (c.points[j * 4], c.points[j * 4 + 1]);
        final h0 = math.sqrt(
          math.pow(fit[k * 3] - fit[k * 3 - 3], 2) +
              math.pow(fit[k * 3 + 1] - fit[k * 3 - 2], 2),
        );
        final h1 = math.sqrt(
          math.pow(fit[k * 3 + 3] - fit[k * 3], 2) +
              math.pow(fit[k * 3 + 4] - fit[k * 3 + 1], 2),
        );
        final left = (p(i).$1 - 2 * p(i - 1).$1 + p(i - 2).$1) / (h0 * h0);
        final right = (p(i + 2).$1 - 2 * p(i + 1).$1 + p(i).$1) / (h1 * h1);
        expect(left, closeTo(right, 1e-9));
      }
    },
  );

  test(
    'elipsa z DXF: punkty spełniają równanie elipsy, łuk w zakresie parametru',
    () async {
      // Duża oś (6, 8) długości 10, stosunek 0,4; łuk od 0,5 do 4 radianów.
      final w = DxfWriter()
        ..entity([
          (0, 'ELLIPSE'), (8, '0'), //
          (10, 5.0), (20, 5.0), (30, 0.0),
          (11, 6.0), (21, 8.0), (31, 0.0),
          (40, 0.4), (41, 0.5), (42, 4.0),
        ]);
      final drawing = await buildDrawing(w.text());
      final space = drawing.spaces.first;
      final curve = space.tiles.single.curves.single;
      final tile = space.tiles.single;
      final ox = space.originX + tile.ox, oy = space.originY + tile.oy;
      final line = polyline(curve.curve, 1e-5);
      const ux = 0.6, uy = 0.8; // kierunek dużej osi
      for (final (lx, ly) in line) {
        final x = lx + ox - 5, y = ly + oy - 5;
        final a = x * ux + y * uy, b = -x * uy + y * ux;
        expect(a * a / 100 + b * b / 16, closeTo(1, 1e-6));
        // Parametr punktu w zakresie łuku.
        var t = math.atan2(b / 4, a / 10);
        if (t < 0) t += 2 * math.pi;
        expect(t, inInclusiveRange(0.5 - 1e-6, 4 + 1e-6));
      }
    },
  );

  test('kolory ACI z publicznej tabeli', () {
    expect(aciColor(1), 0xFF0000);
    expect(aciColor(5), 0x0000FF);
    expect(aciColor(7), foregroundColor);
    expect(aciColor(10), 0xFF0000);
    expect(aciColor(11), 0xFF7F7F);
    expect(aciColor(20), 0xFF3F00);
    expect(aciColor(21), 0xFF9F7F);
    expect(aciColor(30), 0xFF7F00);
    expect(aciColor(40), 0xFFBF00);
    expect(aciColor(50), 0xFFFF00);
    expect(aciColor(130), 0x00FFFF);
    expect(aciColor(170), 0x0000FF);
    expect(aciColor(250), 0x333333);
    expect(aciColor(255), 0xFFFFFF);
  });
}
