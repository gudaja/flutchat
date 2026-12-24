import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/guard.dart';
import 'package:flutchat/src/media/location/iptc.dart';
import 'package:flutchat/src/media/location/jpeg.dart';
import 'package:flutchat/src/media/location/xmp.dart';

const _gpsPointer = 0x8825;
const _exifPointer = 0x8769;
const _interopPointer = 0xA005;
const _thumbnailOffset = 0x0201;
const _thumbnailLength = 0x0202;
const _xmpTag = 700;
const _iptcTag = 33723;
const _photoshopTag = 34377;

/// Najwięcej katalogów IFD w jednym pliku TIFF (łańcuch i podkatalogi razem).
const _maxIfds = 64;

/// Rozmiar jednej wartości typu TIFF; 0 dla nieznanego typu.
int _typeSize(int type) => switch (type) {
  1 || 2 || 6 || 7 => 1,
  3 || 8 => 2,
  4 || 9 || 11 || 13 => 4,
  5 || 10 || 12 => 8,
  _ => 0,
};

/// Usuwa położenie ze struktury TIFF (EXIF) zaczynającej się w pliku w [base] i mającej
/// [size] bajtów: wskaźnik katalogu GPS znika z katalogu IFD (kolejne wpisy przesuwają się
/// o jeden, liczba wpisów maleje), a sam katalog GPS i jego wartości są zerowane. Reszta,
/// także orientacja i profil kolorów, zostaje bajt w bajt. Miniatura JPEG z IFD1 jest
/// przetwarzana jak osobny obraz; XMP, IPTC i zasoby Photoshopa w znacznikach TIFF też.
///
/// Rzuca [MalformedMedia], gdy nagłówek albo IFD0 jest uszkodzony.
void removeTiffLocation(
  RandomBytes src,
  int base,
  int size,
  LocationEdits edits, {
  required int depth,
}) {
  if (depth > 4) throw const MalformedMedia('TIFF: za głęboko');
  if (size < 8 || base < 0 || base + size > src.length) {
    throw const MalformedMedia('TIFF poza plikiem');
  }
  final tiff = _Tiff(src, base, size, edits);
  final header = tiff.read(0, 8);
  final bom = header.ascii(0, 2);
  if (bom != 'II' && bom != 'MM') throw const MalformedMedia('TIFF: kolejność');
  tiff.little = bom == 'II';
  final magic = header.u16(2, little: tiff.little);
  if (magic != 42) {
    // BigTIFF (43) i odmiany surowych plików (ORF, RW2) bez obsługi.
    throw const MalformedMedia('TIFF: nieznany wariant');
  }
  final first = header.u32(4, little: tiff.little);
  final queue = <(int, bool)>[(first, true)];
  final visited = <int>{};
  var chainIndex = 0;
  while (queue.isNotEmpty) {
    final (offset, inChain) = queue.removeAt(0);
    if (offset == 0) continue;
    if (!visited.add(offset)) continue;
    if (visited.length > _maxIfds) {
      throw const MalformedMedia('TIFF: za dużo IFD');
    }
    final isFirst = chainIndex == 0 && inChain;
    final _Ifd ifd;
    try {
      ifd = tiff.ifd(offset);
    } on MalformedMedia {
      // Uszkodzony IFD0 to uszkodzony plik; dalsze katalogi pomijamy.
      if (isFirst) rethrow;
      continue;
    }
    if (inChain) chainIndex++;
    int? thumbOffset;
    int? thumbLength;
    for (final entry in ifd.entries) {
      edits.step();
      switch (entry.tag) {
        case _exifPointer || _interopPointer:
          queue.add((entry.firstValue, false));
        case _thumbnailOffset:
          thumbOffset = entry.firstValue;
        case _thumbnailLength:
          thumbLength = entry.firstValue;
        case _xmpTag || _iptcTag || _photoshopTag:
          _metadataTag(tiff, entry, edits, depth);
      }
    }
    final gps = ifd.entries.where((e) => e.tag == _gpsPointer).firstOrNull;
    if (gps != null) {
      final index = ifd.entries.indexOf(gps);
      if (_withoutPlace(tiff, gps.firstValue)) {
        final at = base + ifd.offset + 2 + 12 * index;
        edits.benign.add((at, at + 12));
      } else {
        _zeroGpsIfd(tiff, gps.firstValue);
        _dropEntry(tiff, ifd, index);
      }
    }
    if (thumbOffset != null && thumbLength != null && thumbLength > 0) {
      final start = base + thumbOffset;
      if (thumbOffset + thumbLength <= size &&
          !edits.images.containsKey(start)) {
        guardBlock(
          edits,
          'miniatura EXIF',
          () => src.read(start, thumbLength!),
          () => removeJpegLocation(
            src,
            start,
            start + thumbLength!,
            edits,
            depth: depth + 1,
          ),
        );
      }
    }
    if (inChain) queue.add((ifd.next, true));
  }
}

void _metadataTag(_Tiff tiff, _Entry entry, LocationEdits edits, int depth) {
  final typeSize = _typeSize(entry.type);
  if (typeSize == 0) return;
  final length = entry.count * typeSize;
  if (length <= 4 || length > maxMetadataBlock) return;
  final offset = entry.value;
  if (offset + length > tiff.size) return;
  final absolute = tiff.base + offset;
  Uint8List data() => tiff.src.read(absolute, length);
  switch (entry.tag) {
    case _xmpTag:
      guardBlock(
        edits,
        'XMP w TIFF',
        data,
        () =>
            removeXmpLocation(data(), Extents.single(absolute, length), edits),
      );
    case _iptcTag:
      guardBlock(
        edits,
        'IPTC w TIFF',
        data,
        () =>
            removeIptcLocation(data(), Extents.single(absolute, length), edits),
      );
    case _photoshopTag:
      guardBlock(
        edits,
        'Photoshop w TIFF',
        data,
        () => removePhotoshopLocation(
          tiff.src,
          absolute,
          length,
          edits,
          depth: depth,
        ),
      );
  }
}

/// Znaczniki katalogu GPS, które mówią, gdzie zrobiono zdjęcie: szerokość, długość i wysokość,
/// cel (`GPSDest…`) i opis obszaru. Sama wersja, data, stan odbiornika czy układ odniesienia
/// tego nie mówią: aparat bez sygnału albo z wyłączonym położeniem zapisuje taki katalog.
const _placeTags = {
  1, 2, 3, 4, 5, 6, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, //
  0x19, 0x1A, 0x1C,
};

/// Czy katalog GPS daje się przeczytać i nie ma w nim miejsca: wtedy plik zostaje bez zmian.
bool _withoutPlace(_Tiff tiff, int offset) {
  final _Ifd ifd;
  try {
    ifd = tiff.ifd(offset);
  } on MalformedMedia {
    return false;
  }
  return !ifd.entries.any((e) => _placeTags.contains(e.tag));
}

/// Zeruje katalog GPS i wartości jego wpisów (to, co wykracza poza TIFF, pomija).
void _zeroGpsIfd(_Tiff tiff, int offset) {
  final _Ifd ifd;
  try {
    ifd = tiff.ifd(offset);
  } on MalformedMedia {
    return;
  }
  for (final entry in ifd.entries) {
    tiff.edits.step();
    final typeSize = _typeSize(entry.type);
    final length = entry.count * typeSize;
    if (typeSize == 0 || length <= 4) continue;
    final value = entry.value;
    if (value + length <= tiff.size) {
      tiff.edits.fill(tiff.base + value, length, LocationKind.exifGps);
    }
  }
  tiff.edits.fill(
    tiff.base + offset,
    2 + 12 * ifd.entries.length + 4,
    LocationKind.exifGps,
  );
}

/// Usuwa wpis [index] z katalogu: przesuwa kolejne wpisy, zmniejsza licznik, zapisuje
/// wskaźnik następnego IFD za ostatnim wpisem i zeruje zwolnione 12 bajtów.
void _dropEntry(_Tiff tiff, _Ifd ifd, int index) {
  final count = ifd.entries.length;
  final raw = tiff.read(ifd.offset, 2 + 12 * count + 4).bytes;
  final out = Uint8List(raw.length);
  final view = ByteData.sublistView(out);
  final endian = tiff.little ? Endian.little : Endian.big;
  view.setUint16(0, count - 1, endian);
  var at = 2;
  for (var i = 0; i < count; i++) {
    if (i == index) continue;
    out.setRange(at, at + 12, raw, 2 + 12 * i);
    at += 12;
  }
  out.setRange(at, at + 4, raw, 2 + 12 * count);
  // Ostatnie 12 bajtów zostają zerami.
  tiff.edits.replace(tiff.base + ifd.offset, out, LocationKind.exifGps);
}

final class _Tiff {
  _Tiff(this.src, this.base, this.size, this.edits);

  final RandomBytes src;
  final int base;
  final int size;
  final LocationEdits edits;
  bool little = false;

  ByteView read(int offset, int count) {
    if (offset < 0 || count < 0 || offset + count > size) {
      throw const MalformedMedia('TIFF: odczyt poza danymi');
    }
    final data = src.read(base + offset, count);
    if (data.length != count) throw const MalformedMedia('TIFF poza plikiem');
    return ByteView(data);
  }

  _Ifd ifd(int offset) {
    final count = read(offset, 2).u16(0, little: little);
    edits.step(count);
    final data = read(offset + 2, 12 * count + 4);
    final entries = [
      for (var i = 0; i < count; i++)
        _Entry(
          data.u16(12 * i, little: little),
          data.u16(12 * i + 2, little: little),
          data.u32(12 * i + 4, little: little),
          data.u32(12 * i + 8, little: little),
          data.u16(12 * i + 8, little: little),
        ),
    ];
    return _Ifd(offset, entries, data.u32(12 * count, little: little));
  }
}

final class _Ifd {
  _Ifd(this.offset, this.entries, this.next);

  final int offset;
  final List<_Entry> entries;
  final int next;
}

final class _Entry {
  _Entry(this.tag, this.type, this.count, this.value, this._short);

  final int tag;
  final int type;
  final int count;

  /// Pole wartości jako liczba 32-bitowa (przesunięcie albo wartość LONG).
  final int value;
  final int _short;

  /// Pierwsza wartość liczbowa (SHORT albo LONG).
  int get firstValue => type == 3 ? _short : value;
}
