import 'dart:math' as math;
import 'dart:typed_data';

/// MD5 (RFC 1321) w czystym Darcie. Służy wyłącznie do sum, których wymaga budowa pliku:
/// identyfikatora rozszerzonego XMP w JPEG i skrótu IPTC Photoshopa. Nie do bezpieczeństwa.
Uint8List md5(List<int> data) {
  final length = data.length;
  final padded = ((length + 8) ~/ 64 + 1) * 64;
  final message = Uint8List(padded)
    ..setRange(0, length, data)
    ..[length] = 0x80;
  final bits = length * 8;
  final view = ByteData.sublistView(message);
  view
    ..setUint32(padded - 8, bits & 0xFFFFFFFF, Endian.little)
    ..setUint32(padded - 4, (bits ~/ 0x100000000) & 0xFFFFFFFF, Endian.little);

  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;
  final m = Uint32List(16);
  for (var chunk = 0; chunk < padded; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      m[i] = view.getUint32(chunk + i * 4, Endian.little);
    }
    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;
    for (var i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      f = (f + a + _k[i] + m[g]) & 0xFFFFFFFF;
      a = d;
      d = c;
      c = b;
      b = (b + _rotl(f, _s[i])) & 0xFFFFFFFF;
    }
    a0 = (a0 + a) & 0xFFFFFFFF;
    b0 = (b0 + b) & 0xFFFFFFFF;
    c0 = (c0 + c) & 0xFFFFFFFF;
    d0 = (d0 + d) & 0xFFFFFFFF;
  }
  final out = ByteData(16)
    ..setUint32(0, a0, Endian.little)
    ..setUint32(4, b0, Endian.little)
    ..setUint32(8, c0, Endian.little)
    ..setUint32(12, d0, Endian.little);
  return out.buffer.asUint8List();
}

/// Skrót jako 32 wielkie cyfry szesnastkowe (tak zapisuje go rozszerzony XMP).
String md5Hex(List<int> data) =>
    [for (final b in md5(data)) b.toRadixString(16).padLeft(2, '0')]
        .join()
        .toUpperCase();

int _rotl(int x, int c) =>
    ((x << c) | ((x & 0xFFFFFFFF) >> (32 - c))) & 0xFFFFFFFF;

const _s = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, //
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, //
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, //
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, //
];

/// Stałe z części ułamkowej sinusa (RFC 1321, 3.4).
final _k = [
  for (var i = 0; i < 64; i++)
    (math.sin(i + 1).abs() * 4294967296).floor() & 0xFFFFFFFF,
];
