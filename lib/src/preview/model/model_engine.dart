import 'dart:async';

import 'package:flutchat/src/preview/model/model_camera.dart';
import 'package:flutchat/src/preview/model/model_engine_stub.dart'
    if (dart.library.io) 'package:flutchat/src/preview/model/model_engine_io.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_raster.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutchat/src/preview/model/model_scene.dart';
import 'package:flutter/foundation.dart';

/// Limity podglądu modeli: na web wszystko idzie w wątku interfejsu.
const modelLimits = kIsWeb
    ? ModelLimits(
        maxTriangles: 1000000,
        maxUnpacked: 64 << 20,
        step: StepLimits(
          maxEntities: 1000000,
          time: Duration(seconds: 30),
          maxRefinePoints: 1 << 20,
        ),
      )
    : ModelLimits(maxTriangles: 4000000, maxUnpacked: 256 << 20);

/// Najwięcej trójkątów rysowanych w ruchu; większy model obraca się uproszczony.
const motionTriangleLimit = kIsWeb ? 60000 : 200000;

/// Wczytany model w skrócie: to, co pokazuje interfejs.
final class ModelSummary {
  const ModelSummary({
    required this.triangles,
    required this.bounds,
    required this.upAxis,
    this.unit,
    this.skipped = 0,
    this.truncated = false,
    this.simplified = false,
    this.faces = 0,
    this.skippedFaces = 0,
    this.interrupted = false,
    this.limited = false,
  });

  final int triangles;

  /// [minX, minY, minZ, maxX, maxY, maxZ] w jednostkach pliku.
  final Float64List bounds;
  final ModelUpAxis upAxis;
  final ModelUnit? unit;
  final int skipped;
  final bool truncated;

  /// W ruchu rysowana jest wersja uproszczona.
  final bool simplified;

  /// Ściany brył STEP: wszystkie i pominięte (model niepełny).
  final int faces;
  final int skippedFaces;

  /// Liczenie przerwane (limit czasu) albo ucięte (limit trójkątów): widać część.
  final bool interrupted;
  final bool limited;
}

/// Prośba o klatkę: kamera, rozmiar obrazu w pikselach, piksele na piksel logiczny
/// ([pixelRatio]) i czy to klatka w ruchu (uproszczona, bez wygładzania).
final class ModelFrameRequest {
  const ModelFrameRequest({
    required this.camera,
    required this.width,
    required this.height,
    required this.pixelRatio,
    required this.motion,
    required this.style,
  });

  final ModelCamera camera;
  final int width;
  final int height;
  final double pixelRatio;
  final bool motion;
  final RasterStyle style;
}

/// Obraz RGBA klatki i czas jej rysowania.
final class ModelFrame {
  const ModelFrame(this.pixels, this.width, this.height, this.micros);

  final Uint8List pixels;
  final int width;
  final int height;
  final int micros;
}

/// Czytanie i rysowanie modelu: w osobnym wątku na komputerach i telefonach, w wątku
/// interfejsu kawałkami na web.
abstract interface class ModelEngine {
  /// Rzuca [ModelReadException], gdy modelu nie da się pokazać.
  Future<ModelSummary> load(Uint8List bytes, ModelFormat format);

  Future<ModelFrame> render(ModelFrameRequest request);

  /// Zwalnia model i wątek; po tym nic nie odpowiada.
  void dispose();
}

/// Tworzenie silnika; testy podstawiają [InlineModelEngine] bez dzielenia na kawałki.
abstract final class ModelEngines {
  @visibleForTesting
  static ModelEngine Function()? debugFactory;

  static ModelEngine create() =>
      debugFactory?.call() ?? createPlatformModelEngine();
}

/// Model i rysownik po stronie wątku, który rysuje.
final class ModelWorker {
  ModelWorker({required this.limits, required this.motionTriangles});

  final ModelLimits limits;
  final int motionTriangles;
  ModelScene? _scene;
  ModelUpAxis _up = ModelUpAxis.z;
  final _rasterizer = ModelRasterizer();

  /// Kroki wczytania (postęp 0–1); po ostatnim [summary] jest gotowe.
  Iterable<double> load(Uint8List bytes, ModelFormat format) sync* {
    final reading = ModelReading(bytes, format, limits);
    yield* reading.steps().map((p) => p * 0.8);
    final result = reading.result!;
    final preparation = ScenePreparation(
      result.mesh,
      motionTriangles: motionTriangles,
      edges: result.edges,
    );
    yield* preparation.steps().map((p) => 0.8 + p * 0.2);
    final scene = preparation.scene!;
    _scene = scene;
    _up = result.upAxis;
    summary = ModelSummary(
      triangles: result.mesh.triangleCount,
      bounds: scene.bounds,
      upAxis: result.upAxis,
      unit: result.unit,
      skipped: result.skipped,
      truncated: result.truncated,
      simplified: scene.motionMesh != null,
      faces: result.faces,
      skippedFaces: result.skippedFaces,
      interrupted: result.interrupted,
      limited: result.limited,
    );
  }

  ModelSummary? summary;

  /// Obraz; tablica ważna do następnego wywołania.
  ModelFrame render(ModelFrameRequest request) {
    final scene = _scene!;
    final watch = Stopwatch()..start();
    final simplified = request.motion && scene.motionMesh != null;
    final mesh = simplified ? scene.motionMesh! : scene.mesh;
    final b = scene.bounds;
    final camera = request.camera;
    final ratio = request.pixelRatio;
    // Obraz nieruchomy wygładzony, jeśli nie jest ogromny.
    final supersample =
        !request.motion && request.width * request.height <= 4 << 20 ? 2 : 1;
    final pixels = _rasterizer.render(
      mesh,
      simplified ? scene.motionEdges : scene.edges,
      RasterView(
        rotation: camera.rotation(_up),
        scale: camera.zoom * ratio,
        centerX: request.width / 2 + camera.panX * ratio,
        centerY: request.height / 2 + camera.panY * ratio,
        pivotX: (b[0] + b[3]) / 2,
        pivotY: (b[1] + b[4]) / 2,
        pivotZ: (b[2] + b[5]) / 2,
        width: request.width,
        height: request.height,
        supersample: supersample,
        lineWidth: ratio < 1 ? 1 : ratio,
      ),
      request.style,
      normals: simplified ? scene.motionNormals : scene.normals,
      cull: simplified ? 0 : scene.cull,
    );
    return ModelFrame(
      pixels,
      request.width,
      request.height,
      watch.elapsedMicroseconds,
    );
  }

  void dispose() => _scene = null;
}

/// Silnik w wątku interfejsu (web i testy). [sliced]: czytanie kawałkami po kilka
/// milisekund z oddaniem klatki między nimi.
final class InlineModelEngine implements ModelEngine {
  InlineModelEngine({
    this.sliced = kIsWeb,
    ModelLimits limits = modelLimits,
    int motionTriangles = motionTriangleLimit,
  }) : _worker = ModelWorker(limits: limits, motionTriangles: motionTriangles);

  final bool sliced;
  final ModelWorker _worker;
  bool _disposed = false;

  @override
  Future<ModelSummary> load(Uint8List bytes, ModelFormat format) async {
    final watch = Stopwatch()..start();
    for (final _ in _worker.load(bytes, format)) {
      if (sliced && watch.elapsedMilliseconds > 12) {
        await Future<void>.delayed(Duration.zero);
        if (_disposed) throw StateError('zamknięty');
        watch.reset();
      }
    }
    return _worker.summary!;
  }

  @override
  Future<ModelFrame> render(ModelFrameRequest request) async {
    if (_disposed) throw StateError('zamknięty');
    final frame = _worker.render(request);
    // Kopia: bufor rysownika wraca do użytku przy następnej klatce.
    return ModelFrame(
      Uint8List.fromList(frame.pixels),
      frame.width,
      frame.height,
      frame.micros,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _worker.dispose();
  }
}
