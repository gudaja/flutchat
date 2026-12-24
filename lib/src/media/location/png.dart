import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/guard.dart';
import 'package:flutchat/src/media/location/inflate.dart';
import 'package:flutchat/src/media/location/iptc.dart';
import 'package:flutchat/src/media/location/scan.dart';
import 'package:flutchat/src/media/location/tiff.dart';
import 'package:flutchat/src/media/location/xmp.dart';

/// Podpis pliku PNG.
const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

/// Typ fragmentu, którym zastępujemy fragment metadanych nie do zmiany w miejscu: pomocniczy
/// (mała pierwsza litera), prywatny (mała druga), zgodny ze standardem (wielka trzecia),
/// bezpieczny do kopiowania (mała czwarta). Dekodery pomijają nieznane fragmenty pomocnicze.
const neutralPngChunk = 'fcRm';

const _xmpKeyword = 'XML:com.adobe.xmp';

/// Usuwa położenie z PNG: katalog GPS w `eXIf` i położenie w XMP (`iTXt`), w miejscu,
/// z nową sumą CRC fragmentu. Skompresowany XMP i surowe profile ImageMagick
/// (`Raw profile type exif/xmp/iptc/APP1`) z położeniem zastępuje cały fragment
/// nieznaczącym fragmentem [neutralPngChunk] tej samej długości. Obraz (`IDAT`) zostaje
/// bajt w bajt.
void removePngLocation(RandomBytes src, LocationEdits edits) {
  final signature = ByteView(src.read(0, 8));
  if (!signature.matches(0, pngSignature)) {
    throw const MalformedMedia('PNG: podpis');
  }
  var pos = 8;
  while (pos + 12 <= src.length) {
    edits.step();
    final head = ByteView(src.read(pos, 8));
    final length = head.u32(0);
    final type = head.ascii(4, 4);
    final dataStart = pos + 8;
    final end = dataStart + length + 4;
    if (length > 0x7FFFFFFF || end > src.length) {
      throw const MalformedMedia('PNG: fragment poza plikiem');
    }
    if (type == 'eXIf' || type == 'iTXt' || type == 'zTXt' || type == 'tEXt') {
      if (length > maxMetadataBlock) {
        throw const MalformedMedia('PNG: fragment metadanych za duży');
      }
      final data = src.read(dataStart, length);
      final chunk = _Chunk(type, pos, data);
      guardBlock(edits, 'PNG $type', () => data, () {
        if (type == 'eXIf') {
          _exif(chunk, edits);
        } else {
          _text(chunk, edits);
        }
      });
    }
    if (type == 'IEND') break;
    pos = end;
  }
}

final class _Chunk {
  _Chunk(this.type, this.start, this.data);

  final String type;
  final int start;
  final Uint8List data;

  int get dataStart => start + 8;
}

void _exif(_Chunk chunk, LocationEdits edits) {
  final sub = edits.fork();
  removeTiffLocation(
    MemoryBytes(chunk.data),
    0,
    chunk.data.length,
    sub,
    depth: 1,
  );
  for (final (start, end) in sub.benign) {
    edits.benign.add((chunk.dataStart + start, chunk.dataStart + end));
  }
  if (!sub.changed) {
    edits.problems.addAll(sub.problems);
    return;
  }
  final changed = applyPatches(chunk.data, sortPatches(sub.patches));
  for (final patch in sub.patches) {
    final bytes = patch.bytes;
    if (bytes == null) {
      edits.fill(
        chunk.dataStart + patch.offset,
        patch.length,
        LocationKind.exifGps,
      );
    } else {
      edits.replace(
        chunk.dataStart + patch.offset,
        bytes,
        LocationKind.exifGps,
      );
    }
  }
  edits
    ..found.addAll(sub.found)
    ..problems.addAll(sub.problems);
  _crc(chunk, changed, edits);
}

/// Nowa suma CRC fragmentu po zmianie danych.
void _crc(_Chunk chunk, Uint8List data, LocationEdits edits) {
  final crc = crc32([...asciiBytes(chunk.type), ...data]);
  final out = Uint8List(4);
  ByteData.sublistView(out).setUint32(0, crc);
  edits.replace(chunk.dataStart + data.length, out, LocationKind.exifGps);
}

void _text(_Chunk chunk, LocationEdits edits) {
  final data = chunk.data;
  final zero = data.indexOf(0);
  if (zero <= 0) return;
  final keyword = latin1.decode(Uint8List.sublistView(data, 0, zero));
  final raw = keyword.startsWith('Raw profile type ');
  if (keyword != _xmpKeyword && !raw) return;
  // Treść i to, czy jest skompresowana, zależą od typu fragmentu.
  late final int textStart;
  var compressed = false;
  switch (chunk.type) {
    case 'tEXt':
      textStart = zero + 1;
    case 'zTXt':
      textStart = zero + 2;
      compressed = true;
    default:
      // iTXt: flaga kompresji, metoda, język\0, przetłumaczone słowo\0, tekst.
      if (zero + 3 > data.length) throw const MalformedMedia('iTXt: krótki');
      compressed = data[zero + 1] != 0;
      var at = zero + 3;
      for (var nul = 0; nul < 2; nul++) {
        final next = data.indexOf(0, at);
        if (next < 0) throw const MalformedMedia('iTXt: brak pól');
        at = next + 1;
      }
      textStart = at;
  }
  final body = Uint8List.sublistView(data, textStart);
  if (!compressed && !raw) {
    final scan = removeXmpLocation(
      body,
      Extents.single(chunk.dataStart + textStart, body.length),
      edits,
    );
    if (scan.blanks.isNotEmpty) {
      _crc(chunk, blankedText(data, textStart, scan), edits);
    }
    return;
  }
  final text = compressed ? inflateZlib(body) : body;
  final hasLocation = raw
      ? _rawProfileHasLocation(keyword, text)
      : _xmpHasLocation(text);
  if (hasLocation) _neutralize(chunk, edits);
}

Uint8List blankedText(Uint8List data, int textStart, XmpScan scan) {
  final out = Uint8List.fromList(data);
  for (final (start, end) in scan.blanks) {
    out.fillRange(textStart + start, textStart + end, 0x20);
  }
  return out;
}

bool _xmpHasLocation(Uint8List xmp) {
  try {
    return scanXmp(xmp).blanks.isNotEmpty;
  } on MalformedMedia {
    return containsLocationMarker(xmp);
  }
}

/// Surowy profil ImageMagick: `\n<nazwa>\n<długość>\n<szesnastkowo…>`.
bool _rawProfileHasLocation(String keyword, Uint8List text) {
  final hex = <int>[];
  var lines = 0;
  var digits = 0;
  int? high;
  for (final c in text) {
    if (lines < 3) {
      if (c == 0x0A) lines++;
      continue;
    }
    final v = switch (c) {
      >= 0x30 && <= 0x39 => c - 0x30,
      >= 0x61 && <= 0x66 => c - 0x57,
      >= 0x41 && <= 0x46 => c - 0x37,
      _ => -1,
    };
    if (v < 0) continue;
    digits++;
    if (high == null) {
      high = v;
    } else {
      hex.add(high * 16 + v);
      high = null;
    }
  }
  if (digits == 0) return containsLocationMarker(text);
  final bytes = Uint8List.fromList(hex);
  if (containsLocationMarker(bytes)) return true;
  final kind = keyword.substring('Raw profile type '.length).toLowerCase();
  try {
    switch (kind) {
      case 'iptc':
        return scanIptc(bytes).isNotEmpty;
      case 'xmp':
        return scanXmp(bytes).blanks.isNotEmpty;
      case 'exif' || 'app1':
        final probe = LocationEdits();
        final at = indexOfBytes(bytes, asciiBytes('Exif\x00'));
        final base = at >= 0 ? at + 6 : 0;
        removeTiffLocation(
          MemoryBytes(bytes),
          base,
          bytes.length - base,
          probe,
          depth: 1,
        );
        return probe.found.isNotEmpty;
    }
  } on MalformedMedia {
    return false;
  }
  return false;
}

/// Zastępuje fragment nieznaczącym fragmentem tej samej długości z zerami.
void _neutralize(_Chunk chunk, LocationEdits edits) {
  final zeros = Uint8List(chunk.data.length);
  edits
    ..replace(
      chunk.start + 4,
      asciiBytes(neutralPngChunk),
      LocationKind.wholeBlock,
    )
    ..fill(chunk.dataStart, chunk.data.length, LocationKind.wholeBlock);
  final crc = crc32([...asciiBytes(neutralPngChunk), ...zeros]);
  final out = Uint8List(4);
  ByteData.sublistView(out).setUint32(0, crc);
  edits.replace(chunk.dataStart + zeros.length, out, LocationKind.wholeBlock);
}

final _crcTable = () {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

/// CRC-32 (PNG, ISO 3309).
int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
