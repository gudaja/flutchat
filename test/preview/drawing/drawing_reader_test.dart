import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_curves.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_text.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutchat/src/preview/drawing/dxf_tags.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/dxf_writer.dart';
import 'samples.dart';

/// Odcinki ciągłe przestrzeni we współrzędnych świata: (x0, y0, x1, y1, styl).
List<(double, double, double, double, int)> segments(DrawingSpace s) => [
  for (final t in s.tiles)
    for (final b in t.lines)
      for (var i = 0; i + 3 < b.segments.length; i += 4)
        (
          b.segments[i] + t.ox + s.originX,
          b.segments[i + 1] + t.oy + s.originY,
          b.segments[i + 2] + t.ox + s.originX,
          b.segments[i + 3] + t.oy + s.originY,
          b.style,
        ),
];

List<CurveItem> curves(DrawingSpace s) => [
  for (final t in s.tiles) ...t.curves,
];
List<FillItem> fills(DrawingSpace s) => [for (final t in s.tiles) ...t.fills];
List<DrawingText> texts(DrawingSpace s) => [
  for (final t in s.tiles) ...t.texts,
];
List<PathItem> paths(DrawingSpace s) => [for (final t in s.tiles) ...t.paths];

/// Punkty krzywej (świat) z tolerancją [tolerance].
List<(double, double)> curvePoints(
  DrawingSpace s,
  CurveItem c, [
  double tolerance = 1e-3,
]) {
  final tile = s.tiles.firstWhere((t) => t.curves.contains(c));
  final sink = PointsSink();
  c.curve.tessellate(sink, tolerance);
  return [
    for (final part in sink.parts)
      for (var i = 0; i + 1 < part.length; i += 2)
        (part[i] + tile.ox + s.originX, part[i + 1] + tile.oy + s.originY),
  ];
}

/// Środek ramki krzywej (świat).
(double, double) curveCenter(DrawingSpace s, CurveItem c) {
  final pts = curvePoints(s, c);
  final xs = pts.map((p) => p.$1), ys = pts.map((p) => p.$2);
  return (
    (xs.reduce(math.min) + xs.reduce(math.max)) / 2,
    (ys.reduce(math.min) + ys.reduce(math.max)) / 2,
  );
}

Future<Drawing> load(DxfWriter w, {bool binary = false}) =>
    buildDrawing(binary ? w.binary(encoding: utf8) : w.text(encoding: utf8));

void main() {
  group('tokenizer', () {
    test('wiersze CRLF, LF i CR, spacje w kodach, BOM', () {
      for (final nl in ['\r\n', '\n', '\r']) {
        final bytes = Uint8List.fromList([
          0xEF, 0xBB, 0xBF, //
          ...ascii.encode(
            '  0${nl}SECTION$nl  2${nl}HEADER$nl 10$nl 1.5e3$nl  0${nl}EOF$nl',
          ),
        ]);
        final t = DxfTokenizer(bytes);
        final got = <(int, String, double)>[];
        while (t.next()) {
          got.add((
            t.code,
            ascii.decode(bytes.sublist(t.start, t.end)),
            t.number,
          ));
        }
        expect(got.map((g) => g.$1), [0, 2, 10, 0], reason: jsonEncode(nl));
        expect(got[2].$3, 1500);
        expect(t.broken, isFalse);
        expect(looksLikeDxf(bytes), isTrue);
      }
    });

    test('liczby: wykładniki, znaki, spacje, wartości nieliczbowe', () {
      double parse(String s) => parseAsciiNumber(ascii.encode(s), 0, s.length);
      expect(parse('  -12.5  '), -12.5);
      expect(parse('+3'), 3);
      expect(parse('1E-3'), 0.001);
      expect(parse('.5'), 0.5);
      expect(parse('5.'), 5);
      expect(parse('123456789.123456789'), closeTo(123456789.123456789, 1e-6));
      expect(parse('0.1'), 0.1);
      expect(parse('4.000000000000001'), 4.000000000000001);
      expect(parse('1e400').isInfinite, isTrue);
      expect(parse('abc').isNaN, isTrue);
      expect(parse('NaN').isNaN, isTrue);
      expect(parse('').isNaN, isTrue);
    });

    test('plik urwany w środku grupy jest oznaczony', () {
      final bytes = ascii.encode('  0\nSECTION\n  2\nENTITIES\n 10');
      final t = DxfTokenizer(Uint8List.fromList(bytes));
      while (t.next()) {}
      expect(t.broken, isTrue);
    });

    test('binarny z kodami 2-bajtowymi i 1-bajtowymi (R12)', () {
      for (final version in ['AC1015', 'AC1009']) {
        final w = DxfWriter(version: version)..entity(dxfLine(1, 2, 3, 4));
        final t = DxfTokenizer(w.binary());
        expect(t.binary, isTrue);
        final codes = <int>[];
        while (t.next()) {
          codes.add(t.code);
        }
        expect(t.broken, isFalse);
        expect(codes.last, 0);
        expect(codes, contains(11));
      }
    });

    test('nie-DXF nie wygląda na DXF', () {
      expect(
        looksLikeDxf(Uint8List.fromList(utf8.encode('hello world'))),
        isFalse,
      );
      expect(
        looksLikeDxf(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])),
        isFalse,
      );
      expect(looksLikeDxf(Uint8List(0)), isFalse);
      expect(
        looksLikeDxf(
          Uint8List.fromList(ascii.encode('999\ncomment\n  0\nSECTION\n')),
        ),
        isTrue,
      );
    });
  });

  group('kodowanie tekstów', () {
    Future<String> textOf(DxfWriter w, {Encoding? encoding}) async {
      final d = await buildDrawing(w.text(encoding: encoding));
      return texts(d.spaces.first).single.plain;
    }

    test('AC1015 z ANSI_1250: polskie litery', () async {
      final w = DxfWriter(codepage: 'ANSI_1250')
        ..entity(dxfTextEntity('Zażółć gęślą jaźń', 0, 0, 1));
      final cp1250 = _Cp1250();
      expect(await textOf(w, encoding: cp1250), 'Zażółć gęślą jaźń');
    });

    test('AC1021 i nowsze: UTF-8 niezależnie od strony kodowej', () async {
      final w = DxfWriter(version: 'AC1021', codepage: 'ANSI_1250')
        ..entity(dxfTextEntity('Łódź €', 0, 0, 1));
      expect(await textOf(w, encoding: utf8), 'Łódź €');
    });

    test(r'sekwencje \U+XXXX w każdej wersji', () async {
      final w = DxfWriter(version: 'AC1009')
        ..entity(dxfTextEntity(r'Pi\U+0119kna \U+2205', 0, 0, 1));
      expect(await textOf(w), 'Piękna ∅');
    });

    test('nieobsługiwana strona kodowa jest zgłaszana', () async {
      final w = DxfWriter(codepage: 'ANSI_932')
        ..entity(dxfTextEntity('A', 0, 0, 1));
      final d = await load(w);
      expect(d.unsupportedCodepage, isTrue);
    });

    test('strony DOS i Windows z generatora', () {
      final d852 = DxfTextDecoder.forFile(
        acadVersion: 'AC1009',
        codepage: 'dos852',
      );
      expect(d852.decode(Uint8List.fromList([0xA5, 0x86, 0xA9]), 0, 3), 'ąćę');
      final d1251 = DxfTextDecoder.forFile(
        acadVersion: 'AC1015',
        codepage: 'ANSI_1251',
      );
      expect(d1251.decode(Uint8List.fromList([0xC0, 0xFF]), 0, 2), 'Ая');
    });
  });

  group('teksty', () {
    test('kody TEXT: %%c, %%d, %%p, %%u, %%nnn', () {
      final runs = parseTextValue('%%c10 %%d %%p0,1 %%uPodkreślone%%u %%065');
      expect(runs.map((r) => r.text).join(), 'Ø10 ° ±0,1 Podkreślone A');
      expect(runs.firstWhere((r) => r.text == 'Podkreślone').underline, isTrue);
    });

    test('formatowanie MTEXT', () {
      final runs = parseMText(
        r'Pierwszy\PDrugi {\C1;czerwony} \H2x;duży\H0.5x; \S1/2; \\ \{x\} %%d {\fArial|b1|i1;gruby} \~koniec',
      );
      final text = runs.map((r) => r.text).join();
      expect(text, 'Pierwszy\nDrugi czerwony duży 1/2 \\ {x} ° gruby  koniec');
      expect(runs.firstWhere((r) => r.text == 'czerwony').color, 0xFF0000);
      expect(runs.firstWhere((r) => r.text.startsWith('duży')).height, 2);
      final bold = runs.firstWhere((r) => r.text == 'gruby');
      expect(bold.bold && bold.italic, isTrue);
      // Wysokość bezwzględna względem wysokości elementu.
      expect(parseMText(r'\H5;abc', height: 2.5).single.height, 2);
    });

    test('wyrównanie TEXT: punkt drugi, wyrównany z długością', () async {
      final w = DxfWriter()
        ..entity([
          (0, 'TEXT'), (8, '0'), (10, 0.0), (20, 0.0), (30, 0.0), (40, 2.0), //
          (72, 2), (11, 50.0), (21, 10.0), (31, 0.0), (1, 'prawo'),
        ])
        ..entity([
          (0, 'TEXT'), (8, '0'), (10, 0.0), (20, 20.0), (30, 0.0), (40, 2.0), //
          (72, 3), (11, 30.0), (21, 60.0), (31, 0.0), (1, 'wyrownany'),
        ]);
      final d = await load(w);
      final s = d.spaces.first;
      final all = texts(s);
      final right = all.firstWhere((t) => t.plain == 'prawo');
      final tile = s.tiles.first;
      expect(right.matrix[4] + tile.ox + s.originX, closeTo(50, 1e-9));
      expect(right.matrix[5] + tile.oy + s.originY, closeTo(10, 1e-9));
      expect(right.hAlign, 2);
      final aligned = all.firstWhere((t) => t.plain == 'wyrownany');
      // Kierunek od punktu 1 do 2 (30, 40): długość 50 przy wysokości 2.
      expect(aligned.fitLength, closeTo(25, 1e-9));
      expect(
        math.atan2(aligned.matrix[1], aligned.matrix[0]),
        closeTo(math.atan2(40, 30), 1e-9),
      );
    });
  });

  group('elementy', () {
    test('tekstowy i binarny dają to samo, także R12', () async {
      for (final version in ['AC1009', 'AC1015', 'AC1032']) {
        final w = samplePlate(version: version);
        final a = await load(w);
        final b = await load(w, binary: true);
        expect(b.binary, isTrue);
        final sa = a.spaces.first, sb = b.spaces.first;
        expect(segments(sb).length, segments(sa).length, reason: version);
        expect(curves(sb).length, curves(sa).length);
        expect(fills(sb).length, fills(sa).length);
        expect(
          texts(sb).map((t) => t.plain).toSet(),
          texts(sa).map((t) => t.plain).toSet(),
        );
        expect(sb.bounds, sa.bounds);
        expect(a.spaces.length, b.spaces.length);
      }
    });

    test('próbka: wszystko pokazane, nic nie pominięte', () async {
      final d = await load(samplePlate());
      expect(d.skipped, isEmpty);
      expect(d.units, 4);
      final s = d.spaces.first;
      expect(s.entityCount, greaterThan(15));
      // 2 otwory, elipsa, splajny, obrys z łukami, śruby w szyku (6 okręgów).
      expect(curves(s).length, greaterThanOrEqualTo(2 + 1 + 2 + 1 + 6));
      expect(fills(s).length, greaterThanOrEqualTo(4));
      expect(paths(s), isNotEmpty, reason: 'osie: linia przerywana');
      expect(d.spaces.map((x) => x.name), ['', 'Arkusz 1']);
      final paper = d.spaces[1];
      expect(paper.viewports, hasLength(1));
      final vp = paper.viewports.single;
      expect(vp.scale, closeTo(170 / 230, 1e-12));
      expect(vp.modelX + d.spaces.first.originX, closeTo(100, 1e-9));
    });

    test('LINE, CIRCLE, ARC: położenie w świecie', () async {
      final w = DxfWriter()
        ..entity(dxfLine(1, 2, 3, 4))
        ..entity(dxfCircle(10, 10, 2))
        ..entity(dxfArc(-5, -5, 1, 0, 180));
      final s = (await load(w)).spaces.first;
      final seg = segments(s).single;
      expect([seg.$1, seg.$2, seg.$3, seg.$4].map((v) => v.roundToDouble()), [
        1,
        2,
        3,
        4,
      ]);
      final circle = curves(s).firstWhere((c) => curveCenter(s, c).$1 > 0);
      final (cx, cy) = curveCenter(s, circle);
      expect(cx, closeTo(10, 1e-6));
      expect(cy, closeTo(10, 1e-6));
      final arc = curves(s).firstWhere((c) => curveCenter(s, c).$1 < 0);
      for (final (_, y) in curvePoints(s, arc)) {
        expect(y, greaterThanOrEqualTo(-5 - 1e-9));
      }
    });

    test('OCS: wyciągnięcie (0,0,-1) odbija X, (1,0,0) kładzie okrąg na boku', () async {
      final w = DxfWriter()
        ..entity([...dxfCircle(10, 0, 1), (210, 0.0), (220, 0.0), (230, -1.0)])
        ..entity([...dxfCircle(0, 0, 3), (210, 1.0), (220, 0.0), (230, 0.0)]);
      final s = (await load(w)).spaces.first;
      final c = curves(s);
      final mirrored = c.firstWhere((x) => curveCenter(s, x).$1 < -5);
      expect(curveCenter(s, mirrored).$1, closeTo(-10, 1e-6));
      // Okrąg w płaszczyźnie YZ widziany z góry: odcinek pionowy (szerokość 0).
      final side = c.firstWhere((x) => curveCenter(s, x).$1.abs() < 1);
      final pts = curvePoints(s, side);
      final xs = pts.map((p) => p.$1);
      expect(xs.reduce(math.max) - xs.reduce(math.min), lessThan(1e-9));
      final ys = pts.map((p) => p.$2);
      expect(ys.reduce(math.max) - ys.reduce(math.min), closeTo(6, 1e-6));
    });

    test('INSERT: baza, skala, obrót, zagnieżdżenie i szyk', () async {
      final w = DxfWriter()
        ..block('KRESKA', dxfLine(0, 0, 1, 0), bx: 0, by: 0)
        ..block(
          'DWIE',
          [...dxfInsert('KRESKA', 0, 0), ...dxfInsert('KRESKA', 0, 1)],
          bx: 0,
          by: 0,
        )
        ..block('BAZA', dxfLine(5, 5, 6, 5), bx: 5, by: 5)
        ..entity(dxfInsert('KRESKA', 10, 0, scale: 2, rotation: 90))
        ..entity(dxfInsert('BAZA', 100, 100))
        ..entity(
          dxfInsert(
            'DWIE',
            50,
            50,
            columns: 3,
            rows: 2,
            columnSpacing: 10,
            rowSpacing: 20,
          ),
        );
      final s = (await load(w)).spaces.first;
      final segs = segments(s);
      expect(segs, hasLength(1 + 1 + 12));
      bool has(double x0, double y0, double x1, double y1) => segs.any(
        (g) =>
            (g.$1 - x0).abs() < 1e-6 &&
            (g.$2 - y0).abs() < 1e-6 &&
            (g.$3 - x1).abs() < 1e-6 &&
            (g.$4 - y1).abs() < 1e-6,
      );
      expect(has(10, 0, 10, 2), isTrue, reason: 'obrót 90° i skala 2');
      expect(has(100, 100, 101, 100), isTrue, reason: 'punkt bazowy bloku');
      expect(
        has(70, 71, 71, 71),
        isTrue,
        reason: 'szyk: kolumna 2, wiersz 0, druga kreska',
      );
      expect(has(50, 70, 51, 70), isTrue, reason: 'szyk: wiersz 1');
    });

    test('kolory i warstwy: JakWarstwa, JakBlok, warstwa 0 w bloku, prawdziwy kolor', () async {
      final w = DxfWriter()
        ..layer('ZIELONA', color: 3)
        ..layer('NIEBIESKA', color: 5, trueColor: 0x123456)
        ..block('B', [
          ...dxfLine(0, 0, 1, 0), // warstwa 0, JakWarstwa → warstwa wstawienia
          ...dxfLine(0, 1, 1, 1, color: 0), // JakBlok → kolor wstawienia
          ...dxfLine(0, 2, 1, 2, layer: 'ZIELONA'),
        ])
        ..entity(dxfInsert('B', 0, 0, layer: 'NIEBIESKA', color: 1))
        ..entity([...dxfLine(0, 10, 1, 10), (420, 0xABCDEF)]);
      final d = await load(w);
      final s = d.spaces.first;
      int colorAt(double y) => d
          .styles[segments(s).firstWhere((g) => (g.$2 - y).abs() < 1e-9).$5]
          .color;
      String layerAt(double y) => d
          .layers[d
              .styles[segments(s).firstWhere((g) => (g.$2 - y).abs() < 1e-9).$5]
              .layer]
          .name;
      expect(
        colorAt(0),
        0x123456,
        reason: 'warstwa 0 dziedziczy warstwę wstawienia',
      );
      expect(layerAt(0), 'NIEBIESKA');
      expect(colorAt(1), 0xFF0000, reason: 'JakBlok: kolor 1 wstawienia');
      expect(colorAt(2), 0x00FF00);
      expect(layerAt(2), 'ZIELONA');
      expect(colorAt(10), 0xABCDEF);
    });

    test(
      'warstwy wyłączone i zamrożone, zamrożona warstwa wstawienia',
      () async {
        final w = DxfWriter()
          ..layer('WYL', color: -4)
          ..layer('ZAMR', frozen: true)
          ..layer('INNA', color: 2)
          ..block('B', dxfLine(0, 0, 1, 1, layer: 'INNA'))
          ..entity(dxfLine(0, 0, 1, 0, layer: 'WYL'))
          ..entity(dxfInsert('B', 5, 5, layer: 'ZAMR'));
        final d = await load(w);
        final byName = {for (final l in d.layers) l.name: l};
        expect(byName['WYL']!.off, isTrue);
        expect(byName['WYL']!.initiallyShown, isFalse);
        expect(byName['WYL']!.color, aciColor(4));
        expect(byName['ZAMR']!.frozen, isTrue);
        final inner = segments(d.spaces.first).firstWhere((g) => g.$1 == 5);
        final style = d.styles[inner.$5];
        expect(d.layers[style.layer].name, 'INNA');
        expect(d.layers[style.host].name, 'ZAMR');
      },
    );

    test('grubość linii JakWarstwa i rodzaj linii z tabeli', () async {
      final w = DxfWriter()
        ..linetype('KRESKI', [5, -2])
        ..layer('GRUBA', lineweight: 70, linetype: 'KRESKI')
        ..entity(dxfLine(0, 0, 100, 0, layer: 'GRUBA'))
        ..entity([...dxfLine(0, 5, 100, 5), (370, 35), (6, 'CONTINUOUS')]);
      final d = await load(w);
      final s = d.spaces.first;
      final dashed = paths(s).single;
      expect(d.styles[dashed.style].weight, 70);
      expect(d.linetypes[dashed.linetype], [5, -2]);
      expect(d.styles[segments(s).single.$5].weight, 35);
    });

    test(
      'LWPOLYLINE z łukami jest krzywą, z szerokością wypełnieniem',
      () async {
        final w = DxfWriter()
          ..entity(dxfLwPolyline([(0, 0, 0), (10, 0, 1), (10, 10, 0)]))
          ..entity(dxfLwPolyline([(0, 20, 0), (10, 20, 0)], width: 2));
        final s = (await load(w)).spaces.first;
        expect(curves(s), hasLength(1));
        final fill = fills(s).single;
        final ys = [
          for (var i = 1; i < fill.points.length; i += 2)
            fill.points[i] + s.tiles.first.oy + s.originY,
        ];
        expect(ys.reduce(math.min), closeTo(19, 1e-6));
        expect(ys.reduce(math.max), closeTo(21, 1e-6));
      },
    );

    test(
      'długie łamane: kawałki ze wspólnymi końcami, kafelki do 16 tys. punktów',
      () async {
        final w = DxfWriter();
        final ring = [
          for (var i = 0; i < 2000; i++)
            (
              100 * math.cos(i * math.pi / 1000),
              100 * math.sin(i * math.pi / 1000),
              0.0,
            ),
        ];
        w.entity(dxfLwPolyline(ring, closed: true));
        for (var row = 0; row < 100; row++) {
          w.entity(
            dxfLwPolyline([
              for (var i = 0; i < 1001; i++) (i * 1.0, 300.0 + row, 0.0),
            ]),
          );
        }
        final s = (await load(w)).spaces.first;
        final segs = segments(s);
        final circle = segs.where((g) => g.$2 < 200 && g.$4 < 200).toList();
        expect(circle, hasLength(2000));
        // Każdy punkt okręgu jest końcem dokładnie dwóch odcinków (bez dziur na stykach).
        final ends = <(double, double), int>{};
        for (final g in circle) {
          for (final p in [(g.$1, g.$2), (g.$3, g.$4)]) {
            final key = (
              (p.$1 * 1e4).roundToDouble(),
              (p.$2 * 1e4).roundToDouble(),
            );
            ends[key] = (ends[key] ?? 0) + 1;
          }
        }
        expect(ends.values, everyElement(2));
        expect(segs.length - circle.length, 100 * 1000);
        for (final t in s.tiles) {
          expect(t.vertices, lessThanOrEqualTo(16384 + 512));
        }
        expect(s.tiles.length, greaterThanOrEqualTo(7));
      },
    );

    test(
      'POLYLINE R12: 2D z VERTEX, siatka polyface, splajn dopasowany',
      () async {
        final w = DxfWriter(version: 'AC1009')
          ..entity([
            (0, 'POLYLINE'),
            (8, '0'),
            (66, 1),
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (70, 1), //
            (0, 'VERTEX'), (8, '0'), (10, 0.0), (20, 0.0), (30, 0.0),
            (0, 'VERTEX'), (8, '0'), (10, 4.0), (20, 0.0), (30, 0.0),
            (0, 'VERTEX'), (8, '0'), (10, 4.0), (20, 3.0), (30, 0.0),
            (0, 'SEQEND'), (8, '0'),
          ])
          ..entity([
            (0, 'POLYLINE'),
            (8, '0'),
            (66, 1),
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (70, 64),
            (71, 3),
            (72, 1), //
            (0, 'VERTEX'),
            (8, '0'),
            (10, 10.0),
            (20, 0.0),
            (30, 0.0),
            (70, 192),
            (0, 'VERTEX'),
            (8, '0'),
            (10, 12.0),
            (20, 0.0),
            (30, 0.0),
            (70, 192),
            (0, 'VERTEX'),
            (8, '0'),
            (10, 11.0),
            (20, 2.0),
            (30, 5.0),
            (70, 192),
            (0, 'VERTEX'),
            (8, '0'),
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (70, 128),
            (71, 1),
            (72, 2),
            (73, -3),
            (0, 'SEQEND'), (8, '0'),
          ])
          ..entity([
            (0, 'POLYLINE'),
            (8, '0'),
            (66, 1),
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (70, 4), //
            (0, 'VERTEX'), (8, '0'), (10, 20.0), (20, 0.0), (30, 0.0), (70, 16),
            (0, 'VERTEX'), (8, '0'), (10, 25.0), (20, 9.0), (30, 0.0), (70, 16),
            (0, 'VERTEX'), (8, '0'), (10, 20.0), (20, 1.0), (30, 0.0), (70, 8),
            (0, 'VERTEX'), (8, '0'), (10, 22.0), (20, 3.0), (30, 0.0), (70, 8),
            (0, 'SEQEND'), (8, '0'),
          ]);
        final s = (await load(w)).spaces.first;
        final segs = segments(s);
        // Zamknięty trójkąt: 3 odcinki; ściana z krawędzią 3→1 niewidoczną: 2; dopasowany: 1.
        expect(segs.where((g) => g.$1 < 5 && g.$3 < 5), hasLength(3));
        expect(segs.where((g) => g.$1 >= 10 && g.$1 < 15), hasLength(2));
        final fitted = segs.where((g) => g.$1 >= 19).toList();
        expect(fitted, hasLength(1));
        expect(
          fitted.single.$4,
          closeTo(3, 1e-6),
          reason: 'bez wierzchołków ramki',
        );
      },
    );

    test(
      'INSERT z atrybutami (widoczny i ukryty), ATTDEF w bloku pominięty',
      () async {
        final w = DxfWriter()
          ..block('TABLICZKA', [
            ...dxfLine(0, 0, 10, 0),
            (0, 'ATTDEF'),
            (8, '0'),
            (10, 0.0),
            (20, 1.0),
            (30, 0.0),
            (40, 1.0),
            (1, ''),
            (3, 'Nr'),
            (2, 'NUMER'),
            (70, 0),
          ])
          ..entity([
            ...dxfInsert('TABLICZKA', 0, 0),
            (66, 1),
            (0, 'ATTRIB'),
            (8, '0'),
            (10, 0.0),
            (20, 1.0),
            (30, 0.0),
            (40, 1.0),
            (1, 'A-12'),
            (2, 'NUMER'),
            (70, 0),
            (0, 'ATTRIB'),
            (8, '0'),
            (10, 0.0),
            (20, 3.0),
            (30, 0.0),
            (40, 1.0),
            (1, 'tajne'),
            (2, 'UKRYTY'),
            (70, 1),
            (0, 'SEQEND'),
            (8, '0'),
          ]);
        final s = (await load(w)).spaces.first;
        expect(texts(s).map((t) => t.plain), ['A-12']);
      },
    );

    test(
      'ATTRIB wieloliniowy (AutoCAD 2018): treść z osadzonego MTEXT',
      () async {
        // Kod 1 przed 101 to pierwszy wiersz; całość jest w obiekcie po „Embedded Object”.
        // Wcześniej rysownik pokazywał tylko pierwszy wiersz.
        final w = DxfWriter(version: 'AC1032')
          ..block('T', dxfLine(0, 0, 10, 0), flags: 2)
          ..entity([
            ...dxfInsert('T', 0, 0),
            (66, 1),
            (0, 'ATTRIB'), (8, '0'), (10, 0.0), (20, 5.0), (30, 0.0), //
            (40, 1.0), (1, 'pierwszy'), (2, 'OPIS'), (70, 0),
            (101, 'Embedded Object'),
            (10, 0.0), (20, 5.0), (30, 0.0), (40, 1.0), (41, 20.0), (71, 1),
            (1, r'pierwszy\Pdrugi'),
            (0, 'SEQEND'), (8, '0'),
          ]);
        final s = (await load(w)).spaces.first;
        expect(texts(s).map((t) => t.plain), ['pierwszy\ndrugi']);
      },
    );

    test(
      'HATCH pełny z otworem: dwa pierścienie; wzór w obszarze, nie w otworze',
      () async {
        List<(int, Object)> hatch({required bool solid}) => [
          (0, 'HATCH'), (8, '0'), (10, 0.0), (20, 0.0), (30, 0.0), //
          (2, solid ? 'SOLID' : 'USER'), (70, solid ? 1 : 0), (71, 0), (91, 2),
          (92, 3), (72, 0), (73, 1), (93, 4),
          (10, 0.0),
          (20, 0.0),
          (10, 10.0),
          (20, 0.0),
          (10, 10.0),
          (20, 10.0),
          (10, 0.0),
          (20, 10.0),
          (97, 0),
          (92, 1), (93, 4),
          (72, 1), (10, 3.0), (20, 3.0), (11, 7.0), (21, 3.0),
          (72, 1), (10, 7.0), (20, 3.0), (11, 7.0), (21, 7.0),
          (72, 1), (10, 7.0), (20, 7.0), (11, 3.0), (21, 7.0),
          (72, 1), (10, 3.0), (20, 7.0), (11, 3.0), (21, 3.0),
          (97, 0),
          (75, 0), (76, 1),
          if (!solid) ...[
            (52, 0.0),
            (41, 1.0),
            (77, 0),
            (78, 1),
            (53, 0.0),
            (43, 0.0),
            (44, 0.5),
            (45, 0.0),
            (46, 1.0),
            (79, 2),
            (49, 1.0),
            (49, -0.5),
          ],
          (98, 0),
        ];
        final solid = (await load(DxfWriter()..entity(hatch(solid: true))))
            .spaces
            .first;
        final fill = fills(solid).single;
        expect(fill.rings, [4, 4]);
        final patterned = (await load(DxfWriter()..entity(hatch(solid: false))))
            .spaces
            .first;
        final segs = segments(patterned);
        expect(segs, isNotEmpty);
        for (final g in segs) {
          expect(g.$2, closeTo(g.$4, 1e-9), reason: 'linie poziome');
          for (final x in [g.$1, g.$3]) {
            expect(x, inInclusiveRange(-1e-9, 10 + 1e-9));
          }
          final y = g.$2;
          // Nic w otworze (3..7 × 3..7).
          if (y > 3 && y < 7) {
            final mid = (g.$1 + g.$3) / 2;
            expect(
              mid < 3 + 1e-9 || mid > 7 - 1e-9,
              isTrue,
              reason: 'odcinek $g w otworze',
            );
          }
          // Kreska ma najwyżej 1 (wzór 1, -0.5).
          expect((g.$3 - g.$1).abs(), lessThanOrEqualTo(1 + 1e-9));
        }
        // Linie co 1 od y = 0,5.
        expect(segs.map((g) => g.$2).toSet(), {
          0.5,
          1.5,
          2.5,
          3.5,
          4.5,
          5.5,
          6.5,
          7.5,
          8.5,
          9.5,
        });
      },
    );

    test(
      'HATCH: gradient jako wypełnienie, zbyt gęsty wzór jako obrys',
      () async {
        final w = DxfWriter()
          ..entity([
            (0, 'HATCH'), (8, '0'), (2, 'SOLID'), (70, 1), (91, 1), //
            (92, 2),
            (72, 0),
            (73, 1),
            (93, 3),
            (10, 0.0),
            (20, 0.0),
            (10, 1.0),
            (20, 0.0),
            (10, 0.0),
            (20, 1.0),
            (97, 0),
            (75, 0), (76, 1), (98, 0), (450, 1), (451, 0), (452, 0), (453, 2),
          ])
          ..entity([
            (0, 'HATCH'), (8, '0'), (2, 'GESTY'), (70, 0), (91, 1), //
            (92, 2), (72, 0), (73, 1), (93, 4),
            (10, 0.0),
            (20, 0.0),
            (10, 1000.0),
            (20, 0.0),
            (10, 1000.0),
            (20, 1000.0),
            (10, 0.0),
            (20, 1000.0),
            (97, 0),
            (75, 0), (76, 1), (52, 0.0), (41, 1.0), (77, 0), (78, 1),
            (53, 0.0), (43, 0.0), (44, 0.0), (45, 0.0), (46, 0.001), (79, 0),
          ]);
        final d = await load(w);
        expect(d.approximated[DrawingApprox.gradient], 1);
        expect(d.approximated[DrawingApprox.patternOutline], 1);
        expect(fills(d.spaces.first), hasLength(1));
      },
    );

    test(
      'SOLID w kolejności 1-2-4-3, 3DFACE bez niewidocznych krawędzi',
      () async {
        final w = DxfWriter()
          ..entity([
            (0, 'SOLID'), (8, '0'), //
            (10, 0.0), (20, 0.0), (30, 0.0), (11, 4.0), (21, 0.0), (31, 0.0),
            (12, 0.0), (22, 2.0), (32, 0.0), (13, 4.0), (23, 2.0), (33, 0.0),
          ])
          ..entity([
            (0, '3DFACE'), (8, '0'), (70, 2), //
            (10, 10.0), (20, 0.0), (30, 0.0), (11, 14.0), (21, 0.0), (31, 0.0),
            (12, 14.0), (22, 3.0), (32, 1.0), (13, 10.0), (23, 3.0), (33, 0.0),
          ]);
        final s = (await load(w)).spaces.first;
        final fill = fills(s).single;
        final t = s.tiles.first;
        final pts = [
          for (var i = 0; i < 8; i += 2)
            (
              (fill.points[i] + t.ox + s.originX).roundToDouble(),
              (fill.points[i + 1] + t.oy + s.originY).roundToDouble(),
            ),
        ];
        expect(pts, [(0.0, 0.0), (4.0, 0.0), (4.0, 2.0), (0.0, 2.0)]);
        expect(
          segments(s),
          hasLength(3),
          reason: 'krawędź 2 (od punktu 2 do 3) niewidoczna',
        );
      },
    );

    test('DIMENSION z bloku, brak bloku liczony, LEADER ze strzałką', () async {
      final w = DxfWriter()
        ..block('*D7', dxfLine(0, 0, 50, 0))
        ..entity([
          (0, 'DIMENSION'),
          (8, '0'),
          (2, '*D7'),
          (10, 0.0),
          (20, 0.0),
          (30, 0.0),
        ])
        ..entity([
          (0, 'DIMENSION'),
          (8, '0'),
          (2, '*D8'),
          (10, 0.0),
          (20, 0.0),
          (30, 0.0),
        ])
        ..entity([
          (0, 'LEADER'), (8, '0'), (71, 1), (76, 2), //
          (10, 0.0), (20, 10.0), (30, 0.0), (10, 10.0), (20, 10.0), (30, 0.0),
        ]);
      final d = await load(w);
      expect(d.skipped, {'DIMENSION': 1});
      final s = d.spaces.first;
      expect(segments(s), hasLength(2));
      expect(fills(s), hasLength(1), reason: 'strzałka');
    });

    test('nieobsługiwane typy są policzone', () async {
      final w = DxfWriter()
        ..entity([(0, 'IMAGE'), (8, '0')])
        ..entity([(0, 'IMAGE'), (8, '0')])
        ..entity([(0, '3DSOLID'), (8, '0'), (1, 'acis')])
        ..entity(dxfLine(0, 0, 1, 1));
      final d = await load(w);
      expect(d.skipped, {'IMAGE': 2, '3DSOLID': 1});
      expect(d.skippedCount, 3);
    });

    test('XLINE i RAY przycięte do rysunku', () async {
      final w = DxfWriter()
        ..entity(dxfLine(0, 0, 100, 100))
        ..entity([
          (0, 'XLINE'),
          (8, '0'),
          (10, 50.0),
          (20, 50.0),
          (30, 0.0),
          (11, 1.0),
          (21, 0.0),
          (31, 0.0),
        ])
        ..entity([
          (0, 'RAY'),
          (8, '0'),
          (10, 50.0),
          (20, 20.0),
          (30, 0.0),
          (11, 0.0),
          (21, 1.0),
          (31, 0.0),
        ]);
      final s = (await load(w)).spaces.first;
      final segs = segments(s);
      expect(segs, hasLength(3));
      final horizontal = segs.firstWhere((g) => g.$2 == 50 && g.$4 == 50);
      expect(math.min(horizontal.$1, horizontal.$3), lessThan(0));
      expect(math.max(horizontal.$1, horizontal.$3), greaterThan(100));
      final ray = segs.firstWhere((g) => g.$1 == 50 && g.$3 == 50);
      expect(math.min(ray.$2, ray.$4), closeTo(20, 1e-9));
    });

    test('układy z bloków *Paper_Space0 i nazwy z obiektów LAYOUT', () async {
      final w = DxfWriter(version: 'AC1021')
        ..entity(dxfLine(0, 0, 1, 1))
        ..block('*Paper_Space0', dxfLine(0, 0, 297, 210))
        ..object([
          (0, 'LAYOUT'),
          (5, 'A1'),
          (100, 'AcDbPlotSettings'),
          (1, 'Ustawienia'),
          (72, 1), //
          (100, 'AcDbLayout'), (1, 'Rzut z góry'), (71, 2), (330, 'B1'),
        ]);
      // Rekord bloku *Paper_Space0 z uchwytem B1.
      final text = utf8
          .decode(w.text(encoding: utf8))
          .replaceFirst(
            '  2\r\n*Paper_Space0\r\n',
            '  2\r\n*Paper_Space0\r\n330\r\nB1\r\n',
          );
      final d = await buildDrawing(Uint8List.fromList(utf8.encode(text)));
      expect(d.spaces.map((s) => s.name), ['', 'Rzut z góry']);
      expect(d.spaces[1].paperUnits, 1);
    });

    test(
      'aktywny arkusz bez kodu 410: nazwa z obiektu LAYOUT po ENTITIES',
      () async {
        // AutoCAD nie zapisuje kodu 410 w elementach aktywnego arkusza, a obiekty LAYOUT są
        // w sekcji OBJECTS dopiero po ENTITIES (tak w próbkach ACadSharp). Wcześniej arkusz
        // dostawał pustą nazwę i jednostki nieznane.
        final w = DxfWriter(version: 'AC1018')
          ..table([
            (0, 'TABLE'), (2, 'BLOCK_RECORD'), //
            (0, 'BLOCK_RECORD'), (5, 'B2'), (2, '*Paper_Space'), (340, 'A2'),
            (0, 'ENDTAB'),
          ])
          ..block('*Paper_Space', [], owner: 'B2')
          ..entity(dxfLine(0, 0, 1, 1))
          ..entity([
            (0, 'LINE'), (8, '0'), (67, 1), //
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (11, 297.0),
            (21, 210.0),
            (31, 0.0),
          ])
          ..object([
            (0, 'LAYOUT'),
            (5, 'A2'),
            (100, 'AcDbPlotSettings'),
            (1, ''),
            (72, 1), //
            (100, 'AcDbLayout'), (1, 'Plan'), (71, 1), (330, 'B2'),
          ]);
        final d = await load(w);
        expect(d.spaces.map((s) => s.name), ['', 'Plan']);
        expect(d.spaces[1].paperUnits, 1);
        expect(d.spaces[1].entityCount, 1);
      },
    );

    test(r'jednostki $INSUNITS i ich brak', () async {
      expect(
        (await load(DxfWriter(units: 6)..entity(dxfLine(0, 0, 1, 1)))).units,
        6,
      );
      expect(
        (await load(DxfWriter()..entity(dxfLine(0, 0, 1, 1)))).units,
        isNull,
      );
      expect(insUnitsSymbol(6), 'm');
      expect(insUnitsSymbol(0), isNull);
    });
  });

  group('duże współrzędne', () {
    test('geodezja: liczby 32-bitowe małe, położenie dokładne', () async {
      // Układ 2000: około 5,5 mln i 7,5 mln metrów, szczegóły milimetrowe.
      const x0 = 7512345.123, y0 = 5543210.987;
      final w = DxfWriter(units: 6);
      for (var i = 0; i < 100; i++) {
        w.entity(dxfLine(x0 + i * 0.001, y0, x0 + i * 0.001, y0 + 0.0005));
      }
      final s = (await load(w)).spaces.first;
      for (final t in s.tiles) {
        for (final b in t.lines) {
          for (final v in b.segments) {
            expect(
              v.abs(),
              lessThan(1),
              reason: 'współrzędna 32-bitowa względem kafelka',
            );
          }
        }
      }
      final segs = segments(s)..sort((a, b) => a.$1.compareTo(b.$1));
      for (var i = 0; i < 100; i++) {
        expect(segs[i].$1, closeTo(x0 + i * 0.001, 1e-7));
        expect(segs[i].$4 - segs[i].$2, closeTo(0.0005, 1e-7));
      }
    });
  });

  test('czytnik bez sekcji: błąd formatu', () async {
    await expectLater(
      buildDrawing(Uint8List.fromList(ascii.encode('  0\nLINE\n  8\n0\n'))),
      throwsA(isA<DxfFormatError>()),
    );
  });
}

/// Windows-1250 tylko dla polskich liter z testu (reszta ASCII).
final class _Cp1250 extends Encoding {
  static const _map = {
    'ą': 0xB9,
    'ć': 0xE6,
    'ę': 0xEA,
    'ł': 0xB3,
    'ń': 0xF1,
    'ó': 0xF3,
    'ś': 0x9C,
    'ź': 0x9F,
    'ż': 0xBF, //
    'Ą': 0xA5,
    'Ć': 0xC6,
    'Ę': 0xCA,
    'Ł': 0xA3,
    'Ń': 0xD1,
    'Ó': 0xD3,
    'Ś': 0x8C,
    'Ź': 0x8F,
    'Ż': 0xAF,
  };

  @override
  Converter<List<int>, String> get decoder => throw UnimplementedError();

  @override
  Converter<String, List<int>> get encoder => const _Cp1250Encoder(_map);

  @override
  String get name => 'windows-1250';
}

final class _Cp1250Encoder extends Converter<String, List<int>> {
  const _Cp1250Encoder(this.map);
  final Map<String, int> map;

  @override
  List<int> convert(String input) => [
    for (final ch in input.split('')) map[ch] ?? ch.codeUnitAt(0),
  ];
}
