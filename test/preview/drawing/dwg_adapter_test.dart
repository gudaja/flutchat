import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cad_drawing_reader/cad_drawing_reader.dart';
import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/dwg_adapter.dart';
import 'package:flutchat/src/preview/drawing/dxf_entities.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/dwg_writer.dart';
import '../../helpers/dxf_writer.dart';
import 'drawing_compare.dart';

// Rysunki DWG składane w kodzie (konstruktory modelu biblioteki) i ich odpowiedniki DXF
// z [DxfWriter]: oba idą przez ten sam rysownik, a wynik ma być taki sam. Tak sprawdzamy
// zamianę jednostek kątów, OCS, kolorów i reszty bez dużych plików.

const _model = 0x1F, _paper = 0x1E;

DwgEntityProperties _p(
  int handle, {
  String layer = '0',
  DwgColor color = DwgColor.byLayer,
  String? linetype,
}) => DwgEntityProperties(
  handle: handle,
  layer: layer,
  color: color,
  linetype: linetype,
);

DwgDrawing _dwg(
  List<DwgEntity> model, {
  List<DwgBlock> blocks = const [],
  List<DwgEntity>? paper,
  List<DwgLayer> layers = const [],
  Map<String, int> unsupported = const {},
  Map<String, int> damaged = const {},
  List<String> warnings = const [],
  DwgHeader header = const DwgHeader(insUnits: 4),
  List<DwgDimensionStyle> dimensionStyles = const [],
}) {
  final modelSpace = DwgBlock(
    handle: _model,
    name: '*Model_Space',
    entities: model,
    layoutHandle: 0x22,
  );
  final paperSpace = paper == null
      ? null
      : DwgBlock(
          handle: _paper,
          name: '*Paper_Space',
          entities: paper,
          layoutHandle: 0x23,
        );
  return DwgDrawing(
    version: 'AC1032',
    maintenanceVersion: 0,
    codepage: 'ANSI_1252',
    header: header,
    layers: [
      const DwgLayer(handle: 0x10, name: '0'),
      ...layers,
    ],
    linetypes: const [],
    textStyles: const [],
    dimensionStyles: dimensionStyles,
    blocks: [modelSpace, ?paperSpace, ...blocks],
    layouts: [
      const DwgLayout(
        handle: 0x22,
        name: 'Model',
        tabOrder: 0,
        blockHandle: _model,
      ),
      if (paperSpace != null)
        const DwgLayout(
          handle: 0x23,
          name: 'Arkusz1',
          tabOrder: 1,
          blockHandle: _paper,
        ),
    ],
    modelSpace: modelSpace,
    paperSpace: paperSpace,
    thumbnail: null,
    report: DwgReadReport(
      unsupportedEntities: unsupported,
      damagedObjects: damaged,
      warnings: warnings,
      objectsInMap: 0,
      objectsRead: 0,
    ),
  );
}

DxfWriter _dxf() => DxfWriter(version: 'AC1032', units: 4)..layer('0');

Future<Drawing> _fromDxf(DxfWriter w) => buildDrawing(w.text());

void _same(Drawing a, Drawing b) {
  final c = compareDrawings(a, b);
  expect(c.identical, isTrue, reason: c.report());
  expect(a.skipped, b.skipped);
}

double _rad(double degrees) => degrees * math.pi / 180;

void main() {
  group('DWG jak DXF', () {
    test('łuk: kąty w radianach, OCS z wyciągnięciem w dół', () async {
      final dwg = await drawingFromDwg(
        _dwg([
          DwgArc(
            _p(1),
            center: const Vec3(10, 5, 0),
            radius: 4,
            startAngle: _rad(30),
            endAngle: _rad(200),
            extrusion: const Vec3(0, 0, -1),
          ),
          DwgCircle(_p(2), center: const Vec3(-3, 2, 0), radius: 1.5),
          DwgEllipse(
            _p(3),
            center: const Vec3(20, 0, 0),
            majorAxis: const Vec3(6, 2, 0),
            ratio: 0.4,
            startParameter: 0.5,
            endParameter: 4,
          ),
        ]),
      );
      final dxf = await _fromDxf(
        _dxf()..entity([
          ...dxfArc(10, 5, 4, 30, 200),
          (210, 0.0), (220, 0.0), (230, -1.0), //
          ...dxfCircle(-3, 2, 1.5),
          (0, 'ELLIPSE'), (8, '0'), (10, 20.0), (20, 0.0), (30, 0.0),
          (11, 6.0), (21, 2.0), (31, 0.0), (40, 0.4), (41, 0.5), (42, 4.0),
        ]),
      );
      expect(dwg.dwg, isTrue);
      expect(dwg.spaces.single.entityCount, 3);
      _same(dwg, dxf);
    });

    test('polilinie: wybrzuszenia, szerokości wierzchołków i stała', () async {
      final dwg = await drawingFromDwg(
        _dwg([
          DwgLwPolyline(
            _p(1),
            vertices: const [
              DwgPolylineVertex(0, 0, bulge: 0.5, startWidth: 1, endWidth: 2),
              DwgPolylineVertex(10, 0, startWidth: 2, endWidth: 0.5),
              DwgPolylineVertex(10, 10, bulge: -1),
            ],
            closed: true,
          ),
          DwgLwPolyline(
            _p(2),
            vertices: const [
              DwgPolylineVertex(0, 20),
              DwgPolylineVertex(15, 25),
            ],
            closed: false,
            constantWidth: 0.75,
            elevation: 3,
          ),
        ]),
      );
      final dxf = await _fromDxf(
        _dxf()..entity([
          (0, 'LWPOLYLINE'), (8, '0'), (90, 3), (70, 1), //
          (10, 0.0), (20, 0.0), (40, 1.0), (41, 2.0), (42, 0.5),
          (10, 10.0), (20, 0.0), (40, 2.0), (41, 0.5),
          (10, 10.0), (20, 10.0), (42, -1.0),
          (0, 'LWPOLYLINE'), (8, '0'), (90, 2), (70, 0), (38, 3.0), (43, 0.75),
          (10, 0.0), (20, 20.0),
          (10, 15.0), (20, 25.0),
        ]),
      );
      _same(dwg, dxf);
    });

    test(
      'kolory: ACI, prawdziwy kolor, JakWarstwa i JakBlok w bloku',
      () async {
        final dwg = await drawingFromDwg(
          _dwg(
            [
              DwgLine(
                _p(1, color: const DwgColor(1)),
                start: Vec3.zero,
                end: const Vec3(10, 0),
              ),
              DwgLine(
                _p(2, color: const DwgColor(256, rgb: 0x336699)),
                start: const Vec3(0, 1),
                end: const Vec3(10, 1),
              ),
              DwgLine(
                _p(3, layer: 'OSIE'),
                start: const Vec3(0, 2),
                end: const Vec3(10, 2),
              ),
              DwgInsert(
                _p(4, color: const DwgColor(3)),
                blockName: 'B',
                insertion: const Vec3(0, 5),
              ),
            ],
            layers: const [
              DwgLayer(handle: 0x11, name: 'OSIE', color: DwgColor(5)),
            ],
            blocks: [
              DwgBlock(
                handle: 0x40,
                name: 'B',
                entities: [
                  DwgLine(
                    _p(0x41, color: DwgColor.byBlock),
                    start: Vec3.zero,
                    end: const Vec3(4, 0),
                  ),
                ],
              ),
            ],
          ),
        );
        final dxf = await _fromDxf(
          _dxf()
            ..layer('OSIE', color: 5)
            ..block('B', dxfLine(0, 0, 4, 0, color: 0))
            ..entity([
              ...dxfLine(0, 0, 10, 0, color: 1),
              (0, 'LINE'), (8, '0'), (420, 0x336699), //
              (10, 0.0), (20, 1.0), (30, 0.0), (11, 10.0), (21, 1.0), (31, 0.0),
              ...dxfLine(0, 2, 10, 2, layer: 'OSIE'),
              ...dxfInsert('B', 0, 5, color: 3),
            ]),
        );
        _same(dwg, dxf);
      },
    );

    test('tekst i wstawienie: obrót i pochylenie w radianach', () async {
      final dwg = await drawingFromDwg(
        _dwg(
          [
            DwgText(
              _p(1),
              value: 'Zażółć',
              insertion: const Vec3(1, 2),
              height: 2.5,
              rotation: _rad(90),
              oblique: _rad(15),
              widthFactor: 0.8,
            ),
            DwgInsert(
              _p(2),
              blockName: 'K',
              insertion: const Vec3(20, 0),
              scale: const Vec3(2, 2, 1),
              rotation: _rad(45),
            ),
          ],
          blocks: [
            DwgBlock(
              handle: 0x40,
              name: 'K',
              entities: [
                DwgLine(_p(0x41), start: Vec3.zero, end: const Vec3(3, 0)),
              ],
            ),
          ],
        ),
      );
      final dxf = await _fromDxf(
        _dxf()
          ..block('K', dxfLine(0, 0, 3, 0))
          ..entity([
            ...dxfTextEntity('Zażółć', 1, 2, 2.5),
            (50, 90.0), (51, 15.0), (41, 0.8), //
            (0, 'INSERT'), (8, '0'), (2, 'K'),
            (10, 20.0), (20, 0.0), (30, 0.0),
            (41, 2.0), (42, 2.0), (43, 1.0), (50, 45.0),
          ]),
      );
      _same(dwg, dxf);
    });

    test('kreskowanie: pętla z łukiem, kąt wzoru w radianach', () async {
      final dwg = await drawingFromDwg(
        _dwg([
          DwgHatch(
            _p(1),
            patternName: 'ANSI31',
            solid: false,
            loops: [
              DwgHatchEdgeLoop(1, [
                const DwgHatchLineEdge(Vec2(0, 0), Vec2(20, 0)),
                DwgHatchArcEdge(
                  const Vec2(20, 10),
                  10,
                  _rad(-90),
                  _rad(90),
                  true,
                ),
                const DwgHatchLineEdge(Vec2(20, 20), Vec2(0, 20)),
                const DwgHatchLineEdge(Vec2(0, 20), Vec2(0, 0)),
              ]),
            ],
            patternLines: [
              DwgHatchPatternLine(
                angle: _rad(45),
                base: const Vec2(0, 0),
                offset: const Vec2(-2.245, 2.245),
                dashes: const [],
              ),
            ],
          ),
        ]),
      );
      final dxf = await _fromDxf(
        _dxf()..entity([
          (0, 'HATCH'), (8, '0'), //
          (10, 0.0), (20, 0.0), (30, 0.0),
          (210, 0.0), (220, 0.0), (230, 1.0),
          (2, 'ANSI31'), (70, 0), (71, 0), (91, 1),
          (92, 1), (93, 4),
          (72, 1), (10, 0.0), (20, 0.0), (11, 20.0), (21, 0.0),
          (72, 2), (10, 20.0), (20, 10.0), (40, 10.0), (50, -90.0),
          (51, 90.0), (73, 1),
          (72, 1), (10, 20.0), (20, 20.0), (11, 0.0), (21, 20.0),
          (72, 1), (10, 0.0), (20, 20.0), (11, 0.0), (21, 0.0),
          (97, 0),
          (75, 0), (76, 1), (52, 45.0), (41, 1.0), (77, 0), (78, 1),
          (53, 45.0), (43, 0.0), (44, 0.0), (45, -2.245), (46, 2.245),
          (79, 0),
          (98, 0),
        ]),
      );
      expect(primitives(dwg, dwg.spaces.single), isNotEmpty);
      _same(dwg, dxf);
    });

    test('wymiar z bloku anonimowego, atrybut wieloliniowy', () async {
      DwgMText mtext(int h, String value) => DwgMText(
        _p(h),
        value: value,
        insertion: const Vec3(0, 30),
        height: 2,
        rectangleWidth: 40,
      );
      final dwg = await drawingFromDwg(
        _dwg(
          [
            DwgDimension(
              _p(1),
              kind: DwgDimensionKind.linear,
              blockName: '*D1',
              definitionPoint: const Vec3(10, 0),
              textMidpoint: const Vec3(5, 2),
            ),
            DwgInsert(
              _p(2),
              blockName: 'TAB',
              insertion: const Vec3(50, 0),
              attributes: [
                DwgAttribute(
                  _p(3),
                  tag: 'OPIS',
                  value: 'pierwszy wiersz',
                  insertion: const Vec3(0, 30),
                  height: 2,
                  multiline: mtext(4, r'pierwszy\Pdrugi wiersz'),
                ),
              ],
            ),
          ],
          blocks: [
            DwgBlock(
              handle: 0x40,
              name: '*D1',
              anonymous: true,
              entities: [
                DwgLine(_p(0x41), start: Vec3.zero, end: const Vec3(10, 0)),
              ],
            ),
            DwgBlock(
              handle: 0x50,
              name: 'TAB',
              hasAttributes: true,
              entities: [
                DwgLine(_p(0x51), start: Vec3.zero, end: const Vec3(40, 0)),
              ],
            ),
          ],
        ),
      );
      final dxf = await _fromDxf(
        _dxf()
          ..block('*D1', dxfLine(0, 0, 10, 0), flags: 1)
          ..block('TAB', dxfLine(0, 0, 40, 0), flags: 2)
          ..entity([
            (0, 'DIMENSION'), (8, '0'), (2, '*D1'), //
            (10, 10.0), (20, 0.0), (30, 0.0), (11, 5.0), (21, 2.0), (31, 0.0),
            (70, 32),
            ...dxfInsert('TAB', 50, 0),
            (66, 1),
            (0, 'ATTRIB'), (8, '0'), (10, 0.0), (20, 30.0), (30, 0.0),
            (40, 2.0), (1, 'pierwszy wiersz'), (2, 'OPIS'), (70, 0),
            (101, 'Embedded Object'),
            (10, 0.0), (20, 30.0), (30, 0.0), (40, 2.0), (41, 40.0), (71, 1),
            (1, r'pierwszy\Pdrugi wiersz'),
            (0, 'SEQEND'), (8, '0'),
          ]),
      );
      final texts = [
        for (final p in primitives(dwg, dwg.spaces.single))
          if (p.kind == PrimitiveKind.text) p.label,
      ];
      expect(texts.join(), contains('drugi wiersz'));
      _same(dwg, dxf);
    });

    test('rzutnie arkusza: numer po kolei, wyłączona pominięta', () async {
      DwgViewport viewport(int h, Vec3 center, {int status = 0}) => DwgViewport(
        _p(h),
        center: center,
        width: 40,
        height: 30,
        viewCenter: const Vec2(5, 5),
        viewHeight: 15,
        status: status,
      );
      final dwg = await drawingFromDwg(
        _dwg(
          [DwgLine(_p(1), start: Vec3.zero, end: const Vec3(10, 10))],
          paper: [
            // Pierwsza rzutnia to sam arkusz.
            viewport(0x60, const Vec3(100, 80), status: 0x8000),
            viewport(0x61, const Vec3(30, 20), status: 0x8000),
            viewport(0x62, const Vec3(80, 20), status: 0x20000),
            DwgLine(_p(0x63), start: Vec3.zero, end: const Vec3(200, 0)),
          ],
        ),
      );
      final dxf = await _fromDxf(
        _dxf()
          ..entity([
            ...dxfLine(0, 0, 10, 10),
            for (final (id, x, y, status) in [
              (1, 100.0, 80.0, 1),
              (2, 30.0, 20.0, 1),
              (3, 80.0, 20.0, 0),
            ]) ...[
              (0, 'VIEWPORT'), (8, '0'), (67, 1), (410, 'Arkusz1'), //
              (10, x), (20, y), (30, 0.0), (40, 40.0), (41, 30.0),
              (68, status), (69, id),
              (12, 5.0), (22, 5.0), (45, 15.0),
            ],
            (0, 'LINE'),
            (8, '0'),
            (67, 1),
            (410, 'Arkusz1'),
            (10, 0.0),
            (20, 0.0),
            (30, 0.0),
            (11, 200.0),
            (21, 0.0),
            (31, 0.0),
          ])
          ..object([
            (0, 'LAYOUT'),
            (5, '23'),
            (100, 'AcDbLayout'),
            (1, 'Arkusz1'),
            (71, 1),
            (330, '1E'),
          ]),
      );
      final sheet = dwg.spaces.singleWhere((s) => !s.model);
      expect(sheet.name, 'Arkusz1');
      expect(sheet.viewports, hasLength(1));
      _same(dwg, dxf);
    });

    test(
      'rysunek z pliku: dynamiczny blok AutoCAD 2018 jak jego DXF',
      () async {
        // Pochodzenie plików: test/fixtures/dwg/README.md.
        final dwg = await buildDwgDrawing(
          File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dwg')
              .readAsBytesSync(),
        );
        final dxf = await buildDrawing(
          File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dxf')
              .readAsBytesSync(),
        );
        expect(dwg.version, 'AC1032');
        expect(dwg.truncated, isFalse);
        expect(dwg.spaces.first.entityCount, greaterThan(0));
        _same(dwg, dxf);
      },
    );
  });

  group('zamiana', () {
    Future<List<DxfEntity>> convert(DwgDrawing dwg) async {
      final out = <DxfEntity>[];
      await DwgAdapter(dwg).convert(out.add);
      return out;
    }

    test('splajn z punktów dopasowania i stycznych jak AutoCAD', () async {
      // Styczne w DWG to pochodne względem długości cięciw sprowadzonej do [0, 1]: z dwóch
      // punktów AutoCAD zapisuje w DXF punkty kontrolne P0 + T0/3 i P1 − T1/3.
      final out = await convert(
        _dwg([
          DwgSpline(
            _p(1),
            degree: 3,
            flags: 8 | 4,
            knots: const [],
            controlPoints: const [],
            weights: const [],
            fitPoints: const [Vec3.zero, Vec3(9, 3)],
            startTangent: const Vec3(0, 6, 0),
            endTangent: const Vec3(6, 0, 0),
          ),
        ]),
      );
      final spline = out.single as DxfSpline;
      expect(spline.degree, 3);
      expect(spline.flags & 4, 0, reason: 'bez wag');
      expect(spline.fit, isEmpty);
      final expected = [0, 0, 0, 0, 2, 0, 7, 3, 0, 9, 3, 0];
      expect(spline.control, hasLength(expected.length));
      for (var i = 0; i < expected.length; i++) {
        expect(spline.control[i], closeTo(expected[i], 1e-9), reason: '$i');
      }
    });

    group('LEADER', () {
      const styles = [
        DwgDimensionStyle(handle: 0x40, name: 'ISO-25', arrowSize: 2.5),
        DwgDimensionStyle(handle: 0x41, name: 'Duzy', scale: 2, arrowSize: 3),
        DwgDimensionStyle(handle: 0x42, name: 'Opisowy', scale: 0),
      ];
      DwgLeader leader(
        List<Vec3> vertices,
        String style, {
        bool spline = false,
      }) => DwgLeader(
        _p(0x512),
        vertices: vertices,
        annotationType: 0,
        styleName: style,
        spline: spline,
      );
      DxfWriter dxf(String style, List<List<double>> points) => _dxf()
        ..dimStyle('ISO-25', arrow: 2.5)
        ..dimStyle('Duzy', scale: 2, arrow: 3)
        ..dimStyle('Opisowy', scale: 0)
        ..entity([
          (0, 'LEADER'),
          (8, '0'),
          (3, style),
          (71, 1),
          for (final [x, y] in points) ...[(10, x), (20, y), (30, 0.0)],
        ]);

      for (final (style, size) in [
        ('ISO-25', 2.5),
        ('iso-25', 2.5),
        ('Duzy', 6.0),
        ('Opisowy', 0.18),
      ]) {
        test('zaczep i strzałka ze stylu $style jak w DXF', () async {
          final drawing = await drawingFromDwg(
            _dwg([
              leader(const [Vec3.zero, Vec3(20, 40), Vec3(50, 10)], style),
            ], dimensionStyles: styles),
          );
          _same(
            drawing,
            await _fromDxf(
              dxf(style, [
                [0, 0],
                [20, 40],
                [50 - size, 10],
                [50, 10],
              ]),
            ),
          );
          // Podstawa grotu leży w odległości rozmiaru strzałki od pierwszego punktu.
          final head = primitives(
            drawing,
            drawing.spaces.single,
          ).singleWhere((p) => p.kind == PrimitiveKind.fill);
          final far = [
            for (var i = 0; i + 1 < head.values.length; i += 2)
              math.sqrt(
                math.pow(head.values[i], 2) + math.pow(head.values[i + 1], 2),
              ),
          ].reduce(math.max);
          expect(far, closeTo(size * math.sqrt(1 + 1 / 36), 1e-6));
        });
      }

      test(
        'bez zaczepu: linia prawie pozioma, splajn, nieznany styl',
        () async {
          for (final e in [
            leader(const [Vec3.zero, Vec3(20, 40), Vec3(50, 41)], 'ISO-25'),
            leader(
              const [Vec3.zero, Vec3(20, 40), Vec3(50, 10)],
              'ISO-25',
              spline: true,
            ),
            leader(const [Vec3.zero, Vec3(20, 40), Vec3(50, 10)], 'BRAK'),
          ]) {
            final out =
                (await convert(_dwg([e], dimensionStyles: styles))).single
                    as DxfLeader;
            expect(out.points, hasLength(9));
          }
        },
      );
    });

    test('MULTILEADER: blok z linią, grotem, półką i tekstem', () async {
      final dwg = _dwg(
        [
          DwgMultiLeader(
            _p(0xB27, layer: 'OPISY', color: const DwgColor(2)),
            roots: [
              DwgLeaderRoot(
                connectionPoint: const Vec3(20, 10),
                direction: const Vec3(1, 0),
                landingDistance: 4,
                lines: [
                  DwgLeaderLine(const [Vec3.zero, Vec3(10, 10)]),
                ],
              ),
            ],
            arrowheadSize: 3,
            text: 'Otwór Ø8',
            textLocation: const Vec3(25, 11),
            textHeight: 2.5,
          ),
        ],
        layers: const [DwgLayer(handle: 0x11, name: 'OPISY')],
      );
      final geometry = (await convert(dwg)).single as DxfBlockGeometry;
      expect(geometry.type, 'MULTILEADER');
      expect(geometry.props.layer, 'OPISY');
      expect(geometry.props.color, 2);
      final drawing = await drawingFromDwg(dwg);
      expect(drawing.skipped, isEmpty);
      final parts = primitives(drawing, drawing.spaces.single);
      final kinds = <PrimitiveKind, int>{};
      for (final p in parts) {
        kinds[p.kind] = (kinds[p.kind] ?? 0) + 1;
      }
      // Linia odniesienia (2 odcinki do punktu połączenia), półka, grot i tekst.
      expect(kinds, {
        PrimitiveKind.segment: 3,
        PrimitiveKind.fill: 1,
        PrimitiveKind.text: 1,
      });
      // Części JakBlok dostają warstwę i kolor elementu.
      expect(
        {for (final p in parts) p.label.split('|').take(2).join('|')},
        {'OPISY|${aciColor(2)}'},
      );
      expect(
        parts.singleWhere((p) => p.kind == PrimitiveKind.text).label,
        contains('Otwór Ø8'),
      );
      final arrow = parts.singleWhere((p) => p.kind == PrimitiveKind.fill);
      // Grot na początku linii (współrzędne w kafelkach są float32).
      expect(arrow.values[0], closeTo(0, 1e-5));
      expect(arrow.values[1], closeTo(0, 1e-5));
    });

    test('nagłówek, pominięte, uszkodzone i ostrzeżenia', () async {
      final dwg = _dwg([
        const DwgUnsupportedEntity(DwgEntityProperties(handle: 1), 'MESH'),
        const DwgUnsupportedEntity(DwgEntityProperties(handle: 2), 'MESH'),
        const DwgUnsupportedEntity(DwgEntityProperties(handle: 3), ''),
      ], header: const DwgHeader(insUnits: 6, linetypeScale: 2.5));
      final drawing = await drawingFromDwg(dwg);
      expect(drawing.units, 6);
      expect(drawing.skipped, {'MESH': 2, '?': 1});
      expect(drawing.truncated, isFalse);
      final adapter = DwgAdapter(dwg);
      await adapter.convert((_) {});
      expect(adapter.document.ltScale, 2.5);
      expect(
        (await drawingFromDwg(_dwg(const [], damaged: {'LINE': 2}))).truncated,
        isTrue,
      );
      expect(
        (await drawingFromDwg(
          _dwg(const [], warnings: ['Object map entry 12 points outside']),
        )).truncated,
        isTrue,
      );
      // Nieczytelna miniatura nie zmienia rysunku.
      expect(
        (await drawingFromDwg(
          _dwg(const [], warnings: ['Thumbnail could not be read']),
        )).truncated,
        isFalse,
      );
    });
  });

  group('odczyt', () {
    final sample = File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dwg')
        .readAsBytesSync();

    test('błędy biblioteki: stara wersja, limit, uszkodzenie', () async {
      await expectLater(
        buildDwgDrawing(testDwg(version: 'AC1014')),
        throwsA(isA<DwgUnsupportedVersionException>()),
      );
      await expectLater(
        buildDwgDrawing(sample, maxDecompressedBytes: 1024),
        throwsA(isA<DwgLimitException>()),
      );
      await expectLater(
        buildDwgDrawing(testDwg()),
        throwsA(isA<DwgFormatException>()),
      );
      final damaged = Uint8List.fromList(sample)..fillRange(0x200, 0x2000, 0);
      await expectLater(buildDwgDrawing(damaged), throwsA(isA<DwgException>()));
    });

    test('przerwanie przed odczytem i w trakcie', () async {
      final early = DrawingPacer()..cancelled = true;
      await expectLater(
        buildDwgDrawing(sample, pacer: early),
        throwsA(isA<DrawingCancelled>()),
      );
      // Kawałki zerowej długości: odczyt oddaje wątek przy każdej kontroli zegara.
      final pacer = DrawingPacer(slice: Duration.zero);
      final load = buildDwgDrawing(sample, pacer: pacer);
      await Future<void>.delayed(Duration.zero);
      pacer.cancelled = true;
      await expectLater(load, throwsA(isA<DrawingCancelled>()));
    });

    test('w kawałkach ten sam wynik co w jednym kroku', () async {
      final once = await buildDwgDrawing(sample);
      final sliced = await buildDwgDrawing(
        sample,
        pacer: DrawingPacer(slice: Duration.zero),
      );
      _same(sliced, once);
    });
  });
}
