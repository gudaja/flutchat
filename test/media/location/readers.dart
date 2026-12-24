// Niezależny od kodu aplikacji odczyt tego, co testy sprawdzają w wyniku: znaczniki IFD0
// w każdym bloku EXIF pliku, segmenty JPEG, fragmenty PNG i pudełka MP4.
import 'dart:convert';
import 'dart:typed_data';

/// Wszystkie nagłówki TIFF (`MM\0*` albo `II*\0` z IFD0 wewnątrz pliku) w pliku: EXIF
/// z przedrostkiem `Exif\0\0` i bez niego (HEIF, PNG, MPF).
List<int> tiffHeaders(Uint8List data) {
  final out = <int>[];
  final view = ByteData.sublistView(data);
  for (var i = 0; i + 8 <= data.length; i++) {
    final big =
        data[i] == 0x4D &&
        data[i + 1] == 0x4D &&
        data[i + 2] == 0 &&
        data[i + 3] == 42;
    final little =
        data[i] == 0x49 &&
        data[i + 1] == 0x49 &&
        data[i + 2] == 42 &&
        data[i + 3] == 0;
    if (!big && !little) continue;
    final ifd = view.getUint32(i + 4, big ? Endian.big : Endian.little);
    if (ifd >= 8 && i + ifd + 2 <= data.length) out.add(i);
  }
  return out;
}

/// Wszystkie miejsca bloków `Exif\0\0` (początek TIFF) w pliku.
List<int> exifBlocks(Uint8List data) {
  final out = <int>[];
  final marker = latin1.encode('Exif\x00\x00');
  for (var i = 0; i + marker.length + 8 <= data.length; i++) {
    var ok = true;
    for (var j = 0; j < marker.length; j++) {
      if (data[i + j] != marker[j]) {
        ok = false;
        break;
      }
    }
    final t = i + marker.length;
    final tiff =
        (data[t] == 0x4D && data[t + 1] == 0x4D && data[t + 3] == 42) ||
        (data[t] == 0x49 && data[t + 1] == 0x49 && data[t + 2] == 42);
    if (ok && tiff) out.add(t);
  }
  return out;
}

/// Znaczniki IFD0 (i podkatalogu EXIF) TIFF zaczynającego się w [base]: znacznik → pierwsza
/// wartość liczbowa albo tekst.
Map<int, Object> tiffTags(Uint8List data, int base) {
  final view = ByteData.sublistView(data, base);
  final little = data[base] == 0x49;
  final e = little ? Endian.little : Endian.big;
  final out = <int, Object>{};
  void read(int ifd, int depth) {
    final count = view.getUint16(ifd, e);
    for (var i = 0; i < count; i++) {
      final at = ifd + 2 + 12 * i;
      final tag = view.getUint16(at, e);
      final type = view.getUint16(at + 2, e);
      final n = view.getUint32(at + 4, e);
      if (type == 2) {
        final off = n <= 4 ? at + 8 : view.getUint32(at + 8, e);
        out[tag] = latin1.decode(data.sublist(base + off, base + off + n - 1));
      } else if (type == 3) {
        out[tag] = view.getUint16(at + 8, e);
      } else {
        out[tag] = view.getUint32(at + 8, e);
      }
      if (tag == 0x8769 && depth == 0) read(view.getUint32(at + 8, e), 1);
    }
  }

  read(view.getUint32(4, e), 0);
  return out;
}

bool containsText(Uint8List data, String text) =>
    _indexOf(data, utf8.encode(text)) >= 0;

int _indexOf(Uint8List data, List<int> p) {
  outer:
  for (var i = 0; i + p.length <= data.length; i++) {
    for (var j = 0; j < p.length; j++) {
      if (data[i + j] != p[j]) continue outer;
    }
    return i;
  }
  return -1;
}

/// Dane od pierwszego znacznika SOS do końca pliku (obraz bez metadanych przed nim).
Uint8List jpegScanData(Uint8List jpeg) {
  var pos = 2;
  while (pos + 4 <= jpeg.length) {
    final marker = jpeg[pos + 1];
    final length = jpeg[pos + 2] << 8 | jpeg[pos + 3];
    if (marker == 0xDA) return jpeg.sublist(pos);
    pos += 2 + length;
  }
  throw StateError('brak SOS');
}

/// Fragmenty PNG: typ i czy suma CRC się zgadza (CRC liczony tu bit po bicie).
List<(String, bool)> pngChunks(Uint8List png) {
  final out = <(String, bool)>[];
  var pos = 8;
  final view = ByteData.sublistView(png);
  while (pos + 12 <= png.length) {
    final length = view.getUint32(pos);
    final type = latin1.decode(png.sublist(pos + 4, pos + 8));
    final crc = view.getUint32(pos + 8 + length);
    out.add((type, _crc(png.sublist(pos + 4, pos + 8 + length)) == crc));
    pos += 12 + length;
  }
  return out;
}

int _crc(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = c & 1 == 1 ? (c >> 1) ^ 0xEDB88320 : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

/// Typy pudełek MP4 na ścieżce (np. `moov/udta`), w kolejności.
List<String> boxTypes(Uint8List data, List<String> path) {
  var start = 0;
  var end = data.length;
  final view = ByteData.sublistView(data);
  for (final step in path) {
    var pos = start;
    var found = false;
    while (pos + 8 <= end) {
      final size = view.getUint32(pos);
      final type = latin1.decode(data.sublist(pos + 4, pos + 8));
      if (type == step) {
        start = pos + 8 + (type == 'meta' && step == 'meta' ? 4 : 0);
        end = pos + size;
        found = true;
        break;
      }
      pos += size;
    }
    if (!found) return const [];
  }
  final out = <String>[];
  var pos = start;
  while (pos + 8 <= end) {
    final size = view.getUint32(pos);
    if (size < 8) break;
    out.add(latin1.decode(data.sublist(pos + 4, pos + 8)));
    pos += size;
  }
  return out;
}
