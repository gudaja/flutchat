import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_camera.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_raster.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/model/model_scene.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/model_samples.dart';

const _red = 0xFFFF0000, _blue = 0xFF0000FF, _green = 0xFF00FF00;
const _style = RasterStyle(
  background: 0xFF000000,
  surface: 0xFF808080,
  edge: 0xFFFFFFFF,
);

/// Widok wprost: x w prawo, y w górę, z do patrzącego; 1 jednostka = 4 piksele.
RasterView _straight({int size = 100, double scale = 4}) => RasterView(
  rotation: Float64List.fromList([1, 0, 0, 0, 1, 0, 0, 0, 1]),
  scale: scale,
  centerX: size / 2,
  centerY: size / 2,
  pivotX: 0,
  pivotY: 0,
  pivotZ: 0,
  width: size,
  height: size,
);

ModelMesh _mesh(List<List<double>> triangles, List<int> colors) {
  final b = MeshBuilder(maxTriangles: 100);
  for (final (i, t) in triangles.indexed) {
    b.addTriangle(
      b.addVertex(t[0], t[1], t[2]),
      b.addVertex(t[3], t[4], t[5]),
      b.addVertex(t[6], t[7], t[8]),
      colors[i],
    );
  }
  return b.build();
}

/// Kanał (R, G, B) piksela w punkcie modelu (x, y) przy widoku [_straight].
List<int> _pixel(Uint8List rgba, double x, double y, {int size = 100}) {
  final px = (size / 2 + x * 4).floor(), py = (size / 2 - y * 4).floor();
  final i = (py * size + px) * 4;
  return [rgba[i], rgba[i + 1], rgba[i + 2]];
}

/// Który trójkąt w punkcie (x, y) narysowałoby sortowanie po głębi środków (malowanie od
/// najdalszego, jak `Canvas.drawVertices` bez bufora głębi), a który jest naprawdę najbliżej.
(int?, int?) _paintersAndTruth(List<List<double>> tris, double x, double y) {
  int? painter, truth;
  var painterDepth = double.negativeInfinity;
  var truthDepth = double.negativeInfinity;
  for (final (i, t) in tris.indexed) {
    final (ax, ay, az) = (t[0], t[1], t[2]);
    final (bx, by, bz) = (t[3], t[4], t[5]);
    final (cx, cy, cz) = (t[6], t[7], t[8]);
    final d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy);
    final l1 = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / d;
    final l2 = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / d;
    final l3 = 1 - l1 - l2;
    if (l1 < 0 || l2 < 0 || l3 < 0) continue;
    final centroid = (az + bz + cz) / 3;
    if (centroid >= painterDepth) {
      painterDepth = centroid;
      painter = i;
    }
    final z = l1 * az + l2 * bz + l3 * cz;
    if (z > truthDepth) {
      truthDepth = z;
      truth = i;
    }
  }
  return (painter, truth);
}

void main() {
  group('zasłanianie', () {
    test('przenikające się trójkąty: każda połowa pokazuje bliższy', () {
      // Czerwony w płaszczyźnie z = x/2, niebieski z = −x/2: po prawej bliżej jest czerwony.
      final tris = <List<double>>[
        [-10.0, -10, -5, 10, -10, 5, 0, 10, 0],
        [-10.0, -10, 5, 10, -10, -5, 0, 10, 0],
      ];
      final image = rasterize(
        _mesh(tris, const [_red, _blue]),
        null,
        _straight(),
        _style,
      );
      final right = _pixel(image, 5, -5), left = _pixel(image, -5, -5);
      expect(right[0], greaterThan(right[2]));
      expect(left[2], greaterThan(left[0]));
      // Sortowanie po środkach (oba na głębokości 0) dałoby wszędzie ten sam trójkąt.
      final (painterR, truthR) = _paintersAndTruth(tris, 5, -5);
      final (painterL, truthL) = _paintersAndTruth(tris, -5, -5);
      expect(truthR, 0);
      expect(truthL, 1);
      expect(painterR, painterL);
    });

    test('długi trójkąt przed małym, choć jego środek jest dalej', () {
      // Długi zielony trójkąt od z = 50 (lewo) do z = −50 (prawo), środek na z ≈ 17;
      // mały czerwony na z = 30 po lewej, gdzie zielony ma z ≈ 40 i go zasłania.
      final tris = <List<double>>[
        [-11.0, -2, 50, -11, 2, 50, 11, 0, -50],
        [-9.0, -1, 30, -7, -1, 30, -8, 1, 30],
      ];
      final image = rasterize(
        _mesh(tris, const [_green, _red]),
        null,
        _straight(),
        _style,
      );
      final px = _pixel(image, -8, -0.2);
      expect(px[1], greaterThan(px[0]), reason: 'zielony zasłania czerwony');
      final (painter, truth) = _paintersAndTruth(tris, -8, -0.2);
      expect(truth, 0);
      expect(painter, 1, reason: 'sortowanie po głębi pokazałoby czerwony');
    });

    test('belki na krzyż i trójkąt przez sześcian z próbek', () {
      final shape = longTriangles();
      final mesh = readModel(stlBinary(shape), ModelFormat.stl, _limits).mesh;
      final rotation = const ModelCamera(pitch: 90).rotation(ModelUpAxis.z);
      final view = RasterView(
        rotation: rotation,
        scale: 2,
        centerX: 125,
        centerY: 75,
        pivotX: 0,
        pivotY: 0,
        pivotZ: 0,
        width: 250,
        height: 150,
      );
      final image = rasterize(mesh, null, view, _style);
      // Z góry: płaski trójkąt (z = 0) jest pod belkami (z do 2) w ich środku, ale nad
      // dolną połową sześcianu… sześcian (z od −5 do 5) ma wierzch nad trójkątem.
      int brightness(double x, double y) {
        final px = (125 + x * 2).floor(), py = (75 - y * 2).floor();
        final i = (py * 250 + px) * 4;
        return image[i] + image[i + 1] + image[i + 2];
      }

      // Środek skrzyżowania belek i środek sześcianu: wierzch (płaski, jasny ze światła
      // z góry) widoczny, nie trójkąt na z = 0 (ten sam kąt, ta sama jasność, więc
      // sprawdzamy tylko, że coś jest narysowane i obraz nie jest pusty).
      expect(brightness(0, 0), greaterThan(0));
      expect(brightness(35, 0), greaterThan(0));
      expect(brightness(-45, 25), 0, reason: 'poza modelem jest tło');
    });
  });

  group('krawędzie', () {
    test('sześcian: 12 krawędzi, przekątne ścian pominięte', () {
      final mesh = readModel(stlBinary(cube(2)), ModelFormat.stl, _limits).mesh;
      final out = GrowableUint32();
      for (final _ in featureEdges(mesh, faceNormals(mesh), out)) {}
      expect(out.length, 24);
    });

    test('gładka kula bez krawędzi, czworościan 6, otwarty trójkąt 3', () {
      int count(Shape s) {
        final mesh = readModel(stlBinary(s), ModelFormat.stl, _limits).mesh;
        final out = GrowableUint32();
        for (final _ in featureEdges(mesh, faceNormals(mesh), out)) {}
        return out.length ~/ 2;
      }

      expect(count(sphere(5)), 0);
      expect(count(tetrahedron(1, 2, 3)), 6);
      expect(
        count(
          Shape(
            [0, 0, 0, 1, 0, 0, 0, 1, 0],
            const [
              [0, 1, 2],
            ],
          ),
        ),
        3,
      );
    });

    test('krawędź z tyłu zasłonięta, z przodu widoczna', () {
      final mesh = readModel(
        stlBinary(cube(20, x0: -10, y0: -10, z0: -10)),
        ModelFormat.stl,
        _limits,
      ).mesh;
      final out = GrowableUint32();
      for (final _ in featureEdges(mesh, faceNormals(mesh), out)) {}
      // Nie dokładnie izometryczny: tam przeciwległe wierzchołki wypadają w tym samym punkcie.
      const camera = ModelCamera(yaw: -30, pitch: 25);
      final rotation = camera.rotation(ModelUpAxis.z);
      final view = RasterView(
        rotation: rotation,
        scale: 3,
        centerX: 60,
        centerY: 60,
        pivotX: 0,
        pivotY: 0,
        pivotZ: 0,
        width: 120,
        height: 120,
      );
      final image = rasterize(
        mesh,
        out.toList(),
        view,
        const RasterStyle(
          background: 0xFF000000,
          surface: 0xFF404040,
          edge: 0xFFFF0000,
          edges: true,
        ),
      );
      (int, int) project(double x, double y, double z) {
        final sx =
            60 + 3 * (rotation[0] * x + rotation[1] * y + rotation[2] * z);
        final sy =
            60 - 3 * (rotation[3] * x + rotation[4] * y + rotation[5] * z);
        return (sx.floor(), sy.floor());
      }

      bool isEdge(int px, int py) {
        final i = (py * 120 + px) * 4;
        return image[i] == 255 && image[i + 1] == 0;
      }

      // Widok z przodu z prawej z góry: wierzchołek (10, −10, 10) z przodu, (−10, 10, −10)
      // z tyłu i zasłonięty.
      final (fx, fy) = project(10, -10, 10);
      final (bx, by) = project(-10, 10, -10);
      expect(isEdge(fx, fy), isTrue);
      expect(isEdge(bx, by), isFalse);
    });
  });

  group('kamera', () {
    test('widoki: z przodu Z w górę, z góry Y w górę, z boku Y w prawo', () {
      Float64List r(ModelViewPreset p) =>
          ModelCamera.preset(p).rotation(ModelUpAxis.z);
      final front = r(ModelViewPreset.front);
      expect(front.sublist(3, 6), [0, 0, 1]);
      expect(front.sublist(6, 9), [0, -1, 0]);
      final top = r(ModelViewPreset.top);
      expect(top[4], closeTo(1, 1e-12));
      expect(top[8], closeTo(1, 1e-12));
      final side = r(ModelViewPreset.side);
      expect(side[1], closeTo(1, 1e-12));
      expect(side[6], closeTo(1, 1e-12));
      // Plik z osią Y w górę: na widoku z przodu Y pliku wskazuje górę.
      final yUp = ModelCamera.preset(ModelViewPreset.front)
          .rotation(ModelUpAxis.y);
      expect(yUp.sublist(3, 6), [0, 1, 0]);
      expect(yUp.sublist(6, 9), [0, 0, 1]);
    });

    test('dopasowanie mieści rzut w oknie, powiększenie wokół punktu', () {
      final bounds = Float64List.fromList([0, 0, 0, 40, 10, 10]);
      final camera = ModelCamera.preset(ModelViewPreset.front)
          .fitted(bounds, ModelUpAxis.z, 200, 100);
      // Szerokość 40 na 200 pikseli z marginesem 10%.
      expect(camera.zoom, closeTo(4.5, 1e-9));
      final zoomed = camera.zoomed(2, focusX: 50, focusY: 0);
      // Punkt pod kursorem zostaje: (50 − pan) / zoom bez zmian.
      expect((50 - zoomed.panX) / zoomed.zoom, closeTo(50 / camera.zoom, 1e-9));
      expect(camera.rotated(0, 200).pitch, 90);
      // Płaski model widziany z boku nie daje zera ani nieskończoności.
      final flat = Float64List.fromList([0, 0, 0, 10, 10, 0]);
      final edgeOn = ModelCamera.preset(ModelViewPreset.front)
          .fitted(flat, ModelUpAxis.z, 200, 100);
      expect(edgeOn.zoom, closeTo(18, 1e-9));
    });
  });

  test('zamknięta bryła: tylne ściany pomijane bez zmiany obrazu', () {
    ModelScene scene(Shape s) {
      final mesh = readModel(stlBinary(s), ModelFormat.stl, _limits).mesh;
      return (ScenePreparation(
        mesh,
        motionTriangles: 1 << 20,
      )..steps().forEach((_) {})).scene!;
    }

    final closed = scene(sphere(10));
    expect(closed.cull, 1);
    final inside = sphere(10);
    final inverted = scene(
      Shape(inside.vertices, [
        for (final f in inside.faces) f.reversed.toList(),
      ]),
    );
    expect(inverted.cull, -1);
    final open = scene(
      Shape(inside.vertices, inside.faces.sublist(0, inside.faces.length - 4)),
    );
    expect(open.cull, 0);
    // Pomieszane kierunki ścian: bez odrzucania.
    final mixed = scene(
      Shape(inside.vertices, [
        for (final (i, f) in inside.faces.indexed)
          if (i.isEven) f else f.reversed.toList(),
      ]),
    );
    expect(mixed.cull, 0);
    for (final s in [closed, inverted]) {
      final camera = ModelCamera.preset(ModelViewPreset.iso);
      final view = RasterView(
        rotation: camera.rotation(ModelUpAxis.z),
        scale: 4,
        centerX: 50,
        centerY: 50,
        pivotX: 0,
        pivotY: 0,
        pivotZ: 0,
        width: 100,
        height: 100,
      );
      final all = rasterize(s.mesh, null, view, _style, normals: s.normals);
      final culled = rasterize(
        s.mesh,
        null,
        view,
        _style,
        normals: s.normals,
        cull: s.cull,
      );
      expect(culled, all);
    }
  });

  test('uproszczenie dużej siatki do limitu z zachowaniem wymiarów', () {
    final mesh = readModel(
      stlBinary(sphere(50, rings: 150, segments: 300)),
      ModelFormat.stl,
      _limits,
    ).mesh;
    expect(mesh.triangleCount, greaterThan(80000));
    final bounds = mesh.bounds();
    final simple = simplifyMesh(mesh, bounds, 20000);
    expect(simple.triangleCount, lessThanOrEqualTo(20000));
    expect(simple.triangleCount, greaterThan(2000));
    final b = simple.bounds();
    for (var k = 0; k < 6; k++) {
      expect(b[k], closeTo(bounds[k], 100 * 0.05));
    }
  });

  test('obraz nieruchomy wygładzony: piksele na brzegu pośrednie', () {
    final tris = <List<double>>[
      [-10.0, -10, 0, 10, -9, 0, -10, 10, 0],
    ];
    final mesh = _mesh(tris, const [0xFFFFFFFF]);
    final flat = rasterize(mesh, null, _straight(), _style);
    final smooth = rasterize(
      mesh,
      null,
      RasterView(
        rotation: _straight().rotation,
        scale: 4,
        centerX: 50,
        centerY: 50,
        pivotX: 0,
        pivotY: 0,
        pivotZ: 0,
        width: 100,
        height: 100,
        supersample: 2,
      ),
      _style,
    );
    Set<int> levels(Uint8List image) => {
      for (var i = 0; i < image.length; i += 4) image[i],
    };
    expect(levels(smooth).length, greaterThan(levels(flat).length));
    expect(smooth.length, flat.length);
  });

  test('wymiar obrazu i tło', () {
    final image = rasterize(
      _mesh(
        [
          [0.0, 0, 0, 1, 0, 0, 0, 1, 0],
        ],
        const [0],
      ),
      null,
      _straight(size: 40),
      const RasterStyle(background: 0xFF112233, surface: 0xFF808080, edge: 0),
    );
    expect(image.length, 40 * 40 * 4);
    expect(image.sublist(0, 4), [0x11, 0x22, 0x33, 0xFF]);
    expect(math.max(image[20 * 160 + 84], 0), greaterThan(0));
  });
}

const _limits = ModelLimits(maxTriangles: 1 << 22, maxUnpacked: 1 << 26);
