// Silnik w osobnym izolacie (komputery i telefony): wczytanie, klatka, błąd i zamknięcie
// w trakcie czytania.
import 'dart:async';

import 'package:flutchat/src/preview/model/model_camera.dart';
import 'package:flutchat/src/preview/model/model_engine.dart';
import 'package:flutchat/src/preview/model/model_engine_io.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_raster.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/model_samples.dart';

const _style = RasterStyle(
  background: 0xFF000000,
  surface: 0xFF808080,
  edge: 0xFFFFFFFF,
  edges: true,
);

void main() {
  test('wczytanie i klatka w izolacie', () async {
    final engine = IsolateModelEngine();
    addTearDown(engine.dispose);
    final summary = await engine.load(stlBinary(cube(2)), ModelFormat.stl);
    expect(summary.triangles, 12);
    final camera = ModelCamera.preset(ModelViewPreset.iso)
        .fitted(summary.bounds, summary.upAxis, 64, 48);
    final frame = await engine.render(
      ModelFrameRequest(
        camera: camera,
        width: 64,
        height: 48,
        pixelRatio: 1,
        motion: false,
        style: _style,
      ),
    );
    expect(frame.pixels.length, 64 * 48 * 4);
  });

  test('uszkodzony plik: wyjątek czytania, wątek dalej odpowiada', () async {
    final engine = IsolateModelEngine();
    addTearDown(engine.dispose);
    await expectLater(
      engine.load(stlBinary(cube(1)).sublist(0, 40), ModelFormat.stl),
      throwsA(isA<ModelReadException>()),
    );
  });

  test('zamknięcie w trakcie czytania nie zostawia błędów', () async {
    final errors = <Object>[];
    await runZonedGuarded(() async {
      final engine = IsolateModelEngine();
      final load = engine.load(stlBinary(terrain(400000)), ModelFormat.stl);
      unawaited(load.then((_) {}, onError: errors.add));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      engine.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }, (error, stack) => errors.add(error));
    expect(errors, isEmpty);
    // Nowy silnik działa jak zwykle.
    final engine = IsolateModelEngine();
    addTearDown(engine.dispose);
    expect(
      (await engine.load(stlBinary(cube(1)), ModelFormat.stl)).triangles,
      12,
    );
  });
}
