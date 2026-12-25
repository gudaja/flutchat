// Małe pliki STEP do testów próby MED-21 (f55). Cudzych modeli w repozytorium nie ma:
// mają własne licencje.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Składanie sekcji DATA: kolejne numery encji.
final class StepWriter {
  final _lines = <String>[];
  var _next = 1;

  int add(String entity) {
    final id = _next++;
    _lines.add('#$id=$entity;');
    return id;
  }

  /// Rezerwuje numer (encja dopisana później przez [put]).
  int reserve() => _next++;

  void put(int id, String entity) => _lines.add('#$id=$entity;');

  String text({
    String schema = 'AP242_MANAGED_MODEL_BASED_3D_ENGINEERING_MIM_LF',
  }) => [
    'ISO-10303-21;',
    'HEADER;',
    "FILE_DESCRIPTION(('test'),'2;1');",
    "FILE_NAME('t.stp','2026-01-01T00:00:00',(''),(''),'','','');",
    "FILE_SCHEMA(('$schema { 1 0 10303 442 1 1 4 }'));",
    'ENDSEC;',
    'DATA;',
    ..._lines,
    'ENDSEC;',
    'END-ISO-10303-21;',
    '',
  ].join('\n');

  Uint8List bytes({String? schema}) => Uint8List.fromList(
    utf8.encode(schema == null ? text() : text(schema: schema)),
  );

  /// Kontekst z jednostką długości: SI z przedrostkiem (np. `.MILLI.`, `$`) albo cal.
  int context({String prefix = '.MILLI.', bool inch = false}) {
    final si = add('( LENGTH_UNIT() NAMED_UNIT(*) SI_UNIT($prefix,.METRE.) )');
    var length = si;
    if (inch) {
      final measure = add(
        'LENGTH_MEASURE_WITH_UNIT(LENGTH_MEASURE(25.4),#$si)',
      );
      final dims = add('DIMENSIONAL_EXPONENTS(1.,0.,0.,0.,0.,0.,0.)');
      length = add(
        "( CONVERSION_BASED_UNIT('INCH',#$measure) LENGTH_UNIT() NAMED_UNIT(#$dims) )",
      );
    }
    final angle = add(
      r'( NAMED_UNIT(*) PLANE_ANGLE_UNIT() SI_UNIT($,.RADIAN.) )',
    );
    return add(
      '( GEOMETRIC_REPRESENTATION_CONTEXT(3) '
      'GLOBAL_UNIT_ASSIGNED_CONTEXT((#$length,#$angle)) '
      "REPRESENTATION_CONTEXT('',''))",
    );
  }

  int point(double x, double y, double z) =>
      add("CARTESIAN_POINT('',(${_n(x)},${_n(y)},${_n(z)}))");

  int direction(double x, double y, double z) =>
      add("DIRECTION('',(${_n(x)},${_n(y)},${_n(z)}))");

  int placement(
    List<double> origin, [
    List<double> axis = const [0, 0, 1],
    List<double> ref = const [1, 0, 0],
  ]) {
    final o = point(origin[0], origin[1], origin[2]);
    final a = direction(axis[0], axis[1], axis[2]);
    final r = direction(ref[0], ref[1], ref[2]);
    return add("AXIS2_PLACEMENT_3D('',#$o,#$a,#$r)");
  }

  /// Kolor wypełnienia powierzchni elementu [item].
  void colour(int item, double r, double g, double b) {
    final rgb = add("COLOUR_RGB('',${_n(r)},${_n(g)},${_n(b)})");
    final fill = add("FILL_AREA_STYLE_COLOUR('',#$rgb)");
    final area = add("FILL_AREA_STYLE('',(#$fill))");
    final surfaceFill = add('SURFACE_STYLE_FILL_AREA(#$area)');
    final side = add("SURFACE_SIDE_STYLE('',(#$surfaceFill))");
    final usage = add('SURFACE_STYLE_USAGE(.BOTH.,#$side)');
    final psa = add('PRESENTATION_STYLE_ASSIGNMENT((#$usage))');
    add("STYLED_ITEM('',(#$psa),#$item)");
  }
}

String _n(double v) {
  final s = v.toString();
  return s.contains('.') || s.contains('e') ? s.toUpperCase() : '$s.';
}

/// Sześcian [size] o rogu w [origin] jako 12 trójkątów (indeksy od 1, na zewnątrz).
(List<List<double>>, List<List<int>>) cubeTriangles(
  double size, [
  List<double> origin = const [0, 0, 0],
]) {
  final p = [
    for (var i = 0; i < 8; i++)
      [
        origin[0] + (i & 1) * size,
        origin[1] + ((i >> 1) & 1) * size,
        origin[2] + ((i >> 2) & 1) * size,
      ],
  ];
  const faces = [
    [0, 2, 3, 1], // dół (z = 0), normalna -z
    [4, 5, 7, 6], // góra
    [0, 1, 5, 4], // y = 0
    [2, 6, 7, 3], // y = 1
    [0, 4, 6, 2], // x = 0
    [1, 3, 7, 5], // x = 1
  ];
  final t = <List<int>>[
    for (final f in faces) ...[
      [f[0] + 1, f[1] + 1, f[2] + 1],
      [f[0] + 1, f[2] + 1, f[3] + 1],
    ],
  ];
  return (p, t);
}

String _points(List<List<double>> p) =>
    '(${p.map((q) => '(${q.map(_n).join(',')})').join(',')})';

String _ints(List<List<int>> t) =>
    '(${t.map((q) => '(${q.join(',')})').join(',')})';

/// Bryła teselowana: sześcian jako `TESSELLATED_SOLID` z jedną `TRIANGULATED_FACE`.
/// Zwraca numer bryły.
int tessellatedCube(StepWriter w, double size) {
  final (p, t) = cubeTriangles(size);
  final coords = w.add("COORDINATES_LIST('',${p.length},${_points(p)})");
  final face = w.add("TRIANGULATED_FACE('',#$coords,0,(),\$,(),${_ints(t)})");
  return w.add("TESSELLATED_SOLID('',(#$face),\$)");
}

/// Część z siatką gotową w reprezentacji z kontekstem [ctx]; zwraca (reprezentacja, bryła).
(int, int) tessellatedPart(StepWriter w, int ctx, double size) {
  final solid = tessellatedCube(w, size);
  final rep = w.add("TESSELLATED_SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  return (rep, solid);
}

/// Sześcian jako pasy i wachlarze (`COMPLEX_TRIANGULATED_SURFACE_SET`) z `pnindex`
/// odwróconym względem listy punktów.
Uint8List complexCubeFile(double size) {
  final w = StepWriter();
  final ctx = w.context();
  final (p, _) = cubeTriangles(size);
  final reversed = p.reversed.toList();
  // pnindex: punkt k (od 1) to reversed[8 - k].
  final pn = [for (var k = 1; k <= 8; k++) 9 - k];
  final coords = w.add("COORDINATES_LIST('',8,${_points(reversed)})");
  // Każda ściana jako pas (a, b, d, c), co daje trójkąty (a, b, d) i (d, b, c)... zgodnie
  // z regułą pasa; a dwie ściany jako wachlarze.
  const faces = [
    [0, 2, 3, 1],
    [4, 5, 7, 6],
    [0, 1, 5, 4],
    [2, 6, 7, 3],
    [0, 4, 6, 2],
    [1, 3, 7, 5],
  ];
  final strips = <List<int>>[
    for (final f in faces.take(4)) [f[0] + 1, f[1] + 1, f[3] + 1, f[2] + 1],
  ];
  final fans = <List<int>>[
    for (final f in faces.skip(4)) [f[0] + 1, f[1] + 1, f[2] + 1, f[3] + 1],
  ];
  final set = w.add(
    "COMPLEX_TRIANGULATED_SURFACE_SET('',#$coords,0,(),(${pn.join(',')}),"
    '${_ints(strips)},${_ints(fans)})',
  );
  w.add("TESSELLATED_SHAPE_REPRESENTATION('',(#$set),#$ctx)");
  return w.bytes();
}

/// Złożenie: część (sześcian [size]) wstawiona dwa razy. Pierwsze wystąpienie przesunięte
/// o (10, 0, 0) w kolejności rep_1 = część. Drugie obrócone o 90° wokół z i przesunięte
/// o (0, 20, 0), zapisane odwrotnie (rep_1 = złożenie), a kierunek podaje NAUO.
Uint8List assemblyFile(double size) {
  final w = StepWriter();
  final ctx = w.context();
  final (part, solid) = tessellatedPart(w, ctx, size);
  w.colour(solid, 1, 0, 0);
  final origin = w.placement([0, 0, 0]);
  final asm = w.add("SHAPE_REPRESENTATION('asm',(#$origin),#$ctx)");
  final partOrigin = w.placement([0, 0, 0]);
  final at1 = w.placement([10, 0, 0]);
  final t1 = w.add("ITEM_DEFINED_TRANSFORMATION('','',#$partOrigin,#$at1)");
  w.add(
    "( REPRESENTATION_RELATIONSHIP('','',#$part,#$asm) "
    'REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(#$t1) '
    'SHAPE_REPRESENTATION_RELATIONSHIP() )',
  );
  final at2 = w.placement([0, 20, 0], [0, 0, 1], [0, 1, 0]);
  final t2 = w.add("ITEM_DEFINED_TRANSFORMATION('','',#$at2,#$partOrigin)");
  final rel2 = w.add(
    "( REPRESENTATION_RELATIONSHIP('','',#$asm,#$part) "
    'REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(#$t2) '
    'SHAPE_REPRESENTATION_RELATIONSHIP() )',
  );
  // Struktura produktu dla drugiego wystąpienia.
  final pdAsm = w.add(r"PRODUCT_DEFINITION('asm','',$,$)");
  final pdPart = w.add(r"PRODUCT_DEFINITION('part','',$,$)");
  final pdsAsm = w.add("PRODUCT_DEFINITION_SHAPE('','',#$pdAsm)");
  w.add('SHAPE_DEFINITION_REPRESENTATION(#$pdsAsm,#$asm)');
  final pdsPart = w.add("PRODUCT_DEFINITION_SHAPE('','',#$pdPart)");
  w.add('SHAPE_DEFINITION_REPRESENTATION(#$pdsPart,#$part)');
  final nauo = w.add(
    "NEXT_ASSEMBLY_USAGE_OCCURRENCE('2','','',#$pdAsm,#$pdPart,\$)",
  );
  final pdsNauo = w.add("PRODUCT_DEFINITION_SHAPE('','',#$nauo)");
  w.add('CONTEXT_DEPENDENT_SHAPE_REPRESENTATION(#$rel2,#$pdsNauo)');
  return w.bytes();
}

/// Część wstawiona przez `MAPPED_ITEM` z odbiciem (skala -1).
Uint8List mirroredFile(double size) {
  final w = StepWriter();
  final ctx = w.context();
  final (part, _) = tessellatedPart(w, ctx, size);
  final origin = w.placement([0, 0, 0]);
  final map = w.add('REPRESENTATION_MAP(#$origin,#$part)');
  final o = w.point(0, 0, 0);
  final x = w.direction(1, 0, 0), y = w.direction(0, 1, 0);
  final z = w.direction(0, 0, 1);
  final op = w.add(
    "CARTESIAN_TRANSFORMATION_OPERATOR_3D('','',#$x,#$y,#$o,-1.,#$z)",
  );
  final item = w.add("MAPPED_ITEM('',#$map,#$op)");
  w.add("SHAPE_REPRESENTATION('asm',(#$item),#$ctx)");
  return w.bytes();
}

/// Złożenie z cyklem: korzeń → A → B → A.
Uint8List cycleFile() {
  final w = StepWriter();
  final ctx = w.context();
  final (part, _) = tessellatedPart(w, ctx, 1);
  final o = w.placement([0, 0, 0]);
  final root = w.add("SHAPE_REPRESENTATION('root',(#$o),#$ctx)");
  final a = w.add("SHAPE_REPRESENTATION('a',(#$o),#$ctx)");
  final b = w.add("SHAPE_REPRESENTATION('b',(#$o),#$ctx)");
  void link(int child, int parent) {
    final t = w.add("ITEM_DEFINED_TRANSFORMATION('','',#$o,#$o)");
    w.add(
      "( REPRESENTATION_RELATIONSHIP('','',#$child,#$parent) "
      'REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(#$t) '
      'SHAPE_REPRESENTATION_RELATIONSHIP() )',
    );
  }

  link(a, root);
  link(b, a);
  link(a, b);
  link(part, b);
  return w.bytes();
}

/// Plik z jedną bryłą teselowaną w podanej jednostce.
Uint8List unitCubeFile(
  double size, {
  String prefix = '.MILLI.',
  bool inch = false,
}) {
  final w = StepWriter();
  final ctx = w.context(prefix: prefix, inch: inch);
  tessellatedPart(w, ctx, size);
  return w.bytes();
}

/// B-rep: prostopadłościan [sx]×[sy]×[sz] z płaszczyzn i krawędzi prostych. Ściana
/// numer [wrongSense] ma płaszczyznę o normalnej do środka przy `same_sense` = .T. (błąd
/// spotykany w plikach: pętle dobre, znak zły).
/// [twice]: bryła także w drugiej reprezentacji (jak w plikach, w których ta sama
/// powłoka jest podpięta i do produktu, i do właściwości kształtu).
Uint8List brepBoxFile(
  double sx,
  double sy,
  double sz, {
  int? wrongSense,
  bool twice = false,
}) {
  final w = StepWriter();
  final ctx = w.context();
  final corners = [
    for (var i = 0; i < 8; i++)
      [(i & 1) * sx, ((i >> 1) & 1) * sy, ((i >> 2) & 1) * sz],
  ];
  final vertices = [
    for (final c in corners)
      w.add("VERTEX_POINT('',#${w.point(c[0], c[1], c[2])})"),
  ];
  final edges = <(int, int), int>{};
  int edge(int a, int b) {
    final key = a < b ? (a, b) : (b, a);
    return edges[key] ??= () {
      final (s, e) = key;
      final d = [for (var k = 0; k < 3; k++) corners[e][k] - corners[s][k]];
      final len = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
      final dir = w.direction(d[0] / len, d[1] / len, d[2] / len);
      final vec = w.add("VECTOR('',#$dir,${_n(len)})");
      final line = w.add(
        "LINE('',#${w.point(corners[s][0], corners[s][1], corners[s][2])},#$vec)",
      );
      return w.add("EDGE_CURVE('',#${vertices[s]},#${vertices[e]},#$line,.T.)");
    }();
  }

  // Ściany: wierzchołki przeciwnie do wskazówek zegara patrząc z zewnątrz, normalna.
  const faces = [
    ([0, 2, 3, 1], [0.0, 0.0, -1.0]),
    ([4, 5, 7, 6], [0.0, 0.0, 1.0]),
    ([0, 1, 5, 4], [0.0, -1.0, 0.0]),
    ([2, 6, 7, 3], [0.0, 1.0, 0.0]),
    ([0, 4, 6, 2], [-1.0, 0.0, 0.0]),
    ([1, 3, 7, 5], [1.0, 0.0, 0.0]),
  ];
  final faceIds = <int>[];
  for (final (loop, normal) in faces) {
    final n = faceIds.length == wrongSense
        ? [for (final x in normal) -x]
        : normal;
    final oriented = <int>[];
    for (var k = 0; k < 4; k++) {
      final a = loop[k], b = loop[(k + 1) % 4];
      final e = edge(a, b);
      oriented.add(w.add("ORIENTED_EDGE('',*,*,#$e,${a < b ? '.T.' : '.F.'})"));
    }
    final el = w.add("EDGE_LOOP('',(${oriented.map((e) => '#$e').join(',')}))");
    final bound = w.add("FACE_OUTER_BOUND('',#$el,.T.)");
    final ref = n[0] == 0 ? [1.0, 0.0, 0.0] : [0.0, 1.0, 0.0];
    final plane = w.add("PLANE('',#${w.placement(corners[loop[0]], n, ref)})");
    faceIds.add(w.add("ADVANCED_FACE('',(#$bound),#$plane,.T.)"));
  }
  final shell = w.add(
    "CLOSED_SHELL('',(${faceIds.map((f) => '#$f').join(',')}))",
  );
  final solid = w.add("MANIFOLD_SOLID_BREP('',#$shell)");
  w.colour(faceIds.first, 0, 0, 1);
  w.add("ADVANCED_BREP_SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  if (twice) w.add("SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// B-rep: walec o promieniu [r] i wysokości [h] (oś z) ze szwem, tak jak zapisuje go
/// OpenCASCADE: ściana boczna ma w pętli dolny okrąg, szew, górny okrąg i szew wstecz.
Uint8List brepCylinderFile(double r, double h) {
  final w = StepWriter();
  final ctx = w.context();
  final v0 = w.add("VERTEX_POINT('',#${w.point(r, 0, 0)})");
  final v1 = w.add("VERTEX_POINT('',#${w.point(r, 0, h)})");
  int circle(double z) =>
      w.add("CIRCLE('',#${w.placement([0, 0, z])},${_n(r)})");
  final c0 = w.add("EDGE_CURVE('',#$v0,#$v0,#${circle(0)},.T.)");
  final c1 = w.add("EDGE_CURVE('',#$v1,#$v1,#${circle(h)},.T.)");
  final dir = w.direction(0, 0, 1);
  final vec = w.add("VECTOR('',#$dir,${_n(h)})");
  final line = w.add("LINE('',#${w.point(r, 0, 0)},#$vec)");
  final seam = w.add("EDGE_CURVE('',#$v0,#$v1,#$line,.T.)");
  int loop(List<(int, bool)> edges) {
    final oriented = [
      for (final (e, f) in edges)
        w.add("ORIENTED_EDGE('',*,*,#$e,${f ? '.T.' : '.F.'})"),
    ];
    final el = w.add("EDGE_LOOP('',(${oriented.map((e) => '#$e').join(',')}))");
    return w.add("FACE_BOUND('',#$el,.T.)");
  }

  final bottom = w.add(
    "ADVANCED_FACE('',(#${loop([(c0, false)])}),"
    "#${w.add("PLANE('',#${w.placement([0, 0, 0], [0, 0, -1])})")},.T.)",
  );
  final top = w.add(
    "ADVANCED_FACE('',(#${loop([(c1, true)])}),"
    "#${w.add("PLANE('',#${w.placement([0, 0, h])})")},.T.)",
  );
  final side = w.add(
    "ADVANCED_FACE('',(#${loop([(c0, true), (seam, true), (c1, false), (seam, false)])}),"
    "#${w.add("CYLINDRICAL_SURFACE('',#${w.placement([0, 0, 0])},${_n(r)})")},.T.)",
  );
  final shell = w.add("CLOSED_SHELL('',(#$bottom,#$top,#$side))");
  final solid = w.add("MANIFOLD_SOLID_BREP('',#$shell)");
  w.add("ADVANCED_BREP_SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// B-rep: kula o promieniu [r] jako jedna ściana z szwem od bieguna do bieguna.
Uint8List brepSphereFile(double r) {
  final w = StepWriter();
  final ctx = w.context();
  final south = w.add("VERTEX_POINT('',#${w.point(0, 0, -r)})");
  final north = w.add("VERTEX_POINT('',#${w.point(0, 0, r)})");
  final circle = w.add(
    "CIRCLE('',#${w.placement([0, 0, 0], [0, -1, 0], [1, 0, 0])},${_n(r)})",
  );
  final seam = w.add("EDGE_CURVE('',#$south,#$north,#$circle,.T.)");
  final e1 = w.add("ORIENTED_EDGE('',*,*,#$seam,.T.)");
  final e2 = w.add("ORIENTED_EDGE('',*,*,#$seam,.F.)");
  final el = w.add("EDGE_LOOP('',(#$e1,#$e2))");
  final bound = w.add("FACE_BOUND('',#$el,.T.)");
  final surface = w.add(
    "SPHERICAL_SURFACE('',#${w.placement([0, 0, 0])},${_n(r)})",
  );
  final face = w.add("ADVANCED_FACE('',(#$bound),#$surface,.T.)");
  final shell = w.add("CLOSED_SHELL('',(#$face))");
  final solid = w.add("MANIFOLD_SOLID_BREP('',#$shell)");
  w.add("ADVANCED_BREP_SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// Pętla z krawędzi skierowanych jako `FACE_BOUND`.
int _bound(StepWriter w, List<(int, bool)> edges, {bool outer = false}) {
  final oriented = [
    for (final (e, f) in edges)
      w.add("ORIENTED_EDGE('',*,*,#$e,${f ? '.T.' : '.F.'})"),
  ];
  final el = w.add("EDGE_LOOP('',(${oriented.map((e) => '#$e').join(',')}))");
  return w.add("${outer ? 'FACE_OUTER_BOUND' : 'FACE_BOUND'}('',#$el,.T.)");
}

Uint8List _solid(StepWriter w, int ctx, List<int> faces) {
  final shell = w.add(
    "CLOSED_SHELL('',(${faces.map((f) => '#$f').join(',')}))",
  );
  final solid = w.add("MANIFOLD_SOLID_BREP('',#$shell)");
  w.add("ADVANCED_BREP_SHAPE_REPRESENTATION('',(#$solid),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// B-rep: torus (oś z, promienie [major] i [minor]) jako powierzchnia obrotowa okręgu
/// (`SURFACE_OF_REVOLUTION`), jedna ściana z dwoma szwami: okręgiem profilu i okręgiem
/// równika, tak jak OpenCASCADE zapisuje torus z obrotu.
Uint8List brepRevolvedTorusFile(double major, double minor) {
  final w = StepWriter();
  final ctx = w.context();
  final v = w.add("VERTEX_POINT('',#${w.point(major + minor, 0, 0)})");
  final profile = w.add(
    "CIRCLE('',#${w.placement([major, 0, 0], [0, -1, 0], [1, 0, 0])},${_n(minor)})",
  );
  final equator = w.add(
    "CIRCLE('',#${w.placement([0, 0, 0])},${_n(major + minor)})",
  );
  final e1 = w.add("EDGE_CURVE('',#$v,#$v,#$profile,.T.)");
  final e2 = w.add("EDGE_CURVE('',#$v,#$v,#$equator,.T.)");
  final axis = w.add(
    "AXIS1_PLACEMENT('',#${w.point(0, 0, 0)},#${w.direction(0, 0, 1)})",
  );
  final surface = w.add("SURFACE_OF_REVOLUTION('',#$profile,#$axis)");
  final face = w.add(
    "ADVANCED_FACE('',(#${_bound(w, [(e2, true), (e1, true), (e2, false), (e1, false)])}),"
    '#$surface,.T.)',
  );
  return _solid(w, ctx, [face]);
}

/// B-rep: stożek (podstawa o promieniu [r] w z = 0, wierzchołek w z = [h]) z boczną
/// ścianą jako wymierna powierzchnia B-spline: rząd punktów kontrolnych w wierzchołku
/// leży w jednym punkcie (biegun), okrąg z dziewięciu punktów (zamknięty w s).
Uint8List brepBSplineConeFile(double r, double h) {
  final w = StepWriter();
  final ctx = w.context();
  const c = [
    [1.0, 0.0],
    [1.0, 1.0],
    [0.0, 1.0],
    [-1.0, 1.0],
    [-1.0, 0.0],
    [-1.0, -1.0],
    [0.0, -1.0],
    [1.0, -1.0],
    [1.0, 0.0],
  ];
  final h2 = math.sqrt(0.5);
  final weights = [
    for (var i = 0; i < 9; i++)
      if (i.isEven) 1.0 else h2,
  ];
  final rows = [
    for (final p in c) [w.point(r * p[0], r * p[1], 0), w.point(0, 0, h)],
  ];
  final grid = rows
      .map((row) => '(${row.map((id) => '#$id').join(',')})')
      .join(',');
  final weightRows = [for (final x in weights) '(${_n(x)},${_n(x)})'].join(',');
  final surface = w.add(
    '( BOUNDED_SURFACE() B_SPLINE_SURFACE(2,1,($grid),.UNSPECIFIED.,.F.,.F.,.F.) '
    'B_SPLINE_SURFACE_WITH_KNOTS((3,2,2,2,3),(2,2),(0.,0.25,0.5,0.75,1.),(0.,1.),'
    '.UNSPECIFIED.) GEOMETRIC_REPRESENTATION_ITEM() '
    'RATIONAL_B_SPLINE_SURFACE(($weightRows)) REPRESENTATION_ITEM(\'\') SURFACE() )',
  );
  final base = w.add("VERTEX_POINT('',#${w.point(r, 0, 0)})");
  final apex = w.add("VERTEX_POINT('',#${w.point(0, 0, h)})");
  final circle = w.add("CIRCLE('',#${w.placement([0, 0, 0])},${_n(r)})");
  final rim = w.add("EDGE_CURVE('',#$base,#$base,#$circle,.T.)");
  final len = math.sqrt(r * r + h * h);
  final dir = w.direction(-r / len, 0, h / len);
  final line = w.add(
    "LINE('',#${w.point(r, 0, 0)},#${w.add("VECTOR('',#$dir,${_n(len)})")})",
  );
  final seam = w.add("EDGE_CURVE('',#$base,#$apex,#$line,.T.)");
  final side = w.add(
    "ADVANCED_FACE('',(#${_bound(w, [(rim, true), (seam, true), (seam, false)])}),"
    '#$surface,.T.)',
  );
  final bottom = w.add(
    "ADVANCED_FACE('',(#${_bound(w, [(rim, false)])}),"
    "#${w.add("PLANE('',#${w.placement([0, 0, 0], [0, 0, -1])})")},.T.)",
  );
  return _solid(w, ctx, [side, bottom]);
}

/// B-rep: pas torusa (oś z, [major], [minor]) między równoleżnikami v = ±[angle] wokół
/// strony zewnętrznej (v = 0) albo, przy [inner], wewnętrznej (v = π) jako powłoka
/// otwarta. [topFirst]: górna pętla pierwsza.
Uint8List brepTorusBandFile(
  double major,
  double minor,
  double angle, {
  bool inner = false,
  bool topFirst = false,
}) {
  final w = StepWriter();
  final ctx = w.context();
  final rho = major + (inner ? -1 : 1) * minor * math.cos(angle);
  final z = minor * math.sin(angle);
  int circle(double h) {
    final v = w.add("VERTEX_POINT('',#${w.point(rho, 0, h)})");
    final c = w.add("CIRCLE('',#${w.placement([0, 0, h])},${_n(rho)})");
    return w.add("EDGE_CURVE('',#$v,#$v,#$c,.T.)");
  }

  // Ściana po lewej stronie pętli patrząc od zewnątrz rury: na zewnątrz torusa dolny
  // okrąg idzie w +u, od środka górny.
  final bottom = _bound(w, [(circle(-z), !inner)]);
  final top = _bound(w, [(circle(z), inner)]);
  final surface = w.add(
    "TOROIDAL_SURFACE('',#${w.placement([0, 0, 0])},${_n(major)},${_n(minor)})",
  );
  final bounds = topFirst ? '#$top,#$bottom' : '#$bottom,#$top';
  final face = w.add("ADVANCED_FACE('',($bounds),#$surface,.T.)");
  final shell = w.add("OPEN_SHELL('',(#$face))");
  final model = w.add("SHELL_BASED_SURFACE_MODEL('',(#$shell))");
  w.add("MANIFOLD_SURFACE_SHAPE_REPRESENTATION('',(#$model),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// Kilka plików z jedną reprezentacją B-rep w jednym: numery encji przesunięte, każda
/// część wstawiona przez `MAPPED_ITEM` w miejsce [offsets] (milimetry), z kolorem bryły
/// [colors] (RGB 0–1, null: bez koloru).
Uint8List combinedFile(
  List<Uint8List> parts,
  List<List<double>> offsets, {
  List<List<double>?> colors = const [],
}) {
  final w = StepWriter();
  final ctx = w.context();
  final items = <int>[];
  for (var i = 0; i < parts.length; i++) {
    final text = utf8.decode(parts[i]);
    final data = text.substring(
      text.indexOf('DATA;') + 5,
      text.lastIndexOf('ENDSEC;'),
    );
    final base = w.reserve();
    var last = base;
    int? rep;
    int? solid;
    for (final line in data.split('\n')) {
      final m = RegExp(r'^#(\d+)=(.*);$').firstMatch(line.trim());
      if (m == null) continue;
      final id = int.parse(m.group(1)!) + base;
      final body = m
          .group(2)!
          .replaceAllMapped(
            RegExp(r'#(\d+)'),
            (r) => '#${int.parse(r.group(1)!) + base}',
          );
      w.put(id, body);
      last = math.max(last, id);
      if (body.startsWith('ADVANCED_BREP_SHAPE_REPRESENTATION') ||
          body.startsWith('MANIFOLD_SURFACE_SHAPE_REPRESENTATION')) {
        rep = id;
      }
      if (body.startsWith('MANIFOLD_SOLID_BREP')) solid = id;
    }
    while (w._next <= last) {
      w.reserve();
    }
    final color = i < colors.length ? colors[i] : null;
    if (color != null && solid != null) {
      w.colour(solid, color[0], color[1], color[2]);
    }
    final origin = w.placement([0, 0, 0]);
    final map = w.add('REPRESENTATION_MAP(#$origin,#$rep)');
    final o = offsets[i];
    items.add(w.add("MAPPED_ITEM('',#$map,#${w.placement(o)})"));
  }
  w.add(
    "SHAPE_REPRESENTATION('',(${items.map((i) => '#$i').join(',')}),#$ctx)",
  );
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// Model do zrzutów i testów podglądu: prostopadłościan, walec, kula, torus z obrotu
/// i stożek B-spline obok siebie, z kolorami części.
Uint8List brepShowcaseFile() => combinedFile(
  [
    brepBoxFile(30, 20, 4),
    brepCylinderFile(4, 10),
    brepSphereFile(5),
    brepRevolvedTorusFile(5, 1.5),
    brepBSplineConeFile(4, 9),
  ],
  [
    [0, 0, 0],
    [6, 6, 4],
    [16, 10, 9],
    [24, 5, 5.5],
    [8, 15, 4],
  ],
  colors: [
    null,
    [0.85, 0.55, 0.2],
    [0.25, 0.55, 0.85],
    [0.3, 0.7, 0.4],
    [0.8, 0.3, 0.35],
  ],
);

/// B-rep: jedna ściana (powłoka otwarta) ograniczona jedną zamkniętą krawędzią z krzywej
/// [curve] (zwraca numer encji krzywej), z wierzchołkiem w [start], na powierzchni
/// [surface] (domyślnie płaszczyzna z = 0). Do plików uszkodzonych i złośliwych.
Uint8List brepSingleFaceFile(
  int Function(StepWriter w) curve,
  List<double> start, {
  int Function(StepWriter w)? surface,
}) {
  final w = StepWriter();
  final ctx = w.context();
  final v = w.add("VERTEX_POINT('',#${w.point(start[0], start[1], start[2])})");
  final edge = w.add("EDGE_CURVE('',#$v,#$v,#${curve(w)},.T.)");
  final plane =
      surface?.call(w) ?? w.add("PLANE('',#${w.placement([0, 0, 0])})");
  final face = w.add(
    "ADVANCED_FACE('',(#${_bound(w, [(edge, true)], outer: true)}),#$plane,.T.)",
  );
  final shell = w.add("OPEN_SHELL('',(#$face))");
  final model = w.add("SHELL_BASED_SURFACE_MODEL('',(#$shell))");
  w.add("MANIFOLD_SURFACE_SHAPE_REPRESENTATION('',(#$model),#$ctx)");
  return w.bytes(schema: 'AUTOMOTIVE_DESIGN');
}

/// Krzywa B-spline [degree] przez [points] (punkty kontrolne) z węzłami [knots]
/// i krotnościami [mults].
int bsplineCurve(
  StepWriter w,
  int degree,
  List<List<double>> points,
  List<int> mults,
  List<double> knots,
) {
  final ids = [for (final p in points) w.point(p[0], p[1], p[2])];
  return w.add(
    "B_SPLINE_CURVE_WITH_KNOTS('',$degree,(${ids.map((i) => '#$i').join(',')}),"
    '.UNSPECIFIED.,.T.,.F.,(${mults.join(',')}),'
    '(${knots.map(_n).join(',')}),.UNSPECIFIED.)',
  );
}

/// Złożenie zagnieżdżone [levels] razy, na każdym poziomie dwa wystąpienia poprzedniego
/// (2^[levels] kopii sześcianu).
Uint8List nestedAssemblyFile(int levels) {
  final w = StepWriter();
  final ctx = w.context();
  var (child, _) = tessellatedPart(w, ctx, 1);
  for (var l = 0; l < levels; l++) {
    final o = w.placement([0, 0, 0]);
    final parent = w.add("SHAPE_REPRESENTATION('l$l',(#$o),#$ctx)");
    for (var k = 0; k < 2; k++) {
      final at = w.placement([k * 2.0, 0, 0]);
      final t = w.add("ITEM_DEFINED_TRANSFORMATION('','',#$o,#$at)");
      w.add(
        "( REPRESENTATION_RELATIONSHIP('','',#$child,#$parent) "
        'REPRESENTATION_RELATIONSHIP_WITH_TRANSFORMATION(#$t) '
        'SHAPE_REPRESENTATION_RELATIONSHIP() )',
      );
    }
    child = parent;
  }
  return w.bytes();
}
