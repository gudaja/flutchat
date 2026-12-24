import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_plan.dart';

export 'package:flutchat/src/media/location/location_plan.dart';

/// Wynik usuwania położenia z jednego pliku.
enum LocationStripStatus {
  /// Bez położenia (albo nie zdjęcie i nie film): plik idzie bez zmian, bajt w bajt.
  unchanged,

  /// Położenie usunięte; wysyłamy kopię.
  cleaned,

  /// Położenie wykryto, ale nie dało się go usunąć (uszkodzona albo nieznana budowa).
  failed,
}

/// Wynik dla pliku w pamięci (web, schowek, testy).
final class MemoryStripResult {
  MemoryStripResult(this.status, this.found, [this.bytes, this.reason]);

  final LocationStripStatus status;
  final Set<LocationKind> found;

  /// Plik bez położenia dla [LocationStripStatus.cleaned].
  final Uint8List? bytes;

  /// Powód niepowodzenia (do dziennika; bez treści pliku).
  final String? reason;
}

/// Usuwa położenie z pliku w pamięci; oryginału [data] nie zmienia.
MemoryStripResult stripLocationInMemory(
  Uint8List data, {
  String name = '',
  String? mimeType,
}) {
  final plan = planLocationRemoval(
    MemoryBytes(data),
    name: name,
    mimeType: mimeType,
  );
  if (!plan.isMedia) {
    return MemoryStripResult(LocationStripStatus.unchanged, const {});
  }
  if (plan.problems.isNotEmpty) {
    return MemoryStripResult(
      LocationStripStatus.failed,
      plan.found,
      null,
      plan.problems.first,
    );
  }
  if (plan.patches.isEmpty) {
    return containsLocationMarker(data)
        ? MemoryStripResult(
            LocationStripStatus.failed,
            plan.found,
            null,
            'ślad położenia w nieznanym miejscu',
          )
        : MemoryStripResult(LocationStripStatus.unchanged, const {});
  }
  final out = applyPatches(data, plan.patches);
  if (_same(out, data)) {
    // Zmiany niczego nie zmieniły (np. pola już puste): plik idzie bez zmian.
    return containsLocationMarker(data)
        ? MemoryStripResult(
            LocationStripStatus.failed,
            plan.found,
            null,
            'ślad położenia w nieznanym miejscu',
          )
        : MemoryStripResult(LocationStripStatus.unchanged, const {});
  }
  if (containsLocationMarker(out)) {
    return MemoryStripResult(
      LocationStripStatus.failed,
      plan.found,
      null,
      'ślad położenia po usunięciu',
    );
  }
  return MemoryStripResult(LocationStripStatus.cleaned, plan.found, out);
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
