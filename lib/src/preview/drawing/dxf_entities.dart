import 'dart:typed_data';

/// Wspólne cechy elementu DXF (kody 8, 62, 420, 6, 48, 370, 60, 67, 410, 210-230).
final class DxfProps {
  String layer = '0';

  /// Kolor ACI: 0 JakBlok, 256 JakWarstwa, 1-255 indeks.
  int color = 256;

  /// Prawdziwy kolor 0xRRGGBB (kod 420); ma pierwszeństwo przed [color].
  int? trueColor;

  /// Rodzaj linii; null: JakWarstwa.
  String? linetype;
  double linetypeScale = 1;

  /// Grubość w setnych mm; -1 JakWarstwa, -2 JakBlok, -3 domyślna.
  int lineweight = -1;
  bool invisible = false;
  bool paperSpace = false;

  /// Nazwa układu (kod 410, od R2000).
  String? layout;

  /// Kierunek wyciągnięcia (oś Z układu OCS).
  double ex = 0, ey = 0, ez = 1;
}

/// Element DXF po odczycie: współrzędne jak w pliku (OCS albo WCS, zależnie od typu).
sealed class DxfEntity {
  DxfEntity(this.props);
  final DxfProps props;
}

final class DxfLine extends DxfEntity {
  DxfLine(super.props, this.p);

  /// x1, y1, z1, x2, y2, z2 (WCS).
  final Float64List p;
}

final class DxfPoint extends DxfEntity {
  DxfPoint(super.props, this.x, this.y, this.z);
  final double x, y, z;
}

/// Okrąg (bez kątów) albo łuk; środek w OCS, kąty w stopniach przeciwnie do zegara.
final class DxfArc extends DxfEntity {
  DxfArc(
    super.props,
    this.cx,
    this.cy,
    this.cz,
    this.radius, {
    this.start,
    this.end,
  });
  final double cx, cy, cz, radius;
  final double? start, end;
  bool get isCircle => start == null;
}

/// Elipsa: środek i koniec dużej osi (względem środka) w WCS, parametry w radianach.
final class DxfEllipse extends DxfEntity {
  DxfEllipse(
    super.props, {
    required this.cx,
    required this.cy,
    required this.cz,
    required this.mx,
    required this.my,
    required this.mz,
    required this.ratio,
    required this.t0,
    required this.t1,
  });
  final double cx, cy, cz, mx, my, mz, ratio, t0, t1;
}

/// Polilinia 2D (LWPOLYLINE, POLYLINE 2D w OCS) albo 3D (WCS).
final class DxfPolyline extends DxfEntity {
  DxfPolyline(
    super.props, {
    required this.points,
    required this.closed,
    this.bulges,
    this.startWidths,
    this.endWidths,
    this.is3d = false,
  });

  /// x, y, z kolejnych wierzchołków.
  final Float64List points;
  final bool closed;
  final Float64List? bulges;
  final Float64List? startWidths;
  final Float64List? endWidths;
  final bool is3d;
  int get length => points.length ~/ 3;
}

/// Siatka (POLYLINE 3D mesh i polyface) jako krawędzie w WCS.
final class DxfMesh extends DxfEntity {
  DxfMesh(super.props, this.segments);

  /// Pary punktów x, y, z.
  final Float64List segments;
}

/// Splajn NURBS w WCS (albo w OCS dla krawędzi kreskowania).
final class DxfSpline extends DxfEntity {
  DxfSpline(
    super.props, {
    required this.degree,
    required this.flags,
    required this.knots,
    required this.control,
    required this.weights,
    required this.fit,
    this.startTangent,
    this.endTangent,
  });
  final int degree;

  /// 1 zamknięty, 2 okresowy, 4 wymierny.
  final int flags;
  final Float64List knots;

  /// x, y, z punktów kontrolnych.
  final Float64List control;
  final Float64List? weights;

  /// x, y, z punktów dopasowania.
  final Float64List fit;
  final Float64List? startTangent;
  final Float64List? endTangent;
  bool get closed => flags & 1 != 0;
}

enum DxfTextKind { text, attrib, attdef }

/// TEXT, ATTRIB i ATTDEF: punkty w OCS, kąty w stopniach.
final class DxfText extends DxfEntity {
  DxfText(
    super.props, {
    required this.kind,
    required this.value,
    required this.x,
    required this.y,
    required this.z,
    required this.height,
    this.x2,
    this.y2,
    this.rotation = 0,
    this.widthFactor = 1,
    this.oblique = 0,
    this.style = 'STANDARD',
    this.generation = 0,
    this.hAlign = 0,
    this.vAlign = 0,
    this.hiddenAttribute = false,
    this.tag = '',
    this.multiline,
  });
  final DxfTextKind kind;
  final String value;
  final double x, y, z, height;
  final double? x2, y2;
  final double rotation, widthFactor, oblique;
  final String style;

  /// 2 tekst odwrócony w poziomie, 4 do góry nogami.
  final int generation;

  /// 0 do lewej, 1 do środka, 2 do prawej, 3 wyrównany, 4 środek, 5 dopasowany.
  final int hAlign;

  /// 0 linia bazowa, 1 dół, 2 środek, 3 góra.
  final int vAlign;
  final bool hiddenAttribute;
  final String tag;

  /// Atrybut wielowierszowy (od AutoCAD 2018): tekst w MTEXT zamiast [value].
  final DxfMText? multiline;
}

/// MTEXT: punkt i kierunek w WCS.
final class DxfMText extends DxfEntity {
  DxfMText(
    super.props, {
    required this.value,
    required this.x,
    required this.y,
    required this.z,
    required this.height,
    this.width = 0,
    this.attachment = 1,
    this.dx,
    this.dy,
    this.dz,
    this.rotation = 0,
    this.style = 'STANDARD',
    this.lineSpacing = 1,
  });
  final String value;
  final double x, y, z, height, width;

  /// 1-9: góra/środek/dół × lewo/środek/prawo.
  final int attachment;
  final double? dx, dy, dz;
  final double rotation;
  final String style;
  final double lineSpacing;
}

/// INSERT (także szyk MINSERT), ACAD_TABLE i inne odwołania do bloku z położeniem.
final class DxfInsert extends DxfEntity {
  DxfInsert(
    super.props, {
    required this.block,
    required this.x,
    required this.y,
    required this.z,
    this.sx = 1,
    this.sy = 1,
    this.sz = 1,
    this.rotation = 0,
    this.columns = 1,
    this.rows = 1,
    this.columnSpacing = 0,
    this.rowSpacing = 0,
  });
  final String block;
  final double x, y, z, sx, sy, sz, rotation;
  final int columns, rows;
  final double columnSpacing, rowSpacing;
  final List<DxfText> attributes = [];
}

/// DIMENSION, ARC_DIMENSION i podobne: geometria w gotowym bloku.
final class DxfBlockGeometry extends DxfEntity {
  DxfBlockGeometry(super.props, this.type, this.block);
  final String type;
  final String? block;
}

/// SOLID, TRACE (OCS) i 3DFACE (WCS): cztery punkty.
final class DxfQuad extends DxfEntity {
  DxfQuad(super.props, this.kind, this.p, {this.hiddenEdges = 0});
  final String kind;

  /// x, y, z czterech punktów.
  final Float64List p;
  final int hiddenEdges;
  bool get isFace => kind == '3DFACE';
}

final class DxfLeader extends DxfEntity {
  DxfLeader(
    super.props, {
    required this.points,
    required this.arrow,
    required this.spline,
    this.style = 'STANDARD',
  });
  final Float64List points;
  final bool arrow;
  final bool spline;

  /// Styl wymiarowania: z niego jest rozmiar strzałki.
  final String style;
}

/// XLINE (prosta) i RAY (półprosta) w WCS.
final class DxfRay extends DxfEntity {
  DxfRay(super.props, this.infinite, this.p, this.d);
  final bool infinite;
  final Float64List p;
  final Float64List d;
}

final class DxfViewport extends DxfEntity {
  DxfViewport(
    super.props, {
    required this.cx,
    required this.cy,
    required this.width,
    required this.height,
    required this.id,
    required this.status,
    required this.viewX,
    required this.viewY,
    required this.targetX,
    required this.targetY,
    required this.viewHeight,
    required this.twist,
    required this.topView,
  });
  final double cx, cy, width, height;
  final int id, status;
  final double viewX, viewY, targetX, targetY, viewHeight, twist;

  /// Widok z góry (kierunek 0,0,1): tylko taki umiemy pokazać.
  final bool topView;
}

/// Kreskowanie w OCS: pętle obrysu, wzór z pliku albo wypełnienie pełne.
final class DxfHatch extends DxfEntity {
  DxfHatch(
    super.props, {
    required this.solid,
    required this.elevation,
    required this.loops,
    required this.lines,
    required this.gradient,
  });
  final bool solid;
  final double elevation;
  final List<DxfHatchLoop> loops;
  final List<DxfPatternLine> lines;
  final bool gradient;
}

/// Pętla obrysu: polilinia albo krawędzie.
sealed class DxfHatchLoop {}

final class DxfHatchPolyline extends DxfHatchLoop {
  DxfHatchPolyline(this.points, this.bulges);

  /// x, y wierzchołków (pętla zawsze zamknięta).
  final Float64List points;
  final Float64List? bulges;
}

final class DxfHatchEdges extends DxfHatchLoop {
  DxfHatchEdges(this.edges);
  final List<DxfHatchEdge> edges;
}

sealed class DxfHatchEdge {}

final class DxfEdgeLine extends DxfHatchEdge {
  DxfEdgeLine(this.x1, this.y1, this.x2, this.y2);
  final double x1, y1, x2, y2;
}

final class DxfEdgeArc extends DxfHatchEdge {
  DxfEdgeArc(this.cx, this.cy, this.r, this.start, this.end, this.ccw);
  final double cx, cy, r, start, end;
  final bool ccw;
}

final class DxfEdgeEllipse extends DxfHatchEdge {
  DxfEdgeEllipse(
    this.cx,
    this.cy,
    this.mx,
    this.my,
    this.ratio,
    this.start,
    this.end,
    this.ccw,
  );
  final double cx, cy, mx, my, ratio, start, end;
  final bool ccw;
}

final class DxfEdgeSpline extends DxfHatchEdge {
  DxfEdgeSpline(this.spline);
  final DxfSpline spline;
}

/// Linia wzoru kreskowania (już obrócona i przeskalowana przez program, który zapisał plik).
final class DxfPatternLine {
  DxfPatternLine({
    required this.angle,
    required this.bx,
    required this.by,
    required this.ox,
    required this.oy,
    required this.dashes,
  });
  final double angle, bx, by, ox, oy;
  final Float64List dashes;
}

/// Element, którego nie umiemy pokazać (liczony w „Pominięto…”).
final class DxfUnsupported extends DxfEntity {
  DxfUnsupported(super.props, this.type, [this.reason]);
  final String type;

  /// Powód inny niż nieznany typ (np. uszkodzony element).
  final String? reason;
}

final class DxfLayer {
  DxfLayer(this.name);
  final String name;
  int color = 7;
  int? trueColor;
  bool off = false;
  bool frozen = false;
  String linetype = 'CONTINUOUS';
  int lineweight = -3;
}

final class DxfLinetype {
  DxfLinetype(this.name, this.pattern);
  final String name;

  /// Długości: dodatnie kreski, ujemne przerwy, 0 kropki.
  final List<double> pattern;
}

final class DxfTextStyle {
  DxfTextStyle(this.name);
  final String name;
  String font = '';
  String? family;
  double fixedHeight = 0;
  double widthFactor = 1;
  double oblique = 0;
  int generation = 0;
  bool bold = false;
  bool italic = false;
}

final class DxfBlock {
  DxfBlock(this.name, this.bx, this.by, this.bz, this.flags);
  final String name;
  final double bx, by, bz;

  /// 4 odnośnik zewnętrzny (xref), 32 nakładka.
  final int flags;
  String? recordHandle;
  final List<DxfEntity> entities = [];
  bool get isXref => flags & 4 != 0;
}

final class DxfLayout {
  DxfLayout(this.name, this.tabOrder, this.recordHandle, this.paperUnits);
  final String name;
  final int tabOrder;
  final String? recordHandle;

  /// 0 cale, 1 mm (ustawienia wydruku układu).
  final int? paperUnits;
}
