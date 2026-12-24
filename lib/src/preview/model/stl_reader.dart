import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_text.dart';

/// Czy STL jest binarny: długość zgadza się z liczbą trójkątów z nagłówka (także gdy
/// nagłówek zaczyna się od `solid`, co robi część programów), a bez tego wszystko, co nie
/// zaczyna się od `solid` i nie wygląda na tekst.
bool isBinaryStl(Uint8List b) {
  if (b.length >= 84) {
    final count = ByteData.sublistView(b).getUint32(80, Endian.little);
    if (84 + 50 * count == b.length) return true;
  }
  if (!startsWithWord(b, 'solid')) return true;
  // `solid` na początku, ale zera w treści: binarny z dziwnym nagłówkiem i złą długością.
  final sample = math.min(b.length, 4096);
  for (var i = 0; i < sample; i++) {
    if (b[i] == 0) return true;
  }
  return false;
}

/// STL binarny albo tekstowy. Normalnych z pliku nie używamy (liczymy je sami).
/// Oddaje postęp 0–1.
Iterable<double> readStl(Uint8List bytes, MeshBuilder out) =>
    isBinaryStl(bytes) ? _binary(bytes, out) : _ascii(bytes, out);

Iterable<double> _binary(Uint8List bytes, MeshBuilder out) sync* {
  if (bytes.length < 84) {
    throw const ModelReadException(ModelProblem.corrupted);
  }
  final data = ByteData.sublistView(bytes);
  final declared = data.getUint32(80, Endian.little);
  // Nagłówek może kłamać: trójkątów jest najwyżej tyle, ile mieści się w pliku.
  final room = (bytes.length - 84) ~/ 50;
  var count = math.min(declared, room);
  if (declared == 0 && room > 0 && (bytes.length - 84) % 50 == 0) {
    // Niektóre programy zostawiają zero w nagłówku.
    count = room;
  } else if (count < declared) {
    out.truncated = true;
  }
  out.reserveTriangles(count);
  for (var t = 0; t < count; t++) {
    final o = 84 + t * 50 + 12;
    out.addTriangleXyz(
      data.getFloat32(o, Endian.little),
      data.getFloat32(o + 4, Endian.little),
      data.getFloat32(o + 8, Endian.little),
      data.getFloat32(o + 12, Endian.little),
      data.getFloat32(o + 16, Endian.little),
      data.getFloat32(o + 20, Endian.little),
      data.getFloat32(o + 24, Endian.little),
      data.getFloat32(o + 28, Endian.little),
      data.getFloat32(o + 32, Endian.little),
    );
    if (t % readerStep == readerStep - 1) yield t / count;
  }
}

Iterable<double> _ascii(Uint8List bytes, MeshBuilder out) sync* {
  final s = ByteScanner(bytes);
  final polygon = Float64List(3 * 64);
  var corners = 0;
  var extra = 0;
  var sawEnd = false;
  var done = 0;

  void flush() {
    if (corners >= 3) {
      for (var k = 1; k < corners - 1; k++) {
        out.addTriangleXyz(
          polygon[0],
          polygon[1],
          polygon[2],
          polygon[k * 3],
          polygon[k * 3 + 1],
          polygon[k * 3 + 2],
          polygon[k * 3 + 3],
          polygon[k * 3 + 4],
          polygon[k * 3 + 5],
        );
      }
    } else if (corners > 0) {
      out.skipped++;
    }
    if (extra > 0) out.skipped++;
    corners = 0;
    extra = 0;
  }

  while (s.nextToken()) {
    if (s.tokenIs('vertex')) {
      final x = s.nextTokenInLine() ? s.tokenDouble() : double.nan;
      final y = s.nextTokenInLine() ? s.tokenDouble() : double.nan;
      final z = s.nextTokenInLine() ? s.tokenDouble() : double.nan;
      if (corners < 64) {
        polygon
          ..[corners * 3] = x
          ..[corners * 3 + 1] = y
          ..[corners * 3 + 2] = z;
        corners++;
      } else {
        extra++;
      }
    } else if (s.tokenIs('facet')) {
      flush();
      done++;
      if (done % readerStep == 0) yield s.pos / bytes.length;
    } else if (s.tokenIs('endloop') || s.tokenIs('endfacet')) {
      flush();
    } else if (s.tokenIs('endsolid')) {
      flush();
      sawEnd = true;
      s.skipLine();
    } else if (s.tokenIs('solid')) {
      // Nazwa bryły do końca wiersza.
      s.skipLine();
    }
  }
  flush();
  // Bez `endsolid` plik się urwał (bez trójkątów to po prostu uszkodzony plik).
  if (!sawEnd) out.truncated = true;
}
