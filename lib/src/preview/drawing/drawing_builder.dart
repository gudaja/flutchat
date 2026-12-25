import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_curves.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_text.dart';
import 'package:flutchat/src/preview/drawing/dxf_entities.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';

/// Limity wczytywania: chronią przed plikami, które rozwijają się w miliardy elementów
/// (blok w bloku w bloku…, ogromne szyki) albo mają uszkodzone dane.
final class DrawingLimits {
  const DrawingLimits({
    this.maxVertices = 4000000,
    this.maxInstances = 1000000,
    this.maxDepth = 64,
    this.maxSplinePoints = 200000,
    this.maxHatchSegments = 200000,
    this.maxHatchLines = 20000,
    this.maxTextLength = 10000,
  });

  /// Przeglądarka: wszystko w wątku interfejsu.
  static const web = DrawingLimits(
    maxVertices: 1000000,
    maxInstances: 250000,
    maxSplinePoints: 50000,
    maxHatchSegments: 50000,
  );

  /// Punkty wszystkich elementów (wierzchołki, punkty kontrolne, narożniki tekstów).
  final int maxVertices;

  /// Wstawienia bloków po rozwinięciu (każda komórka szyku osobno).
  final int maxInstances;
  final int maxDepth;
  final int maxSplinePoints;
  final int maxHatchSegments;
  final int maxHatchLines;
  final int maxTextLength;
}

/// Wczytuje DXF z [bytes] (tekstowy albo binarny). [pacer] oddaje wątek co kawałek pracy
/// (web). Rzuca [DxfFormatError], gdy to nie jest DXF.
Future<Drawing> buildDrawing(
  Uint8List bytes, {
  DrawingLimits limits = const DrawingLimits(),
  DrawingPacer? pacer,
}) async {
  final reader = DxfReader(bytes, pacer: pacer);
  final builder = DrawingBuilder(reader.document, limits);
  final doc = await reader.read(builder.addTop);
  builder.finishBlocks();
  return builder.finish(pacer: pacer, truncated: doc.truncated);
}

/// Przekształcenie afiniczne 3D (wiersze 3×4).
final class Affine {
  const Affine(
    this.a,
    this.b,
    this.c,
    this.d,
    this.e,
    this.f,
    this.g,
    this.h,
    this.i,
    this.j,
    this.k,
    this.l,
  );

  factory Affine.translate(double x, double y, double z) =>
      Affine(1, 0, 0, x, 0, 1, 0, y, 0, 0, 1, z);

  factory Affine.scale(double x, double y, double z) =>
      Affine(x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0);

  factory Affine.rotateZ(double radians) {
    final c = math.cos(radians), s = math.sin(radians);
    return Affine(c, -s, 0, 0, s, c, 0, 0, 0, 0, 1, 0);
  }

  /// Układ OCS → WCS dla kierunku wyciągnięcia (algorytm dowolnej osi z dokumentacji DXF).
  factory Affine.ocs(double x, double y, double z) {
    final len = math.sqrt(x * x + y * y + z * z);
    if (len == 0 || !len.isFinite) return identity;
    final nx = x / len, ny = y / len, nz = z / len;
    if (nx.abs() < 1e-12 && ny.abs() < 1e-12 && nz > 0) return identity;
    double ax, ay, az;
    if (nx.abs() < 1 / 64 && ny.abs() < 1 / 64) {
      // Wy × N
      ax = nz;
      ay = 0;
      az = -nx;
    } else {
      // Wz × N
      ax = -ny;
      ay = nx;
      az = 0;
    }
    final al = math.sqrt(ax * ax + ay * ay + az * az);
    ax /= al;
    ay /= al;
    az /= al;
    // Ay = N × Ax
    final bx = ny * az - nz * ay;
    final by = nz * ax - nx * az;
    final bz = nx * ay - ny * ax;
    return Affine(ax, bx, nx, 0, ay, by, ny, 0, az, bz, nz, 0);
  }

  static const identity = Affine(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0);

  /// x' = a x + b y + c z + d; y' = e x + f y + g z + h; z' = i x + j y + k z + l.
  final double a, b, c, d, e, f, g, h, i, j, k, l;

  /// this ∘ o (najpierw o).
  Affine operator *(Affine o) => Affine(
    a * o.a + b * o.e + c * o.i,
    a * o.b + b * o.f + c * o.j,
    a * o.c + b * o.g + c * o.k,
    a * o.d + b * o.h + c * o.l + d,
    e * o.a + f * o.e + g * o.i,
    e * o.b + f * o.f + g * o.j,
    e * o.c + f * o.g + g * o.k,
    e * o.d + f * o.h + g * o.l + h,
    i * o.a + j * o.e + k * o.i,
    i * o.b + j * o.f + k * o.j,
    i * o.c + j * o.g + k * o.k,
    i * o.d + j * o.h + k * o.l + l,
  );

  double x(double px, double py, double pz) => a * px + b * py + c * pz + d;
  double y(double px, double py, double pz) => e * px + f * py + g * pz + h;

  /// Średnia skala w rzucie na XY (do długości kresek).
  double get planarScale => math.sqrt((a * f - b * e).abs());
}

const _maxCoordinate = 1e12;

bool _ok(double v) => v.isFinite && v.abs() < _maxCoordinate;

/// Najwięcej punktów jednego zapisu łamanej (dłuższe są dzielone).
const _polylineChunk = 512;

/// Najwięcej elementów i punktów w kafelku.
const _tileItems = 2048, _tileVertices = 16384;

/// Kafelek dzielony dalej, gdy jego połowa jest tyle razy mniejsza od całości: punkty
/// kafelka są zapisane w float32 (7 cyfr), więc rysunek daleko od zera z jednym
/// elementem przy zerze tracił szczegóły (mapa w PL-2000: dokładność pół metra).
const _tileSpread = 100.0;

/// Najwięcej takich dodatkowych podziałów w jednej przestrzeni.
const _spreadSplits = 4096;

/// Rosnąca tablica liczb.
final class _F64 {
  Float64List data = Float64List(64);
  int length = 0;

  void add(double v) {
    if (length == data.length) {
      data = Float64List(data.length * 2)..setAll(0, data);
    }
    data[length++] = v;
  }

  void add2(double a, double b) {
    if (length + 2 > data.length) {
      data = Float64List(data.length * 2)..setAll(0, data);
    }
    data[length++] = a;
    data[length++] = b;
  }

  double operator [](int i) => data[i];
}

final class _I32 {
  Int32List data = Int32List(64);
  int length = 0;

  void add(int v) {
    if (length == data.length) {
      data = Int32List(data.length * 2)..setAll(0, data);
    }
    data[length++] = v;
  }

  int operator [](int i) => data[i];
}

final class _F32 {
  Float32List data = Float32List(256);
  int length = 0;

  void add(double v) {
    if (length == data.length) {
      data = Float32List(data.length * 2)..setAll(0, data);
    }
    data[length++] = v;
  }

  Float32List take() =>
      Float32List.fromList(Float32List.sublistView(data, 0, length));
}

final class _Fill {
  _Fill(this.style, this.points, this.rings, this.bounds);
  final int style;
  final Float64List points;
  final Int32List rings;
  final Float64List bounds;
}

final class _Curve {
  _Curve(this.style, this.linetype, this.scale, this.curve, this.bounds);
  final int style, linetype;
  final double scale;
  final Nurbs curve;
  final Float64List bounds;
}

final class _Ray {
  _Ray(this.style, this.infinite, this.x, this.y, this.dx, this.dy);
  final int style;
  final bool infinite;
  final double x, y, dx, dy;
}

final class _PendingViewport {
  _PendingViewport(
    this.cx,
    this.cy,
    this.width,
    this.height,
    this.mx,
    this.my,
    this.scale,
    this.twist,
  );
  final double cx, cy, width, height, mx, my, scale, twist;
}

/// Zawartość jednej przestrzeni (model, układ) przed podziałem na kafelki.
final class _Sink {
  _Sink(this.name, {required this.model, this.paperUnits});
  final String name;
  final bool model;
  final int? paperUnits;

  final coords = _F64();
  final polyStart = _I32();
  final polyLength = _I32();
  final polyStyle = _I32();
  final polyLinetype = _I32();
  final polyClosed = _I32();
  final polyScale = _F64();
  final polyBounds = _F64();

  final points = _F64();
  final pointStyle = _I32();

  final curves = <_Curve>[];
  final fills = <_Fill>[];
  final texts = <DrawingText>[];
  final rays = <_Ray>[];
  final viewports = <_PendingViewport>[];
  int entities = 0;

  double x0 = double.infinity, y0 = double.infinity;
  double x1 = double.negativeInfinity, y1 = double.negativeInfinity;

  void grow(double ax, double ay, double bx, double by) {
    if (ax < x0) x0 = ax;
    if (ay < y0) y0 = ay;
    if (bx > x1) x1 = bx;
    if (by > y1) y1 = by;
  }

  int get primitives =>
      polyStart.length +
      pointStyle.length +
      curves.length +
      fills.length +
      texts.length;
}

/// Kontekst rozwijania bloku: przekształcenie i to, co dziedziczą elementy JakBlok
/// i elementy na warstwie 0.
final class _Frame {
  _Frame(
    this.m, {
    this.layer = -1,
    this.color = foregroundColor,
    this.weight = -3,
    this.linetype,
    this.host = -1,
    this.depth = 0,
    this.block,
    this.parent,
  });
  final Affine m;
  final int layer;
  final int color;
  final int weight;
  final String? linetype;
  final int host;
  final int depth;
  final String? block;
  final _Frame? parent;

  bool contains(String block) {
    for (_Frame? f = this; f != null; f = f.parent) {
      if (f.block == block) return true;
    }
    return false;
  }
}

sealed class _Job {}

final class _BlockJob extends _Job {
  _BlockJob(this.entities, this.frame, this.sink);
  final List<DxfEntity> entities;
  final _Frame frame;
  final _Sink sink;
  int index = 0;
}

final class _ArrayJob extends _Job {
  _ArrayJob(
    this.insert,
    this.block,
    this.frame,
    this.child,
    this.sink,
    this.total,
  );
  final DxfInsert insert;
  final DxfBlock block;
  final _Frame frame;

  /// Dziedziczone cechy (bez przekształcenia) dla każdej komórki.
  final _Frame child;
  final _Sink sink;
  final int total;
  int cell = 0;
}

/// Zamienia elementy DXF na geometrię do rysowania (współrzędne świata w rzucie na XY).
final class DrawingBuilder {
  DrawingBuilder(this.doc, this.limits);

  final DxfDocument doc;
  final DrawingLimits limits;

  final layers = <DrawingLayer>[];
  final _layerIndex = <String, int>{};
  final styles = <DrawingStyle>[];
  final _styleIndex = <int, Map<int, int>>{};
  final linetypes = <Float64List>[];
  final _linetypeIndex = <String, int>{};
  final _sinks = <String, _Sink>{};
  final _jobs = <_Job>[];
  final skipped = <String, int>{};
  final approximated = <String, int>{};

  int _vertices = 0;
  int _instances = 0;
  bool limited = false;
  bool _initialized = false;
  String? _activePaper;

  void _skip(String key, [int count = 1]) =>
      skipped[key] = (skipped[key] ?? 0) + count;

  void _approx(String key) => approximated[key] = (approximated[key] ?? 0) + 1;

  void _init() {
    if (_initialized) return;
    _initialized = true;
    _layer('0');
    for (final layer in doc.layers.values) {
      _layer(layer.name);
    }
  }

  int _layer(String name) {
    final key = name.toUpperCase();
    final known = _layerIndex[key];
    if (known != null) return known;
    final def = doc.layers[key];
    final color = def == null
        ? foregroundColor
        : (def.trueColor ?? aciColor(def.color));
    layers.add(
      DrawingLayer(
        def?.name ?? name,
        color,
        off: def?.off ?? false,
        frozen: def?.frozen ?? false,
      ),
    );
    return _layerIndex[key] = layers.length - 1;
  }

  int _style(int layer, int host, int color, int weight) {
    final normalized = weight <= 25 ? 0 : weight.clamp(0, 211);
    final inner = _styleIndex.putIfAbsent(layer * 65536 + host + 1, () => {});
    final key = (color + 1) * 256 + normalized;
    return inner[key] ??= () {
      styles.add(DrawingStyle(layer, host, color, normalized));
      return styles.length - 1;
    }();
  }

  // ---------------------------------------------------------------- style elementu

  int _effectiveLayer(DxfProps p, _Frame f) =>
      p.layer == '0' && f.layer >= 0 ? f.layer : _layer(p.layer);

  int _color(DxfProps p, _Frame f, int layer) {
    if (p.trueColor case final rgb?) return rgb;
    if (p.color == 0) return f.color;
    if (p.color == 256 || p.color > 256) return layers[layer].color;
    return aciColor(p.color);
  }

  int _weight(DxfProps p, _Frame f, int layer) {
    var w = p.lineweight;
    if (w == -2) w = f.weight;
    if (w == -1) {
      final def = doc.layers[layers[layer].name.toUpperCase()];
      w = def?.lineweight ?? -3;
    }
    if (w < 0) w = doc.lwDefault;
    return w;
  }

  String? _linetypeName(DxfProps p, _Frame f, int layer) {
    final name = p.linetype;
    if (name == null || name.toUpperCase() == 'BYLAYER') {
      return doc.layers[layers[layer].name.toUpperCase()]?.linetype;
    }
    if (name.toUpperCase() == 'BYBLOCK') return f.linetype;
    return name;
  }

  int _linetype(String? name) {
    if (name == null) return -1;
    final key = name.toUpperCase();
    final known = _linetypeIndex[key];
    if (known != null) return known;
    final def = doc.linetypes[key];
    var index = -1;
    if (def != null && def.pattern.length >= 2) {
      final total = def.pattern.fold(0.0, (a, b) => a + b.abs());
      if (total > 0 && total.isFinite) {
        linetypes.add(Float64List.fromList(def.pattern));
        index = linetypes.length - 1;
      }
    }
    return _linetypeIndex[key] = index;
  }

  ({int style, int linetype, double scale}) _look(
    DxfProps p,
    _Frame f,
    Affine m,
  ) {
    final layer = _effectiveLayer(p, f);
    layers[layer].count++;
    final style = _style(
      layer,
      f.host,
      _color(p, f, layer),
      _weight(p, f, layer),
    );
    final linetype = _linetype(_linetypeName(p, f, layer));
    return (
      style: style,
      linetype: linetype,
      scale: doc.ltScale * p.linetypeScale * m.planarScale,
    );
  }

  // ---------------------------------------------------------------- przestrzenie

  _Sink _sinkFor(DxfProps p) {
    if (!p.paperSpace) {
      return _sinks.putIfAbsent('', () => _Sink('', model: true));
    }
    final name = p.layout ?? _activePaperName();
    return _paperSink(name);
  }

  _Sink _paperSink(String name, [int? units]) => _sinks.putIfAbsent(
    'paper:${name.toUpperCase()}',
    () => _Sink(name, model: false, paperUnits: units ?? _unitsOf(name)),
  );

  int? _unitsOf(String name) {
    for (final layout in doc.layouts.values) {
      if (layout.name.toUpperCase() == name.toUpperCase()) {
        return layout.paperUnits;
      }
    }
    return null;
  }

  String _activePaperName() {
    if (_activePaper case final name?) return name;
    final block = doc.blocks['*PAPER_SPACE'];
    return _activePaper = _layoutName(block) ?? '';
  }

  String? _layoutName(DxfBlock? block) {
    final record = block?.recordHandle;
    if (record == null) return null;
    final layout = doc.recordLayouts[record];
    if (layout != null) return doc.layouts[layout]?.name;
    for (final l in doc.layouts.values) {
      if (l.recordHandle == record) return l.name;
    }
    return null;
  }

  /// Element z sekcji ENTITIES.
  void addTop(DxfEntity entity) {
    _init();
    final sink = _sinkFor(entity.props);
    sink.entities++;
    if (limited) {
      _skip(DrawingSkip.limit);
      return;
    }
    _process(entity, _Frame(Affine.identity, weight: doc.lwDefault), sink);
    _drain();
  }

  /// Układy zapisane jako bloki `*Paper_Space0…` i zawartość bloków przestrzeni, gdy
  /// sekcja ENTITIES jej nie miała.
  void finishBlocks() {
    _init();
    for (final block in doc.blocks.values) {
      final key = block.name.toUpperCase();
      if (block.entities.isEmpty) continue;
      _Sink? sink;
      if (key == '*MODEL_SPACE') {
        if ((_sinks['']?.entities ?? 0) > 0) continue;
        sink = _sinks.putIfAbsent('', () => _Sink('', model: true));
      } else if (key.startsWith('*PAPER_SPACE')) {
        final name =
            _layoutName(block) ??
            (key == '*PAPER_SPACE' ? _activePaperName() : block.name);
        sink = _paperSink(name);
        if (key == '*PAPER_SPACE' && sink.entities > 0) continue;
      }
      if (sink == null) continue;
      for (final entity in block.entities) {
        sink.entities++;
        if (limited) {
          _skip(DrawingSkip.limit);
          continue;
        }
        _process(entity, _Frame(Affine.identity, weight: doc.lwDefault), sink);
        _drain();
      }
    }
  }

  void _drain() {
    while (_jobs.isNotEmpty) {
      if (limited) {
        _jobs.clear();
        return;
      }
      final job = _jobs.last;
      switch (job) {
        case _BlockJob():
          if (job.index >= job.entities.length) {
            _jobs.removeLast();
            continue;
          }
          _process(job.entities[job.index++], job.frame, job.sink);
        case _ArrayJob():
          if (job.cell >= job.total) {
            _jobs.removeLast();
            continue;
          }
          if (++_instances > limits.maxInstances) {
            limited = true;
            _skip(DrawingSkip.limit, job.total - job.cell);
            continue;
          }
          final cell = job.cell++;
          final insert = job.insert;
          final col = cell % insert.columns;
          final row = cell ~/ insert.columns;
          final p = insert.props;
          final block = job.block;
          final m =
              job.frame.m *
              Affine.ocs(p.ex, p.ey, p.ez) *
              Affine.translate(insert.x, insert.y, insert.z) *
              Affine.rotateZ(insert.rotation * math.pi / 180) *
              Affine.translate(
                col * insert.columnSpacing,
                row * insert.rowSpacing,
                0,
              ) *
              Affine.scale(insert.sx, insert.sy, insert.sz) *
              Affine.translate(-block.bx, -block.by, -block.bz);
          final c = job.child;
          _jobs.add(
            _BlockJob(
              block.entities,
              _Frame(
                m,
                layer: c.layer,
                color: c.color,
                weight: c.weight,
                linetype: c.linetype,
                host: c.host,
                depth: c.depth,
                block: c.block,
                parent: job.frame,
              ),
              job.sink,
            ),
          );
      }
    }
  }

  // ---------------------------------------------------------------- elementy

  void _process(DxfEntity entity, _Frame f, _Sink sink) {
    final p = entity.props;
    if (p.invisible) return;
    switch (entity) {
      case DxfLine():
        final q = entity.p;
        _polyline(p, f, f.m, sink, q, false);
      case DxfPoint():
        _point(p, f, sink, entity.x, entity.y, entity.z);
      case DxfArc():
        _arc(entity, f, sink);
      case DxfEllipse():
        _ellipse(entity, f, sink);
      case DxfPolyline():
        _polylineEntity(entity, f, sink);
      case DxfMesh():
        final s = entity.segments;
        for (var i = 0; i + 5 < s.length; i += 6) {
          _polyline(
            p,
            f,
            f.m,
            sink,
            Float64List.sublistView(s, i, i + 6),
            false,
          );
        }
      case DxfSpline():
        _spline(entity, f, sink);
      case DxfText():
        if (entity.kind == DxfTextKind.attdef && f.depth > 0) return;
        if (entity.hiddenAttribute) return;
        _text(entity, f, sink);
      case DxfMText():
        _mtext(entity, f, sink);
      case DxfInsert():
        _insert(entity, f, sink);
      case DxfBlockGeometry():
        final name = entity.block;
        final block = name == null ? null : doc.blocks[name.toUpperCase()];
        if (block == null) {
          _skip(entity.type);
          return;
        }
        _push(
          DxfInsert(
            p,
            block: block.name,
            x: block.bx,
            y: block.by,
            z: block.bz,
          ),
          block,
          f,
          sink,
        );
      case DxfQuad():
        _quad(entity, f, sink);
      case DxfLeader():
        _leader(entity, f, sink);
      case DxfRay():
        final look = _look(p, f, f.m);
        final m = f.m;
        final q = entity.p, d = entity.d;
        final x = m.x(q[0], q[1], q[2]), y = m.y(q[0], q[1], q[2]);
        final dx = m.x(q[0] + d[0], q[1] + d[1], q[2] + d[2]) - x;
        final dy = m.y(q[0] + d[0], q[1] + d[1], q[2] + d[2]) - y;
        if (!_ok(x) || !_ok(y) || !(dx.abs() + dy.abs() > 0)) {
          _skip(DrawingSkip.invalid);
          return;
        }
        sink.rays.add(_Ray(look.style, entity.infinite, x, y, dx, dy));
      case DxfViewport():
        _viewport(entity, f, sink);
      case DxfHatch():
        _hatch(entity, f, sink);
      case DxfUnsupported():
        _skip(entity.reason == 'invalid' ? DrawingSkip.invalid : entity.type);
    }
  }

  bool _budget(int vertices) {
    if (_vertices + vertices > limits.maxVertices) {
      limited = true;
      _skip(DrawingSkip.limit);
      return false;
    }
    _vertices += vertices;
    return true;
  }

  /// Łamana z punktów `x, y, z` w układzie [m].
  void _polyline(
    DxfProps p,
    _Frame f,
    Affine m,
    _Sink sink,
    Float64List xyz,
    bool closed,
  ) {
    final n = xyz.length ~/ 3;
    if (n < 2) return;
    final start = sink.coords.length;
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (var i = 0; i < n; i++) {
      final px = xyz[i * 3], py = xyz[i * 3 + 1], pz = xyz[i * 3 + 2];
      final x = m.x(px, py, pz), y = m.y(px, py, pz);
      if (!_ok(x) || !_ok(y)) {
        sink.coords.length = start;
        _skip(DrawingSkip.invalid);
        return;
      }
      sink.coords.add2(x, y);
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
    if (!_budget(n)) {
      sink.coords.length = start;
      return;
    }
    final look = _look(p, f, m);
    sink.grow(x0, y0, x1, y1);
    void record(
      int from,
      int count,
      bool closed,
      double ax,
      double ay,
      double bx,
      double by,
    ) {
      sink.polyStart.add(from);
      sink.polyLength.add(count);
      sink.polyStyle.add(look.style);
      sink.polyLinetype.add(look.linetype);
      sink.polyClosed.add(closed ? 1 : 0);
      sink.polyScale.add(look.scale);
      sink.polyBounds
        ..add2(ax, ay)
        ..add2(bx, by);
    }

    if (n <= _polylineChunk) {
      record(start, n, closed, x0, y0, x1, y1);
      return;
    }
    // Długa łamana w kawałkach ze wspólnymi końcami: kafelki i ich obrazy zostają małe,
    // a niewidoczne kawałki odpadają przy rysowaniu.
    var total = n;
    if (closed) {
      sink.coords.add2(sink.coords.data[start], sink.coords.data[start + 1]);
      total++;
    }
    final c = sink.coords.data;
    for (var from = 0; from < total - 1; from += _polylineChunk - 1) {
      final to = math.min(from + _polylineChunk - 1, total - 1);
      var ax = double.infinity, ay = double.infinity;
      var bx = double.negativeInfinity, by = double.negativeInfinity;
      for (var i = from; i <= to; i++) {
        final x = c[start + i * 2], y = c[start + i * 2 + 1];
        if (x < ax) ax = x;
        if (x > bx) bx = x;
        if (y < ay) ay = y;
        if (y > by) by = y;
      }
      record(start + from * 2, to - from + 1, false, ax, ay, bx, by);
    }
  }

  void _point(
    DxfProps p,
    _Frame f,
    _Sink sink,
    double px,
    double py,
    double pz,
  ) {
    final x = f.m.x(px, py, pz), y = f.m.y(px, py, pz);
    if (!_ok(x) || !_ok(y)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    if (!_budget(1)) return;
    final look = _look(p, f, f.m);
    sink.points.add2(x, y);
    sink.pointStyle.add(look.style);
    sink.grow(x, y, x, y);
  }

  /// Krzywa z punktów `x, y, z, w` w układzie [m].
  void _curve(DxfProps p, _Frame f, Affine m, _Sink sink, Nurbs3 c) {
    final n = c.count;
    final out = Float64List(n * 3);
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (var i = 0; i < n; i++) {
      final px = c.points[i * 4],
          py = c.points[i * 4 + 1],
          pz = c.points[i * 4 + 2];
      final x = m.x(px, py, pz), y = m.y(px, py, pz);
      final w = c.points[i * 4 + 3];
      if (!_ok(x) || !_ok(y) || !(w > 0 && w.isFinite)) {
        _skip(DrawingSkip.invalid);
        return;
      }
      out[i * 3] = x;
      out[i * 3 + 1] = y;
      out[i * 3 + 2] = w;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
    if (!_budget(n)) return;
    final look = _look(p, f, m);
    sink.curves.add(
      _Curve(
        look.style,
        look.linetype,
        look.scale,
        Nurbs(c.degree, c.knots, out),
        Float64List.fromList([x0, y0, x1, y1]),
      ),
    );
    sink.grow(x0, y0, x1, y1);
  }

  /// Wypełnienie z pierścieni (punkty `x, y` w płaszczyźnie z = [z] układu [m]).
  void _fill(
    DxfProps p,
    _Frame f,
    Affine m,
    _Sink sink,
    List<List<double>> rings, {
    double z = 0,
  }) {
    final total = rings.fold(0, (a, r) => a + r.length ~/ 2);
    if (total < 3) return;
    final out = Float64List(total * 2);
    final sizes = Int32List(rings.length);
    var k = 0;
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (var r = 0; r < rings.length; r++) {
      final ring = rings[r];
      sizes[r] = ring.length ~/ 2;
      for (var i = 0; i + 1 < ring.length; i += 2) {
        final x = m.x(ring[i], ring[i + 1], z),
            y = m.y(ring[i], ring[i + 1], z);
        if (!_ok(x) || !_ok(y)) {
          _skip(DrawingSkip.invalid);
          return;
        }
        out[k++] = x;
        out[k++] = y;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (!_budget(total)) return;
    final look = _look(p, f, m);
    final bounds = Float64List.fromList([x0, y0, x1, y1]);
    sink.fills.add(_Fill(look.style, out, sizes, bounds));
    sink.grow(x0, y0, x1, y1);
  }

  void _arc(DxfArc e, _Frame f, _Sink sink) {
    final r = e.radius;
    if (!(r > 0) || !_ok(r) || !_ok(e.cx) || !_ok(e.cy) || !_ok(e.cz)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    final m = f.m * Affine.ocs(e.props.ex, e.props.ey, e.props.ez);
    if (e.isCircle) {
      _curve(
        e.props,
        f,
        m,
        sink,
        arcNurbs(e.cx, e.cy, e.cz, r, 0, 2 * math.pi),
      );
      return;
    }
    final a0 = e.start!, a1 = e.end!;
    if (!a0.isFinite || !a1.isFinite) {
      _skip(DrawingSkip.invalid);
      return;
    }
    var sweep = (a1 - a0) % 360;
    if (sweep <= 1e-12) sweep = 360;
    _curve(
      e.props,
      f,
      m,
      sink,
      arcNurbs(e.cx, e.cy, e.cz, r, a0 * math.pi / 180, sweep * math.pi / 180),
    );
  }

  void _ellipse(DxfEllipse e, _Frame f, _Sink sink) {
    final p = e.props;
    final nl = math.sqrt(p.ex * p.ex + p.ey * p.ey + p.ez * p.ez);
    final nx = p.ex / nl, ny = p.ey / nl, nz = p.ez / nl;
    final mx = e.mx, my = e.my, mz = e.mz;
    final ratio = e.ratio;
    if (![e.cx, e.cy, e.cz, mx, my, mz, ratio, e.t0, e.t1].every(_ok) ||
        mx * mx + my * my + mz * mz == 0 ||
        !(ratio > 0)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    // Mała oś = ratio · (N × duża oś).
    final bx = ratio * (ny * mz - nz * my);
    final by = ratio * (nz * mx - nx * mz);
    final bz = ratio * (nx * my - ny * mx);
    final basis = Affine(mx, bx, nx, e.cx, my, by, ny, e.cy, mz, bz, nz, e.cz);
    var sweep = (e.t1 - e.t0) % (2 * math.pi);
    if (sweep <= 1e-12) sweep = 2 * math.pi;
    _curve(p, f, f.m * basis, sink, arcNurbs(0, 0, 0, 1, e.t0, sweep));
  }

  void _polylineEntity(DxfPolyline e, _Frame f, _Sink sink) {
    final p = e.props;
    final m = e.is3d ? f.m : f.m * Affine.ocs(p.ex, p.ey, p.ez);
    if (e.length < 2) return;
    final s = e.startWidths, w = e.endWidths;
    if (s != null && w != null && !e.is3d) {
      _widePolyline(e, f, m, sink);
      return;
    }
    final b = e.bulges;
    if (b != null && !e.is3d) {
      _curve(p, f, m, sink, bulgeNurbs(e.points, b, e.closed));
      return;
    }
    _polyline(p, f, m, sink, e.points, e.closed);
  }

  /// Polilinia z szerokością: wypełnione czworokąty odcinków (łuki z podziałem).
  void _widePolyline(DxfPolyline e, _Frame f, Affine m, _Sink sink) {
    final pts = e.points;
    final n = e.length;
    final segments = e.closed ? n : n - 1;
    final rings = <List<double>>[];
    final b = e.bulges;
    final w0 = e.startWidths!, w1 = e.endWidths!;
    for (var i = 0; i < segments; i++) {
      final j = (i + 1) % n;
      final ax = pts[i * 3], ay = pts[i * 3 + 1];
      final bx = pts[j * 3], by = pts[j * 3 + 1];
      final ws = w0[i].abs() / 2, we = w1[i].abs() / 2;
      final bulge = b == null ? 0.0 : b[i];
      final path = <double>[ax, ay];
      if (bulge != 0 && bulge.isFinite) {
        final arc = bulgeNurbs(
          Float64List.fromList([ax, ay, 0, bx, by, 0]),
          Float64List.fromList([bulge, 0]),
          false,
        );
        final flat = PointsSink();
        final dist = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
        _toNurbs2(arc)
            .tessellate(flat, math.max(dist * 1e-3, 1e-9), maxPerSpan: 64);
        path
          ..clear()
          ..addAll(flat.parts.expand((x) => x));
      } else {
        path.addAll([bx, by]);
      }
      final count = path.length ~/ 2;
      if (count < 2) continue;
      // Długość łamanej do rozkładu szerokości.
      final lengths = <double>[0];
      for (var k = 1; k < count; k++) {
        final dx = path[k * 2] - path[k * 2 - 2],
            dy = path[k * 2 + 1] - path[k * 2 - 1];
        lengths.add(lengths.last + math.sqrt(dx * dx + dy * dy));
      }
      final total = lengths.last;
      final left = <double>[], right = <double>[];
      for (var k = 0; k < count; k++) {
        final k0 = k == 0 ? 0 : k - 1, k1 = k == count - 1 ? count - 1 : k + 1;
        var dx = path[k1 * 2] - path[k0 * 2],
            dy = path[k1 * 2 + 1] - path[k0 * 2 + 1];
        final len = math.sqrt(dx * dx + dy * dy);
        if (len == 0) {
          dx = 1;
          dy = 0;
        } else {
          dx /= len;
          dy /= len;
        }
        final t = total == 0 ? 0 : lengths[k] / total;
        final half = ws + (we - ws) * t;
        left.addAll([path[k * 2] - dy * half, path[k * 2 + 1] + dx * half]);
        right.addAll([path[k * 2] + dy * half, path[k * 2 + 1] - dx * half]);
      }
      final ring = <double>[...left];
      for (var k = count - 1; k >= 0; k--) {
        ring.addAll([right[k * 2], right[k * 2 + 1]]);
      }
      if (ws == 0 && we == 0) {
        // Odcinek bez szerokości w polilinii z szerokościami: zwykła linia.
        _polyline(
          e.props,
          f,
          m,
          sink,
          Float64List.fromList([
            for (var k = 0; k < count; k++) ...[
              path[k * 2],
              path[k * 2 + 1],
              pts[2],
            ],
          ]),
          false,
        );
        continue;
      }
      rings.add(ring);
    }
    // Każdy odcinek osobno: nakładanie się sąsiednich nie może wycinać dziur.
    for (final ring in rings) {
      _fill(e.props, f, m, sink, [ring], z: pts[2]);
    }
  }

  void _spline(DxfSpline e, _Frame f, _Sink sink) {
    final c = splineNurbs(e, limits.maxSplinePoints);
    switch (c) {
      case null:
        _skip(DrawingSkip.invalid);
      case _TooLarge():
        _skip(DrawingSkip.splineTooLarge);
      case Nurbs3():
        _curve(e.props, f, f.m, sink, c);
    }
  }

  void _text(DxfText e, _Frame f, _Sink sink) {
    final style = doc.styles[e.style.toUpperCase()];
    var h = e.height;
    if (!(h > 0)) h = (style?.fixedHeight ?? 0) > 0 ? style!.fixedHeight : 2.5;
    if (!_ok(h) || ![e.x, e.y, e.z].every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    final runs = parseTextValue(e.value, maxLength: limits.maxTextLength);
    if (runs.isEmpty) return;
    final aligned = e.hAlign == 3 || e.hAlign == 5;
    final x2 = e.x2, y2 = e.y2;
    final useSecond =
        x2 != null &&
        y2 != null &&
        _ok(x2) &&
        _ok(y2) &&
        (e.hAlign != 0 || e.vAlign != 0);
    var px = e.x, py = e.y;
    var rotation = e.rotation * math.pi / 180;
    var fit = 0.0;
    final wf = e.widthFactor;
    if (aligned && useSecond) {
      final dx = x2 - e.x, dy = y2 - e.y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0) {
        rotation = math.atan2(dy, dx);
        fit = d / (h * wf);
      }
    } else if (useSecond) {
      px = x2;
      py = y2;
    }
    if (!rotation.isFinite) rotation = 0;
    final backward = (e.generation | (style?.generation ?? 0)) & 2 != 0;
    final upside = (e.generation | (style?.generation ?? 0)) & 4 != 0;
    final cos = math.cos(rotation), sin = math.sin(rotation);
    final ux = cos * h * wf * (backward ? -1 : 1),
        uy = sin * h * wf * (backward ? -1 : 1);
    final shear = math.tan(e.oblique * math.pi / 180).clamp(-10.0, 10.0);
    final vx = (-sin * h + cos * h * shear) * (upside ? -1 : 1);
    final vy = (cos * h + sin * h * shear) * (upside ? -1 : 1);
    final m = f.m * Affine.ocs(e.props.ex, e.props.ey, e.props.ez);
    _emitText(
      e.props,
      f,
      m,
      sink,
      origin: (px, py, e.z),
      u: (ux, uy, 0),
      v: (vx, vy, 0),
      runs: runs,
      build: (matrix, bounds, look) => DrawingText(
        style: look,
        matrix: matrix,
        runs: runs,
        bounds: bounds,
        hAlign: e.hAlign,
        vAlign: e.vAlign,
        fitLength: fit,
        fitHeight: e.hAlign == 3,
        drafting: _drafting(style),
        bold: style?.bold ?? false,
        italic: style?.italic ?? false,
      ),
      box: () {
        // Szacunek ramki w jednostkach tekstu (szerokość znaku około 0,75 wysokości).
        final width = math.max(
          fit,
          runs.fold(0, (a, r) => a + r.text.length) * 0.75,
        );
        final x0 = switch (e.hAlign) {
          1 || 4 => -width / 2,
          2 => -width,
          _ => 0.0,
        };
        final (y0, y1) = e.hAlign == 4
            ? (-0.7, 0.7)
            : switch (e.vAlign) {
                1 => (0.0, 1.35),
                2 => (-0.7, 0.7),
                3 => (-1.35, 0.0),
                _ => (-0.35, 1.0),
              };
        return (x0, y0, x0 + width, y1);
      }(),
    );
  }

  bool _drafting(DxfTextStyle? style) {
    if (style == null) return true;
    final font = style.font.toLowerCase();
    if (style.family != null && style.family!.isNotEmpty) return false;
    return !(font.endsWith('.ttf') ||
        font.endsWith('.otf') ||
        font.endsWith('.ttc'));
  }

  void _mtext(DxfMText e, _Frame f, _Sink sink) {
    final style = doc.styles[e.style.toUpperCase()];
    var h = e.height;
    if (!(h > 0)) h = (style?.fixedHeight ?? 0) > 0 ? style!.fixedHeight : 2.5;
    if (!_ok(h) || ![e.x, e.y, e.z].every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    final runs = parseMText(
      e.value,
      height: h,
      maxLength: limits.maxTextLength,
    );
    if (runs.isEmpty) return;
    final p = e.props;
    final nl = math.sqrt(p.ex * p.ex + p.ey * p.ey + p.ez * p.ez);
    final nx = p.ex / nl, ny = p.ey / nl, nz = p.ez / nl;
    double dx, dy, dz;
    final ex = e.dx, ey = e.dy, ez = e.dz;
    if (ex != null && ey != null && (ex != 0 || ey != 0 || (ez ?? 0) != 0)) {
      dx = ex;
      dy = ey;
      dz = ez ?? 0;
    } else {
      final r = e.rotation * math.pi / 180;
      final ocs = Affine.ocs(p.ex, p.ey, p.ez);
      final c = math.cos(r), s = math.sin(r);
      dx = ocs.x(c, s, 0);
      dy = ocs.y(c, s, 0);
      dz = ocs.i * c + ocs.j * s;
    }
    final dl = math.sqrt(dx * dx + dy * dy + dz * dz);
    if (!(dl > 0) || !dl.isFinite) {
      dx = 1;
      dy = 0;
      dz = 0;
    } else {
      dx /= dl;
      dy /= dl;
      dz /= dl;
    }
    // Oś y = N × x.
    final yx = ny * dz - nz * dy,
        yy = nz * dx - nx * dz,
        yz = nx * dy - ny * dx;
    // Szerokość akapitu w wysokościach znaku; nieprawdopodobna (uszkodzona) to brak zawijania.
    final ratio = e.width / h;
    final width = ratio >= 0.01 && ratio < 1e6 ? ratio : 0.0;
    final spacing = e.lineSpacing.isFinite
        ? e.lineSpacing.clamp(0.25, 4.0)
        : 1.0;
    final lines = '\n'.allMatches(runs.map((r) => r.text).join()).length + 1;
    final chars = runs.fold(0, (a, r) => a + r.text.length);
    final estWidth = width > 0 ? width : math.min(chars, 200) * 0.8;
    final estLines = width > 0
        ? math.max(lines, (chars * 0.8 / width).ceil())
        : lines;
    _emitText(
      p,
      f,
      f.m,
      sink,
      origin: (e.x, e.y, e.z),
      u: (dx * h, dy * h, dz * h),
      v: (yx * h, yy * h, yz * h),
      runs: runs,
      build: (matrix, bounds, look) => DrawingText(
        style: look,
        matrix: matrix,
        runs: runs,
        bounds: bounds,
        multiline: true,
        attachment: e.attachment >= 1 && e.attachment <= 9 ? e.attachment : 1,
        boxWidth: width,
        lineSpacing: spacing,
        drafting: _drafting(style),
        bold: style?.bold ?? false,
        italic: style?.italic ?? false,
      ),
      box: () {
        final attachment = e.attachment >= 1 && e.attachment <= 9
            ? e.attachment
            : 1;
        final col = (attachment - 1) % 3, row = (attachment - 1) ~/ 3;
        final height = estLines * 1.67 * spacing;
        final x0 = -col * estWidth / 2;
        final top = row * height / 2;
        return (x0, top - height, x0 + estWidth, top);
      }(),
    );
  }

  void _emitText(
    DxfProps p,
    _Frame f,
    Affine m,
    _Sink sink, {
    required (double, double, double) origin,
    required (double, double, double) u,
    required (double, double, double) v,
    required List<DrawingTextRun> runs,
    required DrawingText Function(
      Float64List matrix,
      Float64List bounds,
      int style,
    )
    build,
    required (double, double, double, double) box,
  }) {
    final (px, py, pz) = origin;
    final ox = m.x(px, py, pz), oy = m.y(px, py, pz);
    final ax = m.x(px + u.$1, py + u.$2, pz + u.$3) - ox;
    final ay = m.y(px + u.$1, py + u.$2, pz + u.$3) - oy;
    final bx = m.x(px + v.$1, py + v.$2, pz + v.$3) - ox;
    final by = m.y(px + v.$1, py + v.$2, pz + v.$3) - oy;
    if (![ox, oy, ax, ay, bx, by].every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    // Tekst widziany z boku (płaszczyzna pionowa w rzucie z góry) nic nie pokazuje.
    if ((ax * by - ay * bx).abs() < 1e-18) return;
    if (!_budget(4)) return;
    final look = _look(p, f, m);
    // Ramka z szacunku: do wymiarów całości dokładna, do pomijania niewidocznych z zapasem
    // (szerokość kroju jest znana dopiero przy rysowaniu).
    Float64List frame(double pad) {
      final (bx0, by0, bx1, by1) = box;
      var x0 = double.infinity, y0 = double.infinity;
      var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
      final px = (bx1 - bx0) * pad + pad, py = (by1 - by0) * pad + pad;
      for (final (lx, ly) in [
        (bx0 - px, by0 - py),
        (bx1 + px, by0 - py),
        (bx0 - px, by1 + py),
        (bx1 + px, by1 + py),
      ]) {
        final x = ox + ax * lx + bx * ly, y = oy + ay * lx + by * ly;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
      return Float64List.fromList([x0, y0, x1, y1]);
    }

    final tight = frame(0), padded = frame(0.5);
    if (!tight.every(_ok) || !padded.every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    final matrix = Float64List.fromList([ax, ay, bx, by, ox, oy]);
    sink.texts.add(build(matrix, padded, look.style));
    sink.grow(tight[0], tight[1], tight[2], tight[3]);
  }

  void _insert(DxfInsert e, _Frame f, _Sink sink) {
    final block = doc.blocks[e.block.toUpperCase()];
    if (block == null) {
      _skip(DrawingSkip.missingBlock);
    } else {
      _push(e, block, f, sink);
    }
    if (e.attributes.isEmpty) return;
    // Atrybuty są w układzie rodzica, z cechami wstawienia dla warstwy 0 i JakBlok.
    final child = _childFrame(e, f, block?.name);
    final attrFrame = _Frame(
      f.m,
      layer: child.layer,
      color: child.color,
      weight: child.weight,
      linetype: child.linetype,
      host: child.host,
      depth: f.depth,
      parent: f,
    );
    for (final attribute in e.attributes) {
      if (attribute.props.invisible || attribute.hiddenAttribute) continue;
      if (attribute.multiline case final mtext?) {
        _mtext(mtext, attrFrame, sink);
      } else {
        _text(attribute, attrFrame, sink);
      }
    }
  }

  _Frame _childFrame(DxfInsert e, _Frame f, String? block) {
    final p = e.props;
    final layer = _effectiveLayer(p, f);
    return _Frame(
      Affine.identity,
      layer: layer,
      color: _color(p, f, layer),
      weight: _weight(p, f, layer),
      linetype: _linetypeName(p, f, layer),
      host: f.host >= 0 ? f.host : layer,
      depth: f.depth + 1,
      block: block?.toUpperCase(),
      parent: f,
    );
  }

  void _push(DxfInsert e, DxfBlock block, _Frame f, _Sink sink) {
    final key = block.name.toUpperCase();
    if (f.contains(key)) {
      _skip(DrawingSkip.selfInsert);
      return;
    }
    if (f.depth + 1 > limits.maxDepth) {
      _skip(DrawingSkip.depth);
      return;
    }
    if (block.isXref) {
      _skip(DrawingSkip.xref);
      return;
    }
    if (![
      e.x,
      e.y,
      e.z,
      e.sx,
      e.sy,
      e.sz,
      e.rotation,
      e.columnSpacing,
      e.rowSpacing,
    ].every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    if (block.entities.isEmpty) return;
    // Ponad limit wstawień i tak nie narysujemy; ograniczenie chroni iloczyn przed
    // przepełnieniem przy uszkodzonych liczbach.
    final most = limits.maxInstances + 1;
    final columns = e.columns.clamp(1, most);
    final rows = e.rows.clamp(1, most);
    final total = columns * rows;
    final normalized = columns == e.columns && rows == e.rows
        ? e
        : DxfInsert(
            e.props,
            block: e.block,
            x: e.x,
            y: e.y,
            z: e.z,
            sx: e.sx,
            sy: e.sy,
            sz: e.sz,
            rotation: e.rotation,
            columns: columns,
            rows: rows,
            columnSpacing: e.columnSpacing,
            rowSpacing: e.rowSpacing,
          );
    _jobs.add(
      _ArrayJob(
        normalized,
        block,
        f,
        _childFrame(e, f, block.name),
        sink,
        total,
      ),
    );
  }

  void _quad(DxfQuad e, _Frame f, _Sink sink) {
    final q = e.p;
    if (!q.every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    if (e.isFace) {
      for (var k = 0; k < 4; k++) {
        if (e.hiddenEdges & (1 << k) != 0) continue;
        final a = k, b = (k + 1) % 4;
        if (q[a * 3] == q[b * 3] &&
            q[a * 3 + 1] == q[b * 3 + 1] &&
            q[a * 3 + 2] == q[b * 3 + 2]) {
          continue;
        }
        _polyline(
          e.props,
          f,
          f.m,
          sink,
          Float64List.fromList([
            q[a * 3],
            q[a * 3 + 1],
            q[a * 3 + 2],
            q[b * 3],
            q[b * 3 + 1],
            q[b * 3 + 2],
          ]),
          false,
        );
      }
      return;
    }
    // SOLID i TRACE: kolejność punktów 1, 2, 4, 3.
    final m = f.m * Affine.ocs(e.props.ex, e.props.ey, e.props.ez);
    _fill(e.props, f, m, sink, [
      [q[0], q[1], q[3], q[4], q[9], q[10], q[6], q[7]],
    ], z: q[2]);
  }

  void _leader(DxfLeader e, _Frame f, _Sink sink) {
    final pts = e.points;
    final n = pts.length ~/ 3;
    if (n < 2 || !pts.every(_ok)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    if (e.spline && n > 2) {
      final c = fitNurbs(pts);
      if (c != null) _curve(e.props, f, f.m, sink, c);
    } else {
      _polyline(e.props, f, f.m, sink, pts, false);
    }
    if (!e.arrow) return;
    // Strzałka: zamknięty trójkąt o długości DIMASZ × DIMSCALE na pierwszym punkcie, ze stylu
    // wymiarowania linii; nagłówek ma tylko ustawienia nowych wymiarów.
    final size =
        doc.dimStyles[e.style.toUpperCase()] ?? doc.dimArrow * doc.dimScale;
    var dx = pts[0] - pts[3], dy = pts[1] - pts[4];
    final len = math.sqrt(dx * dx + dy * dy);
    if (!(size > 0) || !_ok(size) || len == 0) return;
    dx /= len;
    dy /= len;
    final bx = pts[0] - dx * size, by = pts[1] - dy * size;
    final w = size / 6;
    _fill(e.props, f, f.m, sink, [
      [pts[0], pts[1], bx - dy * w, by + dx * w, bx + dy * w, by - dx * w],
    ], z: pts[2]);
  }

  void _viewport(DxfViewport e, _Frame f, _Sink sink) {
    if (sink.model || f.depth > 0) return;
    // Rzutnia 1 to widok całego arkusza, nie okno na model.
    if (e.id == 1 || e.status == 0) return;
    if (![
          e.cx,
          e.cy,
          e.width,
          e.height,
          e.viewX,
          e.viewY,
          e.targetX,
          e.targetY,
          e.viewHeight,
        ].every(_ok) ||
        !(e.width > 0 && e.height > 0)) {
      _skip(DrawingSkip.invalid);
      return;
    }
    final hw = e.width / 2, hh = e.height / 2;
    _polyline(
      e.props,
      f,
      f.m,
      sink,
      Float64List.fromList([
        e.cx - hw, e.cy - hh, 0, e.cx + hw, e.cy - hh, 0, //
        e.cx + hw, e.cy + hh, 0, e.cx - hw, e.cy + hh, 0,
      ]),
      true,
    );
    if (!e.topView || !(e.viewHeight > 0)) {
      _skip(DrawingSkip.viewport);
      return;
    }
    sink.viewports.add(
      _PendingViewport(
        e.cx,
        e.cy,
        e.width,
        e.height,
        e.targetX + e.viewX,
        e.targetY + e.viewY,
        e.height / e.viewHeight,
        e.twist * math.pi / 180,
      ),
    );
  }

  // ---------------------------------------------------------------- kreskowanie

  void _hatch(DxfHatch e, _Frame f, _Sink sink) {
    final m =
        f.m *
        Affine.ocs(e.props.ex, e.props.ey, e.props.ez) *
        Affine.translate(0, 0, e.elevation);
    final rings = <List<double>>[];
    // Rozmiar do dokładności łuków obrysu.
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    void grow(double x, double y) {
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }

    for (final loop in e.loops) {
      switch (loop) {
        case DxfHatchPolyline():
          for (var i = 0; i + 1 < loop.points.length; i += 2) {
            grow(loop.points[i], loop.points[i + 1]);
          }
        case DxfHatchEdges():
          for (final edge in loop.edges) {
            switch (edge) {
              case DxfEdgeLine():
                grow(edge.x1, edge.y1);
                grow(edge.x2, edge.y2);
              case DxfEdgeArc():
                grow(edge.cx - edge.r, edge.cy - edge.r);
                grow(edge.cx + edge.r, edge.cy + edge.r);
              case DxfEdgeEllipse():
                final r = math.sqrt(edge.mx * edge.mx + edge.my * edge.my);
                grow(edge.cx - r, edge.cy - r);
                grow(edge.cx + r, edge.cy + r);
              case DxfEdgeSpline():
                final c = edge.spline.control;
                for (var i = 0; i + 2 < c.length; i += 3) {
                  grow(c[i], c[i + 1]);
                }
                final fit = edge.spline.fit;
                for (var i = 0; i + 2 < fit.length; i += 3) {
                  grow(fit[i], fit[i + 1]);
                }
            }
          }
      }
    }
    final size = math.max(x1 - x0, y1 - y0);
    if (!(size > 0) || !_ok(size) || !_ok(x0) || !_ok(y0)) {
      _skip(e.loops.isEmpty ? 'HATCH' : DrawingSkip.invalid);
      return;
    }
    final tolerance = size * 5e-4;
    // Obrys najwyżej tylu punktów, ile zostało w limicie: pół miliona krawędzi łuków
    // (plik 20 MB) to setki milionów punktów i kilka gigabajtów, zanim limit je odrzuci.
    var room = limits.maxVertices - _vertices;
    for (final loop in e.loops) {
      final ring = _flattenLoop(loop, tolerance, room);
      if (ring == null) {
        limited = true;
        _skip(DrawingSkip.limit);
        return;
      }
      room -= ring.length ~/ 2;
      if (ring.length >= 6) rings.add(ring);
    }
    if (rings.isEmpty) {
      _skip(DrawingSkip.invalid);
      return;
    }
    if (e.gradient) _approx(DrawingApprox.gradient);
    if (e.solid) {
      _fill(e.props, f, m, sink, rings);
      return;
    }
    final segments = e.lines.isEmpty ? null : _patternSegments(e.lines, rings);
    if (segments == null) {
      _approx(DrawingApprox.patternOutline);
      for (final ring in rings) {
        final xyz = Float64List(ring.length ~/ 2 * 3);
        for (var i = 0; i < ring.length ~/ 2; i++) {
          xyz[i * 3] = ring[i * 2];
          xyz[i * 3 + 1] = ring[i * 2 + 1];
        }
        _polyline(e.props, f, m, sink, xyz, true);
      }
      return;
    }
    for (var i = 0; i + 3 < segments.length; i += 4) {
      _polyline(
        e.props,
        f,
        m,
        sink,
        Float64List.fromList([
          segments[i],
          segments[i + 1],
          0,
          segments[i + 2],
          segments[i + 3],
          0,
        ]),
        false,
      );
      if (limited) return;
    }
  }

  /// Pętla obrysu jako pierścień punktów `x, y`; null, gdy punktów byłoby więcej niż
  /// [room].
  List<double>? _flattenLoop(DxfHatchLoop loop, double tolerance, int room) {
    final out = <double>[];
    var full = false;
    void add(double x, double y) {
      if (full || !_ok(x) || !_ok(y)) return;
      if (out.length >= room * 2) {
        full = true;
        return;
      }
      final n = out.length;
      if (n >= 2 &&
          (out[n - 2] - x).abs() < 1e-12 &&
          (out[n - 1] - y).abs() < 1e-12) {
        return;
      }
      out.addAll([x, y]);
    }

    void addNurbs(Nurbs3 c) {
      final flat = PointsSink();
      _toNurbs2(c).tessellate(flat, tolerance, maxPerSpan: 256);
      for (final part in flat.parts) {
        for (var i = 0; i + 1 < part.length; i += 2) {
          add(part[i], part[i + 1]);
        }
      }
    }

    switch (loop) {
      case DxfHatchPolyline():
        final pts = loop.points;
        final n = pts.length ~/ 2;
        final b = loop.bulges;
        if (b == null) {
          for (var i = 0; i < n; i++) {
            add(pts[i * 2], pts[i * 2 + 1]);
          }
        } else if (n >= 2) {
          final xyz = Float64List(n * 3);
          for (var i = 0; i < n; i++) {
            xyz[i * 3] = pts[i * 2];
            xyz[i * 3 + 1] = pts[i * 2 + 1];
          }
          addNurbs(bulgeNurbs(xyz, b, true));
        }
      case DxfHatchEdges():
        for (final edge in loop.edges) {
          if (full) break;
          switch (edge) {
            case DxfEdgeLine():
              add(edge.x1, edge.y1);
              add(edge.x2, edge.y2);
            case DxfEdgeArc():
              if (!(edge.r > 0) ||
                  ![
                    edge.cx,
                    edge.cy,
                    edge.r,
                    edge.start,
                    edge.end,
                  ].every(_ok)) {
                continue;
              }
              // Łuk zgodny z zegarem ma w pliku kąty odbite względem osi x.
              final a0 = edge.ccw ? edge.start : -edge.start;
              final a1 = edge.ccw ? edge.end : -edge.end;
              var sweep = edge.ccw ? (a1 - a0) % 360 : -((a0 - a1) % 360);
              if (sweep.abs() <= 1e-12) sweep = edge.ccw ? 360 : -360;
              addNurbs(
                arcNurbs(
                  edge.cx,
                  edge.cy,
                  0,
                  edge.r,
                  a0 * math.pi / 180,
                  sweep * math.pi / 180,
                ),
              );
            case DxfEdgeEllipse():
              final mx = edge.mx, my = edge.my;
              if (mx == 0 && my == 0 ||
                  ![
                    mx,
                    my,
                    edge.cx,
                    edge.cy,
                    edge.ratio,
                    edge.start,
                    edge.end,
                  ].every(_ok)) {
                continue;
              }
              final basis = Affine(
                mx,
                -my * edge.ratio,
                0,
                edge.cx,
                my,
                mx * edge.ratio,
                0,
                edge.cy,
                0,
                0,
                1,
                0,
              );
              final a0 = edge.ccw ? edge.start : -edge.start;
              final a1 = edge.ccw ? edge.end : -edge.end;
              var sweep = edge.ccw ? (a1 - a0) % 360 : -((a0 - a1) % 360);
              if (sweep.abs() <= 1e-12) sweep = edge.ccw ? 360 : -360;
              final unit = arcNurbs(
                0,
                0,
                0,
                1,
                a0 * math.pi / 180,
                sweep * math.pi / 180,
              );
              final pts = unit.points;
              for (var i = 0; i < unit.count; i++) {
                final x = pts[i * 4], y = pts[i * 4 + 1];
                pts[i * 4] = basis.x(x, y, 0);
                pts[i * 4 + 1] = basis.y(x, y, 0);
              }
              addNurbs(unit);
            case DxfEdgeSpline():
              final c = splineNurbs(edge.spline, limits.maxSplinePoints);
              if (c is Nurbs3) addNurbs(c);
          }
        }
    }
    if (full) return null;
    // Pierścień bez powtórzonego punktu na końcu.
    if (out.length >= 4 &&
        (out[0] - out[out.length - 2]).abs() < 1e-12 &&
        (out[1] - out[out.length - 1]).abs() < 1e-12) {
      out.length -= 2;
    }
    return out;
  }

  /// Odcinki wzoru przycięte do obszaru (parzysto-nieparzyście); null, gdy wzór jest zbyt
  /// gęsty (wtedy obrys).
  List<double>? _patternSegments(
    List<DxfPatternLine> lines,
    List<List<double>> rings,
  ) {
    final out = <double>[];
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (final ring in rings) {
      for (var i = 0; i + 1 < ring.length; i += 2) {
        x0 = math.min(x0, ring[i]);
        x1 = math.max(x1, ring[i]);
        y0 = math.min(y0, ring[i + 1]);
        y1 = math.max(y1, ring[i + 1]);
      }
    }
    var familyLines = 0;
    for (final line in lines) {
      final a = line.angle * math.pi / 180;
      final dx = math.cos(a), dy = math.sin(a);
      final nx = -dy, ny = dx;
      final spacing = line.ox * nx + line.oy * ny;
      if (!spacing.isFinite ||
          spacing.abs() < 1e-12 ||
          ![line.angle, line.bx, line.by, line.ox, line.oy].every(_ok)) {
        continue;
      }
      // Zakres numerów linii obejmujący obszar.
      var sMin = double.infinity, sMax = double.negativeInfinity;
      for (final (cx, cy) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]) {
        final s = (cx - line.bx) * nx + (cy - line.by) * ny;
        sMin = math.min(sMin, s);
        sMax = math.max(sMax, s);
      }
      final kMin = math.min(sMin / spacing, sMax / spacing);
      final kMax = math.max(sMin / spacing, sMax / spacing);
      // Zbyt gęsto albo numery linii poza zakresem liczb całkowitych: obrys.
      if (!(kMax - kMin <= limits.maxHatchLines) ||
          math.max(kMin.abs(), kMax.abs()) > 1e15) {
        return null;
      }
      final k0 = kMin.floor(), k1 = kMax.ceil();
      familyLines += k1 - k0 + 1;
      if (familyLines > limits.maxHatchLines) return null;
      // Krawędzie przypisane do numerów linii, które przecinają.
      // Przecięć krawędzi z liniami wzoru najwyżej tyle, ile odcinków wzoru (inaczej
      // obrys): zygzak 200 tys. krawędzi przez 16 tys. linii to 3 mld wpisów i
      // kilkanaście gigabajtów pamięci z pliku 4 MB.
      var crossings = 0;
      for (final ring in rings) {
        final n = ring.length ~/ 2;
        for (var i = 0; i < n; i++) {
          final j = (i + 1) % n;
          final sa =
              ((ring[i * 2] - line.bx) * nx +
                  (ring[i * 2 + 1] - line.by) * ny) /
              spacing;
          final sb =
              ((ring[j * 2] - line.bx) * nx +
                  (ring[j * 2 + 1] - line.by) * ny) /
              spacing;
          crossings += (sa - sb).abs().floor() + 1;
          if (crossings > limits.maxHatchSegments * 4) return null;
        }
      }
      final buckets = <int, List<int>>{};
      final edges = <double>[];
      for (final ring in rings) {
        final n = ring.length ~/ 2;
        for (var i = 0; i < n; i++) {
          final j = (i + 1) % n;
          final ax = ring[i * 2], ay = ring[i * 2 + 1];
          final bx = ring[j * 2], by = ring[j * 2 + 1];
          final sa = ((ax - line.bx) * nx + (ay - line.by) * ny) / spacing;
          final sb = ((bx - line.bx) * nx + (by - line.by) * ny) / spacing;
          final e = edges.length;
          edges.addAll([ax, ay, bx, by, sa, sb]);
          final lo = math.min(sa, sb).ceil(), hi = math.max(sa, sb).floor();
          for (var k = lo; k <= hi; k++) {
            (buckets[k] ??= []).add(e);
          }
        }
      }
      final dashes = line.dashes.every(_ok) ? line.dashes : const <double>[];
      final period = dashes.fold(0.0, (a, b) => a + b.abs());
      // Kresek na najdłuższym odcinku nie więcej niż limit (inaczej obrys).
      if (dashes.isNotEmpty &&
          period > 0 &&
          !((x1 - x0 + y1 - y0) / period * dashes.length <=
              limits.maxHatchSegments)) {
        return null;
      }
      final ts = <double>[];
      for (final entry in buckets.entries) {
        final k = entry.key;
        ts.clear();
        for (final e in entry.value) {
          final sa = edges[e + 4], sb = edges[e + 5];
          // Półotwarte przecięcie: wierzchołek na linii liczy się raz.
          if ((sa <= k && sb > k) || (sb <= k && sa > k)) {
            final t = (k - sa) / (sb - sa);
            final px = edges[e] + (edges[e + 2] - edges[e]) * t;
            final py = edges[e + 1] + (edges[e + 3] - edges[e + 1]) * t;
            ts.add(px * dx + py * dy);
          }
        }
        if (ts.length < 2) continue;
        ts.sort();
        // Punkt linii k najbliżej początku układu: baza + k·przesunięcie.
        final ox = line.bx + k * line.ox, oy = line.by + k * line.oy;
        final origin = ox * dx + oy * dy;
        final px0 = ox - origin * dx, py0 = oy - origin * dy;
        void emit(double t0, double t1) {
          out.addAll([
            px0 + dx * t0,
            py0 + dy * t0,
            px0 + dx * t1,
            py0 + dy * t1,
          ]);
        }

        for (var i = 0; i + 1 < ts.length; i += 2) {
          final ta = ts[i], tb = ts[i + 1];
          if (dashes.isEmpty || !(period > 0)) {
            emit(ta, tb);
          } else {
            // Kreski od początku wzoru tej linii (przesunięcie rośnie z każdą linią).
            final start = origin;
            // Reszta z dzielenia zamiast numeru okresu: bez przepełnienia liczb całkowitych.
            var t = ta - (ta - start) % period;
            var d = 0;
            while (t < tb) {
              final len = dashes[d];
              final next = t + len.abs();
              if (len >= 0) {
                final s = math.max(t, ta),
                    e = math.min(len == 0 ? t : next, tb);
                if (len == 0 && t >= ta && t <= tb) {
                  emit(t, t + period * 1e-3);
                } else if (e > s) {
                  emit(s, e);
                }
              }
              // Kreska ginie w zaokrągleniu daleko od początku układu: obrys.
              if (len != 0 && next <= t) return null;
              t = next;
              d = (d + 1) % dashes.length;
              if (out.length > limits.maxHatchSegments * 4) return null;
            }
          }
          if (out.length > limits.maxHatchSegments * 4) return null;
        }
      }
    }
    return out;
  }

  // ---------------------------------------------------------------- zakończenie

  void _finishRays() {
    for (final sink in _sinks.values) {
      if (sink.rays.isEmpty) continue;
      if (!(sink.x1 >= sink.x0)) {
        _skip('XLINE', sink.rays.length);
        continue;
      }
      final pad = math.max(sink.x1 - sink.x0, sink.y1 - sink.y0) * 0.1 + 1;
      final bx0 = sink.x0 - pad,
          by0 = sink.y0 - pad,
          bx1 = sink.x1 + pad,
          by1 = sink.y1 + pad;
      for (final ray in sink.rays) {
        // Przycięcie prostej do ramki (Liang-Barsky).
        var t0 = ray.infinite ? double.negativeInfinity : 0.0;
        var t1 = double.infinity;
        bool clip(double p, double q) {
          if (p == 0) return q >= 0;
          final r = q / p;
          if (p < 0) {
            if (r > t1) return false;
            if (r > t0) t0 = r;
          } else {
            if (r < t0) return false;
            if (r < t1) t1 = r;
          }
          return true;
        }

        if (clip(-ray.dx, ray.x - bx0) &&
            clip(ray.dx, bx1 - ray.x) &&
            clip(-ray.dy, ray.y - by0) &&
            clip(ray.dy, by1 - ray.y) &&
            t1 > t0 &&
            t0.isFinite &&
            t1.isFinite) {
          final ax = ray.x + ray.dx * t0, ay = ray.y + ray.dy * t0;
          final bx = ray.x + ray.dx * t1, by = ray.y + ray.dy * t1;
          final start = sink.coords.length;
          sink.coords
            ..add2(ax, ay)
            ..add2(bx, by);
          sink.polyStart.add(start);
          sink.polyLength.add(2);
          sink.polyStyle.add(ray.style);
          sink.polyLinetype.add(-1);
          sink.polyClosed.add(0);
          sink.polyScale.add(1);
          sink.polyBounds
            ..add2(math.min(ax, bx), math.min(ay, by))
            ..add2(math.max(ax, bx), math.max(ay, by));
        }
      }
    }
  }

  /// Podział na kafelki i wynik.
  Future<Drawing> finish({
    DrawingPacer? pacer,
    bool truncated = false,
    bool dwg = false,
  }) async {
    _init();
    _finishRays();
    final spaces = <DrawingSpace>[];
    final model = _sinks[''] ?? _Sink('', model: true);
    final modelSpace = await _tile(model, pacer, null);
    spaces.add(modelSpace);
    // Układy w kolejności zakładek.
    final order = <String, int>{
      for (final l in doc.layouts.values) l.name.toUpperCase(): l.tabOrder,
    };
    final papers =
        _sinks.entries
            .where(
              (e) =>
                  e.key != '' &&
                  e.value.primitives + e.value.viewports.length > 0,
            )
            .toList()
          ..sort(
            (a, b) => (order[a.value.name.toUpperCase()] ?? 1 << 20).compareTo(
              order[b.value.name.toUpperCase()] ?? 1 << 20,
            ),
          );
    for (final entry in papers) {
      spaces.add(await _tile(entry.value, pacer, modelSpace));
    }
    return Drawing(
      version: doc.version,
      units: doc.insUnits,
      spaces: spaces,
      layers: layers,
      styles: styles,
      linetypes: linetypes,
      skipped: skipped,
      approximated: approximated,
      truncated: truncated,
      limited: limited,
      unsupportedCodepage: doc.unsupportedCodepage,
      invalidCharacters: doc.invalidCharacters,
      binary: doc.binary,
      dwg: dwg,
    );
  }

  Future<DrawingSpace> _tile(
    _Sink s,
    DrawingPacer? pacer,
    DrawingSpace? model,
  ) async {
    final empty = !(s.x1 >= s.x0);
    final originX = empty ? 0.0 : (s.x0 + s.x1) / 2;
    final originY = empty ? 0.0 : (s.y0 + s.y1) / 2;
    final nPoly = s.polyStart.length;
    final nPoints = s.pointStyle.length;
    final nCurves = s.curves.length;
    final nFills = s.fills.length;
    final total = s.primitives;
    // Rodzaj i numer każdego elementu: 0 łamana, 1 punkt, 2 krzywa, 3 wypełnienie, 4 tekst.
    final kinds = Uint8List(total);
    final refs = Int32List(total);
    final cx = Float64List(total), cy = Float64List(total);
    final box = Float64List(total * 4);
    // Waga elementu: liczba punktów do narysowania (krzywe: punkty kontrolne razy cztery).
    final weight = Int32List(total);
    var n = 0;
    void put(
      int kind,
      int ref,
      double ax,
      double ay,
      double bx,
      double by, [
      int w = 1,
    ]) {
      weight[n] = w;
      kinds[n] = kind;
      refs[n] = ref;
      cx[n] = (ax + bx) / 2;
      cy[n] = (ay + by) / 2;
      box[n * 4] = ax;
      box[n * 4 + 1] = ay;
      box[n * 4 + 2] = bx;
      box[n * 4 + 3] = by;
      n++;
    }

    for (var i = 0; i < nPoly; i++) {
      final b = s.polyBounds.data;
      put(
        0,
        i,
        b[i * 4],
        b[i * 4 + 1],
        b[i * 4 + 2],
        b[i * 4 + 3],
        s.polyLength[i],
      );
    }
    for (var i = 0; i < nPoints; i++) {
      final x = s.points[i * 2], y = s.points[i * 2 + 1];
      put(1, i, x, y, x, y);
    }
    for (var i = 0; i < nCurves; i++) {
      final b = s.curves[i].bounds;
      put(2, i, b[0], b[1], b[2], b[3], s.curves[i].curve.count * 4);
    }
    for (var i = 0; i < nFills; i++) {
      final b = s.fills[i].bounds;
      put(3, i, b[0], b[1], b[2], b[3], s.fills[i].points.length ~/ 2);
    }
    for (var i = 0; i < s.texts.length; i++) {
      final b = s.texts[i].bounds;
      put(4, i, b[0], b[1], b[2], b[3], 4);
    }
    final index = Int32List(total);
    for (var i = 0; i < total; i++) {
      index[i] = i;
    }
    final main = s.model ? _mainPart(cx, cy, box) : null;
    // Podział k-d według środków elementów, aż do kafelków po kilka tysięcy elementów.
    final leaves = <(int, int)>[];
    final stack = <(int, int, int)>[(0, total, 0)];
    var spreadSplits = _spreadSplits;
    while (stack.isNotEmpty) {
      final (lo, hi, depth) = stack.removeLast();
      var points = 0;
      for (var i = lo; i < hi && points <= _tileVertices; i++) {
        points += weight[index[i]];
      }
      if ((hi - lo <= _tileItems && points <= _tileVertices) ||
          hi - lo <= 1 ||
          depth > 40) {
        if (hi - lo > 1 &&
            depth <= 40 &&
            spreadSplits > 0 &&
            _spread(index, lo, hi, cx, cy, box)) {
          spreadSplits--;
          final mid = (lo + hi) >> 1;
          stack
            ..add((lo, mid, depth + 1))
            ..add((mid, hi, depth + 1));
          continue;
        }
        if (hi > lo) leaves.add((lo, hi));
        continue;
      }
      var ax = double.infinity, ay = double.infinity;
      var bx = double.negativeInfinity, by = double.negativeInfinity;
      for (var i = lo; i < hi; i++) {
        final k = index[i];
        ax = math.min(ax, cx[k]);
        bx = math.max(bx, cx[k]);
        ay = math.min(ay, cy[k]);
        by = math.max(by, cy[k]);
      }
      if (bx - ax <= 0 && by - ay <= 0) {
        leaves.add((lo, hi));
        continue;
      }
      final key = bx - ax >= by - ay ? cx : cy;
      final mid = (lo + hi) >> 1;
      _select(index, key, lo, hi - 1, mid);
      stack
        ..add((lo, mid, depth + 1))
        ..add((mid, hi, depth + 1));
      if (pacer != null && pacer.due) await pacer.pause();
    }
    final tiles = <DrawingTile>[];
    for (final (lo, hi) in leaves) {
      tiles.add(_pack(s, index, lo, hi, kinds, refs, box, originX, originY));
      if (pacer != null && pacer.due) await pacer.pause();
    }
    final viewports = [
      if (model != null)
        for (final v in s.viewports)
          DrawingViewport(
            cx: v.cx - originX,
            cy: v.cy - originY,
            width: v.width,
            height: v.height,
            modelX: v.mx - model.originX,
            modelY: v.my - model.originY,
            scale: v.scale,
            twist: v.twist,
          ),
    ];
    return DrawingSpace(
      name: s.name,
      model: s.model,
      originX: originX,
      originY: originY,
      bounds: Float64List.fromList(
        empty
            ? [
                double.infinity,
                double.infinity,
                double.negativeInfinity,
                double.negativeInfinity,
              ]
            : [s.x0 - originX, s.y0 - originY, s.x1 - originX, s.y1 - originY],
      ),
      tiles: tiles,
      viewports: viewports,
      entityCount: s.entities,
      paperUnits: s.paperUnits,
      main: main == null
          ? null
          : Float64List.fromList([
              main[0] - originX,
              main[1] - originY,
              main[2] - originX,
              main[3] - originY,
            ]),
    );
  }

  DrawingTile _pack(
    _Sink s,
    Int32List index,
    int lo,
    int hi,
    Uint8List kinds,
    Int32List refs,
    Float64List box,
    double originX,
    double originY,
  ) {
    var ax = double.infinity, ay = double.infinity;
    var bx = double.negativeInfinity, by = double.negativeInfinity;
    for (var i = lo; i < hi; i++) {
      final k = index[i];
      ax = math.min(ax, box[k * 4]);
      ay = math.min(ay, box[k * 4 + 1]);
      bx = math.max(bx, box[k * 4 + 2]);
      by = math.max(by, box[k * 4 + 3]);
    }
    // Początek kafelka w środku jego ramki (bezwzględnie): liczby 32-bitowe są małe
    // względem niego. W kafelku zapisany względem początku przestrzeni.
    final ox = (ax + bx) / 2, oy = (ay + by) / 2;
    final lines = <int, _F32>{};
    final points = <int, _F32>{};
    final paths = <PathItem>[];
    final curves = <CurveItem>[];
    final fills = <FillItem>[];
    final texts = <DrawingText>[];
    var vertices = 0;
    for (var i = lo; i < hi; i++) {
      final k = index[i];
      final r = refs[k];
      switch (kinds[k]) {
        case 0:
          final start = s.polyStart[r], count = s.polyLength[r];
          final closed = s.polyClosed[r] == 1;
          final c = s.coords.data;
          vertices += count;
          final linetype = s.polyLinetype[r];
          if (linetype >= 0) {
            final pts = Float64List(count * 2);
            for (var q = 0; q < count; q++) {
              pts[q * 2] = c[start + q * 2] - ox;
              pts[q * 2 + 1] = c[start + q * 2 + 1] - oy;
            }
            paths.add(
              PathItem(
                s.polyStyle[r],
                linetype,
                s.polyScale[r],
                pts,
                closed,
                Float64List.fromList([
                  box[k * 4] - ox,
                  box[k * 4 + 1] - oy,
                  box[k * 4 + 2] - ox,
                  box[k * 4 + 3] - oy,
                ]),
              ),
            );
            continue;
          }
          final out = lines.putIfAbsent(s.polyStyle[r], _F32.new);
          final segs = closed ? count : count - 1;
          for (var q = 0; q < segs; q++) {
            final a = start + q * 2;
            final b = start + ((q + 1) % count) * 2;
            out
              ..add(c[a] - ox)
              ..add(c[a + 1] - oy)
              ..add(c[b] - ox)
              ..add(c[b + 1] - oy);
          }
        case 1:
          final out = points.putIfAbsent(s.pointStyle[r], _F32.new);
          out
            ..add(s.points[r * 2] - ox)
            ..add(s.points[r * 2 + 1] - oy);
          vertices++;
        case 2:
          final c = s.curves[r];
          final src = c.curve.points;
          final pts = Float64List(src.length);
          for (var q = 0; q < src.length; q += 3) {
            pts[q] = src[q] - ox;
            pts[q + 1] = src[q + 1] - oy;
            pts[q + 2] = src[q + 2];
          }
          vertices += src.length ~/ 3;
          curves.add(
            CurveItem(
              c.style,
              c.linetype,
              c.scale,
              Nurbs(c.curve.degree, c.curve.knots, pts),
              Float64List.fromList([
                c.bounds[0] - ox,
                c.bounds[1] - oy,
                c.bounds[2] - ox,
                c.bounds[3] - oy,
              ]),
            ),
          );
        case 3:
          final fill = s.fills[r];
          final pts = Float32List(fill.points.length);
          for (var q = 0; q < pts.length; q += 2) {
            pts[q] = fill.points[q] - ox;
            pts[q + 1] = fill.points[q + 1] - oy;
          }
          vertices += pts.length ~/ 2;
          fills.add(
            FillItem(
              fill.style,
              pts,
              fill.rings,
              Float64List.fromList([
                fill.bounds[0] - ox,
                fill.bounds[1] - oy,
                fill.bounds[2] - ox,
                fill.bounds[3] - oy,
              ]),
            ),
          );
        case 4:
          texts.add(s.texts[r].shifted(ox, oy));
          vertices += 4;
      }
    }
    return DrawingTile(
      ox: ox - originX,
      oy: oy - originY,
      bounds: Float64List.fromList([
        ax - originX,
        ay - originY,
        bx - originX,
        by - originY,
      ]),
      lines: [for (final e in lines.entries) LineBatch(e.key, e.value.take())],
      paths: paths,
      curves: curves,
      fills: fills,
      points: [
        for (final e in points.entries) PointBatch(e.key, e.value.take()),
      ],
      texts: texts,
      vertices: vertices,
    );
  }
}

/// Granice głównej części rysunku, gdy najwyżej co dziesiąty element leży bardzo daleko od
/// reszty, a całość jest przez to ponad 20 razy większa; inaczej null. Za resztę uchodzą
/// środki między 5. a 95. setną częścią na każdej osi, z dużym zapasem na boki.
Float64List? _mainPart(Float64List cx, Float64List cy, Float64List box) {
  final n = cx.length;
  if (n < 8) return null;
  final trim = math.max(1, n ~/ 20);
  final index = Int32List(n);
  (double, double) middle(Float64List key) {
    for (var i = 0; i < n; i++) {
      index[i] = i;
    }
    _select(index, key, 0, n - 1, trim);
    final low = key[index[trim]];
    _select(index, key, 0, n - 1, n - 1 - trim);
    return (low, key[index[n - 1 - trim]]);
  }

  final (x0, x1) = middle(cx);
  final (y0, y1) = middle(cy);
  final span = math.max(x1 - x0, y1 - y0);
  if (!(span > 0)) return null;
  final reach = span * 10;
  final main = Float64List(4), whole = Float64List(4);
  for (final b in [main, whole]) {
    b
      ..fillRange(0, 2, double.infinity)
      ..fillRange(2, 4, double.negativeInfinity);
  }
  void grow(Float64List b, int k) {
    b[0] = math.min(b[0], box[k * 4]);
    b[1] = math.min(b[1], box[k * 4 + 1]);
    b[2] = math.max(b[2], box[k * 4 + 2]);
    b[3] = math.max(b[3], box[k * 4 + 3]);
  }

  var far = 0;
  for (var k = 0; k < n; k++) {
    grow(whole, k);
    if (cx[k] < x0 - reach ||
        cx[k] > x1 + reach ||
        cy[k] < y0 - reach ||
        cy[k] > y1 + reach) {
      far++;
    } else {
      grow(main, k);
    }
  }
  if (far == 0 || far * 10 > n) return null;
  double extent(Float64List b) => math.max(b[2] - b[0], b[3] - b[1]);
  return extent(whole) > extent(main) * 20 ? main : null;
}

/// Czy elementy `index[lo..hi)` po podziale w połowie (wzdłuż dłuższego boku środków)
/// mają połowę [_tileSpread] razy mniejszą od całości. Gdy tak, `index` zostaje
/// podzielony; gdy nie, kolejność (a z nią kolejność rysowania) się nie zmienia.
bool _spread(
  Int32List index,
  int lo,
  int hi,
  Float64List cx,
  Float64List cy,
  Float64List box,
) {
  var ax = double.infinity, ay = double.infinity;
  var bx = double.negativeInfinity, by = double.negativeInfinity;
  for (var i = lo; i < hi; i++) {
    final k = index[i];
    ax = math.min(ax, cx[k]);
    bx = math.max(bx, cx[k]);
    ay = math.min(ay, cy[k]);
    by = math.max(by, cy[k]);
  }
  if (!(bx - ax > 0 || by - ay > 0)) return false;
  double extent(int from, int to) {
    var x0 = double.infinity, y0 = double.infinity;
    var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
    for (var i = from; i < to; i++) {
      final k = index[i];
      x0 = math.min(x0, box[k * 4]);
      y0 = math.min(y0, box[k * 4 + 1]);
      x1 = math.max(x1, box[k * 4 + 2]);
      y1 = math.max(y1, box[k * 4 + 3]);
    }
    return math.max(x1 - x0, y1 - y0);
  }

  final whole = extent(lo, hi);
  final before = Int32List.fromList(index.sublist(lo, hi));
  final mid = (lo + hi) >> 1;
  _select(index, bx - ax >= by - ay ? cx : cy, lo, hi - 1, mid);
  final part = math.min(extent(lo, mid), extent(mid, hi));
  if (whole > part * _tileSpread) return true;
  index.setRange(lo, hi, before);
  return false;
}

/// Wybór k-tego elementu (quickselect) w `index[lo..hi]` według [key].
/// Element [k] na swoim miejscu (Hoare). Oś losowa (stałe ziarno): środkowa degeneruje
/// do czasu kwadratowego na regularnych szykach wstawień.
void _select(Int32List index, Float64List key, int from, int to, int k) {
  var lo = from, hi = to;
  var seed = 0x2545F491 ^ (to - from);
  while (hi > lo) {
    seed ^= seed << 13;
    seed &= 0x7FFFFFFF;
    seed ^= seed >> 17;
    seed ^= seed << 5;
    seed &= 0x7FFFFFFF;
    final pivot = key[index[lo + seed % (hi - lo + 1)]];
    var i = lo, j = hi;
    while (i <= j) {
      while (key[index[i]] < pivot) {
        i++;
      }
      while (key[index[j]] > pivot) {
        j--;
      }
      if (i <= j) {
        final t = index[i];
        index[i] = index[j];
        index[j] = t;
        i++;
        j--;
      }
    }
    if (k <= j) {
      hi = j;
    } else if (k >= i) {
      lo = i;
    } else {
      return;
    }
  }
}

/// Krzywa 3D bez przekształcenia jako krzywa 2D (rzut na XY).
Nurbs _toNurbs2(Nurbs3 c) {
  final out = Float64List(c.count * 3);
  for (var i = 0; i < c.count; i++) {
    out[i * 3] = c.points[i * 4];
    out[i * 3 + 1] = c.points[i * 4 + 1];
    out[i * 3 + 2] = c.points[i * 4 + 3];
  }
  return Nurbs(c.degree, c.knots, out);
}

/// Splajn za duży do pokazania.
final class _TooLarge {
  const _TooLarge();
}

/// Krzywa splajnu: punkty kontrolne z węzłami, a gdy węzły są błędne, węzły jednostajne;
/// bez punktów kontrolnych krzywa przez punkty dopasowania. null: nic się nie da narysować.
Object? splineNurbs(DxfSpline e, int maxPoints) {
  final control = e.control;
  final count = control.length ~/ 3;
  if (count > maxPoints ||
      e.knots.length > maxPoints * 2 ||
      e.fit.length ~/ 3 > maxPoints) {
    return const _TooLarge();
  }
  final degree = e.degree;
  final weights = e.weights;
  if (count >= 2 && degree >= 1 && degree <= 11 && count >= degree + 1) {
    for (final v in control) {
      if (!_ok(v)) return null;
    }
    var knots = e.knots;
    if (!validNurbs(degree, knots, count, weights)) {
      if (weights != null &&
          !validNurbs(
            degree,
            clampedUniformKnots(count, degree),
            count,
            weights,
          )) {
        return null;
      }
      knots = clampedUniformKnots(count, degree);
    }
    final pts = Float64List(count * 4);
    for (var i = 0; i < count; i++) {
      pts[i * 4] = control[i * 3];
      pts[i * 4 + 1] = control[i * 3 + 1];
      pts[i * 4 + 2] = control[i * 3 + 2];
      pts[i * 4 + 3] = weights?[i] ?? 1;
    }
    return Nurbs3(degree, knots, pts);
  }
  if (e.fit.length >= 6) {
    for (final v in e.fit) {
      if (!_ok(v)) return null;
    }
    Float64List? unit(Float64List? t) {
      if (t == null) return null;
      final l = math.sqrt(t[0] * t[0] + t[1] * t[1] + t[2] * t[2]);
      if (!(l > 0) || !l.isFinite) return null;
      return Float64List.fromList([t[0] / l, t[1] / l, t[2] / l]);
    }

    return fitNurbs(
      e.fit,
      startTangent: unit(e.startTangent),
      endTangent: unit(e.endTangent),
      closed: e.closed,
    );
  }
  return null;
}
