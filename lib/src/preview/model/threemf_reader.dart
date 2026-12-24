import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:xml/xml.dart' show XmlException;
import 'package:xml/xml_events.dart';

/// Głębokość zagnieżdżenia składowych, po której plik uznajemy za uszkodzony.
const _maxDepth = 64;

/// Najwięcej wystąpień obiektów po rozwinięciu składowych.
const _maxInstances = 1 << 20;

/// Wierzchołek obiektu, którego jeszcze nie ma w siatce.
const _unmapped = 0xFFFFFFFF;

/// Kawałek części modelu przekazywany naraz do czytnika XML.
const _chunk = 256 << 10;

/// Jednostka z pliku 3MF (`<model unit>`, domyślnie milimetr).
final class ThreeMfInfo {
  ModelUnit unit = ModelUnit.millimeter;
}

/// 3MF (archiwum zip z XML): obiekty z siatką i ze składowymi (z przekształceniami), elementy
/// `<build>` z przekształceniami, jednostka, kolory z `basematerials` i `colorgroup`, części
/// w osobnych plikach (`p:path`, rozszerzenie produkcyjne). Rozmiar rozpakowanych części
/// sprawdzany jest przed rozpakowaniem (bomba zip), a biblioteka nie rozpakuje więcej, niż
/// deklaruje archiwum. Cykl składowych to błąd, a liczba trójkątów po rozwinięciu jest liczona,
/// zanim cokolwiek powstanie. Oddaje postęp 0–1.
Iterable<double> read3mf(
  Uint8List bytes,
  MeshBuilder out,
  ModelLimits limits,
  ThreeMfInfo info,
) sync* {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  final entries = <String, ArchiveFile>{
    for (final file in archive.files)
      if (file.isFile) _partName(file.name): file,
  };
  var unpacked = 0;
  Uint8List read(String name) {
    final file = entries[name];
    if (file == null) throw const ModelReadException(ModelProblem.corrupted);
    final size = file.size;
    if (size < 0 || unpacked + size > limits.maxUnpacked) {
      throw ModelReadException(
        ModelProblem.tooLargeUnpacked,
        size: unpacked + math.max(size, 0),
        limit: limits.maxUnpacked,
      );
    }
    final Uint8List? data;
    try {
      data = file.readBytes();
    } on Object {
      throw const ModelReadException(ModelProblem.corrupted);
    } finally {
      file.clear();
    }
    if (data == null || data.length > size) {
      throw const ModelReadException(ModelProblem.corrupted);
    }
    unpacked += data.length;
    return data;
  }

  final root = _rootModel(entries, read);
  final parts = <String, _Part>{};
  final pending = [root];
  var first = true;
  while (pending.isNotEmpty) {
    final name = pending.removeLast();
    if (parts.containsKey(name)) continue;
    final part = _Part(name);
    parts[name] = part;
    final data = read(name);
    for (final done in part.parse(data)) {
      yield (first ? 0.6 : 0.2) * done;
    }
    first = false;
    if (name == root) {
      if (part.unit case final unit?) info.unit = unit;
    }
    for (final path in part.referencedParts()) {
      if (!parts.containsKey(path)) pending.add(path);
    }
  }
  final rootPart = parts[root]!;
  var items = rootPart.items;
  if (items.isEmpty) {
    // Bez <build>: wszystkie obiekty, które nie są czyjąś składową.
    final used = {
      for (final object in rootPart.objects.values)
        for (final c in object.components)
          if (c.path == null || c.path == root) c.objectId,
    };
    items = [
      for (final id in rootPart.objects.keys)
        if (!used.contains(id)) _Ref(id, null, null),
    ];
  }
  // Liczba trójkątów i wystąpień obiektów po rozwinięciu składowych, zanim cokolwiek
  // powstanie: tysiąc składowych po tysiąc pustych obiektów to też bomba.
  final counts = <String, int>{};
  final instances = <String, int>{};
  // Wierzchołki obiektów z trójkątami po rozwinięciu: każde wystąpienie przechodzi przez
  // wszystkie wierzchołki swojego obiektu, także te bez trójkątów.
  final vertexWork = <String, int>{};
  final maxVertexWork = 3 * limits.maxTriangles;
  final visiting = <String>{};
  (int, int, int) count(String part, int id, int depth) {
    final key = '$part#$id';
    if (counts[key] case final known?) {
      return (known, instances[key]!, vertexWork[key]!);
    }
    if (!visiting.add(key)) {
      throw const ModelReadException(ModelProblem.componentCycle);
    }
    if (depth > _maxDepth) {
      throw const ModelReadException(ModelProblem.corrupted);
    }
    final object = parts[part]?.objects[id];
    if (object == null) throw const ModelReadException(ModelProblem.corrupted);
    var triangles = object.triangles.length ~/ 3;
    var nodes = 1;
    var work = triangles > 0 ? object.vertices.length ~/ 3 : 0;
    for (final c in object.components) {
      final (t, n, w) = count(c.path ?? part, c.objectId, depth + 1);
      triangles += t;
      nodes += n;
      work += w;
      if (triangles > limits.maxTriangles ||
          nodes > _maxInstances ||
          work > maxVertexWork) {
        break;
      }
    }
    visiting.remove(key);
    instances[key] = math.min(nodes, _maxInstances + 1);
    vertexWork[key] = math.min(work, maxVertexWork + 1);
    return (
      counts[key] = math.min(triangles, limits.maxTriangles + 1),
      instances[key]!,
      vertexWork[key]!,
    );
  }

  var total = 0;
  var nodes = 0;
  var work = 0;
  for (final item in items) {
    final (t, n, w) = count(item.path ?? root, item.objectId, 0);
    total += t;
    nodes += n;
    work += w;
    // Wierzchołków ponad trzy na trójkąt nie ma w zwykłej siatce: to model za duży na
    // podgląd tak samo jak za dużo trójkątów.
    if (total > limits.maxTriangles || work > maxVertexWork) {
      throw ModelReadException(
        ModelProblem.tooManyTriangles,
        limit: limits.maxTriangles,
      );
    }
    if (nodes > _maxInstances) {
      throw const ModelReadException(ModelProblem.corrupted);
    }
  }
  var emitted = 0;
  for (final item in items) {
    _emit(parts, item.path ?? root, item.objectId, item.transform, out);
    emitted += counts['${item.path ?? root}#${item.objectId}'] ?? 0;
    yield 0.8 + 0.2 * emitted / math.max(1, total);
  }
}

/// Nazwa części w archiwum: bez ukośnika na początku, małymi literami (OPC nie rozróżnia
/// wielkości liter).
String _partName(String name) {
  var n = name.replaceAll(r'\', '/');
  while (n.startsWith('/')) {
    n = n.substring(1);
  }
  return n.toLowerCase();
}

/// Główna część modelu z `_rels/.rels`, a bez niego pierwsza `.model` w `3D/`.
String _rootModel(
  Map<String, ArchiveFile> entries,
  Uint8List Function(String name) read,
) {
  if (entries.containsKey('_rels/.rels')) {
    final rels = utf8.decode(read('_rels/.rels'), allowMalformed: true);
    try {
      for (final event in parseEvents(rels)) {
        if (event is XmlStartElementEvent &&
            _local(event.name) == 'Relationship') {
          final type = _attribute(event, 'Type') ?? '';
          final target = _attribute(event, 'Target');
          if (type.endsWith('/3dmodel') && target != null) {
            final name = _partName(target);
            if (entries.containsKey(name)) return name;
          }
        }
      }
    } on XmlException {
      // Uszkodzone relacje: zostaje szukanie po nazwie.
    }
  }
  final models = entries.keys.where((n) => n.endsWith('.model')).toList()
    ..sort();
  final in3d = models.where((n) => n.startsWith('3d/'));
  if (in3d.isNotEmpty) return in3d.first;
  if (models.isNotEmpty) return models.first;
  throw const ModelReadException(ModelProblem.corrupted);
}

String _local(String name) {
  final colon = name.indexOf(':');
  return colon < 0 ? name : name.substring(colon + 1);
}

String? _attribute(XmlStartElementEvent event, String local) {
  for (final a in event.attributes) {
    if (_local(a.name) == local) return a.value;
  }
  return null;
}

/// Odwołanie do obiektu (element `<build>` albo składowa).
final class _Ref {
  _Ref(this.objectId, this.transform, this.path);

  final int objectId;

  /// Macierz 4×3 wierszami (`m00 m01 m02 m10 … m32`); null: bez przekształcenia.
  final Float64List? transform;

  /// Część z obiektem (`p:path`); null: ta sama.
  final String? path;
}

final class _Object {
  _Object(this.pid, this.pindex);

  final int? pid;
  final int? pindex;
  final vertices = _Floats();
  final triangles = GrowableUint32();
  GrowableUint32? colors;
  final components = <_Ref>[];
}

final class _Floats {
  Float32List data = Float32List(3 * 256);
  int length = 0;

  void add(double value) {
    if (length == data.length) {
      data = Float32List(data.length * 2)..setAll(0, data);
    }
    data[length++] = value;
  }
}

/// Jedna część `.model`.
final class _Part {
  _Part(this.name);

  final String name;
  ModelUnit? unit;
  final objects = <int, _Object>{};
  final items = <_Ref>[];
  final _groups = <int, List<int>>{};

  Iterable<String> referencedParts() sync* {
    for (final object in objects.values) {
      for (final c in object.components) {
        if (c.path case final path?) yield path;
      }
    }
    for (final item in items) {
      if (item.path case final path?) yield path;
    }
  }

  Iterable<double> parse(Uint8List data) sync* {
    final events = <XmlEvent>[];
    final xml = XmlEventDecoder().startChunkedConversion(_Collect(events));
    final text = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(xml);
    final state = _ParseState(this);
    try {
      for (var at = 0; at < data.length; at += _chunk) {
        text.add(
          Uint8List.sublistView(data, at, math.min(data.length, at + _chunk)),
        );
        for (final event in events) {
          state.handle(event);
        }
        events.clear();
        yield math.min(1, (at + _chunk) / data.length);
      }
      text.close();
      for (final event in events) {
        state.handle(event);
      }
    } on XmlException {
      throw const ModelReadException(ModelProblem.corrupted);
    } on FormatException {
      throw const ModelReadException(ModelProblem.corrupted);
    }
    if (!state.sawModel) throw const ModelReadException(ModelProblem.corrupted);
  }
}

final class _Collect implements Sink<List<XmlEvent>> {
  _Collect(this.events);

  final List<XmlEvent> events;

  @override
  void add(List<XmlEvent> data) => events.addAll(data);

  @override
  void close() {}
}

final class _ParseState {
  _ParseState(this.part);

  final _Part part;
  _Object? object;
  List<int>? group;
  bool inBuild = false;
  bool sawModel = false;

  void handle(XmlEvent event) {
    if (event is XmlEndElementEvent) {
      switch (_local(event.name)) {
        case 'object':
          object = null;
        case 'basematerials' || 'colorgroup':
          group = null;
        case 'build':
          inBuild = false;
      }
      return;
    }
    if (event is! XmlStartElementEvent) return;
    final name = _local(event.name);
    switch (name) {
      case 'vertex':
        final o = object;
        if (o == null) return;
        var x = double.nan, y = double.nan, z = double.nan;
        for (final a in event.attributes) {
          switch (a.name) {
            case 'x':
              x = double.tryParse(a.value) ?? double.nan;
            case 'y':
              y = double.tryParse(a.value) ?? double.nan;
            case 'z':
              z = double.tryParse(a.value) ?? double.nan;
          }
        }
        o.vertices
          ..add(x)
          ..add(y)
          ..add(z);
      case 'triangle':
        final o = object;
        if (o == null) return;
        var v1 = -1, v2 = -1, v3 = -1;
        int? pid, p1;
        for (final a in event.attributes) {
          switch (a.name) {
            case 'v1':
              v1 = int.tryParse(a.value) ?? -1;
            case 'v2':
              v2 = int.tryParse(a.value) ?? -1;
            case 'v3':
              v3 = int.tryParse(a.value) ?? -1;
            case 'pid':
              pid = int.tryParse(a.value);
            case 'p1':
              p1 = int.tryParse(a.value);
          }
        }
        o.triangles
          ..add(v1 < 0 ? 0xFFFFFFFF : v1)
          ..add(v2 < 0 ? 0xFFFFFFFF : v2)
          ..add(v3 < 0 ? 0xFFFFFFFF : v3);
        final colors = part._groups[pid ?? o.pid];
        final color = colors == null
            ? 0
            : switch (p1 ?? o.pindex) {
                final i? when i >= 0 && i < colors.length => colors[i],
                _ => 0,
              };
        if (color != 0 && o.colors == null) {
          final filled = o.colors = GrowableUint32();
          for (var i = 0; i < o.triangles.length ~/ 3 - 1; i++) {
            filled.add(0);
          }
        }
        o.colors?.add(color);
      case 'object':
        final id = int.tryParse(_attribute(event, 'id') ?? '');
        if (id == null) return;
        final created = _Object(
          int.tryParse(_attribute(event, 'pid') ?? ''),
          int.tryParse(_attribute(event, 'pindex') ?? ''),
        );
        part.objects[id] = created;
        object = event.isSelfClosing ? null : created;
      case 'component':
        final ref = _ref(event);
        if (ref != null) object?.components.add(ref);
      case 'item':
        if (!inBuild) return;
        final ref = _ref(event);
        if (ref != null) part.items.add(ref);
      case 'build':
        inBuild = !event.isSelfClosing;
      case 'basematerials' || 'colorgroup':
        final id = int.tryParse(_attribute(event, 'id') ?? '');
        if (id == null) return;
        group = part._groups[id] = [];
      case 'base':
        group?.add(_color(_attribute(event, 'displaycolor')));
      case 'color':
        group?.add(_color(_attribute(event, 'color')));
      case 'model':
        sawModel = true;
        part.unit = switch (_attribute(event, 'unit')) {
          'micron' => ModelUnit.micron,
          'centimeter' => ModelUnit.centimeter,
          'meter' => ModelUnit.meter,
          'inch' => ModelUnit.inch,
          'foot' => ModelUnit.foot,
          _ => ModelUnit.millimeter,
        };
    }
  }

  _Ref? _ref(XmlStartElementEvent event) {
    final id = int.tryParse(_attribute(event, 'objectid') ?? '');
    if (id == null) return null;
    final path = _attribute(event, 'path');
    return _Ref(
      id,
      _matrix(_attribute(event, 'transform')),
      path == null || path.isEmpty ? null : _partName(path),
    );
  }
}

/// `#RRGGBB` albo `#RRGGBBAA` → 0xFFRRGGBB (przezroczystości nie pokazujemy); 0, gdy zły.
int _color(String? value) {
  if (value == null || !value.startsWith('#')) return 0;
  final hex = value.substring(1);
  if (hex.length != 6 && hex.length != 8) return 0;
  final rgb = int.tryParse(hex.substring(0, 6), radix: 16);
  return rgb == null ? 0 : 0xFF000000 | rgb;
}

Float64List? _matrix(String? value) {
  if (value == null) return null;
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.length != 12) {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  final m = Float64List(12);
  for (var i = 0; i < 12; i++) {
    final v = double.tryParse(parts[i]);
    if (v == null || !v.isFinite) {
      throw const ModelReadException(ModelProblem.corrupted);
    }
    m[i] = v;
  }
  return m;
}

/// Złożenie: najpierw [a], potem [b] (punkt jako wiersz: p × A × B).
Float64List? _compose(Float64List? a, Float64List? b) {
  if (a == null) return b;
  if (b == null) return a;
  final c = Float64List(12);
  for (var r = 0; r < 4; r++) {
    for (var k = 0; k < 3; k++) {
      var sum = r == 3 ? b[9 + k] : 0.0;
      for (var j = 0; j < 3; j++) {
        sum += a[r * 3 + j] * b[j * 3 + k];
      }
      c[r * 3 + k] = sum;
    }
  }
  return c;
}

void _emit(
  Map<String, _Part> parts,
  String part,
  int id,
  Float64List? transform,
  MeshBuilder out,
) {
  final object = parts[part]!.objects[id]!;
  final vertexCount = object.vertices.length ~/ 3;
  if (object.triangles.length > 0) {
    final p = object.vertices.data;
    // Do siatki trafiają tylko wierzchołki trójkątów, przy pierwszym użyciu.
    final map = Uint32List(vertexCount)..fillRange(0, vertexCount, _unmapped);
    final m = transform;
    int vertex(int v) {
      final known = map[v];
      if (known != _unmapped) return known;
      final x = p[v * 3], y = p[v * 3 + 1], z = p[v * 3 + 2];
      return map[v] = m == null
          ? out.addVertex(x, y, z)
          : out.addVertex(
              x * m[0] + y * m[3] + z * m[6] + m[9],
              x * m[1] + y * m[4] + z * m[7] + m[10],
              x * m[2] + y * m[5] + z * m[8] + m[11],
            );
    }

    // Odbicie lustrzane odwraca kolejność wierzchołków (strona zewnętrzna).
    final mirrored =
        m != null &&
        m[0] * (m[4] * m[8] - m[5] * m[7]) -
                m[1] * (m[3] * m[8] - m[5] * m[6]) +
                m[2] * (m[3] * m[7] - m[4] * m[6]) <
            0;
    final t = object.triangles;
    final colors = object.colors;
    for (var i = 0; i < t.length ~/ 3; i++) {
      final a = t[i * 3], b = t[i * 3 + 1], c = t[i * 3 + 2];
      if (a >= vertexCount || b >= vertexCount || c >= vertexCount) {
        out.skipped++;
        continue;
      }
      final color = colors == null || i >= colors.length ? 0 : colors[i];
      final va = vertex(a), vb = vertex(b), vc = vertex(c);
      if (mirrored) {
        out.addTriangle(va, vc, vb, color);
      } else {
        out.addTriangle(va, vb, vc, color);
      }
    }
  }
  for (final c in object.components) {
    _emit(
      parts,
      c.path ?? part,
      c.objectId,
      _compose(c.transform, transform),
      out,
    );
  }
}
