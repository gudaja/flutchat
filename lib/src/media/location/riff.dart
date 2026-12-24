import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/guard.dart';
import 'package:flutchat/src/media/location/tiff.dart';
import 'package:flutchat/src/media/location/xmp.dart';

/// Usuwa położenie z WebP: katalog GPS we fragmencie `EXIF` (z przedrostkiem `Exif\0\0`
/// albo bez) i położenie we fragmencie `XMP `. RIFF nie ma sum kontrolnych, a długości się
/// nie zmieniają.
void removeWebpLocation(RandomBytes src, LocationEdits edits) {
  final head = ByteView(src.read(0, 12));
  if (head.length < 12 ||
      head.ascii(0, 4) != 'RIFF' ||
      head.ascii(8, 4) != 'WEBP') {
    throw const MalformedMedia('WebP: nagłówek');
  }
  final riffEnd = 8 + head.u32(4, little: true);
  final end = riffEnd < src.length ? riffEnd : src.length;
  var pos = 12;
  while (pos + 8 <= end) {
    edits.step();
    final chunk = ByteView(src.read(pos, 8));
    final type = chunk.ascii(0, 4);
    final size = chunk.u32(4, little: true);
    final data = pos + 8;
    if (data + size > end) throw const MalformedMedia('WebP: fragment poza');
    switch (type) {
      case 'EXIF':
        guardBlock(edits, 'EXIF w WebP', () => src.read(data, size), () {
          final prefix = ByteView(src.read(data, 6))
              .matches(0, asciiBytes('Exif\x00\x00'));
          final base = prefix ? data + 6 : data;
          removeTiffLocation(src, base, size - (base - data), edits, depth: 0);
        });
      case 'XMP ':
        guardBlock(edits, 'XMP w WebP', () => src.read(data, size), () {
          if (size > maxMetadataBlock) {
            throw const MalformedMedia('XMP za duży');
          }
          removeXmpLocation(
            src.read(data, size),
            Extents.single(data, size),
            edits,
          );
        });
    }
    pos = data + size + (size.isOdd ? 1 : 0);
  }
}
