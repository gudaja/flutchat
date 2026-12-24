import 'dart:io';
import 'dart:typed_data';

/// Klatka z `screenshot-raw` mpv (piksele BGR0, [stride] bajtów na wiersz, obraz
/// [width]×[height] bez obrotu) jako PNG: obrócona o [rotate] stopni zgodnie z ruchem
/// wskazówek zegara (metadane obrotu filmu) i zmniejszona tak, żeby zmieściła się w
/// [maxWidth]×[maxHeight]. Po stronie Darta, a nie filtrem mpv: libmpv na Androidzie (i
/// może iOS, macOS) jest zbudowana bez filtrów FFmpeg i z filtrem nie robiła klatek wcale.
/// Null, gdy bajty nie pasują do rozmiaru.
Uint8List? framePng(
  Uint8List bgra, {
  required int width,
  required int height,
  required int stride,
  required int rotate,
  required int maxWidth,
  required int maxHeight,
}) {
  if (width <= 0 ||
      height <= 0 ||
      stride < width * 4 ||
      bgra.length < stride * (height - 1) + width * 4) {
    return null;
  }
  final turned = rotate == 90 || rotate == 270;
  final (shownWidth, shownHeight) = turned ? (height, width) : (width, height);
  var scale = maxWidth / shownWidth;
  if (maxHeight / shownHeight < scale) scale = maxHeight / shownHeight;
  if (scale > 1) scale = 1;
  final outWidth = (shownWidth * scale).round().clamp(1, shownWidth);
  final outHeight = (shownHeight * scale).round().clamp(1, shownHeight);
  // Zmniejszenie (średnia z prostokąta pikseli) jeszcze bez obrotu.
  final (w, h) = turned ? (outHeight, outWidth) : (outWidth, outHeight);
  final small = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    final y0 = y * height ~/ h;
    final y1 = ((y + 1) * height ~/ h).clamp(y0 + 1, height);
    for (var x = 0; x < w; x++) {
      final x0 = x * width ~/ w;
      final x1 = ((x + 1) * width ~/ w).clamp(x0 + 1, width);
      var b = 0, g = 0, r = 0;
      for (var sy = y0; sy < y1; sy++) {
        var i = sy * stride + x0 * 4;
        for (var sx = x0; sx < x1; sx++, i += 4) {
          b += bgra[i];
          g += bgra[i + 1];
          r += bgra[i + 2];
        }
      }
      final n = (y1 - y0) * (x1 - x0);
      final o = (y * w + x) * 3;
      small[o] = r ~/ n;
      small[o + 1] = g ~/ n;
      small[o + 2] = b ~/ n;
    }
  }
  // Wiersze PNG: bajt filtra i piksele RGB po obrocie.
  final line = outWidth * 3 + 1;
  final rows = Uint8List(outHeight * line);
  var o = 0;
  for (var y = 0; y < outHeight; y++) {
    rows[o++] = y == 0 ? 0 : 2;
    for (var x = 0; x < outWidth; x++) {
      final (sx, sy) = switch (rotate) {
        90 => (y, h - 1 - x),
        180 => (w - 1 - x, h - 1 - y),
        270 => (w - 1 - y, x),
        _ => (x, y),
      };
      final i = (sy * w + sx) * 3;
      rows[o++] = small[i];
      rows[o++] = small[i + 1];
      rows[o++] = small[i + 2];
    }
  }
  // Filtr „Up” (różnica z wierszem wyżej): plik o ok. 20% mniejszy niż bez filtra.
  for (var i = rows.length - 1; i >= line; i--) {
    if (i % line != 0) rows[i] -= rows[i - line];
  }
  final png = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = Uint8List(4 + data.length)
      ..setAll(0, type.codeUnits)
      ..setAll(4, data);
    png
      ..add(_uint32(data.length))
      ..add(body)
      ..add(_uint32(_crc32(body)));
  }

  chunk('IHDR', [
    ..._uint32(outWidth),
    ..._uint32(outHeight),
    // 8 bitów na kanał, RGB, bez przeplotu.
    8, 2, 0, 0, 0,
  ]);
  chunk('IDAT', ZLibEncoder().convert(rows));
  chunk('IEND', const []);
  return png.takeBytes();
}

Uint8List _uint32(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value);

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >>> 8);
  }
  return c ^ 0xFFFFFFFF;
}
