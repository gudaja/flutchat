import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';

/// Rodzaj usuniętego położenia (do raportu i testów).
enum LocationKind {
  /// Katalog GPS w EXIF (JPEG, PNG `eXIf`, WebP `EXIF`, HEIF/AVIF, TIFF).
  exifGps,

  /// Właściwości położenia w XMP (`exif:GPS…`, miasto, kraj, `LocationShown`…).
  xmp,

  /// Miasto, region i kraj w IPTC IIM.
  iptc,

  /// `©xyz`, `loci` i klucze `com.apple.quicktime.location.*` w filmie.
  quickTime,

  /// Ścieżka danych z położeniem w filmie (GoPro `gpmd`, `camm`).
  timedMetadata,

  /// Cały fragment z metadanymi, którego nie da się zmienić w miejscu (np. skompresowany XMP
  /// w PNG); zastąpiony nieznaczącym fragmentem tej samej długości.
  wholeBlock,
}

/// Zmiany zebrane przez parsery jednego pliku.
final class LocationEdits {
  LocationEdits({int maxSteps = 2000000}) : _budget = _Budget(maxSteps);

  LocationEdits._fork(this._budget);

  /// Osobne zmiany z tym samym limitem pracy (próba, którą można odrzucić).
  LocationEdits fork() => LocationEdits._fork(_budget);

  /// Dołącza zmiany udanej próby z [fork].
  void merge(LocationEdits other) {
    patches.addAll(other.patches);
    found.addAll(other.found);
    problems.addAll(other.problems);
    images.addAll(other.images);
    benign.addAll(other.benign);
  }

  final patches = <Patch>[];
  final found = <LocationKind>{};

  /// Położenie wykryte, ale nie dało się go usunąć (powód dla dziennika, bez danych pliku).
  final problems = <String>[];

  /// Zakresy pliku `[start, end)` przeczytane i puste (katalog GPS bez współrzędnych, pusta
  /// właściwość XMP): zostają bez zmian, a ślad położenia w nich nie zatrzymuje pliku.
  final benign = <(int, int)>[];

  /// Obrazy w pliku już przetworzone (początek → koniec), żeby ten sam obraz nie był
  /// przetwarzany dwa razy, a przegląd danych za obrazem mógł go przeskoczyć.
  final images = <int, int>{};

  /// Budowa pliku okazała się uszkodzona; zmiany sprzed miejsca błędu zostają.
  bool damaged = false;

  /// Limit pracy parserów (elementy, wpisy, pola, kawałki czytanych danych): zapętlony albo
  /// spreparowany plik nie zajmie procesora bez końca.
  final _Budget _budget;

  void step([int count = 1]) {
    final budget = _budget..used += count;
    if (budget.used > budget.max) {
      throw const MalformedMedia('zbyt wiele elementów');
    }
  }

  void fill(int offset, int length, LocationKind kind, {int fill = 0}) {
    if (length <= 0) return;
    patches.add(Patch.fill(offset, length, fill: fill));
    found.add(kind);
  }

  void replace(int offset, Uint8List bytes, LocationKind kind) {
    if (bytes.isEmpty) return;
    patches.add(Patch(offset, bytes));
    found.add(kind);
  }

  bool get changed => patches.isNotEmpty;
}

final class _Budget {
  _Budget(this.max);

  final int max;
  int used = 0;
}

/// Odwzorowanie ciągłych danych logicznych (np. pozycji HEIF złożonej z kilku zakresów albo
/// rozszerzonego XMP pociętego na segmenty) na miejsca w pliku.
final class Extents {
  Extents(this._parts);

  /// Jeden ciągły zakres pliku.
  Extents.single(int offset, int length) : _parts = [(offset, length)];

  final List<(int offset, int length)> _parts;

  int get length => _parts.fold(0, (sum, p) => sum + p.$2);

  /// Czyta wszystkie zakresy do pamięci (najwyżej [maxMetadataBlock]).
  Uint8List read(RandomBytes src) {
    final total = length;
    if (total > maxMetadataBlock) {
      throw const MalformedMedia('blok metadanych za duży');
    }
    final out = Uint8List(total);
    var at = 0;
    for (final (offset, len) in _parts) {
      final chunk = src.read(offset, len);
      if (chunk.length != len) {
        throw const MalformedMedia('zakres poza plikiem');
      }
      out.setRange(at, at + len, chunk);
      at += len;
    }
    return out;
  }

  /// Zmiana [length] bajtów od logicznego [start], rozbita na zakresy pliku.
  void fill(
    LocationEdits edits,
    int start,
    int length,
    LocationKind kind, {
    int fill = 0,
  }) {
    _map(start, length, (offset, from, count) {
      edits.fill(offset, count, kind, fill: fill);
    });
  }

  /// Pusty zakres danych logicznych (patrz [LocationEdits.benign]).
  void benign(LocationEdits edits, int start, int length) {
    _map(start, length, (offset, from, count) {
      edits.benign.add((offset, offset + count));
    });
  }

  void replace(
    LocationEdits edits,
    int start,
    Uint8List bytes,
    LocationKind kind,
  ) {
    _map(start, bytes.length, (offset, from, count) {
      edits.replace(
        offset,
        Uint8List.sublistView(bytes, from, from + count),
        kind,
      );
    });
  }

  void _map(
    int start,
    int length,
    void Function(int offset, int from, int count) emit,
  ) {
    var logical = 0;
    final end = start + length;
    for (final (offset, len) in _parts) {
      final partEnd = logical + len;
      final from = start > logical ? start : logical;
      final to = end < partEnd ? end : partEnd;
      if (from < to) emit(offset + from - logical, from - start, to - from);
      logical = partEnd;
      if (logical >= end) break;
    }
  }
}
