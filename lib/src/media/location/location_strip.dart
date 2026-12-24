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
  final check = _MemoryCheck(data, name, mimeType);
  return check.result ??
      check.finish(containsLocationMarker(check.scanned, ignore: check.ignore));
}

/// To samo co [stripLocationInMemory], ale cały plik przeszukuje kawałkami po [chunk] bajtów
/// i między nimi oddaje pętlę zdarzeń. W przeglądarce nie ma osobnego wątku, a szukanie śladów
/// w filmie 500 MB trwa kilka sekund: okno nie może w tym czasie stać.
Future<MemoryStripResult> stripLocationInMemoryAsync(
  Uint8List data, {
  String name = '',
  String? mimeType,
  int chunk = 1024 * 1024,
}) async {
  final check = _MemoryCheck(data, name, mimeType);
  if (check.result case final result?) return result;
  final scanned = check.scanned;
  final scanner = LocationScanner(ignore: check.ignore);
  for (var at = 0; at < scanned.length && !scanner.found; at += chunk) {
    await Future<void>.delayed(Duration.zero);
    final end = at + chunk < scanned.length ? at + chunk : scanned.length;
    scanner.add(Uint8List.sublistView(scanned, at, end));
  }
  return check.finish(scanner.found);
}

/// Wspólna część obu odmian: plan i decyzja, która zależy już tylko od tego, czy w [scanned]
/// jest ślad położenia.
final class _MemoryCheck {
  factory _MemoryCheck(Uint8List data, String name, String? mimeType) {
    final plan = planLocationRemoval(
      MemoryBytes(data),
      name: name,
      mimeType: mimeType,
    );
    if (!plan.isMedia) {
      return _MemoryCheck._done(
        MemoryStripResult(LocationStripStatus.unchanged, const {}),
      );
    }
    if (plan.problems.isNotEmpty) {
      return _MemoryCheck._done(
        MemoryStripResult(
          LocationStripStatus.failed,
          plan.found,
          null,
          plan.problems.first,
        ),
      );
    }
    // Zmiany niczego nie zmieniają (np. pola już puste): plik idzie bez zmian, o ile nie ma
    // w nim śladu w nieznanym miejscu. Sprawdzane na zmianach, bez porównania całego pliku.
    final changed = plan.patches.any((p) => p.differs(data, 0));
    return _MemoryCheck._(
      plan,
      changed ? applyPatches(data, plan.patches) : null,
      data,
    );
  }

  _MemoryCheck._(this._plan, this._out, this._data) : result = null;

  _MemoryCheck._done(this.result) : _plan = null, _out = null, _data = null;

  final MemoryStripResult? result;
  final LocationPlan? _plan;
  final Uint8List? _out;
  final Uint8List? _data;

  /// Bajty do przeszukania: wynik po zmianach albo, bez zmian, sam plik.
  Uint8List get scanned => _out ?? _data!;

  List<(int, int)> get ignore => _plan!.benign;

  MemoryStripResult finish(bool marker) {
    final plan = _plan!;
    final out = _out;
    if (marker) {
      return MemoryStripResult(
        LocationStripStatus.failed,
        plan.found,
        null,
        out == null
            ? 'ślad położenia w nieznanym miejscu'
            : 'ślad położenia po usunięciu',
      );
    }
    return out == null
        ? MemoryStripResult(LocationStripStatus.unchanged, const {})
        : MemoryStripResult(LocationStripStatus.cleaned, plan.found, out);
  }
}
