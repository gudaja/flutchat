import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/obj_reader.dart';
import 'package:flutchat/src/preview/model/ply_reader.dart';
import 'package:flutchat/src/preview/model/stl_reader.dart';
import 'package:flutchat/src/preview/model/threemf_reader.dart';

enum ModelFormat {
  stl('STL'),
  obj('OBJ'),
  ply('PLY'),
  threeMf('3MF');

  const ModelFormat(this.label);

  /// Nazwa formatu dla użytkownika.
  final String label;
}

/// Format po rozszerzeniu, a bez znanego rozszerzenia po typie z serwera.
ModelFormat? modelFormatFor(String extension, String? mimeType) =>
    switch (extension) {
      'stl' => ModelFormat.stl,
      'obj' => ModelFormat.obj,
      'ply' => ModelFormat.ply,
      '3mf' => ModelFormat.threeMf,
      '' => switch (mimeType) {
        'model/stl' ||
        'model/x.stl-binary' ||
        'model/x.stl-ascii' ||
        'application/sla' ||
        'application/vnd.ms-pki.stl' => ModelFormat.stl,
        'model/obj' => ModelFormat.obj,
        'model/3mf' ||
        'application/vnd.ms-package.3dmanufacturing-3dmodel+xml' =>
          ModelFormat.threeMf,
        _ => null,
      },
      _ => null,
    };

/// Czytanie modelu krokami: [steps] oddaje postęp 0–1 (na web interfejs dostaje między
/// krokami czas na klatkę), a po ostatnim kroku wynik jest w [result].
final class ModelReading {
  ModelReading(this.bytes, this.format, this.limits);

  final Uint8List bytes;
  final ModelFormat format;
  final ModelLimits limits;
  ModelReadResult? result;

  Iterable<double> steps() sync* {
    final out = MeshBuilder(maxTriangles: limits.maxTriangles);
    final info = ThreeMfInfo();
    final Iterable<double> reader = switch (format) {
      ModelFormat.stl => readStl(bytes, out),
      ModelFormat.obj => readObj(bytes, out),
      ModelFormat.ply => readPly(bytes, out),
      ModelFormat.threeMf => read3mf(bytes, out, limits, info),
    };
    try {
      yield* reader;
    } on ModelReadException {
      rethrow;
    } on Object {
      // Błąd czytnika na nieprzewidzianym pliku to też uszkodzony plik, nie awaria.
      throw const ModelReadException(ModelProblem.corrupted);
    }
    if (out.triangleCount == 0) {
      // Same uszkodzone trójkąty (np. przecinki zamiast kropek) to nie pusty plik.
      throw ModelReadException(
        out.truncated || out.skipped > 0
            ? ModelProblem.corrupted
            : ModelProblem.empty,
      );
    }
    result = ModelReadResult(
      mesh: out.build(),
      unit: format == ModelFormat.threeMf ? info.unit : null,
      upAxis: switch (format) {
        ModelFormat.obj || ModelFormat.ply => ModelUpAxis.y,
        ModelFormat.stl || ModelFormat.threeMf => ModelUpAxis.z,
      },
      skipped: out.skipped,
      truncated: out.truncated,
    );
  }
}

/// Cały odczyt naraz (w osobnym wątku albo w testach).
ModelReadResult readModel(
  Uint8List bytes,
  ModelFormat format,
  ModelLimits limits,
) {
  final reading = ModelReading(bytes, format, limits);
  for (final _ in reading.steps()) {}
  return reading.result!;
}
