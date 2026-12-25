import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/drawing_curves.dart';

/// Kolor 7 (biały/czarny): czarny na jasnym tle, biały na ciemnym.
const foregroundColor = -1;

/// Kolor ACI 1-255 jako 0xRRGGBB, a 7 jako [foregroundColor]. Barwy 10-249 to 24 odcienie co
/// 15° w pięciu jasnościach (255, 204, 153, 127, 76), każda pełna i z połową nasycenia;
/// 250-255 to szarości (publiczna tabela kolorów AutoCAD).
int aciColor(int index) {
  switch (index) {
    case 1:
      return 0xFF0000;
    case 2:
      return 0xFFFF00;
    case 3:
      return 0x00FF00;
    case 4:
      return 0x00FFFF;
    case 5:
      return 0x0000FF;
    case 6:
      return 0xFF00FF;
    case 7:
      return foregroundColor;
    case 8:
      return 0x808080;
    case 9:
      return 0xC0C0C0;
  }
  if (index >= 250 && index <= 255) {
    const grays = [51, 91, 132, 173, 214, 255];
    final g = grays[index - 250];
    return g << 16 | g << 8 | g;
  }
  if (index < 10 || index > 249) return foregroundColor;
  const values = [255, 204, 153, 127, 76];
  final hue = (index - 10) ~/ 10 * 15.0;
  final variant = index % 10;
  final v = values[variant ~/ 2].toDouble();
  final s = variant.isOdd ? 0.5 : 1.0;
  final h = hue / 60;
  final c = v * s;
  final x = c * (1 - (h % 2 - 1).abs());
  final m = v - c;
  final (r, g, b) = switch (h.floor()) {
    0 => (c, x, 0.0),
    1 => (x, c, 0.0),
    2 => (0.0, c, x),
    3 => (0.0, x, c),
    4 => (x, 0.0, c),
    _ => (c, 0.0, x),
  };
  int ch(double value) => (value + m).floor().clamp(0, 255);
  return ch(r) << 16 | ch(g) << 8 | ch(b);
}

/// Wygląd grupy elementów: warstwa, warstwa wstawienia bloku z poziomu pliku (zamrożona
/// ukrywa całą zawartość), kolor i grubość (setne mm; 0: linia włosowa).
final class DrawingStyle {
  const DrawingStyle(this.layer, this.host, this.color, this.weight);
  final int layer;
  final int host;
  final int color;
  final int weight;
}

final class DrawingLayer {
  DrawingLayer(this.name, this.color, {this.off = false, this.frozen = false});
  final String name;
  final int color;
  final bool off;
  final bool frozen;

  /// Liczba elementów na tej warstwie (z rozwiniętymi blokami).
  int count = 0;

  /// Widoczna na starcie: nie wyłączona i nie zamrożona.
  bool get initiallyShown => !off && !frozen;
}

/// Odcinki jednego stylu: x0, y0, x1, y1, … względem początku kafelka.
final class LineBatch {
  LineBatch(this.style, this.segments);
  final int style;
  final Float32List segments;
}

final class PointBatch {
  PointBatch(this.style, this.points);
  final int style;
  final Float32List points;
}

/// Łamana z rodzajem linii (kreski liczone przy rysowaniu, zależnie od powiększenia).
final class PathItem {
  PathItem(
    this.style,
    this.linetype,
    this.patternScale,
    this.points,
    this.closed,
    this.bounds,
  );
  final int style;
  final int linetype;
  final double patternScale;
  final Float64List points;
  final bool closed;
  final Float64List bounds;
}

/// Krzywa (łuk, elipsa, splajn, polilinia z łukami) liczona przy rysowaniu.
final class CurveItem {
  CurveItem(
    this.style,
    this.linetype,
    this.patternScale,
    this.curve,
    this.bounds,
  );
  final int style;

  /// Indeks w [Drawing.linetypes]; -1: linia ciągła.
  final int linetype;
  final double patternScale;
  final Nurbs curve;
  final Float64List bounds;
}

/// Wypełnienie (kreskowanie pełne, SOLID, szeroka polilinia): pierścienie, parzysto-nieparzyste.
final class FillItem {
  FillItem(this.style, this.points, this.rings, this.bounds);
  final int style;
  final Float32List points;

  /// Liczba wierzchołków kolejnych pierścieni.
  final Int32List rings;
  final Float64List bounds;
}

/// Fragment tekstu z jednym formatowaniem. `\n` w [text] to nowy akapit.
final class DrawingTextRun {
  const DrawingTextRun(
    this.text, {
    this.color,
    this.height = 1,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.overline = false,
    this.strike = false,
  });
  final String text;

  /// Kolor 0xRRGGBB albo [foregroundColor]; null: kolor elementu.
  final int? color;

  /// Wysokość względem wysokości elementu.
  final double height;
  final bool bold, italic, underline, overline, strike;
}

/// Tekst: [matrix] (a, b, c, d, tx, ty) przekształca układ tekstu (x w prawo, y w górę,
/// jednostka = wysokość tekstu) do układu kafelka.
final class DrawingText {
  DrawingText({
    required this.style,
    required this.matrix,
    required this.runs,
    required this.bounds,
    this.multiline = false,
    this.hAlign = 0,
    this.vAlign = 0,
    this.attachment = 1,
    this.fitLength = 0,
    this.fitHeight = false,
    this.boxWidth = 0,
    this.lineSpacing = 1,
    this.drafting = true,
    this.bold = false,
    this.italic = false,
  });
  final int style;
  final Float64List matrix;
  final List<DrawingTextRun> runs;
  final Float64List bounds;
  final bool multiline;
  final int hAlign, vAlign, attachment;

  /// TEXT wyrównany (3) albo dopasowany (5): długość linii bazowej w jednostkach tekstu.
  final double fitLength;

  /// Wyrównany: wysokość zmienia się razem z szerokością.
  final bool fitHeight;

  /// MTEXT: szerokość ramki w jednostkach tekstu (0: bez zawijania).
  final double boxWidth;
  final double lineSpacing;

  /// Krój kreślarski (SHX) zamiast zwykłego (TrueType).
  final bool drafting;
  final bool bold, italic;

  String get plain => runs.map((r) => r.text).join();

  /// Kopia przesunięta o (-[dx], -[dy]) (do układu kafelka).
  DrawingText shifted(double dx, double dy) => DrawingText(
    style: style,
    matrix: Float64List.fromList([
      matrix[0],
      matrix[1],
      matrix[2],
      matrix[3],
      matrix[4] - dx,
      matrix[5] - dy,
    ]),
    runs: runs,
    bounds: Float64List.fromList([
      bounds[0] - dx,
      bounds[1] - dy,
      bounds[2] - dx,
      bounds[3] - dy,
    ]),
    multiline: multiline,
    hAlign: hAlign,
    vAlign: vAlign,
    attachment: attachment,
    fitLength: fitLength,
    fitHeight: fitHeight,
    boxWidth: boxWidth,
    lineSpacing: lineSpacing,
    drafting: drafting,
    bold: bold,
    italic: italic,
  );

  /// Wysokość tekstu w jednostkach rysunku.
  double get height {
    final sx = math.sqrt(matrix[2] * matrix[2] + matrix[3] * matrix[3]);
    return sx;
  }
}

/// Fragment przestrzeni z własnym początkiem: dane w liczbach 32-bitowych względem
/// ([ox], [oy]), które są liczbami 64-bitowymi względem początku przestrzeni.
final class DrawingTile {
  DrawingTile({
    required this.ox,
    required this.oy,
    required this.bounds,
    required this.lines,
    required this.paths,
    required this.curves,
    required this.fills,
    required this.points,
    required this.texts,
    required this.vertices,
  });
  final double ox, oy;

  /// x0, y0, x1, y1 względem początku przestrzeni.
  final Float64List bounds;
  final List<LineBatch> lines;
  final List<PathItem> paths;
  final List<CurveItem> curves;
  final List<FillItem> fills;
  final List<PointBatch> points;
  final List<DrawingText> texts;
  final int vertices;
}

/// Rzutnia układu: prostokąt na papierze i fragment modelu w skali.
final class DrawingViewport {
  DrawingViewport({
    required this.cx,
    required this.cy,
    required this.width,
    required this.height,
    required this.modelX,
    required this.modelY,
    required this.scale,
    required this.twist,
  });

  /// Środek i rozmiar na papierze (względem początku przestrzeni papieru).
  final double cx, cy, width, height;

  /// Środek widoku w modelu (względem początku przestrzeni modelu).
  final double modelX, modelY;

  /// Jednostki papieru na jednostkę modelu.
  final double scale;

  /// Obrót widoku w radianach.
  final double twist;
}

/// Przestrzeń modelu albo układ (papier).
final class DrawingSpace {
  DrawingSpace({
    required this.name,
    required this.model,
    required this.originX,
    required this.originY,
    required this.bounds,
    required this.tiles,
    required this.viewports,
    required this.entityCount,
    this.paperUnits,
    this.main,
  });

  /// Nazwa układu; pusta dla przestrzeni modelu i papieru R12.
  final String name;
  final bool model;
  final double originX, originY;

  /// x0, y0, x1, y1 względem początku; puste (nieskończone), gdy nic nie ma.
  final Float64List bounds;
  final List<DrawingTile> tiles;
  final List<DrawingViewport> viewports;
  final int entityCount;
  final int? paperUnits;

  /// Granice głównej części (jak [bounds]), gdy pojedyncze elementy leżą tak daleko od
  /// reszty, że w całości nic nie widać (np. zabłąkana linia przy zerze, gdy mapa leży w
  /// milionach); null, gdy takich elementów nie ma.
  final Float64List? main;

  bool get isEmpty => !(bounds[2] >= bounds[0]);
  double get width => isEmpty ? 0 : bounds[2] - bounds[0];
  double get height => isEmpty ? 0 : bounds[3] - bounds[1];

  /// Rozmiar tego, co widać po otwarciu: głównej części albo całości.
  double get shownWidth => main == null ? width : main![2] - main![0];
  double get shownHeight => main == null ? height : main![3] - main![1];
}

/// Wynik wczytania rysunku (DXF albo DWG).
final class Drawing {
  Drawing({
    required this.version,
    required this.units,
    required this.spaces,
    required this.layers,
    required this.styles,
    required this.linetypes,
    required this.skipped,
    required this.approximated,
    required this.truncated,
    required this.limited,
    required this.unsupportedCodepage,
    required this.invalidCharacters,
    required this.binary,
    this.dwg = false,
  });

  /// `AC1015` itd.; null bez nagłówka.
  final String? version;

  /// `$INSUNITS`; null albo 0: brak jednostki.
  final int? units;
  final List<DrawingSpace> spaces;
  final List<DrawingLayer> layers;
  final List<DrawingStyle> styles;

  /// Wzory rodzajów linii (dodatnie kreski, ujemne przerwy, 0 kropki).
  final List<Float64List> linetypes;

  /// Pominięte: typ elementu albo powód (`#…`) → liczba.
  final Map<String, int> skipped;

  /// Pokazane w uproszczeniu (np. gradient jako jednolite wypełnienie).
  final Map<String, int> approximated;
  final bool truncated;

  /// Przekroczony limit: pokazana tylko część rysunku.
  final bool limited;
  final bool unsupportedCodepage;
  final bool invalidCharacters;
  final bool binary;

  /// Rysunek z pliku DWG (przez bibliotekę cad_drawing_reader).
  final bool dwg;

  int get skippedCount => skipped.values.fold(0, (a, b) => a + b);
}

/// Powody pominięcia (klucze w [Drawing.skipped] obok nazw typów).
abstract final class DrawingSkip {
  static const invalid = '#invalid';
  static const selfInsert = '#selfInsert';
  static const depth = '#depth';
  static const limit = '#limit';
  static const missingBlock = '#missingBlock';
  static const xref = '#xref';
  static const splineTooLarge = '#splineTooLarge';
  static const viewport = '#viewport';
}

/// Uproszczenia (klucze w [Drawing.approximated]).
abstract final class DrawingApprox {
  static const gradient = '#gradient';

  /// Wzór kreskowania za gęsty albo bez definicji: pokazany obrys.
  static const patternOutline = '#patternOutline';
}

/// Nazwa wersji AutoCAD z sześciu pierwszych znaków pliku (DXF `$ACADVER` albo DWG).
String? acadVersionName(String? code) => switch (code) {
  'AC1.2' ||
  'AC1.40' ||
  'AC1.50' ||
  'AC2.10' ||
  'AC1001' ||
  'AC1002' => 'AutoCAD 2.x',
  'AC1003' => 'AutoCAD 2.6',
  'AC1004' => 'AutoCAD R9',
  'AC1006' => 'AutoCAD R10',
  'AC1009' => 'AutoCAD R11/R12',
  'AC1012' => 'AutoCAD R13',
  'AC1014' => 'AutoCAD R14',
  'AC1015' => 'AutoCAD 2000',
  'AC1018' => 'AutoCAD 2004',
  'AC1021' => 'AutoCAD 2007',
  'AC1024' => 'AutoCAD 2010',
  'AC1027' => 'AutoCAD 2013',
  'AC1032' => 'AutoCAD 2018',
  _ => null,
};

/// Skrót jednostki `$INSUNITS`; null dla 0 (bez jednostki) i nieznanych.
String? insUnitsSymbol(int? units) => switch (units) {
  1 => 'in',
  2 => 'ft',
  3 => 'mi',
  4 => 'mm',
  5 => 'cm',
  6 => 'm',
  7 => 'km',
  8 => 'µin',
  9 => 'mil',
  10 => 'yd',
  11 => 'Å',
  12 => 'nm',
  13 => 'µm',
  14 => 'dm',
  15 => 'dam',
  16 => 'hm',
  17 => 'Gm',
  18 => 'AU',
  19 => 'ly',
  20 => 'pc',
  21 => 'ft (US)',
  22 => 'in (US)',
  23 => 'yd (US)',
  24 => 'mi (US)',
  _ => null,
};
