import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';

/// Kolory (0xAARRGGBB, z motywu) i opcje obrazu.
final class RasterStyle {
  const RasterStyle({
    required this.background,
    required this.surface,
    required this.edge,
    this.edges = false,
  });

  final int background;

  /// Kolor ścian bez koloru z pliku.
  final int surface;
  final int edge;
  final bool edges;
}

/// Rzut: macierz obrotu (z układu pliku do widoku), skala w pikselach obrazu na jednostkę,
/// położenie środka obrotu modelu ([pivotX]…) na obrazie ([centerX], [centerY]).
final class RasterView {
  const RasterView({
    required this.rotation,
    required this.scale,
    required this.centerX,
    required this.centerY,
    required this.pivotX,
    required this.pivotY,
    required this.pivotZ,
    required this.width,
    required this.height,
    this.supersample = 1,
    this.lineWidth = 1,
  });

  final Float64List rotation;
  final double scale;
  final double centerX;
  final double centerY;
  final double pivotX;
  final double pivotY;
  final double pivotZ;
  final int width;
  final int height;

  /// Próbki na piksel w każdej osi (wygładzanie krawędzi obrazu nieruchomego).
  final int supersample;

  /// Grubość krawędzi w pikselach obrazu.
  final double lineWidth;
}

/// Kierunek światła w układzie widoku (z lewej, z góry, od patrzącego) i połówkowy dla
/// odblasku.
const _lx = -0.42, _ly = 0.55, _lz = 0.72;

/// Słabsze światło wypełniające z prawej i z dołu: ściany w cieniu nie są czarne.
const _fx = 0.55, _fy = -0.1, _fz = 0.83;

/// Rysuje [mesh] z buforem głębi (każdy piksel pokazuje najbliższą ścianę, także przy
/// przenikających się i długich trójkątach) i zwraca obraz RGBA [RasterView.width] ×
/// [RasterView.height]. Ściany cieniowane płasko światłem z kierunku patrzącego,
/// dwustronnie (otwarte siatki i odwrócone ściany nie są czarne). Krawędzie ([edges], pary
/// wierzchołków) z testem głębi. Jednorazowo; do kolejnych klatek [ModelRasterizer].
Uint8List rasterize(
  ModelMesh mesh,
  Uint32List? edges,
  RasterView view,
  RasterStyle style, {
  Float32List? normals,
  int cull = 0,
}) => ModelRasterizer().render(
  mesh,
  edges,
  view,
  style,
  normals: normals,
  cull: cull,
);

/// Rysownik z buforami wielokrotnego użytku (klatka za klatką bez nowych tablic).
final class ModelRasterizer {
  Uint32List _color = Uint32List(0);
  Float32List _depth = Float32List(0);
  Float32List _tx = Float32List(0), _ty = Float32List(0), _tz = Float32List(0);

  /// Obraz RGBA; tablica jest ważna do następnego wywołania. [normals]: normalne ścian
  /// w układzie pliku (bez nich liczone z wierzchołków). [cull] 1 albo −1 pomija ściany
  /// tyłem do patrzącego zamkniętej bryły (`ModelScene.cull`).
  Uint8List render(
    ModelMesh mesh,
    Uint32List? edges,
    RasterView view,
    RasterStyle style, {
    Float32List? normals,
    int cull = 0,
  }) {
    final ss = math.max(1, view.supersample);
    final w = view.width * ss, h = view.height * ss;
    if (_color.length < w * h) {
      _color = Uint32List(w * h);
      _depth = Float32List(w * h);
    }
    final color = Uint32List.sublistView(_color, 0, w * h);
    final depth = Float32List.sublistView(_depth, 0, w * h)
      ..fillRange(0, w * h, double.negativeInfinity);
    color.fillRange(0, w * h, _rgba(style.background));
    final n = mesh.vertexCount;
    if (_tx.length < n) {
      _tx = Float32List(n);
      _ty = Float32List(n);
      _tz = Float32List(n);
    }
    final tx = _tx, ty = _ty, tz = _tz;
    final r = view.rotation;
    final s = view.scale * ss;
    final cx = view.centerX * ss, cy = view.centerY * ss;
    final p = mesh.positions;
    for (var v = 0; v < n; v++) {
      final x = p[v * 3] - view.pivotX;
      final y = p[v * 3 + 1] - view.pivotY;
      final z = p[v * 3 + 2] - view.pivotZ;
      tx[v] = cx + s * (r[0] * x + r[1] * y + r[2] * z);
      ty[v] = cy - s * (r[3] * x + r[4] * y + r[5] * z);
      tz[v] = s * (r[6] * x + r[7] * y + r[8] * z);
    }
    _triangles(
      mesh,
      normals,
      r,
      cull,
      style.surface,
      tx,
      ty,
      tz,
      color,
      depth,
      w,
      h,
    );
    if (style.edges && edges != null && edges.isNotEmpty) {
      _edges(
        edges,
        _rgba(style.edge),
        tx,
        ty,
        tz,
        color,
        depth,
        w,
        h,
        view.lineWidth * ss,
      );
    }
    final out = ss == 1 ? color : _downsample(color, w, h, ss);
    return out.buffer.asUint8List(out.offsetInBytes, out.lengthInBytes);
  }
}

/// 0xAARRGGBB → bajty R, G, B, A w pamięci (Uint32 w kolejności little-endian).
int _rgba(int argb) =>
    (argb & 0xFF00FF00) | ((argb >> 16) & 0xFF) | ((argb & 0xFF) << 16);

void _triangles(
  ModelMesh mesh,
  Float32List? normals,
  Float64List r,
  int cull,
  int surface,
  Float32List tx,
  Float32List ty,
  Float32List tz,
  Uint32List color,
  Float32List depth,
  int w,
  int h,
) {
  final idx = mesh.indices;
  final faceColors = mesh.faceColors;
  final count = mesh.triangleCount;
  // Wektor połówkowy (światło + kierunek patrzenia) dla odblasku.
  const hlen = 1.854;
  const hx = _lx / hlen, hy = _ly / hlen, hz = (_lz + 1) / hlen;
  for (var t = 0; t < count; t++) {
    final i0 = idx[t * 3], i1 = idx[t * 3 + 1], i2 = idx[t * 3 + 2];
    final x0 = tx[i0], y0 = ty[i0], z0 = tz[i0];
    var x1 = tx[i1], y1 = ty[i1], z1 = tz[i1];
    var x2 = tx[i2], y2 = ty[i2], z2 = tz[i2];
    // Prostokąt otaczający w obrazie.
    final minXf = math.min(x0, math.min(x1, x2));
    final maxXf = math.max(x0, math.max(x1, x2));
    final minYf = math.min(y0, math.min(y1, y2));
    final maxYf = math.max(y0, math.max(y1, y2));
    if (maxXf < 0 || maxYf < 0 || minXf >= w || minYf >= h) continue;
    var area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
    if (area == 0 || !area.isFinite) continue;
    // Zamknięta bryła: ściana skierowana na zewnątrz i widoczna ma w obrazie (oś y w dół)
    // ujemne pole.
    if (cull * area > 0) continue;
    double nx, ny, nz;
    if (normals != null) {
      final a = normals[t * 3], b = normals[t * 3 + 1], c = normals[t * 3 + 2];
      nx = r[0] * a + r[1] * b + r[2] * c;
      ny = r[3] * a + r[4] * b + r[5] * c;
      nz = r[6] * a + r[7] * b + r[8] * c;
    } else {
      // Normalna w układzie widoku (y obrazu rośnie w dół).
      final ux = x1 - x0, uy = y0 - y1, uz = z1 - z0;
      final vx = x2 - x0, vy = y0 - y2, vz = z2 - z0;
      nx = uy * vz - uz * vy;
      ny = uz * vx - ux * vz;
      nz = ux * vy - uy * vx;
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (len > 0) {
        nx /= len;
        ny /= len;
        nz /= len;
      }
    }
    // Dwustronnie: normalna zawsze w stronę patrzącego.
    if (nz < 0) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    final diffuse = math.max(0, nx * _lx + ny * _ly + nz * _lz);
    final nh = math.max(0, nx * hx + ny * hy + nz * hz);
    final nh2 = nh * nh, nh4 = nh2 * nh2, nh8 = nh4 * nh4;
    final specular = nh8 * nh8 * nh8 * 0.18 * 255;
    final fill = math.max(0, nx * _fx + ny * _fy + nz * _fz);
    final light = 0.34 + 0.56 * diffuse + 0.2 * fill;
    final base = faceColors != null && faceColors[t] != 0
        ? faceColors[t]
        : surface;
    final red = math.min(255, ((base >> 16) & 0xFF) * light + specular).toInt();
    final green = math
        .min(255, ((base >> 8) & 0xFF) * light + specular)
        .toInt();
    final blue = math.min(255, (base & 0xFF) * light + specular).toInt();
    final pixel = 0xFF000000 | blue << 16 | green << 8 | red;
    if (area < 0) {
      // Kolejność przeciwna: zamiana wierzchołków 1 i 2, żeby wnętrze było dodatnie.
      final sx = x1, sy = y1, sz = z1;
      x1 = x2;
      y1 = y2;
      z1 = z2;
      x2 = sx;
      y2 = sy;
      z2 = sz;
      area = -area;
    }
    // Płaszczyzna głębi z = z0 + dzdx (x − x0) + dzdy (y − y0).
    final dzdx = ((z1 - z0) * (y2 - y0) - (z2 - z0) * (y1 - y0)) / area;
    final dzdy = ((z2 - z0) * (x1 - x0) - (z1 - z0) * (x2 - x0)) / area;
    // Funkcje krawędzi e = a·px + b·py + c, wnętrze: wszystkie ≥ 0.
    final a0 = y1 - y2, b0 = x2 - x1, c0 = -(a0 * x1 + b0 * y1);
    final a1 = y2 - y0, b1 = x0 - x2, c1 = -(a1 * x2 + b1 * y2);
    final a2 = y0 - y1, b2 = x1 - x0, c2 = -(a2 * x0 + b2 * y0);
    final yStart = math.max(0, (minYf - 0.5).ceil());
    final yEnd = math.min(h - 1, (maxYf - 0.5).floor());
    final xMin = math.max(0, (minXf - 0.5).ceil());
    final xMax = math.min(w - 1, (maxXf - 0.5).floor());
    if (xMin > xMax) continue;
    for (var y = yStart; y <= yEnd; y++) {
      final py = y + 0.5;
      // Zakres x w wierszu z trzech półpłaszczyzn: bez sprawdzania pustych pikseli długich
      // i cienkich trójkątów.
      var lo = xMin.toDouble(), hi = xMax.toDouble();
      final e0 = b0 * py + c0, e1 = b1 * py + c1, e2 = b2 * py + c2;
      if (a0 > 0) {
        lo = math.max(lo, -e0 / a0 - 0.5 - 1e-4);
      } else if (a0 < 0) {
        hi = math.min(hi, -e0 / a0 - 0.5 + 1e-4);
      } else if (e0 < 0) {
        continue;
      }
      if (a1 > 0) {
        lo = math.max(lo, -e1 / a1 - 0.5 - 1e-4);
      } else if (a1 < 0) {
        hi = math.min(hi, -e1 / a1 - 0.5 + 1e-4);
      } else if (e1 < 0) {
        continue;
      }
      if (a2 > 0) {
        lo = math.max(lo, -e2 / a2 - 0.5 - 1e-4);
      } else if (a2 < 0) {
        hi = math.min(hi, -e2 / a2 - 0.5 + 1e-4);
      } else if (e2 < 0) {
        continue;
      }
      final xs = lo.ceil(), xe = hi.floor();
      if (xs > xe) continue;
      final row = y * w;
      var z = z0 + dzdx * (xs + 0.5 - x0) + dzdy * (py - y0);
      for (var x = xs; x <= xe; x++) {
        final i = row + x;
        if (z > depth[i]) {
          depth[i] = z;
          color[i] = pixel;
        }
        z += dzdx;
      }
    }
  }
}

void _edges(
  Uint32List edges,
  int pixel,
  Float32List tx,
  Float32List ty,
  Float32List tz,
  Uint32List color,
  Float32List depth,
  int w,
  int h,
  double lineWidth,
) {
  // Zapas głębi: krawędź leży na ścianie, a środek piksela nie zawsze na krawędzi.
  final thick = math.max(1, lineWidth.round());
  final bias = 1.5 * thick + 2;
  final half = (thick - 1) ~/ 2;
  for (var e = 0; e + 1 < edges.length; e += 2) {
    final a = edges[e], b = edges[e + 1];
    final x0 = tx[a], y0 = ty[a], z0 = tz[a];
    final dx = tx[b] - x0, dy = ty[b] - y0, dz = tz[b] - z0;
    final steps = math.max(dx.abs(), dy.abs()).ceil();
    if (steps > 4 * (w + h)) continue;
    for (var k = 0; k <= steps; k++) {
      final f = steps == 0 ? 0.0 : k / steps;
      final px = (x0 + dx * f).floor() - half;
      final py = (y0 + dy * f).floor() - half;
      final pz = z0 + dz * f + bias;
      for (var oy = 0; oy < thick; oy++) {
        final yy = py + oy;
        if (yy < 0 || yy >= h) continue;
        for (var ox = 0; ox < thick; ox++) {
          final xx = px + ox;
          if (xx < 0 || xx >= w) continue;
          final i = yy * w + xx;
          if (pz >= depth[i]) color[i] = pixel;
        }
      }
    }
  }
}

/// Średnia z bloków [ss] × [ss].
Uint32List _downsample(Uint32List src, int w, int h, int ss) {
  final ow = w ~/ ss, oh = h ~/ ss;
  final out = Uint32List(ow * oh);
  final n = ss * ss;
  for (var y = 0; y < oh; y++) {
    for (var x = 0; x < ow; x++) {
      var r = 0, g = 0, b = 0;
      for (var sy = 0; sy < ss; sy++) {
        final row = (y * ss + sy) * w + x * ss;
        for (var sx = 0; sx < ss; sx++) {
          final c = src[row + sx];
          r += c & 0xFF;
          g += (c >> 8) & 0xFF;
          b += (c >> 16) & 0xFF;
        }
      }
      out[y * ow + x] = 0xFF000000 | (b ~/ n) << 16 | (g ~/ n) << 8 | (r ~/ n);
    }
  }
  return out;
}
