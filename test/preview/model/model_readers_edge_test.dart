// Nietypowe, ale prawidłowe pliki modeli i pliki, które próbują zająć za dużo pamięci
// albo czasu (przegląd f48).
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/model_samples.dart';

const _limits = ModelLimits(maxTriangles: 1 << 22, maxUnpacked: 64 << 20);

ModelReadResult _read(
  List<int> bytes,
  ModelFormat format, [
  ModelLimits limits = _limits,
]) => readModel(Uint8List.fromList(bytes), format, limits);

List<double> _size(ModelMesh mesh) {
  final b = mesh.bounds();
  return [b[3] - b[0], b[4] - b[1], b[5] - b[2]];
}

Matcher _problem(ModelProblem problem) => throwsA(
  isA<ModelReadException>().having((e) => e.problem, 'problem', problem),
);

void main() {
  group('STL', () {
    test('tekstowy z BOM UTF-8, CRLF i tabulatorami', () {
      final text = utf8
          .decode(stlAscii(cube(2)))
          .replaceAll('\n', '\r\n')
          .replaceAll('  ', '\t');
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(text)];
      final r = _read(bytes, ModelFormat.stl);
      expect(r.mesh.triangleCount, 12);
      expect(r.truncated, isFalse);
      expect(r.skipped, 0);
      expect(_size(r.mesh), [2, 2, 2]);
    });
    test('same uszkodzone trójkąty (przecinki dziesiętne): uszkodzony', () {
      final text = utf8
          .decode(stlAscii(cube(2).translated(0.5, 0.25, 0.75)))
          .replaceAllMapped(RegExp(r'(\d)\.(\d)'), (m) => '${m[1]},${m[2]}');
      expect(text, contains(','));
      expect(
        () => _read(utf8.encode(text), ModelFormat.stl),
        _problem(ModelProblem.corrupted),
      );
    });
  });

  group('OBJ', () {
    test('komentarz na końcu wiersza nie psuje ściany ani koloru', () {
      const text =
          'v 0 0 0 # róg\n'
          'v 1 0 0\n'
          'v 0 1 0\n'
          'v 0 0 1\n'
          'f 1 3 2 # spód\n'
          'f 1 2 4\n'
          'f 1 4 3\n'
          'f 2 3 4 #\n';
      final r = _read(utf8.encode(text), ModelFormat.obj);
      expect(r.mesh.triangleCount, 4);
      expect(r.skipped, 0);
      expect(r.mesh.faceColors, isNull);
    });

    test('ściana z ponad 1024 wierzchołkami dzielona na n − 2 trójkąty', () {
      const n = 1500;
      final out = StringBuffer();
      for (var i = 0; i < n; i++) {
        final a = 2 * math.pi * i / n;
        out.writeln('v ${math.cos(a)} ${math.sin(a)} 0');
      }
      out.writeln('f ${[for (var i = 1; i <= n; i++) i].join(' ')}');
      final r = _read(utf8.encode(out.toString()), ModelFormat.obj);
      expect(r.mesh.triangleCount, n - 2);
    });
  });

  group('PLY', () {
    test('double i lista uint32 (tekstowy i binarny)', () {
      const header =
          'ply\r\n'
          'format FORMAT 1.0\r\n'
          'comment z innego programu\r\n'
          'element vertex 4\r\n'
          'property double x\r\n'
          'property double y\r\n'
          'property double z\r\n'
          'element face 4\r\n'
          'property list uint32 int vertex_indices\r\n'
          'end_header\r\n';
      const v = [
        [0.0, 0.0, 0.0],
        [3.0, 0.0, 0.0],
        [0.0, 2.0, 0.0],
        [0.0, 0.0, 1.0],
      ];
      const f = [
        [0, 2, 1],
        [0, 1, 3],
        [0, 3, 2],
        [1, 2, 3],
      ];
      final ascii = StringBuffer(header.replaceFirst('FORMAT', 'ascii'));
      for (final p in v) {
        ascii.write('${p.join(' ')}\r\n');
      }
      for (final t in f) {
        ascii.write('3 ${t.join(' ')}\r\n');
      }
      final binary = BytesBuilder()
        ..add(
          utf8.encode(header.replaceFirst('FORMAT', 'binary_little_endian')),
        );
      for (final p in v) {
        final d = ByteData(24);
        for (var k = 0; k < 3; k++) {
          d.setFloat64(k * 8, p[k], Endian.little);
        }
        binary.add(d.buffer.asUint8List());
      }
      for (final t in f) {
        final d = ByteData(16)..setUint32(0, 3, Endian.little);
        for (var k = 0; k < 3; k++) {
          d.setInt32(4 + k * 4, t[k], Endian.little);
        }
        binary.add(d.buffer.asUint8List());
      }
      for (final bytes in [utf8.encode(ascii.toString()), binary.toBytes()]) {
        final r = _read(bytes, ModelFormat.ply);
        expect(r.mesh.triangleCount, 4);
        expect(r.truncated, isFalse);
        expect(_size(r.mesh), [3, 2, 1]);
      }
    });

    test('chmura punktów bez ścian: pusty, bez czytania wierzchołków', () {
      // 2 mln wierzchołków binarnie (24 MB) i żadnej ściany.
      const count = 2000000;
      final header = utf8.encode(
        'ply\nformat binary_little_endian 1.0\n'
        'element vertex $count\n'
        'property float x\nproperty float y\nproperty float z\n'
        'end_header\n',
      );
      final bytes = Uint8List(header.length + count * 12)..setAll(0, header);
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i < count; i++) {
        data.setFloat32(header.length + i * 12, i.toDouble(), Endian.little);
      }
      final watch = Stopwatch()..start();
      expect(() => _read(bytes, ModelFormat.ply), _problem(ModelProblem.empty));
      // Wczytanie i złączenie 2 mln wierzchołków trwa kilkaset ms i zajmuje ~100 MB.
      expect(watch.elapsedMilliseconds, lessThan(200));
    });
  });

  group('3MF', () {
    test('kilka elementów build i jednostka w calach', () {
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [ThreeMfObject.mesh(1, cube(1)), ThreeMfObject.mesh(2, cube(2))],
          [(1, translation(10, 0, 0)), (2, null), (1, translation(0, 0, 5))],
          unit: 'inch',
        ),
      });
      final r = _read(bytes, ModelFormat.threeMf);
      expect(r.unit, ModelUnit.inch);
      expect(r.mesh.triangleCount, 36);
      expect(_size(r.mesh), [11, 2, 6]);
    });

    test('wierzchołki bez trójkątów nie mnożą się przez składowe', () {
      // Obiekt z 2000 wierzchołkami i jednym trójkątem, 64 × 64 wystąpienia: bez
      // ograniczenia siatka dostaje 8 mln wierzchołków (i tyle przejść w pętli).
      final vertices = [for (var i = 0; i < 2000; i++) ..._point(i)];
      final shape = Shape(vertices, const [
        [0, 1, 2],
      ]);
      ThreeMfObject level(int id, int child) => ThreeMfObject.components(id, [
        for (var i = 0; i < 64; i++)
          (child, translation(i * 3.0 * (id - 1), 0, 0)),
      ]);
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [ThreeMfObject.mesh(1, shape), level(2, 1), level(3, 2)],
          [(3, null)],
        ),
      });
      final r = _read(bytes, ModelFormat.threeMf);
      expect(r.mesh.triangleCount, 64 * 64);
      expect(r.mesh.vertexCount, lessThanOrEqualTo(3 * 64 * 64));
    });

    test('nieużywane wierzchołki w wielu wystąpieniach: limit przed pętlą', () {
      // 20 000 wierzchołków, jeden trójkąt, 4096 wystąpień: 80 mln przejść.
      final vertices = [for (var i = 0; i < 20000; i++) ..._point(i)];
      final shape = Shape(vertices, const [
        [0, 1, 2],
      ]);
      ThreeMfObject level(int id, int child) => ThreeMfObject.components(id, [
        for (var i = 0; i < 64; i++) (child, translation(i * 1.0, 0, 0)),
      ]);
      final bytes = threeMfPackage({
        '3D/3dmodel.model': threeMfModel(
          [ThreeMfObject.mesh(1, shape), level(2, 1), level(3, 2)],
          [(3, null)],
        ),
      });
      final watch = Stopwatch()..start();
      expect(
        () => _read(
          bytes,
          ModelFormat.threeMf,
          const ModelLimits(maxTriangles: 100000, maxUnpacked: 64 << 20),
        ),
        _problem(ModelProblem.tooManyTriangles),
      );
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });
  });
}

/// Punkty, z których pierwsze trzy nie leżą na prostej.
List<double> _point(int i) => [
  i.toDouble(),
  (i * i % 101).toDouble(),
  (i % 7).toDouble(),
];
