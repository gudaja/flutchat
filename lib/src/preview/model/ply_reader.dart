import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_text.dart';

enum _Type { int8, uint8, int16, uint16, int32, uint32, float32, float64 }

const _typeNames = {
  'char': _Type.int8, 'int8': _Type.int8, 'uchar': _Type.uint8, //
  'uint8': _Type.uint8, 'short': _Type.int16, 'int16': _Type.int16,
  'ushort': _Type.uint16, 'uint16': _Type.uint16, 'int': _Type.int32,
  'int32': _Type.int32, 'uint': _Type.uint32, 'uint32': _Type.uint32,
  'float': _Type.float32, 'float32': _Type.float32, 'double': _Type.float64,
  'float64': _Type.float64,
};

int _size(_Type t) => switch (t) {
  _Type.int8 || _Type.uint8 => 1,
  _Type.int16 || _Type.uint16 => 2,
  _Type.int32 || _Type.uint32 || _Type.float32 => 4,
  _Type.float64 => 8,
};

final class _Property {
  _Property(this.name, this.type, [this.countType]);

  final String name;
  final _Type type;

  /// Typ liczby elementów listy; null dla zwykłej wartości.
  final _Type? countType;
}

final class _Element {
  _Element(this.name, this.count);

  final String name;
  final int count;
  final properties = <_Property>[];

  /// Najmniejszy rozmiar jednego elementu w pliku binarnym (listy puste).
  int get minBinarySize =>
      properties.fold(0, (sum, p) => sum + _size(p.countType ?? p.type));
}

/// Odczyt jednej wartości (binarnie albo tekstem).
abstract interface class _Values {
  bool get atEnd;
  double read(_Type type);
}

final class _BinaryValues implements _Values {
  _BinaryValues(Uint8List bytes, this.pos, this.endian)
    : data = ByteData.sublistView(bytes);

  final ByteData data;
  final Endian endian;
  int pos;

  @override
  bool get atEnd => pos >= data.lengthInBytes;

  @override
  double read(_Type type) {
    final size = _size(type);
    if (pos + size > data.lengthInBytes) throw const _Truncated();
    final at = pos;
    pos += size;
    return switch (type) {
      _Type.int8 => data.getInt8(at).toDouble(),
      _Type.uint8 => data.getUint8(at).toDouble(),
      _Type.int16 => data.getInt16(at, endian).toDouble(),
      _Type.uint16 => data.getUint16(at, endian).toDouble(),
      _Type.int32 => data.getInt32(at, endian).toDouble(),
      _Type.uint32 => data.getUint32(at, endian).toDouble(),
      _Type.float32 => data.getFloat32(at, endian),
      _Type.float64 => data.getFloat64(at, endian),
    };
  }
}

final class _TextValues implements _Values {
  _TextValues(this.scanner);

  final ByteScanner scanner;

  @override
  bool get atEnd {
    final s = scanner;
    while (!s.atEnd && s.bytes[s.pos] <= 0x20) {
      s.pos++;
    }
    return s.atEnd;
  }

  @override
  double read(_Type type) {
    if (!scanner.nextToken()) throw const _Truncated();
    return scanner.tokenDouble();
  }
}

final class _Truncated implements Exception {
  const _Truncated();
}

/// PLY tekstowy i binarny (obie kolejności bajtów): wierzchołki z kolorami (`red`, `green`,
/// `blue`, też `diffuse_*`; bajty albo liczby 0–1), ściany jako wielokąty, inne elementy
/// pomijane. Liczby elementów z nagłówka nie rezerwują pamięci. Oddaje postęp 0–1.
Iterable<double> readPly(Uint8List bytes, MeshBuilder out) sync* {
  final header = _header(bytes);
  final (format, elements, dataStart) = header;
  final _Values values = switch (format) {
    'ascii' => _TextValues(ByteScanner(bytes, dataStart)),
    'binary_little_endian' => _BinaryValues(bytes, dataStart, Endian.little),
    'binary_big_endian' => _BinaryValues(bytes, dataStart, Endian.big),
    _ => throw const ModelReadException(ModelProblem.corrupted),
  };
  // Bez ścian (np. chmura punktów ze skanera) nie ma czego pokazać: bez czytania
  // milionów wierzchołków do pamięci.
  final hasFaces = elements.any(
    (e) =>
        e.name == 'face' &&
        e.count > 0 &&
        e.properties.any(
          (p) =>
              (p.name == 'vertex_indices' || p.name == 'vertex_index') &&
              p.countType != null,
        ),
  );
  if (!hasFaces) throw const ModelReadException(ModelProblem.empty);
  final vertices = GrowableUint32();
  GrowableUint32? colors;
  final polygon = <int>[];
  final polygonColors = <int>[];
  var processed = 0;
  try {
    for (final element in elements) {
      final isVertex = element.name == 'vertex';
      final isFace = element.name == 'face';
      final props = element.properties;
      final xyz = [
        for (final axis in ['x', 'y', 'z'])
          props.indexWhere((p) => p.name == axis && p.countType == null),
      ];
      final rgb = [
        for (final channel in ['red', 'green', 'blue'])
          props.indexWhere(
            (p) =>
                (p.name == channel || p.name == 'diffuse_$channel') &&
                p.countType == null,
          ),
      ];
      final hasColor = rgb.every((i) => i >= 0);
      final list = props.indexWhere(
        (p) =>
            (p.name == 'vertex_indices' || p.name == 'vertex_index') &&
            p.countType != null,
      );
      if (isVertex && xyz.any((i) => i < 0)) {
        throw const ModelReadException(ModelProblem.corrupted);
      }
      // Za mało bajtów na zapowiedzianą liczbę: czytamy, co jest, i zgłaszamy obcięcie.
      if (values is _BinaryValues &&
          element.count * element.minBinarySize > bytes.length - values.pos) {
        out.truncated = true;
      }
      final row = Float64List(props.length);
      for (var i = 0; i < element.count; i++) {
        if (values.atEnd) throw const _Truncated();
        polygon.clear();
        for (var p = 0; p < props.length; p++) {
          final prop = props[p];
          final countType = prop.countType;
          if (countType == null) {
            row[p] = values.read(prop.type);
            continue;
          }
          final count = values.read(countType);
          if (!(count >= 0) || count > 1 << 16) {
            throw const ModelReadException(ModelProblem.corrupted);
          }
          for (var k = 0; k < count; k++) {
            final v = values.read(prop.type);
            if (isFace && p == list) {
              final index = v.isFinite ? v.toInt() : -1;
              polygon.add(index);
            }
          }
        }
        if (isVertex) {
          vertices.add(out.addVertex(row[xyz[0]], row[xyz[1]], row[xyz[2]]));
          if (hasColor) {
            final c = colors ??= GrowableUint32();
            final floats =
                props[rgb[0]].type == _Type.float32 ||
                props[rgb[0]].type == _Type.float64;
            int channel(double v) =>
                v.isNaN ? 0 : (floats ? v * 255 : v).round().clamp(0, 255);
            c.add(
              0xFF000000 |
                  channel(row[rgb[0]]) << 16 |
                  channel(row[rgb[1]]) << 8 |
                  channel(row[rgb[2]]),
            );
          }
        } else if (isFace && list >= 0) {
          _face(polygon, polygonColors, vertices, colors, out);
        }
        if (++processed % readerStep == 0) {
          yield math.min(1, processed / _total(elements));
        }
      }
    }
  } on _Truncated {
    out.truncated = true;
  }
}

int _total(List<_Element> elements) =>
    math.max(1, elements.fold(0, (sum, e) => sum + e.count));

void _face(
  List<int> polygon,
  List<int> polygonColors,
  GrowableUint32 vertices,
  GrowableUint32? colors,
  MeshBuilder out,
) {
  polygonColors.clear();
  for (var k = 0; k < polygon.length; k++) {
    final index = polygon[k];
    if (index < 0 || index >= vertices.length) {
      out.skipped++;
      return;
    }
    polygon[k] = vertices[index];
    polygonColors.add(colors == null ? 0 : colors[index]);
  }
  if (polygon.length < 3) {
    out.skipped++;
    return;
  }
  final color = averageColor(polygonColors);
  triangulatePolygon(
    polygon,
    out.coordinate,
    (a, b, c) => out.addTriangle(a, b, c, color),
  );
}

/// Nagłówek: format, elementy i początek danych.
(String, List<_Element>, int) _header(Uint8List bytes) {
  if (!startsWithWord(bytes, 'ply')) {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  final s = ByteScanner(bytes, 0, math.min(bytes.length, 1 << 16));
  String? format;
  final elements = <_Element>[];
  s.skipLine();
  while (!s.atEnd) {
    if (!s.nextTokenInLine()) {
      s.skipLine();
      continue;
    }
    if (s.tokenIs('end_header')) {
      s.skipLine();
      if (format == null) break;
      return (format, elements, s.pos);
    } else if (s.tokenIs('format')) {
      if (s.nextTokenInLine()) format = s.tokenString();
    } else if (s.tokenIs('element')) {
      final name = s.nextTokenInLine() ? s.tokenString() : '';
      final count = s.nextTokenInLine() ? s.tokenInt() : null;
      if (count == null || count < 0) break;
      elements.add(_Element(name, count));
    } else if (s.tokenIs('property')) {
      if (elements.isEmpty || !s.nextTokenInLine()) break;
      if (s.tokenIs('list')) {
        final countType = s.nextTokenInLine()
            ? _typeNames[s.tokenString()]
            : null;
        final type = s.nextTokenInLine() ? _typeNames[s.tokenString()] : null;
        final name = s.nextTokenInLine() ? s.tokenString() : null;
        if (countType == null || type == null || name == null) break;
        elements.last.properties.add(_Property(name, type, countType));
      } else {
        final type = _typeNames[s.tokenString()];
        final name = s.nextTokenInLine() ? s.tokenString() : null;
        if (type == null || name == null) break;
        elements.last.properties.add(_Property(name, type));
      }
    }
    s.skipLine();
  }
  throw const ModelReadException(ModelProblem.corrupted);
}
