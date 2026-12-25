import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/dxf_tags.dart';

/// Pliki DXF do testów: grupy (kod, wartość) zapisane jako tekst albo binarnie.
final class DxfWriter {
  DxfWriter({this.version = 'AC1015', this.codepage = 'ANSI_1252', this.units});

  final String version;
  final String codepage;
  final int? units;

  final _tags = <(int, Object)>[];
  final _header = <(int, Object)>[];
  final _tables = <(int, Object)>[];
  final _blocks = <(int, Object)>[];
  final _entities = <(int, Object)>[];
  final _objects = <(int, Object)>[];

  /// Dodatkowa zmienna nagłówka.
  void header(String name, List<(int, Object)> values) {
    _header
      ..add((9, name))
      ..addAll(values);
  }

  void layer(
    String name, {
    int color = 7,
    bool frozen = false,
    String linetype = 'CONTINUOUS',
    int? trueColor,
    int? lineweight,
  }) {
    _layers.add([
      (0, 'LAYER'),
      (2, name),
      (70, frozen ? 1 : 0),
      (62, color),
      if (trueColor != null) (420, trueColor),
      (6, linetype),
      if (lineweight != null) (370, lineweight),
    ]);
  }

  void linetype(String name, List<double> pattern) {
    _linetypes.add([
      (0, 'LTYPE'),
      (2, name),
      (70, 0),
      (3, name),
      (72, 65),
      (73, pattern.length),
      (40, pattern.fold<double>(0, (a, b) => a + b.abs())),
      for (final p in pattern) ...[(49, p), (74, 0)],
    ]);
  }

  /// Styl wymiarowania; [scale] i [arrow] pominięte jak w eksporcie wartości domyślnych.
  void dimStyle(String name, {double? scale, double? arrow}) {
    _dimStyles.add([
      (0, 'DIMSTYLE'),
      (2, name),
      (70, 0),
      if (scale != null) (40, scale),
      if (arrow != null) (41, arrow),
    ]);
  }

  void style(String name, {String font = 'txt', double height = 0}) {
    _styles.add([
      (0, 'STYLE'),
      (2, name),
      (70, 0),
      (40, height),
      (41, 1.0),
      (50, 0.0),
      (71, 0),
      (3, font),
    ]);
  }

  final _layers = <List<(int, Object)>>[];
  final _linetypes = <List<(int, Object)>>[];
  final _styles = <List<(int, Object)>>[];
  final _dimStyles = <List<(int, Object)>>[];

  /// Blok [name] z bazą ([bx], [by]) i elementami [entities] (każdy zaczyna się od (0, typ)).
  void block(
    String name,
    List<(int, Object)> entities, {
    double bx = 0,
    double by = 0,
    int flags = 0,
    String? owner,
  }) {
    _blocks.addAll([
      (0, 'BLOCK'),
      if (owner != null) (330, owner),
      (8, '0'),
      (2, name),
      (70, flags),
      (10, bx),
      (20, by),
      (30, 0.0),
      (3, name),
      ...entities,
      (0, 'ENDBLK'),
      (8, '0'),
    ]);
  }

  void entity(List<(int, Object)> tags) => _entities.addAll(tags);

  /// Własna tabela (np. BLOCK_RECORD) na końcu sekcji TABLES.
  void table(List<(int, Object)> tags) => _tables.addAll(tags);
  void object(List<(int, Object)> tags) => _objects.addAll(tags);
  void raw(List<(int, Object)> tags) => _tags.addAll(tags);

  List<(int, Object)> tags() => [
    (0, 'SECTION'),
    (2, 'HEADER'),
    (9, r'$ACADVER'),
    (1, version),
    (9, r'$DWGCODEPAGE'),
    (3, codepage),
    if (units != null) ...[(9, r'$INSUNITS'), (70, units!)],
    ..._header,
    (0, 'ENDSEC'),
    (0, 'SECTION'),
    (2, 'TABLES'),
    (0, 'TABLE'),
    (2, 'LTYPE'),
    for (final l in _linetypes) ...l,
    (0, 'ENDTAB'),
    (0, 'TABLE'),
    (2, 'LAYER'),
    for (final l in _layers) ...l,
    (0, 'ENDTAB'),
    (0, 'TABLE'),
    (2, 'STYLE'),
    for (final l in _styles) ...l,
    (0, 'ENDTAB'),
    if (_dimStyles.isNotEmpty) ...[
      (0, 'TABLE'),
      (2, 'DIMSTYLE'),
      for (final l in _dimStyles) ...l,
      (0, 'ENDTAB'),
    ],
    ..._tables,
    (0, 'ENDSEC'),
    (0, 'SECTION'),
    (2, 'BLOCKS'),
    ..._blocks,
    (0, 'ENDSEC'),
    (0, 'SECTION'),
    (2, 'ENTITIES'),
    ..._entities,
    (0, 'ENDSEC'),
    if (_objects.isNotEmpty) ...[
      (0, 'SECTION'),
      (2, 'OBJECTS'),
      ..._objects,
      (0, 'ENDSEC'),
    ],
    ..._tags,
    (0, 'EOF'),
  ];

  /// DXF tekstowy; teksty w [encoding] (domyślnie UTF-8 od AC1021, inaczej Latin-1 bajtów
  /// podanych jako znaki).
  Uint8List text({Encoding? encoding, String newline = '\r\n'}) => dxfTextBytes(
    tags(),
    encoding: encoding ?? _defaultEncoding,
    newline: newline,
  );

  Encoding get _defaultEncoding =>
      int.parse(version.substring(2, 6)) >= 1021 ? utf8 : latin1;

  /// DXF binarny (kody 2-bajtowe od R13, 1-bajtowe dla R12).
  Uint8List binary({Encoding? encoding}) => dxfBinary(
    tags(),
    encoding: encoding ?? _defaultEncoding,
    wideCodes: version != 'AC1009',
  );
}

String _format(int code, Object value) {
  if (value is double) {
    final kind = dxfValueKind(code);
    if (kind == DxfValueKind.real) {
      final s = value.toString();
      return s;
    }
    return value.round().toString();
  }
  return value.toString();
}

Uint8List dxfTextBytes(
  List<(int, Object)> tags, {
  Encoding encoding = utf8,
  String newline = '\r\n',
}) {
  final out = BytesBuilder();
  for (final (code, value) in tags) {
    out
      ..add(ascii.encode('${code.toString().padLeft(3)}$newline'))
      ..add(encoding.encode(_format(code, value)))
      ..add(ascii.encode(newline));
  }
  return out.takeBytes();
}

Uint8List dxfBinary(
  List<(int, Object)> tags, {
  Encoding encoding = utf8,
  bool wideCodes = true,
}) {
  final out = BytesBuilder()..add(latin1.encode(dxfBinarySentinel));
  final data = ByteData(8);
  for (final (code, value) in tags) {
    if (wideCodes) {
      data.setInt16(0, code, Endian.little);
      out.add(data.buffer.asUint8List(0, 2));
    } else if (code < 255) {
      out.addByte(code);
    } else {
      out.addByte(255);
      data.setInt16(0, code, Endian.little);
      out.add(data.buffer.asUint8List(0, 2));
    }
    final kind = dxfValueKind(code)!;
    switch (kind) {
      case DxfValueKind.string:
        out
          ..add(encoding.encode(value.toString()))
          ..addByte(0);
      case DxfValueKind.real:
        data.setFloat64(0, (value as num).toDouble(), Endian.little);
        out.add(data.buffer.asUint8List(0, 8));
      case DxfValueKind.int16:
        data.setInt16(0, (value as num).toInt(), Endian.little);
        out.add(data.buffer.asUint8List(0, 2));
      case DxfValueKind.int32:
        data.setInt32(0, (value as num).toInt(), Endian.little);
        out.add(data.buffer.asUint8List(0, 4));
      case DxfValueKind.int64:
        data.setInt64(0, (value as num).toInt(), Endian.little);
        out.add(data.buffer.asUint8List(0, 8));
      case DxfValueKind.boolean:
        out.addByte((value as num).toInt());
      case DxfValueKind.binary:
        final bytes = value as List<int>;
        out
          ..addByte(bytes.length)
          ..add(bytes);
    }
  }
  return out.takeBytes();
}

/// Elementy pomocnicze.
List<(int, Object)> dxfLine(
  double x1,
  double y1,
  double x2,
  double y2, {
  String layer = '0',
  int? color,
}) => [
  (0, 'LINE'),
  (8, layer),
  if (color != null) (62, color),
  (10, x1),
  (20, y1),
  (30, 0.0),
  (11, x2),
  (21, y2),
  (31, 0.0),
];

List<(int, Object)> dxfCircle(
  double x,
  double y,
  double r, {
  String layer = '0',
  int? color,
}) => [
  (0, 'CIRCLE'),
  (8, layer),
  if (color != null) (62, color),
  (10, x),
  (20, y),
  (30, 0.0),
  (40, r),
];

List<(int, Object)> dxfArc(
  double x,
  double y,
  double r,
  double start,
  double end, {
  String layer = '0',
}) => [
  (0, 'ARC'),
  (8, layer),
  (10, x),
  (20, y),
  (30, 0.0),
  (40, r),
  (50, start),
  (51, end),
];

List<(int, Object)> dxfTextEntity(
  String text,
  double x,
  double y,
  double height, {
  String layer = '0',
  int? color,
}) => [
  (0, 'TEXT'),
  (8, layer),
  if (color != null) (62, color),
  (10, x),
  (20, y),
  (30, 0.0),
  (40, height),
  (1, text),
];

List<(int, Object)> dxfInsert(
  String block,
  double x,
  double y, {
  double scale = 1,
  double rotation = 0,
  String layer = '0',
  int? color,
  int columns = 1,
  int rows = 1,
  double columnSpacing = 0,
  double rowSpacing = 0,
}) => [
  (0, 'INSERT'),
  (8, layer),
  if (color != null) (62, color),
  (2, block),
  (10, x),
  (20, y),
  (30, 0.0),
  (41, scale),
  (42, scale),
  (43, scale),
  (50, rotation),
  if (columns != 1 || rows != 1) ...[
    (70, columns),
    (71, rows),
    (44, columnSpacing),
    (45, rowSpacing),
  ],
];

List<(int, Object)> dxfLwPolyline(
  List<(double, double, double)> vertices, {
  bool closed = false,
  String layer = '0',
  double? width,
}) => [
  (0, 'LWPOLYLINE'),
  (8, layer),
  (90, vertices.length),
  (70, closed ? 1 : 0),
  if (width != null) (43, width),
  for (final (x, y, bulge) in vertices) ...[
    (10, x),
    (20, y),
    if (bulge != 0) (42, bulge),
  ],
];
