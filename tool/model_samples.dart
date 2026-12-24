// Pliki próbne modeli 3D (MED-17): znane bryły we wszystkich formatach i pliki trudne.
// Bez pobierania cudzych modeli. Biblioteka dla testów i polecenie:
//
//   dart run tool/model_samples.dart KATALOG
//
// zapisuje próbki do KATALOG (poza repozytorium) do prób na żywo.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

/// Bryła: wierzchołki (x, y, z) i ściany jako wielokąty (kolejność przeciwna do ruchu
/// wskazówek zegara patrząc z zewnątrz).
final class Shape {
  Shape(this.vertices, this.faces, {this.colors});

  final List<double> vertices;
  final List<List<int>> faces;

  /// Kolor wierzchołka 0xRRGGBB albo null.
  final List<int>? colors;

  int get vertexCount => vertices.length ~/ 3;

  /// Ściany jako trójkąty (wachlarz; ściany próbek są wypukłe).
  List<List<int>> get triangles => [
    for (final f in faces)
      for (var i = 1; i < f.length - 1; i++) [f[0], f[i], f[i + 1]],
  ];

  /// Objętość z twierdzenia o dywergencji, liczona w podwójnej precyzji na danych
  /// generatora (niezależnie od czytników).
  double get volume {
    var sum = 0.0;
    for (final t in triangles) {
      final a = t[0] * 3, b = t[1] * 3, c = t[2] * 3;
      final v = vertices;
      sum +=
          v[a] * (v[b + 1] * v[c + 2] - v[b + 2] * v[c + 1]) -
          v[a + 1] * (v[b] * v[c + 2] - v[b + 2] * v[c]) +
          v[a + 2] * (v[b] * v[c + 1] - v[b + 1] * v[c]);
    }
    return sum / 6;
  }

  Shape translated(double dx, double dy, double dz) => Shape(
    [
      for (var i = 0; i < vertices.length; i++)
        vertices[i] + (i % 3 == 0 ? dx : (i % 3 == 1 ? dy : dz)),
    ],
    faces,
    colors: colors,
  );
}

/// Sześcian o boku [size] od (x0, y0, z0); ściany jako czworokąty.
Shape cube(double size, {double x0 = 0, double y0 = 0, double z0 = 0}) {
  final v = <double>[];
  for (var i = 0; i < 8; i++) {
    v
      ..add(x0 + (i & 1) * size)
      ..add(y0 + ((i >> 1) & 1) * size)
      ..add(z0 + ((i >> 2) & 1) * size);
  }
  return Shape(v, const [
    [0, 2, 3, 1], // z = 0 (dół)
    [4, 5, 7, 6], // z = size (góra)
    [0, 1, 5, 4], // y = 0
    [2, 6, 7, 3], // y = size
    [0, 4, 6, 2], // x = 0
    [1, 3, 7, 5], // x = size
  ]);
}

/// Czworościan prostokątny o krawędziach [a], [b], [c] wzdłuż osi: objętość abc/6.
Shape tetrahedron(double a, double b, double c) => Shape(
  [0, 0, 0, a, 0, 0, 0, b, 0, 0, 0, c],
  const [
    [0, 2, 1],
    [0, 1, 3],
    [0, 3, 2],
    [1, 2, 3],
  ],
);

/// Kula UV o promieniu [r]: [rings] pasów i [segments] południków.
Shape sphere(double r, {int rings = 24, int segments = 48}) {
  final v = <double>[0, 0, -r];
  for (var i = 1; i < rings; i++) {
    final phi = -math.pi / 2 + math.pi * i / rings;
    for (var j = 0; j < segments; j++) {
      final theta = 2 * math.pi * j / segments;
      v
        ..add(r * math.cos(phi) * math.cos(theta))
        ..add(r * math.cos(phi) * math.sin(theta))
        ..add(r * math.sin(phi));
    }
  }
  v.addAll([0, 0, r]);
  final top = v.length ~/ 3 - 1;
  int at(int ring, int seg) => 1 + (ring - 1) * segments + seg % segments;
  final faces = <List<int>>[];
  for (var j = 0; j < segments; j++) {
    faces.add([0, at(1, j + 1), at(1, j)]);
    for (var i = 1; i < rings - 1; i++) {
      faces.add([at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)]);
    }
    faces.add([top, at(rings - 1, j), at(rings - 1, j + 1)]);
  }
  return Shape(v, faces);
}

/// Pofalowana powierzchnia z ok. [triangles] trójkątami (duży model do pomiarów).
Shape terrain(int triangles) {
  final n = math.sqrt(triangles / 2).ceil();
  final v = <double>[];
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= n; j++) {
      final x = i / n * 100, y = j / n * 100;
      v.addAll([
        x,
        y,
        6 * math.sin(x / 7) * math.cos(y / 9) + 3 * math.sin((x + y) / 4),
      ]);
    }
  }
  final faces = <List<int>>[];
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < n; j++) {
      final a = i * (n + 1) + j;
      faces
        ..add([a, a + n + 1, a + n + 2])
        ..add([a, a + n + 2, a + 1]);
    }
  }
  return Shape(v, faces);
}

/// Dwie długie cienkie belki przenikające się na krzyż i długi płaski trójkąt przechodzący
/// przez sześcian: sortowanie trójkątów po głębi rysuje to źle.
Shape longTriangles() {
  final v = <double>[];
  final faces = <List<int>>[];
  void add(Shape s) {
    final base = v.length ~/ 3;
    v.addAll(s.vertices);
    faces.addAll([
      for (final f in s.faces) [for (final i in f) base + i],
    ]);
  }

  Shape beam(double angle) {
    final c = math.cos(angle), s = math.sin(angle);
    final box = cube(1);
    final p = <double>[];
    for (var i = 0; i < box.vertexCount; i++) {
      final x = (box.vertices[i * 3] - 0.5) * 100;
      final y = (box.vertices[i * 3 + 1] - 0.5) * 4;
      final z = (box.vertices[i * 3 + 2] - 0.5) * 4;
      p.addAll([x * c - y * s, x * s + y * c, z]);
    }
    return Shape(p, box.faces);
  }

  add(beam(0.35));
  add(beam(-0.35));
  add(cube(10, x0: 30, y0: -5, z0: -5));
  add(
    Shape(
      [-50, -30, 0, 60, -30, 0, 0, 30, 0],
      const [
        [0, 1, 2],
      ],
    ),
  );
  return Shape(v, faces);
}

List<double> _normal(List<double> v, List<int> t) {
  final a = t[0] * 3, b = t[1] * 3, c = t[2] * 3;
  final ux = v[b] - v[a], uy = v[b + 1] - v[a + 1], uz = v[b + 2] - v[a + 2];
  final wx = v[c] - v[a], wy = v[c + 1] - v[a + 1], wz = v[c + 2] - v[a + 2];
  final nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = ux * wy - uy * wx;
  final l = math.sqrt(nx * nx + ny * ny + nz * nz);
  return l == 0 ? [0, 0, 0] : [nx / l, ny / l, nz / l];
}

/// Binarny STL; [header] domyślnie zaczyna się od `solid`, jak w części programów CAD.
Uint8List stlBinary(Shape s, {String header = 'solid binarny od generatora'}) {
  final tris = s.triangles;
  final data = ByteData(84 + 50 * tris.length);
  final h = ascii.encode(header);
  for (var i = 0; i < math.min(80, h.length); i++) {
    data.setUint8(i, h[i]);
  }
  data.setUint32(80, tris.length, Endian.little);
  var o = 84;
  for (final t in tris) {
    for (final n in _normal(s.vertices, t)) {
      data.setFloat32(o, n, Endian.little);
      o += 4;
    }
    for (final i in t) {
      for (var k = 0; k < 3; k++) {
        data.setFloat32(o, s.vertices[i * 3 + k], Endian.little);
        o += 4;
      }
    }
    o += 2;
  }
  return data.buffer.asUint8List();
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

Uint8List stlAscii(Shape s) {
  final out = StringBuffer('solid probka\n');
  for (final t in s.triangles) {
    final n = _normal(s.vertices, t);
    out
      ..writeln('  facet normal ${n.map(_num).join(' ')}')
      ..writeln('    outer loop');
    for (final i in t) {
      out.writeln(
        '      vertex ${[for (var k = 0; k < 3; k++) _num(s.vertices[i * 3 + k])].join(' ')}',
      );
    }
    out
      ..writeln('    endloop')
      ..writeln('  endfacet');
  }
  out.writeln('endsolid probka');
  return utf8.encode(out.toString());
}

/// OBJ z wielokątami; [negative] zapisuje ściany ujemnymi indeksami, [groups] dzieli ściany
/// na grupy z materiałami (pliku `.mtl` nie ma).
Uint8List obj(Shape s, {bool negative = false, bool groups = false}) {
  final out = StringBuffer('# probka\nmtllib probka.mtl\no bryla\n');
  if (!negative) {
    for (var i = 0; i < s.vertexCount; i++) {
      out.write(
        'v ${[for (var k = 0; k < 3; k++) _num(s.vertices[i * 3 + k])].join(' ')}',
      );
      final c = s.colors?[i];
      if (c != null) {
        out.write(
          ' ${(c >> 16 & 255) / 255} ${(c >> 8 & 255) / 255} ${(c & 255) / 255}',
        );
      }
      out.writeln();
    }
    out.writeln('vn 0 0 1');
  }
  for (final (n, f) in s.faces.indexed) {
    if (groups && n.isEven) out.writeln('g czesc$n\nusemtl material$n');
    if (negative) {
      // Każda ściana z własnymi wierzchołkami tuż przed nią.
      for (final i in f) {
        out.writeln(
          'v ${[for (var k = 0; k < 3; k++) _num(s.vertices[i * 3 + k])].join(' ')}',
        );
      }
      out.writeln('f ${[for (var k = f.length; k > 0; k--) '-$k'].join(' ')}');
    } else {
      out.writeln('f ${f.map((i) => '${i + 1}//1').join(' ')}');
    }
  }
  return utf8.encode(out.toString());
}

/// PLY tekstowy albo binarny ([endian]); kolory wierzchołków, gdy bryła je ma.
Uint8List ply(Shape s, {Endian? endian}) {
  final colored = s.colors != null;
  final format = switch (endian) {
    null => 'ascii',
    Endian.little => 'binary_little_endian',
    _ => 'binary_big_endian',
  };
  final header = StringBuffer('ply\nformat $format 1.0\ncomment probka\n')
    ..writeln('element vertex ${s.vertexCount}')
    ..writeln('property float x\nproperty float y\nproperty float z');
  if (colored) {
    header.writeln(
      'property uchar red\nproperty uchar green\nproperty uchar blue',
    );
  }
  header
    ..writeln('element face ${s.faces.length}')
    ..writeln('property list uchar int vertex_indices')
    ..writeln('end_header');
  if (endian == null) {
    final out = StringBuffer(header.toString());
    for (var i = 0; i < s.vertexCount; i++) {
      out.write(
        [for (var k = 0; k < 3; k++) _num(s.vertices[i * 3 + k])].join(' '),
      );
      if (colored) {
        final c = s.colors![i];
        out.write(' ${c >> 16 & 255} ${c >> 8 & 255} ${c & 255}');
      }
      out.writeln();
    }
    for (final f in s.faces) {
      out.writeln('${f.length} ${f.join(' ')}');
    }
    return utf8.encode(out.toString());
  }
  final b = BytesBuilder()..add(ascii.encode(header.toString()));
  final vertexSize = 12 + (colored ? 3 : 0);
  final vd = ByteData(vertexSize * s.vertexCount);
  for (var i = 0; i < s.vertexCount; i++) {
    for (var k = 0; k < 3; k++) {
      vd.setFloat32(i * vertexSize + k * 4, s.vertices[i * 3 + k], endian);
    }
    if (colored) {
      final c = s.colors![i];
      vd
        ..setUint8(i * vertexSize + 12, c >> 16 & 255)
        ..setUint8(i * vertexSize + 13, c >> 8 & 255)
        ..setUint8(i * vertexSize + 14, c & 255);
    }
  }
  b.add(vd.buffer.asUint8List());
  for (final f in s.faces) {
    final fd = ByteData(1 + 4 * f.length)..setUint8(0, f.length);
    for (final (k, i) in f.indexed) {
      fd.setInt32(1 + k * 4, i, endian);
    }
    b.add(fd.buffer.asUint8List());
  }
  return b.toBytes();
}

/// Obiekt 3MF: siatka albo składowe (id obiektu i przekształcenie 4×3).
final class ThreeMfObject {
  ThreeMfObject.mesh(this.id, Shape this.shape, {this.color})
    : components = const [];
  ThreeMfObject.components(this.id, this.components)
    : shape = null,
      color = null;

  final int id;
  final Shape? shape;
  final List<(int, List<double>?)> components;

  /// Kolor obiektu `#RRGGBB` (basematerials).
  final String? color;
}

String _matrix(List<double>? m) =>
    m == null ? '' : ' transform="${m.map(_num).join(' ')}"';

/// Przesunięcie w macierzy 3MF (`m00 … m32`).
List<double> translation(double x, double y, double z) => [
  1,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  x,
  y,
  z,
];

/// Obrót o [degrees] wokół osi Z i przesunięcie.
List<double> rotationZ(
  double degrees, [
  double x = 0,
  double y = 0,
  double z = 0,
]) {
  final a = degrees * math.pi / 180;
  final c = math.cos(a), s = math.sin(a);
  return [c, s, 0, -s, c, 0, 0, 0, 1, x, y, z];
}

String threeMfModel(
  List<ThreeMfObject> objects,
  List<(int, List<double>?)> build, {
  String unit = 'millimeter',
}) {
  final out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<model unit="$unit" xml:lang="pl-PL" '
      'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">',
    )
    ..writeln('<metadata name="Title">Próbka &amp; test</metadata>')
    ..writeln('<resources>');
  final colors = [for (final o in objects) ?o.color];
  if (colors.isNotEmpty) {
    out.writeln('<basematerials id="900">');
    for (final c in colors) {
      out.writeln('<base name="kolor" displaycolor="$c"/>');
    }
    out.writeln('</basematerials>');
  }
  for (final o in objects) {
    final colorIndex = o.color == null ? -1 : colors.indexOf(o.color!);
    final pid = colorIndex < 0 ? '' : ' pid="900" pindex="$colorIndex"';
    out.writeln('<object id="${o.id}" type="model"$pid>');
    if (o.shape case final s?) {
      out.writeln('<mesh><vertices>');
      for (var i = 0; i < s.vertexCount; i++) {
        out.writeln(
          '<vertex x="${_num(s.vertices[i * 3])}" y="${_num(s.vertices[i * 3 + 1])}" '
          'z="${_num(s.vertices[i * 3 + 2])}"/>',
        );
      }
      out.writeln('</vertices><triangles>');
      for (final t in s.triangles) {
        out.writeln('<triangle v1="${t[0]}" v2="${t[1]}" v3="${t[2]}"/>');
      }
      out.writeln('</triangles></mesh>');
    } else {
      out.writeln('<components>');
      for (final (id, m) in o.components) {
        out.writeln('<component objectid="$id"${_matrix(m)}/>');
      }
      out.writeln('</components>');
    }
    out.writeln('</object>');
  }
  out
    ..writeln('</resources>')
    ..writeln('<build>');
  for (final (id, m) in build) {
    out.writeln('<item objectid="$id"${_matrix(m)}/>');
  }
  out
    ..writeln('</build>')
    ..writeln('</model>');
  return out.toString();
}

const _contentTypes =
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"> '
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/> '
    '<Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/> '
    '</Types>';

String _rels(String target) =>
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"> '
    '<Relationship Target="/$target" Id="rel0" '
    'Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>'
    '</Relationships>';

/// Archiwum 3MF z częściami [parts] (nazwa → treść); główna część to [root].
Uint8List threeMfPackage(
  Map<String, String> parts, {
  String root = '3D/3dmodel.model',
  int? lieAboutSize,
}) => zip({
  '[Content_Types].xml': utf8.encode(_contentTypes),
  '_rels/.rels': utf8.encode(_rels(root)),
  for (final MapEntry(:key, :value) in parts.entries) key: utf8.encode(value),
}, lieAboutSize: lieAboutSize);

/// 3MF z jedną bryłą.
Uint8List threeMf(
  Shape s, {
  String unit = 'millimeter',
  List<double>? transform,
}) => threeMfPackage({
  '3D/3dmodel.model': threeMfModel(
    [ThreeMfObject.mesh(1, s)],
    [(1, transform)],
    unit: unit,
  ),
});

/// Zip z kompresją deflate. [lieAboutSize] wpisuje w nagłówki fałszywy rozmiar po
/// rozpakowaniu (próba bomby, która kłamie).
Uint8List zip(Map<String, List<int>> files, {int? lieAboutSize}) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  var count = 0;
  for (final MapEntry(key: name, value: data) in files.entries) {
    final packed = ZLibEncoder(raw: true, level: 9).convert(data);
    final crc = getCrc32(data);
    final nameBytes = utf8.encode(name);
    final size = lieAboutSize ?? data.length;
    final offset = out.length;
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(8, 8, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, packed.length, Endian.little)
      ..setUint32(22, size, Endian.little)
      ..setUint16(26, nameBytes.length, Endian.little);
    out
      ..add(local.buffer.asUint8List())
      ..add(nameBytes)
      ..add(packed);
    final entry = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(10, 8, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, packed.length, Endian.little)
      ..setUint32(24, size, Endian.little)
      ..setUint16(28, nameBytes.length, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central
      ..add(entry.buffer.asUint8List())
      ..add(nameBytes);
    count++;
  }
  final centralStart = out.length;
  final centralBytes = central.toBytes();
  out.add(centralBytes);
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, count, Endian.little)
    ..setUint16(10, count, Endian.little)
    ..setUint32(12, centralBytes.length, Endian.little)
    ..setUint32(16, centralStart, Endian.little);
  out.add(end.buffer.asUint8List());
  return out.toBytes();
}

/// Bomba zip: część modelu z [megabytes] MB spacji po rozpakowaniu.
Uint8List zipBomb(int megabytes) {
  final model = BytesBuilder()
    ..add(
      utf8.encode('<?xml version="1.0"?><model unit="millimeter"><resources>'),
    )
    ..add(Uint8List(megabytes << 20)..fillRange(0, megabytes << 20, 0x20))
    ..add(utf8.encode('</resources><build/></model>'));
  return zip({
    '[Content_Types].xml': utf8.encode(_contentTypes),
    '_rels/.rels': utf8.encode(_rels('3D/3dmodel.model')),
    '3D/3dmodel.model': model.toBytes(),
  });
}

/// 3MF, w którym obiekt 2 jest składową 3, a 3 składową 2.
Uint8List threeMfCycle() => threeMfPackage({
  '3D/3dmodel.model': threeMfModel(
    [
      ThreeMfObject.mesh(1, tetrahedron(1, 1, 1)),
      ThreeMfObject.components(2, [(1, null), (3, null)]),
      ThreeMfObject.components(3, [(2, translation(5, 0, 0))]),
    ],
    [(2, null)],
  ),
});

/// Binarny STL z nagłówkiem zapowiadającym [declared] trójkątów i [actual] trójkątami
/// w pliku (z NaN i nieskończonością w dwóch z nich, gdy [broken]).
Uint8List stlLying({
  required int declared,
  required int actual,
  bool broken = false,
}) {
  final good = stlBinary(cube(10)).sublist(84, 84 + 50 * math.min(actual, 12));
  final b = BytesBuilder()..add(Uint8List(80));
  b.add(
    (ByteData(4)..setUint32(0, declared, Endian.little)).buffer.asUint8List(),
  );
  b.add(good);
  final bytes = b.toBytes();
  if (broken && actual >= 2) {
    final data = ByteData.sublistView(bytes);
    data
      ..setFloat32(84 + 12, double.nan, Endian.little)
      ..setFloat32(84 + 50 + 24, double.infinity, Endian.little);
  }
  return bytes;
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('użycie: dart run tool/model_samples.dart KATALOG');
    exitCode = 2;
    return;
  }
  final dir = Directory(args.single)..createSync(recursive: true);
  void write(String name, List<int> bytes) =>
      File('${dir.path}/$name').writeAsBytesSync(bytes);
  final shapes = {
    'szescian': cube(20),
    'kula': sphere(15),
    'czworoscian': tetrahedron(30, 20, 10),
    'belki': longTriangles(),
  };
  for (final MapEntry(key: name, value: s) in shapes.entries) {
    write('$name-binarny.stl', stlBinary(s));
    write('$name-tekst.stl', stlAscii(s));
    write('$name.obj', obj(s, groups: true));
    write('$name.ply', ply(s, endian: Endian.little));
    write('$name.3mf', threeMf(s));
  }
  final teren = terrain(200000);
  write('teren-200k.stl', stlBinary(teren));
  write('kula-200k.stl', stlBinary(sphere(50, rings: 224, segments: 448)));
  write('teren-1m.stl', stlBinary(terrain(1000000)));
  write('teren-200k.3mf', threeMf(teren, unit: 'centimeter'));
  write('uszkodzony-naglowek.stl', stlLying(declared: 4000000000, actual: 12));
  write('nan.stl', stlLying(declared: 12, actual: 12, broken: true));
  write('bomba.3mf', zipBomb(600));
  write('cykl.3mf', threeMfCycle());
  write('losowe.ply', [
    ...ascii.encode(
      'ply\nformat binary_little_endian 1.0\nelement vertex 99999999\n'
      'property float x\nproperty float y\nproperty float z\nend_header\n',
    ),
    ...List.generate(1000, (i) => (i * 7919) & 255),
  ]);
  stdout.writeln('Zapisano próbki w ${dir.path}');
}
