import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/model/model_text.dart';
import 'package:flutchat/src/preview/model/stl_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/model_samples.dart';

const _limits = ModelLimits(maxTriangles: 1 << 22, maxUnpacked: 64 << 20);

ModelReadResult _read(
  List<int> bytes,
  ModelFormat format, [
  ModelLimits limits = _limits,
]) => readModel(Uint8List.fromList(bytes), format, limits);

/// Objętość siatki z twierdzenia o dywergencji (podwójna precyzja).
double _volume(ModelMesh mesh) {
  final p = mesh.positions;
  final idx = mesh.indices;
  var sum = 0.0;
  for (var t = 0; t < mesh.triangleCount; t++) {
    final a = idx[t * 3] * 3, b = idx[t * 3 + 1] * 3, c = idx[t * 3 + 2] * 3;
    sum +=
        p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) -
        p[a + 1] * (p[b] * p[c + 2] - p[b + 2] * p[c]) +
        p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c]);
  }
  return sum / 6;
}

List<double> _size(ModelMesh mesh) {
  final b = mesh.bounds();
  return [b[3] - b[0], b[4] - b[1], b[5] - b[2]];
}

Matcher _close(double expected, [double relative = 1e-5]) =>
    closeTo(expected, expected.abs() * relative + 1e-9);

/// Zapis bryły we wszystkich formatach i wariantach.
Map<String, (ModelFormat, List<int>)> _allFormats(Shape s) => {
  'STL binarny (nagłówek „solid”)': (ModelFormat.stl, stlBinary(s)),
  'STL binarny': (ModelFormat.stl, stlBinary(s, header: 'CAD export')),
  'STL tekstowy': (ModelFormat.stl, stlAscii(s)),
  'OBJ': (ModelFormat.obj, obj(s)),
  'OBJ z ujemnymi indeksami i grupami': (
    ModelFormat.obj,
    obj(s, negative: true, groups: true),
  ),
  'PLY tekstowy': (ModelFormat.ply, ply(s)),
  'PLY binarny LE': (ModelFormat.ply, ply(s, endian: Endian.little)),
  'PLY binarny BE': (ModelFormat.ply, ply(s, endian: Endian.big)),
  '3MF': (ModelFormat.threeMf, threeMf(s)),
};

void main() {
  group('znane bryły: ten sam wynik we wszystkich formatach', () {
    final cases = [
      (
        name: 'sześcian 20',
        shape: cube(20, x0: 5, y0: -3, z0: 1),
        volume: 8000.0,
        size: [20.0, 20.0, 20.0],
        triangles: 12,
        tolerance: 1e-6,
      ),
      (
        name: 'czworościan 30 × 20 × 10',
        shape: tetrahedron(30, 20, 10),
        volume: 30 * 20 * 10 / 6,
        size: [30.0, 20.0, 10.0],
        triangles: 4,
        tolerance: 1e-6,
      ),
      (
        name: 'kula r = 15',
        shape: sphere(15),
        // Wielościan wpisany w kulę: objętość nieco mniejsza niż 4/3 πr³ (sprawdzone
        // osobno niżej); tu porównanie z objętością liczoną przez generator.
        volume: sphere(15).volume,
        size: [30.0, 30.0, 30.0],
        triangles: 2 * 48 + 22 * 48 * 2,
        tolerance: 1e-5,
      ),
    ];
    for (final c in cases) {
      for (final MapEntry(key: label, value: (format, bytes)) in _allFormats(
        c.shape,
      ).entries) {
        test('${c.name}: $label', () {
          final result = _read(bytes, format);
          expect(result.mesh.triangleCount, c.triangles);
          expect(_volume(result.mesh), _close(c.volume, c.tolerance));
          final size = _size(result.mesh);
          for (var k = 0; k < 3; k++) {
            expect(size[k], _close(c.size[k], 1e-6));
          }
          expect(result.skipped, 0);
          expect(result.truncated, isFalse);
        });
      }
    }

    test('kula: objętość wielościanu zbiega do 4/3 πr³', () {
      final exact = 4 / 3 * math.pi * math.pow(15, 3);
      final coarse = _volume(
        _read(stlBinary(sphere(15)), ModelFormat.stl).mesh,
      );
      final fine = _volume(
        _read(
          stlBinary(sphere(15, rings: 96, segments: 192)),
          ModelFormat.stl,
        ).mesh,
      );
      expect(coarse, lessThan(exact));
      expect((exact - coarse) / exact, lessThan(0.01));
      expect((exact - fine) / exact, lessThan((exact - coarse) / exact / 10));
    });

    test('jednostka tylko z 3MF; oś pionowa zależna od formatu', () {
      final s = cube(1);
      expect(_read(stlBinary(s), ModelFormat.stl).unit, isNull);
      expect(_read(obj(s), ModelFormat.obj).unit, isNull);
      expect(_read(ply(s), ModelFormat.ply).unit, isNull);
      expect(_read(threeMf(s), ModelFormat.threeMf).unit, ModelUnit.millimeter);
      expect(
        _read(threeMf(s, unit: 'inch'), ModelFormat.threeMf).unit,
        ModelUnit.inch,
      );
      expect(
        _read(threeMf(s, unit: 'micron'), ModelFormat.threeMf).unit,
        ModelUnit.micron,
      );
      expect(_read(obj(s), ModelFormat.obj).upAxis, ModelUpAxis.y);
      expect(_read(stlBinary(s), ModelFormat.stl).upAxis, ModelUpAxis.z);
    });

    test('wierzchołki STL łączone w wspólne', () {
      final mesh = _read(stlBinary(cube(3)), ModelFormat.stl).mesh;
      expect(mesh.vertexCount, 8);
    });
  });

  group('STL', () {
    test('binarny rozpoznany po długości, także z nagłówkiem „solid”', () {
      expect(isBinaryStl(stlBinary(cube(1))), isTrue);
      expect(isBinaryStl(stlBinary(cube(1), header: 'x')), isTrue);
      expect(isBinaryStl(stlAscii(cube(1))), isFalse);
    });

    test('nagłówek zapowiada 4 mld trójkątów: czyta to, co jest', () {
      final watch = Stopwatch()..start();
      final r = _read(
        stlLying(declared: 4000000000, actual: 12),
        ModelFormat.stl,
      );
      expect(r.mesh.triangleCount, 12);
      expect(r.truncated, isTrue);
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('obcięty w połowie trójkąta: pełne trójkąty i informacja', () {
      final bytes = stlBinary(cube(10));
      final r = _read(bytes.sublist(0, 84 + 50 * 5 + 20), ModelFormat.stl);
      expect(r.mesh.triangleCount, 5);
      expect(r.truncated, isTrue);
    });

    test('tekstowy obcięty', () {
      final text = utf8.decode(stlAscii(cube(10)));
      final r = _read(
        utf8.encode(text.substring(0, text.length * 2 ~/ 3)),
        ModelFormat.stl,
      );
      expect(r.truncated, isTrue);
      expect(r.mesh.triangleCount, inInclusiveRange(6, 8));
    });

    test('NaN i nieskończoność pomijane i liczone', () {
      final r = _read(
        stlLying(declared: 12, actual: 12, broken: true),
        ModelFormat.stl,
      );
      expect(r.mesh.triangleCount, 10);
      expect(r.skipped, 2);
      final b = r.mesh.bounds();
      expect(b.every((v) => v.isFinite), isTrue);
    });

    test('trójkąty o zerowym polu pomijane', () {
      const text = '''
solid zero
facet normal 0 0 0
outer loop
vertex 0 0 0
vertex 1 1 1
vertex 2 2 2
endloop
endfacet
facet normal 0 0 0
outer loop
vertex 0 0 0
vertex 0 0 0
vertex 1 0 0
endloop
endfacet
facet normal 0 0 1
outer loop
vertex 0 0 0
vertex 1 0 0
vertex 0 1 0
endloop
endfacet
endsolid zero
''';
      final r = _read(utf8.encode(text), ModelFormat.stl);
      expect(r.mesh.triangleCount, 1);
      expect(r.skipped, 2);
    });

    test('pusty i za krótki', () {
      expect(
        () => _read(utf8.encode('solid x\nendsolid x\n'), ModelFormat.stl),
        _problem(ModelProblem.empty),
      );
      expect(
        () => _read(Uint8List(40), ModelFormat.stl),
        _problem(ModelProblem.corrupted),
      );
      expect(
        () => _read(Uint8List(84), ModelFormat.stl),
        _problem(ModelProblem.empty),
      );
    });

    test(
      'losowe bajty: obcięty albo uszkodzony, bez wyjątku innego rodzaju',
      () {
        final random = math.Random(7);
        for (var n = 0; n < 20; n++) {
          final bytes = List.generate(
            100 + random.nextInt(4000),
            (_) => random.nextInt(256),
          );
          try {
            final r = _read(bytes, ModelFormat.stl);
            expect(r.truncated || r.mesh.triangleCount > 0, isTrue);
            expect(r.mesh.bounds().every((v) => v.isFinite), isTrue);
          } on ModelReadException catch (e) {
            expect(
              e.problem,
              anyOf(ModelProblem.corrupted, ModelProblem.empty),
            );
          }
        }
      },
    );
  });

  group('OBJ', () {
    test('wklęsły wielokąt dzielony bez trójkątów poza nim', () {
      // Kształt L zaczynający się od wierzchołka, z którego wachlarz wychodzi poza obrys.
      const text = '''
v 2 1 0
v 1 1 0
v 1 2 0
v 0 2 0
v 0 0 0
v 2 0 0
f 1 2 3 4 5 6
''';
      final mesh = _read(utf8.encode(text), ModelFormat.obj).mesh;
      expect(mesh.triangleCount, 4);
      var area = 0.0;
      final p = mesh.positions;
      for (var t = 0; t < 4; t++) {
        final a = mesh.indices[t * 3] * 3;
        final b = mesh.indices[t * 3 + 1] * 3;
        final c = mesh.indices[t * 3 + 2] * 3;
        final cross =
            (p[b] - p[a]) * (p[c + 1] - p[a + 1]) -
            (p[b + 1] - p[a + 1]) * (p[c] - p[a]);
        // Ta sama strona co wielokąt (przeciwnie do wskazówek zegara).
        expect(cross, greaterThan(0));
        area += cross / 2;
      }
      expect(area, closeTo(3, 1e-9));
    });

    test(
      'indeksy v/vt/vn, ujemne, kontynuacja wiersza, kolory wierzchołków',
      () {
        const text = '''
# komentarz
mtllib nie-pobierany.mtl
o pierwszy
v 0 0 0 1 0 0
v 1 0 0 1 0 0
v 0 1 0 0 0 1
vt 0 0
vn 0 0 1
g grupa
usemtl czerwony
f 1/1/1 2/1/1 \\
  3/1/1
f -3//1 -2//1 -1//1
s off
l 1 2
''';
        final r = _read(utf8.encode(text), ModelFormat.obj);
        expect(r.mesh.triangleCount, 2);
        final colors = r.mesh.faceColors!;
        // Średnia z dwóch czerwonych i niebieskiego.
        expect(colors[0], 0xFFAA0055);
      },
    );

    test('zły indeks pomija ścianę', () {
      const text = 'v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 9\nf 1 2 3\nf 0 1 2\n';
      final r = _read(utf8.encode(text), ModelFormat.obj);
      expect(r.mesh.triangleCount, 1);
      expect(r.skipped, 2);
    });

    test('bez ścian: pusty; nie OBJ: uszkodzony', () {
      expect(
        () => _read(utf8.encode('v 0 0 0\nv 1 1 1\n'), ModelFormat.obj),
        _problem(ModelProblem.empty),
      );
      expect(
        () => _read(
          utf8.encode(List.filled(100, 'zwykły tekst').join('\n')),
          ModelFormat.obj,
        ),
        _problem(ModelProblem.corrupted),
      );
    });
  });

  group('PLY', () {
    test('kolory wierzchołków (bajty) dają kolory ścian', () {
      final s = Shape(
        tetrahedron(1, 1, 1).vertices,
        tetrahedron(1, 1, 1).faces,
        colors: [0xFF0000, 0xFF0000, 0xFF0000, 0x0000FF],
      );
      for (final endian in [null, Endian.little, Endian.big]) {
        final r = _read(ply(s, endian: endian), ModelFormat.ply);
        final colors = r.mesh.faceColors!;
        expect(colors[0], 0xFFFF0000, reason: '$endian');
        expect(colors.toSet(), {0xFFFF0000, 0xFFAA0055});
      }
    });

    test('dodatkowe właściwości i elementy są pomijane', () {
      final header = ascii.encode('''
ply
format binary_big_endian 1.0
element vertex 3
property double x
property double y
property double z
property list uchar float extra
property float nx
element material 2
property uchar kind
property list ushort uint ids
element face 1
property uchar flags
property list uint int vertex_index
property float red
end_header
''');
      final d = ByteData(
        3 * (24 + 1 + 4 + 4) + 2 * (1 + 2) + 4 + (1 + 4 + 12 + 4),
      );
      var o = 0;
      final points = [
        [0.0, 0.0, 0.0],
        [2.0, 0.0, 0.0],
        [0.0, 3.0, 0.0],
      ];
      for (final p in points) {
        for (final v in p) {
          d.setFloat64(o, v);
          o += 8;
        }
        d
          ..setUint8(o, 1)
          ..setFloat32(o + 1, 9);
        o += 5;
        d.setFloat32(o, 1);
        o += 4;
      }
      for (var m = 0; m < 2; m++) {
        d
          ..setUint8(o, m)
          ..setUint16(o + 1, m == 0 ? 0 : 1);
        o += 3;
        if (m == 1) {
          d.setUint32(o, 77);
          o += 4;
        }
      }
      d
        ..setUint8(o, 0)
        ..setUint32(o + 1, 3)
        ..setInt32(o + 5, 0)
        ..setInt32(o + 9, 1)
        ..setInt32(o + 13, 2)
        ..setFloat32(o + 17, 0.5);
      final bytes = [...header, ...d.buffer.asUint8List(0, o + 21)];
      final r = _read(bytes, ModelFormat.ply);
      expect(r.mesh.triangleCount, 1);
      expect(_size(r.mesh), [2, 3, 0]);
      expect(r.truncated, isFalse);
    });

    test('liczba wierzchołków z nagłówka większa niż plik', () {
      final bytes = [
        ...ascii.encode(
          'ply\nformat binary_little_endian 1.0\nelement vertex 4000000000\n'
          'property float x\nproperty float y\nproperty float z\n'
          'element face 4000000000\nproperty list uchar int vertex_indices\n'
          'end_header\n',
        ),
        ...Uint8List(12 * 3 + 13),
      ];
      final watch = Stopwatch()..start();
      expect(
        () => _read(bytes, ModelFormat.ply),
        _problem(ModelProblem.corrupted),
      );
      expect(watch.elapsedMilliseconds, lessThan(1000));
      final good = ply(tetrahedron(1, 1, 1), endian: Endian.little);
      final cut = _read(good.sublist(0, good.length - 5), ModelFormat.ply);
      expect(cut.truncated, isTrue);
      expect(cut.mesh.triangleCount, 3);
    });

    test('zły nagłówek i nieznany format', () {
      for (final text in [
        'ply\nformat ascii 1.0\nelement vertex 1\nproperty floaty x\nend_header\n',
        'ply\nformat binary_middle_endian 1.0\nelement vertex 0\nend_header\n',
        'ply\nformat ascii 1.0\n',
        'nie ply',
      ]) {
        expect(
          () => _read(ascii.encode(text), ModelFormat.ply),
          _problem(ModelProblem.corrupted),
          reason: text,
        );
      }
    });
  });

  group('3MF', () {
    test('przekształcenia elementów i składowych, odbicie lustrzane', () {
      final t = tetrahedron(3, 2, 1);
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [
            ThreeMfObject.mesh(1, t),
            ThreeMfObject.components(2, [
              (1, null),
              (1, rotationZ(90, 10, 0, 0)),
              // Odbicie w osi X: objętość dalej dodatnia.
              (1, [-1, 0, 0, 0, 1, 0, 0, 0, 1, -10, 0, 0]),
            ]),
          ],
          [(2, translation(0, 0, 5))],
          unit: 'centimeter',
        ),
      });
      final r = _read(bytes, ModelFormat.threeMf);
      expect(r.unit, ModelUnit.centimeter);
      expect(r.mesh.triangleCount, 12);
      expect(_volume(r.mesh), _close(3 * t.volume));
      final b = r.mesh.bounds();
      expect(b[0], closeTo(-13, 1e-5));
      expect(b[3], closeTo(10, 1e-5));
      expect(b[2], closeTo(5, 1e-5));
      expect(b[5], closeTo(6, 1e-5));
    });

    test('kolory z basematerials', () {
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [
            ThreeMfObject.mesh(1, cube(1), color: '#FF8000'),
            ThreeMfObject.mesh(2, cube(1, x0: 2)),
          ],
          [(1, null), (2, null)],
        ),
      });
      final colors = _read(bytes, ModelFormat.threeMf).mesh.faceColors!;
      expect(colors.toSet(), {0xFFFF8000, 0});
    });

    test('obiekt w osobnej części (p:path)', () {
      final bytes = threeMfPackage({
        '3D/3dmodel.model':
            '<?xml version="1.0"?><model unit="millimeter" '
            'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" '
            'xmlns:p="http://schemas.microsoft.com/3dmanufacturing/production/2015/06"> '
            '<resources><object id="5" type="model"><components> '
            '<component p:path="/3D/Objects/czesc.model" objectid="1" '
            'transform="1 0 0 0 1 0 0 0 1 100 0 0"/> '
            '</components></object></resources>'
            '<build><item objectid="5"/></build></model>',
        '3D/Objects/czesc.model': threeMfModel([
          ThreeMfObject.mesh(1, cube(2)),
        ], const []),
      });
      final r = _read(bytes, ModelFormat.threeMf);
      expect(r.mesh.triangleCount, 12);
      expect(r.mesh.bounds()[0], 100);
    });

    test('cykl składowych', () {
      expect(
        () => _read(threeMfCycle(), ModelFormat.threeMf),
        _problem(ModelProblem.componentCycle),
      );
    });

    test('bomba zip: rozmiar sprawdzony przed rozpakowaniem', () {
      expect(
        () => _read(
          zipBomb(4),
          ModelFormat.threeMf,
          const ModelLimits(maxTriangles: 1000, maxUnpacked: 1 << 20),
        ),
        throwsA(
          isA<ModelReadException>()
              .having(
                (e) => e.problem,
                'problem',
                ModelProblem.tooLargeUnpacked,
              )
              .having((e) => e.size, 'size', greaterThan(4 << 20)),
        ),
      );
    });

    test('archiwum kłamiące o rozmiarze nie rozpakowuje więcej', () {
      final model = threeMfModel(
        [ThreeMfObject.mesh(1, sphere(5))],
        [(1, null)],
      );
      expect(model.length, greaterThan(10000));
      expect(
        () => _read(
          threeMfPackage({'3D/3dmodel.model': model}, lieAboutSize: 2000),
          ModelFormat.threeMf,
        ),
        _problem(ModelProblem.corrupted),
      );
    });

    test('rozwinięcie składowych ponad limit trójkątów i wystąpień', () {
      // Każdy poziom to 10 kopii poprzedniego: 4 · 10⁶ trójkątów.
      ThreeMfObject level(int id) => ThreeMfObject.components(id, [
        for (var i = 0; i < 10; i++) (id - 1, translation(i * 2.0, 0, 0)),
      ]);
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [
            ThreeMfObject.mesh(1, tetrahedron(1, 1, 1)),
            for (var id = 2; id <= 7; id++) level(id),
          ],
          [(7, null)],
        ),
      });
      final watch = Stopwatch()..start();
      expect(
        () => _read(
          bytes,
          ModelFormat.threeMf,
          const ModelLimits(maxTriangles: 100000, maxUnpacked: 1 << 20),
        ),
        throwsA(
          isA<ModelReadException>()
              .having(
                (e) => e.problem,
                'problem',
                ModelProblem.tooManyTriangles,
              )
              .having((e) => e.limit, 'limit', 100000),
        ),
      );
      expect(watch.elapsedMilliseconds, lessThan(2000));

      // Puste obiekty: trójkątów zero, ale miliony wystąpień.
      final empty = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [
            ThreeMfObject.components(1, const []),
            for (var id = 2; id <= 9; id++) level(id),
          ],
          [(9, null)],
        ),
      });
      expect(
        () => _read(empty, ModelFormat.threeMf),
        _problem(ModelProblem.corrupted),
      );
    });

    test('uszkodzone: nie zip, obcięty, bez modelu, zły XML', () {
      final good = threeMf(cube(1));
      for (final bytes in [
        utf8.encode('to nie jest zip'),
        good.sublist(0, good.length ~/ 2),
        zip({'inny.txt': utf8.encode('x')}),
        threeMfPackage({'3D/3dmodel.model': '<model><resources><object'}),
        threeMfPackage({
          '3D/3dmodel.model': threeMfModel(
            [ThreeMfObject.mesh(1, cube(1))],
            [
              (1, const [1.0, 0, 0]),
            ],
          ),
        }),
      ]) {
        expect(
          () => _read(bytes, ModelFormat.threeMf),
          _problem(ModelProblem.corrupted),
        );
      }
    });
  });

  test('limit trójkątów', () {
    expect(
      () => _read(
        stlBinary(sphere(1)),
        ModelFormat.stl,
        const ModelLimits(maxTriangles: 100, maxUnpacked: 0),
      ),
      throwsA(
        isA<ModelReadException>()
            .having((e) => e.problem, 'problem', ModelProblem.tooManyTriangles)
            .having((e) => e.limit, 'limit', 100),
      ),
    );
  });

  test('liczby dziesiętne z bajtów', () {
    double parse(String s) {
      final b = ascii.encode(s);
      return parseAsciiDouble(b, 0, b.length);
    }

    expect(parse('1.5'), 1.5);
    expect(parse('-0.1'), -0.1);
    expect(parse('+2e3'), 2000);
    expect(parse('1.25E-2'), 0.0125);
    expect(parse('123456789012345678901'), 123456789012345678901.0);
    expect(parse('1e-30'), 1e-30);
    expect(parse('.5'), 0.5);
    expect(parse('nan').isNaN, isTrue);
    expect(parse('-inf'), double.negativeInfinity);
    expect(parse('1.2.3').isNaN, isTrue);
    expect(parse('abc').isNaN, isTrue);
    expect(parse('1e').isNaN, isTrue);
  });
}

Matcher _problem(ModelProblem problem) => throwsA(
  isA<ModelReadException>().having((e) => e.problem, 'problem', problem),
);
