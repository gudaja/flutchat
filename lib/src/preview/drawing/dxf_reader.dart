import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/dxf_entities.dart';
import 'package:flutchat/src/preview/drawing/dxf_tags.dart';

/// Oddawanie wątku w trakcie długiej pracy (web, gdzie wszystko idzie w wątku interfejsu)
/// i przerwanie po zamknięciu podglądu. W osobnym wątku (isolate) nie jest potrzebne.
class DrawingPacer {
  DrawingPacer({this.slice = const Duration(milliseconds: 12)});

  final Duration slice;
  final _watch = Stopwatch()..start();
  int _ticks = 0;

  bool _cancelled = false;
  final _onCancel = <void Function()>[];

  /// Ustawione przez właściciela, gdy wynik nie jest już potrzebny.
  bool get cancelled => _cancelled;
  set cancelled(bool value) {
    if (!value || _cancelled) {
      _cancelled = value;
      return;
    }
    _cancelled = true;
    final listeners = List.of(_onCancel);
    _onCancel.clear();
    for (final listener in listeners) {
      listener();
    }
  }

  /// [listener] dostaje wiadomość o przerwaniu (np. przerwanie czytnika z własnym
  /// znacznikiem); od razu, gdy już przerwano.
  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _onCancel.add(listener);
    }
  }

  /// Czy pora oddać wątek (sprawdza zegar co kilkaset wywołań).
  bool get due {
    if (++_ticks & 255 != 0) return false;
    return _watch.elapsed >= slice;
  }

  Future<void> pause() async {
    await Future<void>.delayed(Duration.zero);
    _watch.reset();
    if (cancelled) throw const DrawingCancelled();
  }
}

/// Wczytywanie przerwane przez zamknięcie podglądu.
final class DrawingCancelled implements Exception {
  const DrawingCancelled();
}

/// Plik nie jest DXF (żadnej sekcji).
final class DxfFormatError implements Exception {
  const DxfFormatError();
}

/// Odczytany DXF bez elementów przestrzeni modelu i papieru (te idą strumieniem do
/// [DxfReader.read]).
final class DxfDocument {
  String? version;
  String? codepage;
  int? insUnits;
  double ltScale = 1;
  int lwDefault = 25;
  double dimArrow = 0.18;
  double dimScale = 1;

  /// Rozmiar strzałki (DIMASZ × DIMSCALE) stylów wymiarowania; nazwy wielkimi literami.
  final dimStyles = <String, double>{};
  bool binary = false;

  /// Plik urwany albo uszkodzony w środku: pokazujemy odczytaną część.
  bool truncated = false;

  /// Teksty w nieobsługiwanej stronie kodowej.
  bool unsupportedCodepage = false;
  bool invalidCharacters = false;

  final layers = <String, DxfLayer>{};
  final linetypes = <String, DxfLinetype>{};
  final styles = <String, DxfTextStyle>{};
  final blocks = <String, DxfBlock>{};

  /// Uchwyt rekordu bloku → uchwyt układu (BLOCK_RECORD, kod 340).
  final recordLayouts = <String, String>{};

  /// Uchwyt rekordu bloku → nazwa bloku.
  final recordNames = <String, String>{};

  /// Uchwyt układu → układ.
  final layouts = <String, DxfLayout>{};
}

/// Bufor rekordu: grupy od jednego kodu 0 do następnego.
final class _Record {
  _Record(this.tokens);
  final DxfTokenizer tokens;
  late DxfTextDecoder decoder;

  int length = 0;
  Int32List codes = Int32List(256);
  Float64List numbers = Float64List(256);
  Int32List starts = Int32List(256);
  Int32List ends = Int32List(256);

  void clear() => length = 0;

  void add() {
    if (length == codes.length) {
      final size = codes.length * 2;
      codes = Int32List(size)..setAll(0, codes);
      numbers = Float64List(size)..setAll(0, numbers);
      starts = Int32List(size)..setAll(0, starts);
      ends = Int32List(size)..setAll(0, ends);
    }
    codes[length] = tokens.code;
    numbers[length] = tokens.number;
    starts[length] = tokens.start;
    ends[length] = tokens.end;
    length++;
  }

  /// Wartość tekstowa grupy [i].
  String str(int i) => decoder.decode(tokens.bytes, starts[i], ends[i]);

  /// Wartość tekstowa ASCII wielkimi literami (nazwy, uchwyty).
  String key(int i) =>
      decoder.decode(tokens.bytes, starts[i], ends[i]).trim().toUpperCase();

  double num(int i) => numbers[i];
  int integer(int i) {
    final v = numbers[i];
    return v.isFinite ? v.truncate() : 0;
  }

  /// Pierwsza grupa z kodem [code] (od [from]); -1, gdy jej nie ma.
  int find(int code, [int from = 0]) {
    for (var i = from; i < length; i++) {
      if (codes[i] == code) return i;
    }
    return -1;
  }

  String? stringOf(int code) {
    final i = find(code);
    return i < 0 ? null : str(i);
  }

  /// Liczba z grupy [code]; [fallback], gdy grupy nie ma. Wartość nieczytelna zostaje
  /// NaN: element z nią jest liczony jako błędny, a nie rysowany w zgadniętym miejscu.
  double numberOf(int code, double fallback) {
    final i = find(code);
    return i < 0 ? fallback : numbers[i];
  }

  int intOf(int code, int fallback) {
    final i = find(code);
    if (i < 0 || !numbers[i].isFinite) return fallback;
    return numbers[i].truncate();
  }
}

/// Czytnik DXF (tekstowy i binarny, R12 do bieżących wersji). Nagłówek, tabele, bloki
/// i układy trafiają do [document]; elementy przestrzeni modelu z sekcji ENTITIES do
/// `onEntity` po kolei (bez zapamiętywania całego pliku), chyba że bloki są w pliku dopiero
/// po nich; elementy arkusza po przeczytaniu całości.
final class DxfReader {
  DxfReader(Uint8List bytes, {this.pacer})
    : _tokens = DxfTokenizer(bytes),
      document = DxfDocument() {
    _record = _Record(_tokens)..decoder = DxfTextDecoder.forFile();
    document.binary = _tokens.binary;
  }

  final DxfTokenizer _tokens;
  final DrawingPacer? pacer;
  final DxfDocument document;
  late final _Record _record;

  String? _section;
  DxfBlock? _block;
  bool _blocksRead = false;
  final _pending = <DxfEntity>[];
  void Function(DxfEntity entity)? _onEntity;

  /// Otwarta POLYLINE (zbiera VERTEX do SEQEND) albo INSERT z atrybutami.
  _OpenComplex? _open;

  /// Liczba odczytanych elementów (na poziomie pliku i w blokach).
  int entityCount = 0;

  /// Czyta cały plik. Elementy przestrzeni modelu i papieru dostaje [onEntity]; przy
  /// blokach zapisanych po sekcji ENTITIES dopiero po przeczytaniu całości.
  Future<DxfDocument> read(void Function(DxfEntity entity) onEntity) async {
    _onEntity = onEntity;
    String? type;
    var sections = 0;
    var sawEof = false;
    final record = _record;
    while (true) {
      final more = _tokens.next();
      if (!more || _tokens.code == 0) {
        if (type != null) {
          if (type == 'SECTION') sections++;
          _handle(type);
        }
        if (!more) break;
        type = _tokens.upperAscii();
        record.clear();
        if (type == 'EOF') {
          type = null;
          sawEof = true;
          break;
        }
        final pacer = this.pacer;
        if (pacer != null && pacer.due) await pacer.pause();
        continue;
      }
      if (type == null) {
        // Grupy przed pierwszym kodem 0 (np. komentarz 999) pomijamy.
        continue;
      }
      record.add();
    }
    _closeComplex();
    if (sections == 0) throw const DxfFormatError();
    // Bez znacznika EOF: plik urwany między sekcjami (zapisujący zawsze go dodają).
    if (_tokens.broken || !sawEof) document.truncated = true;
    document.invalidCharacters = _record.decoder.sawInvalid;
    for (final entity in _pending) {
      onEntity(entity);
    }
    _pending.clear();
    return document;
  }

  void _handle(String type) {
    final r = _record;
    switch (type) {
      case 'SECTION':
        _closeComplex();
        final name = r.find(2);
        _section = name < 0 ? null : r.key(name);
        if (_section == 'HEADER') _readHeader();
        return;
      case 'ENDSEC':
        _closeComplex();
        if (_section == 'BLOCKS') _blocksRead = true;
        _section = null;
        return;
    }
    switch (_section) {
      case 'TABLES':
        _tableRecord(type);
      case 'BLOCKS':
        _blockRecord(type);
      case 'ENTITIES':
        _entityRecord(type, toBlock: null);
      case 'OBJECTS':
        if (type == 'LAYOUT') _layout();
    }
  }

  void _readHeader() {
    final r = _record;
    final doc = document;
    String? variable;
    for (var i = 0; i < r.length; i++) {
      final code = r.codes[i];
      if (code == 9) {
        variable = r.key(i);
        continue;
      }
      switch (variable) {
        case r'$ACADVER' when code == 1:
          doc.version = r.key(i);
        case r'$DWGCODEPAGE' when code == 3:
          doc.codepage = r.str(i).trim();
        case r'$INSUNITS' when code == 70:
          doc.insUnits = r.integer(i);
        case r'$LTSCALE' when code == 40:
          final v = r.num(i);
          if (v.isFinite && v > 0) doc.ltScale = v;
        case r'$LWDEFAULT' when code == 370:
          doc.lwDefault = r.integer(i);
        case r'$DIMASZ' when code == 40:
          final v = r.num(i);
          if (v.isFinite && v >= 0) doc.dimArrow = v;
        case r'$DIMSCALE' when code == 40:
          final v = r.num(i);
          if (v.isFinite && v > 0) doc.dimScale = v;
      }
    }
    r.decoder = DxfTextDecoder.forFile(
      acadVersion: doc.version,
      codepage: doc.codepage,
    );
    doc.unsupportedCodepage = r.decoder.unsupported;
  }

  void _tableRecord(String type) {
    final r = _record;
    if (type == 'TABLE' || type == 'ENDTAB') return;
    final nameAt = r.find(2);
    if (nameAt < 0) return;
    final name = r.str(nameAt).trim();
    switch (type) {
      case 'LAYER':
        final layer = DxfLayer(name);
        final color = r.intOf(62, 7);
        layer
          ..color = color == 0 ? 7 : color.abs()
          ..off = color < 0
          ..frozen = r.intOf(70, 0) & 1 != 0
          ..linetype = (r.stringOf(6) ?? 'CONTINUOUS').trim()
          ..lineweight = r.intOf(370, -3);
        final tc = r.find(420);
        if (tc >= 0) layer.trueColor = r.integer(tc) & 0xFFFFFF;
        document.layers[name.toUpperCase()] = layer;
      case 'LTYPE':
        final pattern = <double>[];
        for (var i = 0; i < r.length; i++) {
          if (r.codes[i] == 49) {
            final v = r.num(i);
            if (v.isFinite) pattern.add(v);
          }
        }
        document.linetypes[name.toUpperCase()] = DxfLinetype(name, pattern);
      case 'STYLE':
        final style = DxfTextStyle(name)
          ..font = (r.stringOf(3) ?? '').trim()
          ..fixedHeight = r.numberOf(40, 0)
          ..widthFactor = r.numberOf(41, 1)
          ..oblique = r.numberOf(50, 0)
          ..generation = r.intOf(71, 0);
        // Rozszerzone dane ACAD: nazwa rodziny i styl kroju TrueType.
        final app = r.find(1001);
        if (app >= 0) {
          final family = r.find(1000, app);
          if (family >= 0) style.family = r.str(family).trim();
          final flags = r.find(1071, app);
          if (flags >= 0) {
            final f = r.integer(flags);
            style
              ..italic = f & 0x1000000 != 0
              ..bold = f & 0x2000000 != 0;
          }
        }
        document.styles[name.toUpperCase()] = style;
      case 'DIMSTYLE':
        // Eksport pomija wartości domyślne. Skala 0 (opisowa) nie zmienia rozmiaru.
        final scale = r.numberOf(40, 1);
        final size = r.numberOf(41, 0.18) * (scale == 0 ? 1 : scale);
        if (size.isFinite && size >= 0) {
          document.dimStyles.putIfAbsent(name.toUpperCase(), () => size);
        }
      case 'BLOCK_RECORD':
        final handle = r.find(5);
        if (handle < 0) return;
        final h = r.key(handle);
        document.recordNames[h] = name;
        final layout = r.find(340);
        if (layout >= 0) document.recordLayouts[h] = r.key(layout);
    }
  }

  void _blockRecord(String type) {
    final r = _record;
    if (type == 'BLOCK') {
      _closeComplex();
      final nameAt = r.find(2);
      final name = nameAt < 0 ? '' : r.str(nameAt).trim();
      final block = DxfBlock(
        name,
        _finite(r.numberOf(10, 0)),
        _finite(r.numberOf(20, 0)),
        _finite(r.numberOf(30, 0)),
        r.intOf(70, 0),
      );
      final owner = _owner(r);
      if (owner != null) block.recordHandle = owner;
      _block = block;
      // Pierwsza definicja wygrywa (jak w AutoCAD przy powtórzonej nazwie).
      document.blocks.putIfAbsent(name.toUpperCase(), () => block);
      return;
    }
    if (type == 'ENDBLK') {
      _closeComplex();
      _block = null;
      return;
    }
    final block = _block;
    if (block != null) _entityRecord(type, toBlock: block);
  }

  void _layout() {
    final r = _record;
    String? subclass;
    String? name;
    String? record;
    String? handle;
    int? units;
    var tab = 0;
    var depth = 0;
    for (var i = 0; i < r.length; i++) {
      final code = r.codes[i];
      if (code == 102) {
        depth += r.str(i).startsWith('{') ? 1 : -1;
        continue;
      }
      if (depth > 0) continue;
      switch (code) {
        case 5:
          handle = r.key(i);
        case 100:
          subclass = r.str(i).trim();
        case 1 when subclass == 'AcDbLayout':
          name = r.str(i).trim();
        case 71 when subclass == 'AcDbLayout':
          tab = r.integer(i);
        case 72 when subclass == 'AcDbPlotSettings':
          units = r.integer(i);
        case 330 when subclass == 'AcDbLayout':
          record = r.key(i);
      }
    }
    if (handle == null || name == null) return;
    document.layouts[handle] = DxfLayout(name, tab, record, units);
  }

  void _closeComplex() {
    final open = _open;
    if (open == null) return;
    _open = null;
    _emit(open.finish(), open.block);
  }

  void _emit(DxfEntity entity, DxfBlock? block) {
    entityCount++;
    if (block != null) {
      block.entities.add(entity);
    } else if (_blocksRead && !entity.props.paperSpace) {
      _onEntity!(entity);
    } else {
      // Elementy arkusza czekają do końca pliku: nazwę i jednostki układu podają obiekty
      // LAYOUT z sekcji OBJECTS, która jest po ENTITIES (bez tego aktywny arkusz bez kodu
      // 410 dostawał pustą nazwę).
      _pending.add(entity);
    }
  }

  void _entityRecord(String type, {required DxfBlock? toBlock}) {
    final r = _record;
    final open = _open;
    if (open != null) {
      if (open.accepts(type)) {
        if (type == 'SEQEND') {
          _closeComplex();
        } else {
          open.add(type, r);
        }
        return;
      }
      _closeComplex();
    }
    if (type == 'SEQEND' || type == 'VERTEX') return;
    final props = _props(r);
    switch (type) {
      case 'POLYLINE':
        _open = _OpenPolyline(props, r, toBlock);
        return;
      case 'INSERT':
        final insert = _insert(props, r);
        if (r.intOf(66, 0) == 1) {
          _open = _OpenInsert(insert, toBlock);
        } else {
          _emit(insert, toBlock);
        }
        return;
    }
    final entity = _parseSimple(type, props, r);
    if (entity != null) _emit(entity, toBlock);
  }
}

double _finite(double v) => v.isFinite ? v : 0;

String? _owner(_Record r) {
  var depth = 0;
  for (var i = 0; i < r.length; i++) {
    final code = r.codes[i];
    if (code == 102) {
      depth += r.str(i).startsWith('{') ? 1 : -1;
      continue;
    }
    if (depth == 0 && code == 330) return r.key(i);
  }
  return null;
}

DxfProps _props(_Record r) {
  final p = DxfProps();
  var depth = 0;
  for (var i = 0; i < r.length; i++) {
    final code = r.codes[i];
    if (code == 102) {
      depth += r.str(i).startsWith('{') ? 1 : -1;
      continue;
    }
    // Obiekt osadzony (np. MTEXT w atrybucie) i dane rozszerzone to już nie ten element.
    if (code == 101 || code >= 1000) break;
    if (depth > 0) continue;
    switch (code) {
      case 8:
        p.layer = r.str(i).trim();
      case 62:
        p.color = r.integer(i).abs();
      case 420:
        p.trueColor = r.integer(i) & 0xFFFFFF;
      case 6:
        p.linetype = r.str(i).trim();
      case 48:
        final v = r.num(i);
        if (v.isFinite && v > 0) p.linetypeScale = v;
      case 370:
        p.lineweight = r.integer(i);
      case 60:
        p.invisible = r.integer(i) == 1;
      case 67:
        p.paperSpace = r.integer(i) == 1;
      case 410:
        p.layout = r.str(i).trim();
      case 210:
        p.ex = r.num(i);
      case 220:
        p.ey = r.num(i);
      case 230:
        p.ez = r.num(i);
    }
  }
  if (!(p.ex.isFinite && p.ey.isFinite && p.ez.isFinite) ||
      p.ex * p.ex + p.ey * p.ey + p.ez * p.ez < 1e-24) {
    p
      ..ex = 0
      ..ey = 0
      ..ez = 1;
  }
  return p;
}

/// Liczba grup danego kodu przed pierwszym obiektem osadzonym / danymi rozszerzonymi.
int _limit(_Record r) {
  for (var i = 0; i < r.length; i++) {
    final c = r.codes[i];
    if (c == 101 || c >= 1000) return i;
  }
  return r.length;
}

DxfInsert _insert(DxfProps props, _Record r) {
  final nameAt = r.find(2);
  return DxfInsert(
    props,
    block: nameAt < 0 ? '' : r.str(nameAt).trim(),
    x: r.numberOf(10, 0),
    y: r.numberOf(20, 0),
    z: r.numberOf(30, 0),
    sx: r.numberOf(41, 1),
    sy: r.numberOf(42, 1),
    sz: r.numberOf(43, 1),
    rotation: r.numberOf(50, 0),
    columns: r.intOf(70, 1),
    rows: r.intOf(71, 1),
    columnSpacing: r.numberOf(44, 0),
    rowSpacing: r.numberOf(45, 0),
  );
}

DxfText _text(DxfTextKind kind, DxfProps props, _Record r) {
  final n = _limit(r);
  var value = '';
  var tag = '';
  double? x2, y2;
  var x = 0.0, y = 0.0, z = 0.0;
  var height = 0.0, rotation = 0.0, widthFactor = 1.0, oblique = 0.0;
  var style = 'STANDARD';
  var generation = 0, hAlign = 0, vAlign = 0, flags = 0;
  for (var i = 0; i < n; i++) {
    switch (r.codes[i]) {
      case 1:
        value = r.str(i);
      case 2:
        tag = r.str(i);
      case 7:
        style = r.str(i).trim();
      case 10:
        x = r.num(i);
      case 20:
        y = r.num(i);
      case 30:
        z = r.num(i);
      case 11:
        x2 = r.num(i);
      case 21:
        y2 = r.num(i);
      case 40:
        height = r.num(i);
      case 41:
        widthFactor = r.num(i);
      case 50:
        rotation = r.num(i);
      case 51:
        oblique = r.num(i);
      case 70:
        flags = r.integer(i);
      case 71:
        generation = r.integer(i);
      case 72:
        hAlign = r.integer(i);
      case 73 when kind == DxfTextKind.text:
        vAlign = r.integer(i);
      case 74 when kind != DxfTextKind.text:
        vAlign = r.integer(i);
    }
  }
  return DxfText(
    props,
    kind: kind,
    value: kind == DxfTextKind.attdef ? tag : value,
    x: x,
    y: y,
    z: z,
    x2: x2,
    y2: y2,
    height: height,
    rotation: rotation,
    widthFactor: widthFactor.isFinite && widthFactor > 0 ? widthFactor : 1,
    oblique: oblique.isFinite ? oblique : 0,
    style: style,
    generation: generation,
    hAlign: hAlign,
    vAlign: vAlign,
    hiddenAttribute: kind != DxfTextKind.text && flags & 1 != 0,
    tag: tag,
    multiline: kind == DxfTextKind.text ? null : _embeddedMText(props, r),
  );
}

/// Tekst wielowierszowy atrybutu: obiekt osadzony po kodzie 101 (grupy jak w MTEXT) do
/// danych rozszerzonych; null, gdy go nie ma albo jest pusty.
DxfMText? _embeddedMText(DxfProps props, _Record r) {
  final start = r.find(101);
  if (start < 0) return null;
  var end = r.length;
  for (var i = start + 1; i < r.length; i++) {
    if (r.codes[i] >= 1000) {
      end = i;
      break;
    }
  }
  final text = StringBuffer();
  String? last;
  double? dx, dy, dz;
  var x = 0.0, y = 0.0, z = 0.0, height = 1.0, width = 0.0;
  var rotation = 0.0, spacing = 1.0;
  var attachment = 1;
  for (var i = start + 1; i < end; i++) {
    final v = r.num(i);
    switch (r.codes[i]) {
      case 3:
        text.write(r.str(i));
      case 1:
        last = r.str(i);
      case 10:
        x = v;
      case 20:
        y = v;
      case 30:
        z = v;
      case 11:
        dx = v;
      case 21:
        dy = v;
      case 31:
        dz = v;
      case 40:
        height = v;
      case 41:
        width = v;
      case 44:
        spacing = v;
      case 50:
        rotation = v;
      case 71:
        attachment = r.integer(i);
    }
  }
  if (last != null) text.write(last);
  if (text.isEmpty) return null;
  return DxfMText(
    props,
    value: text.toString(),
    x: x,
    y: y,
    z: z,
    height: height,
    width: width,
    attachment: attachment,
    dx: dx,
    dy: dy,
    dz: dz,
    rotation: rotation,
    lineSpacing: spacing,
  );
}

/// Element bez elementów podrzędnych z rekordu [r]; null dla obiektów, które celowo nic
/// nie rysują.
DxfEntity? _parseSimple(String type, DxfProps props, _Record r) {
  try {
    return _parse(type, props, r);
  } on FormatException {
    return DxfUnsupported(props, type, 'invalid');
  }
}

DxfEntity? _parse(String type, DxfProps props, _Record r) {
  switch (type) {
    case 'LINE':
      return DxfLine(
        props,
        Float64List.fromList([
          r.numberOf(10, 0),
          r.numberOf(20, 0),
          r.numberOf(30, 0),
          r.numberOf(11, 0),
          r.numberOf(21, 0),
          r.numberOf(31, 0),
        ]),
      );
    case 'POINT':
      return DxfPoint(
        props,
        r.numberOf(10, 0),
        r.numberOf(20, 0),
        r.numberOf(30, 0),
      );
    case 'CIRCLE':
      return DxfArc(
        props,
        r.numberOf(10, 0),
        r.numberOf(20, 0),
        r.numberOf(30, 0),
        r.numberOf(40, 0),
      );
    case 'ARC':
      return DxfArc(
        props,
        r.numberOf(10, 0),
        r.numberOf(20, 0),
        r.numberOf(30, 0),
        r.numberOf(40, 0),
        start: r.numberOf(50, 0),
        end: r.numberOf(51, 360),
      );
    case 'ELLIPSE':
      return DxfEllipse(
        props,
        cx: r.numberOf(10, 0),
        cy: r.numberOf(20, 0),
        cz: r.numberOf(30, 0),
        mx: r.numberOf(11, 1),
        my: r.numberOf(21, 0),
        mz: r.numberOf(31, 0),
        ratio: r.numberOf(40, 1),
        t0: r.numberOf(41, 0),
        t1: r.numberOf(42, 6.283185307179586),
      );
    case 'LWPOLYLINE':
      return _lwPolyline(props, r);
    case 'SPLINE' || 'HELIX':
      return _spline(props, r, 0, r.length);
    case 'TEXT':
      return _text(DxfTextKind.text, props, r);
    case 'ATTDEF':
      return _text(DxfTextKind.attdef, props, r);
    case 'ATTRIB':
      return _text(DxfTextKind.attrib, props, r);
    case 'MTEXT':
      return _mtext(props, r);
    case 'SOLID' || 'TRACE' || '3DFACE':
      final p = Float64List(12);
      for (var k = 0; k < 4; k++) {
        p[k * 3] = r.numberOf(10 + k, 0);
        p[k * 3 + 1] = r.numberOf(20 + k, 0);
        p[k * 3 + 2] = r.numberOf(30 + k, 0);
      }
      // Brak czwartego punktu: trójkąt.
      if (r.find(13) < 0) {
        p
          ..[9] = p[6]
          ..[10] = p[7]
          ..[11] = p[8];
      }
      return DxfQuad(props, type, p, hiddenEdges: r.intOf(70, 0));
    case 'LEADER':
      final points = <double>[];
      final n = _limit(r);
      for (var i = 0; i < n; i++) {
        if (r.codes[i] == 10) points.addAll([r.num(i), 0, 0]);
        if (r.codes[i] == 20 && points.isNotEmpty) {
          points[points.length - 2] = r.num(i);
        }
        if (r.codes[i] == 30 && points.isNotEmpty) points.last = r.num(i);
      }
      return DxfLeader(
        props,
        points: Float64List.fromList(points),
        arrow: r.intOf(71, 1) != 0,
        spline: r.intOf(72, 0) == 1,
        style: (r.stringOf(3) ?? 'STANDARD').trim(),
      );
    case 'DIMENSION' || 'ARC_DIMENSION' || 'LARGE_RADIAL_DIMENSION':
      final block = r.find(2);
      return DxfBlockGeometry(
        props,
        type,
        block < 0 ? null : r.str(block).trim(),
      );
    case 'ACAD_TABLE':
      final block = r.find(2);
      if (block < 0) return DxfUnsupported(props, type);
      final dx = r.numberOf(11, 1), dy = r.numberOf(21, 0);
      return DxfInsert(
        props,
        block: r.str(block).trim(),
        x: r.numberOf(10, 0),
        y: r.numberOf(20, 0),
        z: r.numberOf(30, 0),
        rotation: _degrees(dx, dy),
      );
    case 'XLINE' || 'RAY':
      return DxfRay(
        props,
        type == 'XLINE',
        Float64List.fromList([
          r.numberOf(10, 0),
          r.numberOf(20, 0),
          r.numberOf(30, 0),
        ]),
        Float64List.fromList([
          r.numberOf(11, 1),
          r.numberOf(21, 0),
          r.numberOf(31, 0),
        ]),
      );
    case 'VIEWPORT':
      final dx = r.numberOf(16, 0), dy = r.numberOf(26, 0);
      final dz = r.numberOf(36, 1);
      return DxfViewport(
        props,
        cx: r.numberOf(10, 0),
        cy: r.numberOf(20, 0),
        width: r.numberOf(40, 0),
        height: r.numberOf(41, 0),
        id: r.intOf(69, 0),
        status: r.intOf(68, 1),
        viewX: r.numberOf(12, 0),
        viewY: r.numberOf(22, 0),
        targetX: r.numberOf(17, 0),
        targetY: r.numberOf(27, 0),
        viewHeight: r.numberOf(45, 0),
        twist: r.numberOf(51, 0),
        topView: dx.abs() < 1e-9 && dy.abs() < 1e-9 && dz > 0,
      );
    case 'HATCH':
      return _hatch(props, r);
    // Obiekty pomocnicze bez wyglądu.
    case 'SEQEND' || 'ENDBLK' || 'BLOCK' || 'VERTEX':
      return null;
  }
  return DxfUnsupported(props, type);
}

double _degrees(double x, double y) =>
    x == 0 && y == 0 ? 0 : math.atan2(y, x) * 180 / math.pi;

DxfPolyline _lwPolyline(DxfProps props, _Record r) {
  final n = _limit(r);
  final xs = <double>[];
  final ys = <double>[];
  final bulges = <double>[];
  final w0 = <double>[];
  final w1 = <double>[];
  var anyBulge = false;
  var anyWidth = false;
  final constWidth = r.numberOf(43, 0);
  final elevation = r.numberOf(38, 0);
  for (var i = 0; i < n; i++) {
    switch (r.codes[i]) {
      case 10:
        xs.add(r.num(i));
        ys.add(0);
        bulges.add(0);
        w0.add(constWidth);
        w1.add(constWidth);
      case 20 when ys.isNotEmpty:
        ys.last = r.num(i);
      case 40 when w0.isNotEmpty:
        w0.last = r.num(i);
        if (r.num(i) != 0) anyWidth = true;
      case 41 when w1.isNotEmpty:
        w1.last = r.num(i);
        if (r.num(i) != 0) anyWidth = true;
      case 42 when bulges.isNotEmpty:
        bulges.last = r.num(i);
        if (r.num(i) != 0) anyBulge = true;
    }
  }
  final points = Float64List(xs.length * 3);
  for (var i = 0; i < xs.length; i++) {
    points[i * 3] = xs[i];
    points[i * 3 + 1] = ys[i];
    points[i * 3 + 2] = elevation;
  }
  if (constWidth > 0) anyWidth = true;
  return DxfPolyline(
    props,
    points: points,
    closed: r.intOf(70, 0) & 1 != 0,
    bulges: anyBulge ? Float64List.fromList(bulges) : null,
    startWidths: anyWidth ? Float64List.fromList(w0) : null,
    endWidths: anyWidth ? Float64List.fromList(w1) : null,
  );
}

DxfSpline _spline(DxfProps props, _Record r, int from, int to) {
  final knots = <double>[];
  final control = <double>[];
  final weights = <double>[];
  final fit = <double>[];
  Float64List? startTangent, endTangent;
  var degree = 3;
  var flags = 0;
  final end = to < _limit(r) ? to : _limit(r);
  for (var i = from; i < end; i++) {
    final v = r.num(i);
    switch (r.codes[i]) {
      case 70:
        flags = r.integer(i);
      case 71:
        degree = r.integer(i);
      case 40:
        knots.add(v);
      case 41:
        weights.add(v);
      case 10:
        control.addAll([v, 0, 0]);
      case 20 when control.isNotEmpty:
        control[control.length - 2] = v;
      case 30 when control.isNotEmpty:
        control.last = v;
      case 11:
        fit.addAll([v, 0, 0]);
      case 21 when fit.isNotEmpty:
        fit[fit.length - 2] = v;
      case 31 when fit.isNotEmpty:
        fit.last = v;
      case 12:
        startTangent = Float64List(3)..[0] = v;
      case 22:
        startTangent?[1] = v;
      case 32:
        startTangent?[2] = v;
      case 13:
        endTangent = Float64List(3)..[0] = v;
      case 23:
        endTangent?[1] = v;
      case 33:
        endTangent?[2] = v;
    }
  }
  return DxfSpline(
    props,
    degree: degree,
    flags: flags,
    knots: Float64List.fromList(knots),
    control: Float64List.fromList(control),
    weights: weights.length == control.length ~/ 3 && weights.isNotEmpty
        ? Float64List.fromList(weights)
        : null,
    fit: Float64List.fromList(fit),
    startTangent: startTangent,
    endTangent: endTangent,
  );
}

DxfMText _mtext(DxfProps props, _Record r) {
  final n = _limit(r);
  final text = StringBuffer();
  String? last;
  double? dx, dy, dz;
  for (var i = 0; i < n; i++) {
    switch (r.codes[i]) {
      case 3:
        text.write(r.str(i));
      case 1:
        last = r.str(i);
      case 11:
        dx = r.num(i);
      case 21:
        dy = r.num(i);
      case 31:
        dz = r.num(i);
    }
  }
  if (last != null) text.write(last);
  return DxfMText(
    props,
    value: text.toString(),
    x: r.numberOf(10, 0),
    y: r.numberOf(20, 0),
    z: r.numberOf(30, 0),
    height: r.numberOf(40, 1),
    width: r.numberOf(41, 0),
    attachment: r.intOf(71, 1),
    dx: dx,
    dy: dy,
    dz: dz,
    rotation: r.numberOf(50, 0),
    style: (r.stringOf(7) ?? 'STANDARD').trim(),
    lineSpacing: r.numberOf(44, 1),
  );
}

/// Kursor po grupach kreskowania (kolejność grup jest tu znacząca).
final class _Cursor {
  _Cursor(this.r, this.i, this.end);
  final _Record r;
  int i;
  final int end;

  bool get done => i >= end;
  int get code => r.codes[i];

  /// Wartość grupy [code], jeśli to następna grupa; inaczej [fallback] bez przesunięcia.
  double take(int code, [double fallback = 0]) {
    if (i < end && r.codes[i] == code) return r.num(i++);
    return fallback;
  }

  int takeInt(int code, [int fallback = 0]) {
    final v = take(code, double.nan);
    return v.isFinite ? v.truncate() : fallback;
  }

  /// Przesuwa do następnej grupy [code] (przed [stop], jeśli jest); false, gdy jej nie ma.
  bool seek(int code, {Set<int> stop = const {}}) {
    while (i < end) {
      final c = r.codes[i];
      if (c == code) return true;
      if (stop.contains(c)) return false;
      i++;
    }
    return false;
  }
}

DxfHatch _hatch(DxfProps props, _Record r) {
  final end = _limit(r);
  final c = _Cursor(r, 0, end);
  var solid = false;
  var elevation = 0.0;
  var gradient = false;
  final loops = <DxfHatchLoop>[];
  final lines = <DxfPatternLine>[];
  // Nagłówek do liczby pętli (91).
  while (!c.done && c.code != 91) {
    switch (c.code) {
      case 30:
        elevation = r.num(c.i);
      case 70:
        solid = r.integer(c.i) & 1 != 0;
    }
    c.i++;
  }
  final loopCount = c.takeInt(91);
  for (var l = 0; l < loopCount && !c.done; l++) {
    if (!c.seek(92)) break;
    final flags = c.takeInt(92);
    if (flags & 2 != 0) {
      final hasBulge = c.takeInt(72) != 0;
      c.takeInt(73);
      final count = c.takeInt(93);
      final points = <double>[];
      final bulges = <double>[];
      for (var v = 0; v < count && !c.done; v++) {
        if (!c.seek(10, stop: const {92, 97})) break;
        final x = c.take(10);
        final y = c.take(20);
        points.addAll([x, y]);
        bulges.add(hasBulge ? c.take(42) : 0);
      }
      loops.add(
        DxfHatchPolyline(
          Float64List.fromList(points),
          hasBulge ? Float64List.fromList(bulges) : null,
        ),
      );
    } else {
      final count = c.takeInt(93);
      final edges = <DxfHatchEdge>[];
      for (var e = 0; e < count && !c.done; e++) {
        if (!c.seek(72, stop: const {92, 97})) break;
        final type = c.takeInt(72);
        switch (type) {
          case 1:
            edges.add(
              DxfEdgeLine(c.take(10), c.take(20), c.take(11), c.take(21)),
            );
          case 2:
            edges.add(
              DxfEdgeArc(
                c.take(10),
                c.take(20),
                c.take(40),
                c.take(50),
                c.take(51, 360),
                c.takeInt(73, 1) != 0,
              ),
            );
          case 3:
            edges.add(
              DxfEdgeEllipse(
                c.take(10),
                c.take(20),
                c.take(11, 1),
                c.take(21),
                c.take(40, 1),
                c.take(50),
                c.take(51, 360),
                c.takeInt(73, 1) != 0,
              ),
            );
          case 4:
            edges.add(DxfEdgeSpline(_hatchSpline(c)));
        }
      }
      loops.add(DxfHatchEdges(edges));
    }
    // Obiekty źródłowe obrysu.
    final sources = c.takeInt(97);
    for (var s = 0; s < sources && !c.done && c.code == 330; s++) {
      c.i++;
    }
  }
  // Wzór: 78 linii, każda 53, 43, 44, 45, 46, 79 i kreski 49.
  while (!c.done) {
    final code = c.code;
    if (code == 78) {
      final count = c.takeInt(78);
      for (var k = 0; k < count && !c.done; k++) {
        if (!c.seek(53, stop: const {47, 98, 450})) break;
        final angle = c.take(53);
        final bx = c.take(43);
        final by = c.take(44);
        final ox = c.take(45);
        final oy = c.take(46);
        final dashCount = c.takeInt(79);
        final dashes = <double>[];
        for (var d = 0; d < dashCount && !c.done && c.code == 49; d++) {
          dashes.add(c.take(49));
        }
        lines.add(
          DxfPatternLine(
            angle: angle,
            bx: bx,
            by: by,
            ox: ox,
            oy: oy,
            dashes: Float64List.fromList(dashes),
          ),
        );
      }
      continue;
    }
    if (code == 450) gradient = r.integer(c.i) != 0;
    c.i++;
  }
  return DxfHatch(
    props,
    solid: solid || gradient,
    elevation: elevation.isFinite ? elevation : 0,
    loops: loops,
    lines: lines,
    gradient: gradient,
  );
}

DxfSpline _hatchSpline(_Cursor c) {
  final degree = c.takeInt(94, 3);
  final rational = c.takeInt(73) != 0;
  final periodic = c.takeInt(74) != 0;
  final knotCount = c.takeInt(95);
  final controlCount = c.takeInt(96);
  final knots = <double>[];
  for (var k = 0; k < knotCount && !c.done && c.code == 40; k++) {
    knots.add(c.take(40));
  }
  final control = <double>[];
  final weights = <double>[];
  for (var k = 0; k < controlCount && !c.done && c.code == 10; k++) {
    control.addAll([c.take(10), c.take(20), 0]);
    if (rational) weights.add(c.take(42, 1));
  }
  final fit = <double>[];
  Float64List? startTangent, endTangent;
  if (!c.done && c.code == 97) {
    final fitCount = c.takeInt(97);
    for (var k = 0; k < fitCount && !c.done && c.code == 11; k++) {
      fit.addAll([c.take(11), c.take(21), 0]);
    }
    if (!c.done && c.code == 12) {
      startTangent = Float64List.fromList([c.take(12), c.take(22), 0]);
    }
    if (!c.done && c.code == 13) {
      endTangent = Float64List.fromList([c.take(13), c.take(23), 0]);
    }
  }
  return DxfSpline(
    DxfProps(),
    degree: degree,
    flags: (periodic ? 2 : 0) | (rational ? 4 : 0),
    knots: Float64List.fromList(knots),
    control: Float64List.fromList(control),
    weights: rational && weights.length == control.length ~/ 3
        ? Float64List.fromList(weights)
        : null,
    fit: Float64List.fromList(fit),
    startTangent: startTangent,
    endTangent: endTangent,
  );
}

/// POLYLINE zbierająca VERTEX do SEQEND.
sealed class _OpenComplex {
  _OpenComplex(this.block);
  final DxfBlock? block;
  bool accepts(String type);
  void add(String type, _Record r);
  DxfEntity finish();
}

final class _OpenPolyline extends _OpenComplex {
  _OpenPolyline(this.props, _Record r, super.block)
    : flags = r.intOf(70, 0),
      elevation = r.numberOf(30, 0),
      defaultStart = r.numberOf(40, 0),
      defaultEnd = r.numberOf(41, 0),
      meshM = r.intOf(71, 0),
      meshN = r.intOf(72, 0),
      smoothType = r.intOf(75, 0);

  final DxfProps props;
  final int flags;
  final double elevation, defaultStart, defaultEnd;
  final int meshM, meshN, smoothType;
  final xs = <double>[], ys = <double>[], zs = <double>[];
  final bulges = <double>[], w0 = <double>[], w1 = <double>[];
  final vflags = <int>[];
  final faces = <int>[];

  @override
  bool accepts(String type) => type == 'VERTEX' || type == 'SEQEND';

  @override
  void add(String type, _Record r) {
    final f = r.intOf(70, 0);
    if (flags & 64 != 0 && f & 128 != 0 && f & 64 == 0) {
      // Ściana siatki polyface: indeksy wierzchołków (ujemne: krawędź niewidoczna).
      faces.addAll([
        r.intOf(71, 0),
        r.intOf(72, 0),
        r.intOf(73, 0),
        r.intOf(74, 0),
      ]);
      return;
    }
    xs.add(r.numberOf(10, 0));
    ys.add(r.numberOf(20, 0));
    zs.add(r.numberOf(30, 0));
    bulges.add(r.numberOf(42, 0));
    w0.add(r.numberOf(40, defaultStart));
    w1.add(r.numberOf(41, defaultEnd));
    vflags.add(f);
  }

  @override
  DxfEntity finish() {
    final closed = flags & 1 != 0;
    if (flags & 64 != 0) return _polyface();
    if (flags & 16 != 0) return _mesh();
    final is3d = flags & 8 != 0;
    // Splajn dopasowany (flaga 4): rysujemy wierzchołki utworzone przez dopasowanie (8),
    // bez wierzchołków ramki (16).
    final splineFit = flags & 4 != 0 && vflags.any((f) => f & 8 != 0);
    final keep = <int>[
      for (var i = 0; i < xs.length; i++)
        if (!(splineFit && vflags[i] & 16 != 0)) i,
    ];
    final points = Float64List(keep.length * 3);
    var anyBulge = false, anyWidth = false;
    final b = Float64List(keep.length);
    final s = Float64List(keep.length);
    final e = Float64List(keep.length);
    for (var k = 0; k < keep.length; k++) {
      final i = keep[k];
      points[k * 3] = xs[i];
      points[k * 3 + 1] = ys[i];
      points[k * 3 + 2] = is3d ? zs[i] : elevation;
      if (!is3d) {
        b[k] = bulges[i];
        s[k] = w0[i];
        e[k] = w1[i];
        if (b[k] != 0) anyBulge = true;
        if (s[k] != 0 || e[k] != 0) anyWidth = true;
      }
    }
    return DxfPolyline(
      props,
      points: points,
      closed: closed,
      bulges: anyBulge ? b : null,
      startWidths: anyWidth ? s : null,
      endWidths: anyWidth ? e : null,
      is3d: is3d,
    );
  }

  DxfEntity _mesh() =>
      polygonMesh(props, xs, ys, zs, meshM, meshN, flags) ??
      DxfUnsupported(props, 'POLYLINE', 'invalid');

  DxfEntity _polyface() => polyfaceMesh(props, xs, ys, zs, faces);
}

/// Siatka M × N (POLYLINE z flagą 16) jako krawędzie: flaga 1 zamyka ją w kierunku M,
/// 32 w kierunku N. null, gdy wymiary nie zgadzają się z liczbą wierzchołków.
DxfMesh? polygonMesh(
  DxfProps props,
  List<double> xs,
  List<double> ys,
  List<double> zs,
  int m,
  int n,
  int flags,
) {
  if (m <= 0 || n <= 0 || m * n > xs.length) return null;
  final closedM = flags & 1 != 0, closedN = flags & 32 != 0;
  final out = <double>[];
  void seg(int a, int b) =>
      out.addAll([xs[a], ys[a], zs[a], xs[b], ys[b], zs[b]]);
  for (var i = 0; i < m; i++) {
    for (var j = 0; j < n; j++) {
      final k = i * n + j;
      if (j + 1 < n) {
        seg(k, k + 1);
      } else if (closedN) {
        seg(k, i * n);
      }
      if (i + 1 < m) {
        seg(k, k + n);
      } else if (closedM) {
        seg(k, j);
      }
    }
  }
  return DxfMesh(props, Float64List.fromList(out));
}

/// Siatka ścian (polyface) jako krawędzie. [faces]: po cztery indeksy od 1 (0: brak
/// wierzchołka, ujemny: krawędź od tego wierzchołka niewidoczna).
DxfMesh polyfaceMesh(
  DxfProps props,
  List<double> xs,
  List<double> ys,
  List<double> zs,
  List<int> faces,
) {
  final out = <double>[];
  final count = xs.length;
  for (var f = 0; f + 3 < faces.length; f += 4) {
    final idx = [faces[f], faces[f + 1], faces[f + 2], faces[f + 3]];
    final used = idx.where((i) => i != 0).toList();
    for (var k = 0; k < used.length; k++) {
      final a = used[k];
      final b = used[(k + 1) % used.length];
      // Ujemny indeks: krawędź od tego wierzchołka jest niewidoczna.
      if (a < 0) continue;
      final ia = a.abs() - 1, ib = b.abs() - 1;
      if (ia >= count || ib >= count || ia < 0 || ib < 0) continue;
      out.addAll([xs[ia], ys[ia], zs[ia], xs[ib], ys[ib], zs[ib]]);
    }
  }
  return DxfMesh(props, Float64List.fromList(out));
}

final class _OpenInsert extends _OpenComplex {
  _OpenInsert(this.insert, super.block);
  final DxfInsert insert;

  @override
  bool accepts(String type) => type == 'ATTRIB' || type == 'SEQEND';

  @override
  void add(String type, _Record r) {
    final props = _props(r);
    insert.attributes.add(_text(DxfTextKind.attrib, props, r));
  }

  @override
  DxfEntity finish() => insert;
}
