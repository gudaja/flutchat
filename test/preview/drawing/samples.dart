import 'dart:math' as math;

import '../../helpers/dxf_writer.dart';

/// Rysunek próbny: płyta z otworami, osie, kreskowanie, wymiar z bloku, szyk śrub,
/// splajny, elipsa, odnośnik, teksty z polskimi literami, warstwa zamrożona i układ
/// z rzutnią. Wszystkie współrzędne są wymyślone.
DxfWriter samplePlate({String version = 'AC1032'}) {
  final w = DxfWriter(version: version, units: 4)
    ..linetype('OS', [10, -3, 2, -3])
    ..layer('KONTUR', lineweight: 50)
    ..layer('OSIE', color: 1, linetype: 'OS')
    ..layer('WYMIARY', color: 3)
    ..layer('KRESKOWANIE', color: 8)
    ..layer('OPISY', color: 5)
    ..layer('UKRYTA', color: 2, frozen: true)
    ..style('STANDARD')
    ..style('OPIS', font: 'arial.ttf');

  // Śruba: okrąg z krzyżykiem.
  w
    ..block('SRUBA', [
      ...dxfCircle(0, 0, 4),
      ...dxfLine(-5, 0, 5, 0, layer: 'OSIE'),
      ...dxfLine(0, -5, 0, 5, layer: 'OSIE'),
    ])
    // Wymiar z gotowego bloku: linie, strzałki i tekst.
    ..block('*D1', [
      ...dxfLine(0, -8, 0, -26, layer: 'WYMIARY'),
      ...dxfLine(200, -8, 200, -26, layer: 'WYMIARY'),
      ...dxfLine(0, -22, 200, -22, layer: 'WYMIARY'),
      (0, 'SOLID'), (8, 'WYMIARY'), //
      (10, 0.0), (20, -22.0), (30, 0.0),
      (11, 6.0), (21, -20.8), (31, 0.0),
      (12, 6.0), (22, -23.2), (32, 0.0),
      (0, 'SOLID'), (8, 'WYMIARY'),
      (10, 200.0), (20, -22.0), (30, 0.0),
      (11, 194.0), (21, -20.8), (31, 0.0),
      (12, 194.0), (22, -23.2), (32, 0.0),
      (0, 'MTEXT'), (8, 'WYMIARY'),
      (10, 100.0), (20, -20.5), (30, 0.0),
      (40, 5.0), (71, 8), (1, '200'),
    ]);

  // Obrys płyty z zaokrąglonymi narożnikami (bulge 90°).
  final b = math.tan(math.pi / 8);
  w
    ..entity([
      (0, 'LWPOLYLINE'), (8, 'KONTUR'), (90, 8), (70, 1), //
      (10, 10.0), (20, 0.0),
      (10, 190.0), (20, 0.0), (42, b),
      (10, 200.0), (20, 10.0),
      (10, 200.0), (20, 110.0), (42, b),
      (10, 190.0), (20, 120.0),
      (10, 10.0), (20, 120.0), (42, b),
      (10, 0.0), (20, 110.0),
      (10, 0.0), (20, 10.0), (42, b),
    ])
    ..entity(dxfCircle(40, 60, 15, layer: 'KONTUR'))
    ..entity(dxfCircle(160, 60, 15, layer: 'KONTUR'))
    ..entity([
      (0, 'ELLIPSE'), (8, 'KONTUR'), //
      (10, 100.0), (20, 60.0), (30, 0.0),
      (11, 28.0), (21, 0.0), (31, 0.0),
      (40, 0.5), (41, 0.0), (42, 2 * math.pi),
    ])
    // Kreskowanie wzorem 45° wokół elipsy (prostokąt z otworem eliptycznym).
    ..entity([
      (0, 'HATCH'), (8, 'KRESKOWANIE'), //
      (10, 0.0), (20, 0.0), (30, 0.0),
      (210, 0.0), (220, 0.0), (230, 1.0),
      (2, 'ANSI31'), (70, 0), (71, 0), (91, 2),
      (92, 7), (72, 0), (73, 1), (93, 4),
      (10, 64.0), (20, 40.0), (10, 136.0), (20, 40.0),
      (10, 136.0), (20, 80.0), (10, 64.0), (20, 80.0),
      (97, 0),
      (92, 1), (93, 1),
      (72, 3), (10, 100.0), (20, 60.0), (11, 28.0), (21, 0.0),
      (40, 0.5), (50, 0.0), (51, 360.0), (73, 1),
      (97, 0),
      (75, 0), (76, 1), (52, 0.0), (41, 1.0), (77, 0), (78, 1),
      (53, 45.0), (43, 0.0), (44, 0.0), (45, -2.828), (46, 2.828), (79, 0),
    ])
    // Pełne wypełnienie elipsy w środku.
    ..entity([
      (0, 'HATCH'), (8, 'OPISY'), //
      (10, 0.0), (20, 0.0), (30, 0.0),
      (2, 'SOLID'), (70, 1), (71, 0), (91, 1),
      (92, 1), (93, 1),
      (72, 2), (10, 100.0), (20, 60.0), (40, 6.0),
      (50, 0.0), (51, 360.0), (73, 1),
      (97, 0),
      (75, 0), (76, 1), (98, 0),
    ])
    // Osie otworów.
    ..entity(dxfLine(20, 60, 180, 60, layer: 'OSIE'))
    ..entity(dxfLine(40, 35, 40, 85, layer: 'OSIE'))
    ..entity(dxfLine(160, 35, 160, 85, layer: 'OSIE'))
    // Szyk śrub 3 × 2.
    ..entity(
      dxfInsert(
        'SRUBA',
        70,
        12,
        columns: 3,
        rows: 2,
        columnSpacing: 30,
        rowSpacing: 96,
        layer: 'KONTUR',
      ),
    )
    ..entity([
      (0, 'DIMENSION'), (8, 'WYMIARY'), (2, '*D1'), //
      (10, 200.0), (20, -22.0), (30, 0.0), (70, 32),
    ])
    // Splajn z punktów kontrolnych (krzywa nad płytą).
    ..entity([
      (0, 'SPLINE'), (8, 'OPISY'), (70, 8), (71, 3), (72, 8), (73, 4), //
      (40, 0.0), (40, 0.0), (40, 0.0), (40, 0.0),
      (40, 1.0), (40, 1.0), (40, 1.0), (40, 1.0),
      (10, 0.0), (20, 135.0), (30, 0.0),
      (10, 60.0), (20, 165.0), (30, 0.0),
      (10, 140.0), (20, 115.0), (30, 0.0),
      (10, 200.0), (20, 140.0), (30, 0.0),
    ])
    // Splajn z samych punktów dopasowania.
    ..entity([
      (0, 'SPLINE'), (8, 'WYMIARY'), (70, 8), (71, 3), (74, 5), //
      (11, 0.0), (21, -40.0), (31, 0.0),
      (11, 50.0), (21, -32.0), (31, 0.0),
      (11, 100.0), (21, -44.0), (31, 0.0),
      (11, 150.0), (21, -32.0), (31, 0.0),
      (11, 200.0), (21, -40.0), (31, 0.0),
    ])
    ..entity([
      (0, 'LEADER'), (8, 'WYMIARY'), (71, 1), (72, 0), (76, 3), //
      (10, 150.0), (20, 70.0), (30, 0.0),
      (10, 175.0), (20, 95.0), (30, 0.0),
      (10, 215.0), (20, 95.0), (30, 0.0),
    ])
    ..entity([
      (0, 'TEXT'), (8, 'OPISY'), (7, 'STANDARD'), //
      (10, 178.0), (20, 97.0), (30, 0.0), (40, 5.0), (1, '2×%%c30'),
    ])
    ..entity([
      (0, 'TEXT'), (8, '0'), (7, 'OPIS'), //
      (10, 100.0), (20, 128.0), (30, 0.0), (40, 7.0),
      (72, 1), (11, 100.0), (21, 128.0), (31, 0.0),
      (1, 'Płyta montażowa'),
    ])
    ..entity([
      (0, 'MTEXT'), (8, 'OPISY'), //
      (10, 4.0), (20, -50.0), (30, 0.0), (40, 4.0), (41, 120.0), (71, 1),
      (1, r'Materiał: stal S235\P{\C1;Krawędzie} załamać 0,5×45%%d'),
    ])
    // Gruba polilinia (szerokość 2).
    ..entity(
      dxfLwPolyline([(205, 0, 0), (205, 120, 0)], width: 2, layer: 'KONTUR'),
    )
    ..entity([
      (0, 'POINT'), (8, 'OSIE'), (10, 100.0), (20, 60.0), (30, 0.0), //
    ])
    // Na warstwie zamrożonej: nie widać na starcie.
    ..entity(dxfLine(0, 0, 200, 120, layer: 'UKRYTA'))
    // Układ z ramką arkusza i rzutnią na model.
    ..entity([
      (0, 'LINE'), (8, '0'), (67, 1), (410, 'Arkusz 1'), //
      (10, 0.0), (20, 0.0), (30, 0.0), (11, 297.0), (21, 0.0), (31, 0.0),
    ])
    ..entity([
      (0, 'LWPOLYLINE'),
      (8, '0'),
      (67, 1),
      (410, 'Arkusz 1'),
      (90, 4),
      (70, 1), //
      (10, 0.0), (20, 0.0), (10, 297.0), (20, 0.0),
      (10, 297.0), (20, 210.0), (10, 0.0), (20, 210.0),
    ])
    ..entity([
      (0, 'VIEWPORT'), (8, '0'), (67, 1), (410, 'Arkusz 1'), //
      (10, 148.5),
      (20, 105.0),
      (30, 0.0),
      (40, 297.0),
      (41, 210.0),
      (68, 1),
      (69, 1),
    ])
    ..entity([
      (0, 'VIEWPORT'), (8, '0'), (67, 1), (410, 'Arkusz 1'), //
      (10, 148.5),
      (20, 115.0),
      (30, 0.0),
      (40, 260.0),
      (41, 170.0),
      (68, 2),
      (69, 2),
      (12, 100.0), (22, 50.0), (13, 0.0), (23, 0.0),
      (16, 0.0), (26, 0.0), (36, 1.0), (17, 0.0), (27, 0.0), (37, 0.0),
      (45, 230.0), (51, 0.0),
    ])
    ..entity([
      (0, 'TEXT'), (8, 'OPISY'), (67, 1), (410, 'Arkusz 1'), //
      (10, 10.0), (20, 12.0), (30, 0.0), (40, 6.0), (1, 'Arkusz 1 z 1'),
    ]);
  return w;
}
