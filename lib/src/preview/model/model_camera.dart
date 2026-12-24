import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';

/// Gotowe widoki.
enum ModelViewPreset { front, top, side, iso }

/// Kąt pochylenia widoku ukośnego (izometrycznego): atan(1/√2).
final _isoPitch = math.atan(1 / math.sqrt2) * 180 / math.pi;

/// Kamera rzutu prostokątnego: obrót wokół pionowej osi świata ([yaw]) i pochylenie
/// ([pitch], od −90 z dołu do 90 z góry), skala w pikselach logicznych na jednostkę modelu
/// i przesunięcie środka modelu względem środka okna. Niezmienna; bez Fluttera, bo liczy
/// także wątek rysujący.
final class ModelCamera {
  const ModelCamera({
    this.yaw = 0,
    this.pitch = 0,
    this.zoom = 1,
    this.panX = 0,
    this.panY = 0,
  });

  factory ModelCamera.preset(ModelViewPreset preset) => switch (preset) {
    ModelViewPreset.front => const ModelCamera(),
    ModelViewPreset.top => const ModelCamera(pitch: 90),
    ModelViewPreset.side => const ModelCamera(yaw: -90),
    ModelViewPreset.iso => ModelCamera(yaw: -45, pitch: _isoPitch),
  };

  final double yaw;
  final double pitch;
  final double zoom;
  final double panX;
  final double panY;

  ModelCamera copyWith({
    double? yaw,
    double? pitch,
    double? zoom,
    double? panX,
    double? panY,
  }) => ModelCamera(
    yaw: yaw ?? this.yaw,
    pitch: pitch ?? this.pitch,
    zoom: zoom ?? this.zoom,
    panX: panX ?? this.panX,
    panY: panY ?? this.panY,
  );

  /// Obrót o kąty w stopniach; pochylenie bez przewrotu przez biegun.
  ModelCamera rotated(double dYaw, double dPitch) => copyWith(
    yaw: (yaw + dYaw) % 360,
    pitch: (pitch + dPitch).clamp(-90, 90).toDouble(),
  );

  /// Powiększenie [factor] razy wokół punktu [focusX], [focusY] (piksele logiczne od środka
  /// okna), który zostaje w miejscu.
  ModelCamera zoomed(double factor, {double focusX = 0, double focusY = 0}) =>
      copyWith(
        zoom: zoom * factor,
        panX: focusX - (focusX - panX) * factor,
        panY: focusY - (focusY - panY) * factor,
      );

  ModelCamera panned(double dx, double dy) =>
      copyWith(panX: panX + dx, panY: panY + dy);

  /// Macierz 3×3 (wierszami) z układu pliku do układu widoku (x w prawo, y w górę, z do
  /// patrzącego).
  Float64List rotation(ModelUpAxis up) {
    final a = yaw * math.pi / 180, b = pitch * math.pi / 180;
    final ca = math.cos(a),
        sa = math.sin(a),
        cb = math.cos(b),
        sb = math.sin(b);
    // Świat: Z w górę, widok z przodu patrzy wzdłuż +Y. Obrót wokół Z:
    // X' = X ca − Y sa, Y' = X sa + Y ca; do widoku x0 = X', y0 = Z, z0 = −Y';
    // pochylenie wokół x: y = y0 cb − z0 sb, z = y0 sb + z0 cb.
    final world = Float64List.fromList([
      ca, -sa, 0, //
      sa * sb, ca * sb, cb,
      -sa * cb, -ca * cb, sb,
    ]);
    if (up == ModelUpAxis.z) return world;
    // Plik z osią Y w górę: (x, y, z) pliku to (x, −z, y) świata.
    final m = Float64List(9);
    for (var r = 0; r < 3; r++) {
      m[r * 3] = world[r * 3];
      m[r * 3 + 1] = world[r * 3 + 2];
      m[r * 3 + 2] = -world[r * 3 + 1];
    }
    return m;
  }

  /// Ta sama orientacja z dopasowaniem skali do okna [width] × [height] (piksele logiczne)
  /// z marginesem; środek modelu na środku okna.
  ModelCamera fitted(
    Float64List bounds,
    ModelUpAxis up,
    double width,
    double height,
  ) {
    final (ex, ey) = projectedExtent(bounds, up);
    const margin = 0.9;
    final sx = ex > 0 ? width * margin / ex : double.infinity;
    final sy = ey > 0 ? height * margin / ey : double.infinity;
    var scale = math.min(sx, sy);
    if (!scale.isFinite || scale <= 0) scale = 1;
    return copyWith(zoom: scale, panX: 0, panY: 0);
  }

  /// Szerokość i wysokość prostopadłościanu otaczającego w rzucie (jednostki modelu).
  (double, double) projectedExtent(Float64List bounds, ModelUpAxis up) {
    final r = rotation(up);
    var minX = double.infinity, maxX = double.negativeInfinity;
    var minY = double.infinity, maxY = double.negativeInfinity;
    for (var i = 0; i < 8; i++) {
      final x = bounds[(i & 1) * 3];
      final y = bounds[1 + ((i >> 1) & 1) * 3];
      final z = bounds[2 + ((i >> 2) & 1) * 3];
      final vx = r[0] * x + r[1] * y + r[2] * z;
      final vy = r[3] * x + r[4] * y + r[5] * z;
      minX = math.min(minX, vx);
      maxX = math.max(maxX, vx);
      minY = math.min(minY, vy);
      maxY = math.max(maxY, vy);
    }
    return (maxX - minX, maxY - minY);
  }

  @override
  bool operator ==(Object other) =>
      other is ModelCamera &&
      other.yaw == yaw &&
      other.pitch == pitch &&
      other.zoom == zoom &&
      other.panX == panX &&
      other.panY == panY;

  @override
  int get hashCode => Object.hash(yaw, pitch, zoom, panX, panY);
}
