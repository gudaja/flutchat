import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/md5.dart';
import 'package:flutchat/src/media/location/tiff.dart';
import 'package:flutchat/src/media/location/xmp.dart';

/// Pola IPTC IIM (rekord 2) z miejscem: kod i nazwa miejsca treści, miasto, część miasta,
/// region, kod i nazwa kraju.
const iptcLocationDatasets = {26, 27, 90, 92, 95, 100, 101};

/// Zakresy wartości pól położenia w danych IPTC IIM [data] (`[start, end)`).
List<(int, int)> scanIptc(Uint8List data, {LocationEdits? budget}) {
  final view = ByteView(data);
  final out = <(int, int)>[];
  var pos = 0;
  while (pos + 5 <= data.length) {
    budget?.step();
    if (data[pos] != 0x1C) {
      // Za ostatnim polem bywa dopełnienie zerami.
      for (var i = pos; i < data.length; i++) {
        if (data[i] != 0) throw const MalformedMedia('IPTC: zły znacznik');
      }
      break;
    }
    final record = data[pos + 1];
    final dataset = data[pos + 2];
    var size = view.u16(pos + 3);
    var start = pos + 5;
    if (size & 0x8000 != 0) {
      final count = size & 0x7FFF;
      if (count > 4) throw const MalformedMedia('IPTC: długie pole');
      size = 0;
      for (var i = 0; i < count; i++) {
        size = size * 256 + view.u8(start + i);
      }
      start += count;
    }
    final end = start + size;
    if (end > data.length) throw const MalformedMedia('IPTC: pole poza danymi');
    if (record == 2 &&
        iptcLocationDatasets.contains(dataset) &&
        data.sublist(start, end).any((b) => b != 0x20)) {
      out.add((start, end));
    }
    pos = end;
  }
  return out;
}

/// Zastępuje spacjami pola położenia w IPTC [data] leżącym w pliku w [where]. Zwraca kopię
/// danych po zmianie albo null, gdy nic nie zmieniono.
Uint8List? removeIptcLocation(
  Uint8List data,
  Extents where,
  LocationEdits edits,
) {
  final ranges = scanIptc(data, budget: edits);
  if (ranges.isEmpty) return null;
  final changed = Uint8List.fromList(data);
  for (final (start, end) in ranges) {
    where.fill(edits, start, end - start, LocationKind.iptc, fill: 0x20);
    changed.fillRange(start, end, 0x20);
  }
  return changed;
}

/// Zasoby Photoshopa (`8BIM`, segment APP13 JPEG, znacznik 34377 TIFF) zaczynające się
/// w pliku w [offset]: IPTC (0x0404), EXIF (0x0422), XMP (0x0424). Skrót IPTC (0x0425)
/// liczony od nowa po zmianie, żeby programy nie uznały IPTC za uszkodzone.
void removePhotoshopLocation(
  RandomBytes src,
  int offset,
  int length,
  LocationEdits edits, {
  required int depth,
}) {
  final block = src.read(offset, length);
  if (block.length != length) throw const MalformedMedia('8BIM poza plikiem');
  final view = ByteView(block);
  var pos = 0;
  int? digestAt;
  Uint8List? changedIptc;
  while (pos + 12 <= block.length) {
    edits.step();
    final signature = view.ascii(pos, 4);
    if (!const {'8BIM', 'PHUT', 'AgHg', 'DCSR', 'MeSa'}.contains(signature)) {
      break;
    }
    final id = view.u16(pos + 4);
    final nameLength = view.u8(pos + 6);
    // Nazwa Pascala dopełniona do parzystej długości razem z bajtem długości.
    var at = pos + 7 + nameLength;
    if ((nameLength + 1).isOdd) at++;
    final size = view.u32(at);
    final dataStart = at + 4;
    final dataEnd = dataStart + size;
    if (dataEnd > block.length) throw const MalformedMedia('8BIM: zasób poza');
    final absolute = offset + dataStart;
    if (signature == '8BIM') {
      switch (id) {
        case 0x0404:
          changedIptc = removeIptcLocation(
            Uint8List.sublistView(block, dataStart, dataEnd),
            Extents.single(absolute, size),
            edits,
          );
        case 0x0422:
          removeTiffLocation(src, absolute, size, edits, depth: depth + 1);
        case 0x0424:
          removeXmpLocation(
            Uint8List.sublistView(block, dataStart, dataEnd),
            Extents.single(absolute, size),
            edits,
          );
        case 0x0425 when size == 16:
          digestAt = absolute;
      }
    }
    pos = dataEnd + (size.isOdd ? 1 : 0);
  }
  final digest = digestAt;
  if (changedIptc != null && digest != null) {
    edits.replace(digest, md5(changedIptc), LocationKind.iptc);
  }
}
