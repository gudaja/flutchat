import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cad_drawing_reader/cad_drawing_reader.dart';
import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_curves.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/dxf_entities.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';

/// Rysunki DWG (MED-23): biblioteka cad_drawing_reader czyta plik, a ten plik zamienia jej
/// tabele i elementy na model DXF ([DxfDocument], [DxfEntity]), który rysuje ten sam
/// [DrawingBuilder] co pliki DXF. Różnice, o które trzeba dbać:
///
/// * kąty w bibliotece są w radianach, w modelu DXF w stopniach (łuki, teksty, wstawienia,
///   kreskowanie, rzutnie, style tekstu); parametry elipsy w obu w radianach;
/// * współrzędne zostają jak w pliku: elementy płaskie w układzie OCS z kierunkiem
///   wyciągnięcia, reszta w WCS (tak samo jak w DXF);
/// * kolor: indeks ACI (0 JakBlok, 256 JakWarstwa) i prawdziwy kolor, który ma
///   pierwszeństwo; rodzaj linii null to JakWarstwa, „ByBlock” po nazwie;
/// * MULTILEADER, którego rysownik DXF nie zna, staje się blokiem z liniami odniesienia,
///   strzałkami, półką i tekstem albo blokiem treści;
/// * numer rzutni (DXF 69) jest kolejnym numerem rzutni w bloku arkusza (tak liczy go
///   ACadSharp), a „wyłączona” to bit 0x20000 flag (DXF 90).

/// Największa ilość danych po rozpakowaniu (wszystkie sekcje razem), którą przyjmujemy.
///
/// Zmierzone na próbkach ACadSharp (2004–2018): dane rozpakowane to 1,25–4,5 rozmiaru
/// pliku, a obiekty biblioteki i model rysunku zajmują w pamięci kilka razy więcej niż
/// dane, z których powstały. Limit 4 × największy plik podglądu przepuszcza prawdziwe
/// rysunki z zapasem, a zatrzymuje pliki, które z kilku megabajtów rozwijają się w setki
/// (ochrona przed brakiem pamięci, a w przeglądarce przed zamarznięciem karty).
abstract final class DwgReadLimits {
  /// Komputer: domyślny limit biblioteki.
  static const desktop = 256 << 20;

  /// Telefon: pamięć dla aplikacji jest kilka razy mniejsza niż na komputerze.
  static const phone = 128 << 20;

  /// Przeglądarka: plik do 16 MiB, cała praca w wątku interfejsu, liczby w JavaScripcie
  /// zajmują więcej niż w Darcie.
  static const web = 64 << 20;
}

/// Wczytuje rysunek DWG z [bytes]. Bez [pacer] w jednym kroku (osobny wątek), z [pacer]
/// w kawałkach z przerwaniem (web). Rzuca wyjątki biblioteki ([DwgException]) albo
/// [DrawingCancelled].
Future<Drawing> buildDwgDrawing(
  Uint8List bytes, {
  DrawingLimits limits = const DrawingLimits(),
  int maxDecompressedBytes = DwgReadLimits.desktop,
  DrawingPacer? pacer,
}) async {
  final options = DwgReadOptions(
    maxDecompressedBytes: maxDecompressedBytes,
    timeSlice: pacer?.slice ?? const Duration(milliseconds: 12),
  );
  final DwgDrawing dwg;
  if (pacer == null) {
    dwg = readDwgSync(bytes, options: options);
  } else {
    final token = DwgCancelToken();
    pacer.onCancel(token.cancel);
    try {
      dwg = await readDwg(bytes, options: options, cancelToken: token);
    } on DwgCancelledException {
      throw const DrawingCancelled();
    }
  }
  return drawingFromDwg(dwg, limits: limits, pacer: pacer);
}

/// Rysunek z odczytanego pliku DWG: zamiana na model DXF i ten sam [DrawingBuilder].
Future<Drawing> drawingFromDwg(
  DwgDrawing dwg, {
  DrawingLimits limits = const DrawingLimits(),
  DrawingPacer? pacer,
}) async {
  final adapter = DwgAdapter(dwg, pacer: pacer);
  final builder = DrawingBuilder(adapter.document, limits);
  await adapter.convert(builder.addTop);
  builder.finishBlocks();
  return builder.finish(
    pacer: pacer,
    truncated: adapter.document.truncated,
    dwg: true,
  );
}

/// Zamiana [DwgDrawing] na [DxfDocument] i elementy z poziomu pliku (jak sekcja ENTITIES).
final class DwgAdapter {
  DwgAdapter(this.dwg, {this.pacer});

  final DwgDrawing dwg;
  final DrawingPacer? pacer;
  final document = DxfDocument();

  /// Kolejne numery bloków z treścią MULTILEADER.
  var _leaderBlocks = 0;

  /// Wypełnia [document] (nagłówek, tabele, bloki, układy), potem podaje [onEntity]
  /// elementy przestrzeni modelu i aktywnego arkusza, w kolejności rysowania.
  Future<DxfDocument> convert(void Function(DxfEntity entity) onEntity) async {
    _header();
    _tables();
    _layouts();
    final model = dwg.modelSpace;
    final paper = dwg.paperSpace;
    for (final block in dwg.blocks) {
      final top = identical(block, model) || identical(block, paper);
      final def = DxfBlock(
        block.name,
        block.basePoint.x,
        block.basePoint.y,
        block.basePoint.z,
        (block.anonymous ? 1 : 0) |
            (block.hasAttributes ? 2 : 0) |
            (block.isXref || block.isXrefOverlay ? 4 : 0) |
            (block.isXrefOverlay ? 8 : 0),
      )..recordHandle = _hex(block.handle);
      // Pierwsza definicja wygrywa (jak w czytniku DXF).
      document.blocks.putIfAbsent(block.name.toUpperCase(), () => def);
      // Przestrzeń modelu i aktywny arkusz idą strumieniem, jak sekcja ENTITIES w DXF.
      if (top) continue;
      final space = block.isPaperSpace;
      await _entities(block, space, _layoutOf(block), def.entities.add);
    }
    await _entities(model, false, null, onEntity);
    if (paper != null) {
      await _entities(paper, true, _layoutOf(paper), onEntity);
    }
    return document;
  }

  Future<void> _entities(
    DwgBlock block,
    bool paperSpace,
    String? layout,
    void Function(DxfEntity entity) add,
  ) async {
    var viewports = 0;
    for (final entity in block.entities) {
      final id = entity is DwgViewport ? ++viewports : 0;
      final converted = _entity(entity, paperSpace, layout, id);
      if (converted != null) add(converted);
      final pacer = this.pacer;
      if (pacer != null && pacer.due) await pacer.pause();
    }
  }

  // ---------------------------------------------------------------- nagłówek i tabele

  void _header() {
    final h = dwg.header;
    final doc = document
      ..version = dwg.version
      ..codepage = dwg.codepage
      ..insUnits = h.insUnits
      ..invalidCharacters = dwg.report.textDecodingIssues;
    if (h.linetypeScale.isFinite && h.linetypeScale > 0) {
      doc.ltScale = h.linetypeScale;
    }
    if (h.dimensionArrowSize.isFinite && h.dimensionArrowSize >= 0) {
      doc.dimArrow = h.dimensionArrowSize;
    }
    if (h.dimensionScale.isFinite && h.dimensionScale > 0) {
      doc.dimScale = h.dimensionScale;
    }
    // Uszkodzone obiekty biblioteka pomija i liczy: pokazujemy resztę z uwagą jak przy
    // urwanym DXF. Nieodczytana miniatura nie zmienia rysunku.
    final report = dwg.report;
    doc.truncated =
        report.damagedCount > 0 ||
        report.warnings.any((w) => !w.startsWith('Thumbnail'));
  }

  void _tables() {
    final doc = document;
    for (final l in dwg.layers) {
      final c = l.color;
      final layer = DxfLayer(l.name)
        ..color = c.index >= 1 && c.index <= 255 ? c.index : 7
        ..trueColor = c.rgb
        ..off = l.off
        ..frozen = l.frozen
        ..linetype = l.linetype
        ..lineweight = l.lineweight;
      doc.layers.putIfAbsent(l.name.toUpperCase(), () => layer);
    }
    for (final t in dwg.linetypes) {
      doc.linetypes.putIfAbsent(
        t.name.toUpperCase(),
        () => DxfLinetype(t.name, [for (final e in t.elements) e.length]),
      );
    }
    for (final s in dwg.textStyles) {
      if (s.isShapeFile || s.name.isEmpty) continue;
      final style = DxfTextStyle(s.name)
        ..font = s.font
        ..fixedHeight = s.fixedHeight
        ..widthFactor = s.widthFactor
        ..oblique = _deg(s.oblique)
        ..generation = s.generation;
      doc.styles.putIfAbsent(s.name.toUpperCase(), () => style);
    }
    for (final s in dwg.dimensionStyles) {
      final size = s.scaledArrowSize;
      if (size.isFinite && size >= 0) {
        doc.dimStyles.putIfAbsent(s.name.toUpperCase(), () => size);
      }
    }
  }

  void _layouts() {
    for (final l in dwg.layouts) {
      document.layouts[_hex(l.handle)] = DxfLayout(
        l.name,
        l.tabOrder,
        _hex(l.blockHandle),
        l.paperUnits,
      );
    }
    for (final b in dwg.blocks) {
      if (b.layoutHandle != 0) {
        document.recordLayouts[_hex(b.handle)] = _hex(b.layoutHandle);
      }
      document.recordNames[_hex(b.handle)] = b.name;
    }
  }

  String? _layoutOf(DwgBlock block) {
    for (final l in dwg.layouts) {
      if (l.blockHandle == block.handle || l.handle == block.layoutHandle) {
        return l.name;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- elementy

  DxfProps _props(
    DwgEntity e, {
    Vec3? extrusion,
    bool paperSpace = false,
    String? layout,
  }) {
    final p = e.properties;
    final c = p.color;
    final props = DxfProps()
      ..layer = p.layer
      ..color = _aci(c)
      ..trueColor = c.rgb
      ..linetype = p.linetype
      ..linetypeScale = p.linetypeScale.isFinite && p.linetypeScale > 0
          ? p.linetypeScale
          : 1
      ..lineweight = p.lineweight
      ..invisible = p.invisible
      ..paperSpace = paperSpace
      ..layout = layout;
    if (extrusion != null) _extrude(props, extrusion);
    return props;
  }

  DxfEntity? _entity(DwgEntity e, bool paperSpace, String? layout, int id) {
    DxfProps props([Vec3? extrusion]) =>
        _props(e, extrusion: extrusion, paperSpace: paperSpace, layout: layout);
    switch (e) {
      case DwgLine():
        return DxfLine(
          props(e.extrusion),
          Float64List.fromList([
            e.start.x,
            e.start.y,
            e.start.z,
            e.end.x,
            e.end.y,
            e.end.z,
          ]),
        );
      case DwgPoint():
        return DxfPoint(
          props(e.extrusion),
          e.location.x,
          e.location.y,
          e.location.z,
        );
      case DwgCircle():
        return DxfArc(
          props(e.extrusion),
          e.center.x,
          e.center.y,
          e.center.z,
          e.radius,
        );
      case DwgArc():
        return DxfArc(
          props(e.extrusion),
          e.center.x,
          e.center.y,
          e.center.z,
          e.radius,
          start: _deg(e.startAngle),
          end: _deg(e.endAngle),
        );
      case DwgEllipse():
        return DxfEllipse(
          props(e.extrusion),
          cx: e.center.x,
          cy: e.center.y,
          cz: e.center.z,
          mx: e.majorAxis.x,
          my: e.majorAxis.y,
          mz: e.majorAxis.z,
          ratio: e.ratio,
          t0: e.startParameter,
          t1: e.endParameter,
        );
      case DwgLwPolyline():
        return _lwPolyline(e, props(e.extrusion));
      case DwgPolyline():
        return _polyline(e, props(e.extrusion));
      case DwgSpline():
        return _spline(props(), e);
      case DwgText():
        return _text(DxfTextKind.text, props(e.extrusion), e);
      case DwgAttribute():
        // Atrybuty są tylko na liście wstawienia.
        return _text(DxfTextKind.attrib, props(e.extrusion), e);
      case DwgAttributeDefinition():
        return _text(DxfTextKind.attdef, props(e.extrusion), e);
      case DwgMText():
        return _mtext(props(e.extrusion), e);
      case DwgInsert():
        final insert = DxfInsert(
          props(e.extrusion),
          block: e.blockName,
          x: e.insertion.x,
          y: e.insertion.y,
          z: e.insertion.z,
          sx: e.scale.x,
          sy: e.scale.y,
          sz: e.scale.z,
          rotation: _deg(e.rotation),
          columns: e.columns,
          rows: e.rows,
          columnSpacing: e.columnSpacing,
          rowSpacing: e.rowSpacing,
        );
        for (final a in e.attributes) {
          insert.attributes.add(
            _text(
              DxfTextKind.attrib,
              _props(
                a,
                extrusion: a.extrusion,
                paperSpace: paperSpace,
                layout: layout,
              ),
              a,
            ),
          );
        }
        return insert;
      case DwgDimension():
        // Wygląd wymiaru jest w bloku anonimowym (*D…), jak w DXF.
        return DxfBlockGeometry(props(e.extrusion), e.type, e.blockName);
      case DwgTable():
        final block = e.blockName;
        if (block == null) return DxfUnsupported(props(), e.type);
        return DxfInsert(
          props(e.extrusion),
          block: block,
          x: e.insertion.x,
          y: e.insertion.y,
          z: e.insertion.z,
          sx: e.scale.x,
          sy: e.scale.y,
          sz: e.scale.z,
          rotation: _deg(e.rotation),
        );
      case DwgSolid():
        return DxfQuad(props(e.extrusion), e.type, _corners(e.corners));
      case Dwg3dFace():
        return DxfQuad(
          props(),
          e.type,
          _corners(e.corners),
          hiddenEdges: e.invisibleEdges,
        );
      case DwgXLine():
        return DxfRay(props(), true, _xyz(e.point), _xyz(e.direction));
      case DwgRay():
        return DxfRay(props(), false, _xyz(e.start), _xyz(e.direction));
      case DwgLeader():
        return DxfLeader(
          props(e.extrusion),
          points: _points(_withHookLine(e)),
          arrow: e.arrowhead,
          spline: e.spline,
          style: e.styleName,
        );
      case DwgMultiLeader():
        return _multiLeader(e, props(e.normal));
      case DwgViewport():
        final d = e.viewDirection;
        return DxfViewport(
          props(),
          cx: e.center.x,
          cy: e.center.y,
          width: e.width,
          height: e.height,
          id: id,
          // Bit 0x20000 flag rzutni (DXF 90): rzutnia wyłączona.
          status: e.status & 0x20000 != 0 ? 0 : 1,
          viewX: e.viewCenter.x,
          viewY: e.viewCenter.y,
          targetX: e.viewTarget.x,
          targetY: e.viewTarget.y,
          viewHeight: e.viewHeight,
          twist: _deg(e.twistAngle),
          topView: d.x.abs() < 1e-9 && d.y.abs() < 1e-9 && d.z > 0,
        );
      case DwgHatch():
        return _hatch(props(e.extrusion), e);
      case DwgUnsupportedEntity():
        final name = e.dxfName.trim();
        return DxfUnsupported(props(), name.isEmpty ? '?' : name);
    }
  }

  DxfPolyline _lwPolyline(DwgLwPolyline e, DxfProps props) {
    final v = e.vertices;
    final n = v.length;
    final points = Float64List(n * 3);
    final bulges = Float64List(n);
    final w0 = Float64List(n);
    final w1 = Float64List(n);
    var anyBulge = false;
    // Szerokości wierzchołków są w pliku tylko wtedy, gdy nie ma stałej szerokości.
    final perVertex = v.any((p) => p.startWidth != 0 || p.endWidth != 0);
    final anyWidth = perVertex || e.constantWidth != 0;
    for (var i = 0; i < n; i++) {
      points[i * 3] = v[i].x;
      points[i * 3 + 1] = v[i].y;
      points[i * 3 + 2] = e.elevation;
      bulges[i] = v[i].bulge;
      if (v[i].bulge != 0) anyBulge = true;
      w0[i] = perVertex ? v[i].startWidth : e.constantWidth;
      w1[i] = perVertex ? v[i].endWidth : e.constantWidth;
    }
    return DxfPolyline(
      props,
      points: points,
      closed: e.closed,
      bulges: anyBulge ? bulges : null,
      startWidths: anyWidth ? w0 : null,
      endWidths: anyWidth ? w1 : null,
    );
  }

  DxfEntity _polyline(DwgPolyline e, DxfProps props) {
    final v = e.vertices;
    if (e.kind == DwgPolylineKind.polygonMesh) {
      return polygonMesh(
            props,
            [for (final p in v) p.location.x],
            [for (final p in v) p.location.y],
            [for (final p in v) p.location.z],
            e.meshM,
            e.meshN,
            e.flags,
          ) ??
          DxfUnsupported(props, e.type, 'invalid');
    }
    if (e.kind == DwgPolylineKind.polyfaceMesh) {
      return polyfaceMesh(
        props,
        [for (final p in v) p.location.x],
        [for (final p in v) p.location.y],
        [for (final p in v) p.location.z],
        [
          for (final f in e.faces) ...[
            ...f.take(4),
            ...List.filled(4 - math.min(4, f.length), 0),
          ],
        ],
      );
    }
    final is3d = e.kind == DwgPolylineKind.polyline3d;
    // Splajn dopasowany (flaga 4): wierzchołki z dopasowania (8) bez ramki (16), jak w DXF.
    final splineFit = e.flags & 4 != 0 && v.any((p) => p.flags & 8 != 0);
    final keep = [
      for (final p in v)
        if (!(splineFit && p.flags & 16 != 0)) p,
    ];
    final n = keep.length;
    final points = Float64List(n * 3);
    final b = Float64List(n), s = Float64List(n), w = Float64List(n);
    var anyBulge = false, anyWidth = false;
    for (var i = 0; i < n; i++) {
      final p = keep[i];
      points[i * 3] = p.location.x;
      points[i * 3 + 1] = p.location.y;
      points[i * 3 + 2] = is3d ? p.location.z : e.elevation;
      if (!is3d) {
        b[i] = p.bulge;
        s[i] = p.startWidth;
        w[i] = p.endWidth;
        if (b[i] != 0) anyBulge = true;
        if (s[i] != 0 || w[i] != 0) anyWidth = true;
      }
    }
    return DxfPolyline(
      props,
      points: points,
      closed: e.closed,
      bulges: anyBulge ? b : null,
      startWidths: anyWidth ? s : null,
      endWidths: anyWidth ? w : null,
      is3d: is3d,
    );
  }

  DxfSpline _spline(DxfProps props, DwgSpline e) {
    final count = e.controlPoints.length;
    if (count == 0 && e.fitPoints.length >= 2) {
      final fitted = _fitted(props, e);
      if (fitted != null) return fitted;
    }
    return DxfSpline(
      props,
      degree: e.degree,
      flags: e.flags,
      knots: Float64List.fromList(e.knots),
      control: _points(e.controlPoints),
      weights: e.weights.isNotEmpty && e.weights.length == count
          ? Float64List.fromList(e.weights)
          : null,
      fit: _points(e.fitPoints),
      startTangent: e.startTangent == null ? null : _xyz(e.startTangent!),
      endTangent: e.endTangent == null ? null : _xyz(e.endTangent!),
    );
  }

  /// Splajn zapisany punktami dopasowania (AutoCAD 2013 i nowsze) jako punkty kontrolne.
  /// Styczne końców w DWG to pochodne względem parametru długości cięciw sprowadzonego do
  /// [0, 1], z długością (AutoCAD z dwóch punktów i stycznych daje punkty kontrolne
  /// P0 + T0/3 i P1 − T1/3, tak jak w jego eksporcie DXF). Rysownik DXF dostaje same
  /// kierunki, więc pochodne trzeba podzielić przez łączną długość cięciw.
  DxfSpline? _fitted(DxfProps props, DwgSpline e) {
    final fit = _points(e.fitPoints);
    var total = 0.0;
    for (var i = 1; i < e.fitPoints.length; i++) {
      final a = e.fitPoints[i - 1], b = e.fitPoints[i];
      final dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z;
      total += math.sqrt(dx * dx + dy * dy + dz * dz);
    }
    if (!(total > 0) || !total.isFinite) return null;
    Float64List? derivative(Vec3? t) =>
        t == null ||
            (t.x == 0 && t.y == 0 && t.z == 0) ||
            ![t.x, t.y, t.z].every((v) => v.isFinite)
        ? null
        : Float64List.fromList([t.x / total, t.y / total, t.z / total]);
    final curve = fitNurbs(
      fit,
      startTangent: derivative(e.startTangent),
      endTangent: derivative(e.endTangent),
      closed: e.closed,
    );
    if (curve == null) return null;
    final n = curve.count;
    final control = Float64List(n * 3);
    for (var i = 0; i < n; i++) {
      control[i * 3] = curve.points[i * 4];
      control[i * 3 + 1] = curve.points[i * 4 + 1];
      control[i * 3 + 2] = curve.points[i * 4 + 2];
    }
    return DxfSpline(
      props,
      degree: curve.degree,
      flags: e.flags & ~4,
      knots: curve.knots,
      control: control,
      weights: null,
      fit: Float64List(0),
    );
  }

  DxfText _text(DxfTextKind kind, DxfProps props, DwgTextBase e) {
    final (tag, hidden, multiline) = switch (e) {
      DwgAttribute() => (e.tag, e.hidden, e.multiline),
      DwgAttributeDefinition() => (e.tag, e.flags & 1 != 0, e.multiline),
      DwgText() => ('', false, null),
    };
    final second = e.alignment;
    return DxfText(
      props,
      kind: kind,
      // Definicja atrybutu poza blokiem pokazuje nazwę (jak w czytniku DXF).
      value: kind == DxfTextKind.attdef ? tag : e.value,
      x: e.insertion.x,
      y: e.insertion.y,
      z: e.insertion.z,
      x2: second?.x,
      y2: second?.y,
      height: e.height,
      rotation: _deg(e.rotation),
      widthFactor: e.widthFactor.isFinite && e.widthFactor > 0
          ? e.widthFactor
          : 1,
      oblique: e.oblique.isFinite ? _deg(e.oblique) : 0,
      style: e.style,
      generation: e.generation,
      hAlign: e.horizontalAlignment,
      vAlign: e.verticalAlignment,
      hiddenAttribute: hidden,
      tag: tag,
      multiline: multiline == null || multiline.value.isEmpty
          ? null
          : _mtext(props, multiline),
    );
  }

  DxfMText _mtext(DxfProps props, DwgMText e) {
    final d = e.xAxisDirection;
    return DxfMText(
      props,
      value: e.value,
      x: e.insertion.x,
      y: e.insertion.y,
      z: e.insertion.z,
      height: e.height,
      width: e.rectangleWidth,
      attachment: e.attachment,
      dx: d.x,
      dy: d.y,
      dz: d.z,
      style: e.style,
      lineSpacing: e.lineSpacingFactor,
    );
  }

  /// Punkty LEADER z zaczepem (krótka kreska przy tekście) przed ostatnim punktem, tak jak
  /// w eksporcie DXF. W DWG zaczepu nie ma: długość to strzałka ze stylu wymiarowania.
  List<Vec3> _withHookLine(DwgLeader e) {
    final size = dwg.dimensionStyleByName(e.styleName)?.scaledArrowSize;
    final hook = size == null ? null : e.hookLineEnd(size);
    if (hook == null) return e.vertices;
    return [...e.vertices.take(e.vertices.length - 1), hook, e.vertices.last];
  }

  /// MULTILEADER jako blok (jeden element jak w pliku): linie odniesienia ze strzałkami,
  /// półka i tekst albo blok treści. Części bez własnej warstwy i koloru dziedziczą je
  /// z elementu (warstwa 0, JakBlok), więc warstwy i kolory działają jak w AutoCAD.
  DxfEntity _multiLeader(DwgMultiLeader e, DxfProps props) {
    final parts = <DxfEntity>[];
    DxfProps part(DwgColor color) {
      final p = DxfProps()
        ..color = color.rgb == null && color.index == 256 ? 0 : _aci(color)
        ..trueColor = color.rgb
        ..linetype = 'BYBLOCK'
        ..lineweight = -2;
      _extrude(p, e.normal);
      return p;
    }

    final arrow = e.arrowheadSize;
    for (final root in e.roots) {
      final c = root.connectionPoint;
      if (e.pathType != 0) {
        for (final line in root.lines) {
          final pts = [...line.points, c];
          if (pts.length < 2) continue;
          final lineProps = part(e.lineColor);
          parts.add(
            DxfLeader(
              lineProps,
              points: _points(pts),
              arrow: false,
              spline: e.pathType == 2,
            ),
          );
          final head = _arrowhead(pts, arrow);
          if (head != null) {
            parts.add(DxfQuad(part(e.lineColor), 'SOLID', head));
          }
        }
      }
      final d = root.direction;
      final len = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
      final landing = root.landingDistance;
      if (e.doglegEnabled && landing > 0 && len > 0 && len.isFinite) {
        final k = landing / len;
        parts.add(
          DxfLine(
            part(e.lineColor),
            Float64List.fromList([
              c.x,
              c.y,
              c.z,
              c.x + d.x * k,
              c.y + d.y * k,
              c.z + d.z * k,
            ]),
          ),
        );
      }
    }
    final text = e.text;
    final at = e.textLocation;
    if (text != null && text.isNotEmpty && at != null) {
      final d = e.textDirection;
      parts.add(
        DxfMText(
          part(e.textColor),
          value: text,
          x: at.x,
          y: at.y,
          z: at.z,
          height: e.textHeight,
          width: e.textWidth,
          attachment: e.textAttachment,
          dx: d.x,
          dy: d.y,
          dz: d.z,
          rotation: _deg(e.textRotation),
          style: e.textStyle ?? 'STANDARD',
        ),
      );
    }
    final block = e.blockName;
    final where = e.blockLocation;
    if (block != null && where != null) {
      parts.add(
        DxfInsert(
          part(DwgColor.byBlock),
          block: block,
          x: where.x,
          y: where.y,
          z: where.z,
          sx: e.blockScale.x,
          sy: e.blockScale.y,
          sz: e.blockScale.z,
          rotation: _deg(e.blockRotation),
        ),
      );
    }
    // Dwukropka nie ma w nazwach bloków AutoCAD: nazwa nie zderzy się z blokiem z pliku.
    final name = '*MLEADER:${_hex(e.handle)}:${_leaderBlocks++}';
    document.blocks[name.toUpperCase()] = DxfBlock(name, 0, 0, 0, 1)
      ..entities.addAll(parts);
    return DxfBlockGeometry(props, e.type, name);
  }

  DxfHatch _hatch(DxfProps props, DwgHatch e) {
    final loops = <DxfHatchLoop>[];
    for (final loop in e.loops) {
      switch (loop) {
        case DwgHatchPolylineLoop():
          final v = loop.vertices;
          final points = Float64List(v.length * 2);
          final bulges = Float64List(v.length);
          var anyBulge = false;
          for (var i = 0; i < v.length; i++) {
            points[i * 2] = v[i].x;
            points[i * 2 + 1] = v[i].y;
            bulges[i] = v[i].bulge;
            if (v[i].bulge != 0) anyBulge = true;
          }
          loops.add(DxfHatchPolyline(points, anyBulge ? bulges : null));
        case DwgHatchEdgeLoop():
          loops.add(
            DxfHatchEdges([for (final edge in loop.edges) _edge(edge)]),
          );
      }
    }
    return DxfHatch(
      props,
      solid: e.solid || e.gradient,
      elevation: e.elevation.isFinite ? e.elevation : 0,
      loops: loops,
      lines: [
        for (final l in e.patternLines)
          DxfPatternLine(
            angle: _deg(l.angle),
            bx: l.base.x,
            by: l.base.y,
            ox: l.offset.x,
            oy: l.offset.y,
            dashes: Float64List.fromList(l.dashes),
          ),
      ],
      gradient: e.gradient,
    );
  }

  DxfHatchEdge _edge(DwgHatchEdge edge) => switch (edge) {
    DwgHatchLineEdge() => DxfEdgeLine(
      edge.start.x,
      edge.start.y,
      edge.end.x,
      edge.end.y,
    ),
    DwgHatchArcEdge() => DxfEdgeArc(
      edge.center.x,
      edge.center.y,
      edge.radius,
      _deg(edge.startAngle),
      _deg(edge.endAngle),
      edge.counterClockwise,
    ),
    DwgHatchEllipseEdge() => DxfEdgeEllipse(
      edge.center.x,
      edge.center.y,
      edge.majorAxis.x,
      edge.majorAxis.y,
      edge.ratio,
      _deg(edge.startAngle),
      _deg(edge.endAngle),
      edge.counterClockwise,
    ),
    DwgHatchSplineEdge() => DxfEdgeSpline(
      DxfSpline(
        DxfProps(),
        degree: edge.degree,
        flags: (edge.periodic ? 2 : 0) | (edge.rational ? 4 : 0),
        knots: Float64List.fromList(edge.knots),
        control: _points2(edge.controlPoints),
        weights:
            edge.rational &&
                edge.weights.length == edge.controlPoints.length &&
                edge.weights.isNotEmpty
            ? Float64List.fromList(edge.weights)
            : null,
        fit: _points2(edge.fitPoints),
        startTangent: edge.startTangent == null
            ? null
            : Float64List.fromList([
                edge.startTangent!.x,
                edge.startTangent!.y,
                0,
              ]),
        endTangent: edge.endTangent == null
            ? null
            : Float64List.fromList([edge.endTangent!.x, edge.endTangent!.y, 0]),
      ),
    ),
  };
}

/// Grot strzałki (zamknięty, wypełniony) na pierwszym punkcie [pts]: długość [size],
/// szerokość jedna trzecia długości, jak strzałka LEADER w rysowniku.
Float64List? _arrowhead(List<Vec3> pts, double size) {
  if (!(size > 0) || !size.isFinite) return null;
  final tip = pts[0];
  Vec3? next;
  for (final p in pts.skip(1)) {
    if (p.x != tip.x || p.y != tip.y) {
      next = p;
      break;
    }
  }
  if (next == null) return null;
  var dx = tip.x - next.x, dy = tip.y - next.y;
  final len = math.sqrt(dx * dx + dy * dy);
  dx /= len;
  dy /= len;
  final bx = tip.x - dx * size, by = tip.y - dy * size;
  final w = size / 6;
  // SOLID: punkty 1, 2, 3 i 4 = 3 (trójkąt).
  return Float64List.fromList([
    tip.x, tip.y, tip.z, //
    bx - dy * w, by + dx * w, tip.z,
    bx + dy * w, by - dx * w, tip.z,
    bx + dy * w, by - dx * w, tip.z,
  ]);
}

/// Indeks ACI z koloru biblioteki (0 JakBlok, 256 JakWarstwa; spoza zakresu JakWarstwa).
int _aci(DwgColor c) {
  final i = c.index.abs();
  return i > 256 ? 256 : i;
}

void _extrude(DxfProps p, Vec3 n) {
  final ok =
      n.x.isFinite &&
      n.y.isFinite &&
      n.z.isFinite &&
      n.x * n.x + n.y * n.y + n.z * n.z >= 1e-24;
  p
    ..ex = ok ? n.x : 0
    ..ey = ok ? n.y : 0
    ..ez = ok ? n.z : 1;
}

double _deg(double radians) => radians * 180 / math.pi;

String _hex(int handle) => handle.toRadixString(16).toUpperCase();

Float64List _xyz(Vec3 v) => Float64List.fromList([v.x, v.y, v.z]);

Float64List _points(List<Vec3> points) {
  final out = Float64List(points.length * 3);
  for (var i = 0; i < points.length; i++) {
    out[i * 3] = points[i].x;
    out[i * 3 + 1] = points[i].y;
    out[i * 3 + 2] = points[i].z;
  }
  return out;
}

Float64List _points2(List<Vec2> points) {
  final out = Float64List(points.length * 3);
  for (var i = 0; i < points.length; i++) {
    out[i * 3] = points[i].x;
    out[i * 3 + 1] = points[i].y;
  }
  return out;
}

Float64List _corners(List<Vec3> corners) {
  final out = Float64List(12);
  for (var k = 0; k < 4; k++) {
    final c = corners.isEmpty
        ? Vec3.zero
        : corners[math.min(k, corners.length - 1)];
    out[k * 3] = c.x;
    out[k * 3 + 1] = c.y;
    out[k * 3 + 2] = c.z;
  }
  return out;
}
