import 'dart:typed_data';

import 'package:flutchat/src/media/location/bmff.dart';
import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/guard.dart';
import 'package:flutchat/src/media/location/iptc.dart';
import 'package:flutchat/src/media/location/md5.dart';
import 'package:flutchat/src/media/location/tiff.dart';
import 'package:flutchat/src/media/location/xmp.dart';

final _exif = asciiBytes('Exif\x00');
final _xmp = asciiBytes('http://ns.adobe.com/xap/1.0/\x00');
final _extendedXmp = asciiBytes('http://ns.adobe.com/xmp/extension/\x00');
final _photoshop = asciiBytes('Photoshop 3.0\x00');
final _mpf = asciiBytes('MPF\x00');
final _ftyp = asciiBytes('ftyp');

/// Najwięcej obrazów MPF i nieudanych prób rozpoznania danych za obrazem: spreparowany plik
/// nie zmusi parsera do wielokrotnego czytania całości.
const _maxPictures = 64;
const _maxProbes = 32;

/// Cały plik JPEG: pierwszy obraz, obrazy MPF (głębia, mapa wzmocnienia HDR, inne ujęcia)
/// i to, co doklejono za końcem pierwszego obrazu (film „zdjęcia w ruchu” albo kolejne
/// obrazy JPEG).
void removeJpegFileLocation(RandomBytes src, LocationEdits edits) {
  final end = src.length;
  final firstEnd = removeJpegLocation(src, 0, end, edits, depth: 0);
  _trailing(src, firstEnd, end, edits);
}

/// Usuwa położenie z obrazu JPEG zaczynającego się w [start] (nie dalej niż [end]): katalog
/// GPS w EXIF (razem z miniaturą), położenie w XMP, także rozszerzonym, i w IPTC. Obrazy
/// wskazane przez MPF są przetwarzane tak samo. Zwraca miejsce za znacznikiem końca obrazu
/// (albo [end], gdy go nie ma). Dane obrazu tylko przegląda, niczego w nich nie zmienia.
int removeJpegLocation(
  RandomBytes src,
  int start,
  int end,
  LocationEdits edits, {
  required int depth,
}) {
  if (depth > 4) throw const MalformedMedia('JPEG: za głęboko');
  final soi = src.read(start, 2);
  if (soi.length < 2 || soi[0] != 0xFF || soi[1] != 0xD8) {
    throw const MalformedMedia('JPEG: brak początku');
  }
  edits.images[start] = end;
  var pos = start + 2;
  var imageEnd = end;
  int? mainGuidAt;
  final extended = <String, List<_ExtendedChunk>>{};
  final pictures = <int>[];
  try {
    while (true) {
      edits.step();
      if (pos + 2 > end) break;
      final head = ByteView(src.read(pos, 4));
      if (head.length < 2 || head.u8(0) != 0xFF) {
        throw const MalformedMedia('JPEG: oczekiwany znacznik');
      }
      final marker = head.u8(1);
      if (marker == 0xFF) {
        pos++;
        continue;
      }
      if (marker == 0xD9) {
        imageEnd = pos + 2;
        break;
      }
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        pos += 2;
        continue;
      }
      if (marker == 0xD8 || marker == 0x00 || head.length < 4) {
        throw const MalformedMedia('JPEG: zły znacznik');
      }
      final length = head.u16(2);
      if (length < 2) throw const MalformedMedia('JPEG: zła długość');
      final segStart = pos + 4;
      final segEnd = pos + 2 + length;
      if (segEnd > end) {
        throw const MalformedMedia('JPEG: segment poza plikiem');
      }
      final segLength = segEnd - segStart;
      Uint8List segment() => src.read(segStart, segLength);
      switch (marker) {
        case 0xE1:
          final data = segment();
          final view = ByteView(data);
          if (view.matches(0, _exif) && data.length > 6) {
            guardBlock(
              edits,
              'EXIF',
              segment,
              () => removeTiffLocation(
                src,
                segStart + 6,
                segLength - 6,
                edits,
                depth: depth,
              ),
            );
          } else if (view.matches(0, _xmp)) {
            final at = _xmp.length;
            guardBlock(edits, 'XMP', segment, () {
              final scan = removeXmpLocation(
                Uint8List.sublistView(data, at),
                Extents.single(segStart + at, segLength - at),
                edits,
              );
              final guid = scan.extendedGuid;
              if (guid != null && guid.$2 - guid.$1 == 32) {
                mainGuidAt = segStart + at + guid.$1;
              }
            });
          } else if (view.matches(0, _extendedXmp)) {
            final at = _extendedXmp.length;
            if (data.length >= at + 40) {
              final guid = view.ascii(at, 32);
              (extended[guid] ??= []).add(
                _ExtendedChunk(
                  segStart + at,
                  view.u32(at + 32),
                  view.u32(at + 36),
                  segStart + at + 40,
                  segLength - at - 40,
                ),
              );
            }
          }
        case 0xE2:
          final data = segment();
          if (ByteView(data).matches(0, _mpf)) {
            guardBlock(
              edits,
              'MPF',
              segment,
              () => pictures.addAll(
                _mpfImages(src, segStart + 4, segLength - 4, edits),
              ),
            );
          }
        case 0xED:
          if (ByteView(segment()).matches(0, _photoshop)) {
            final at = _photoshop.length;
            guardBlock(
              edits,
              'IPTC',
              segment,
              () => removePhotoshopLocation(
                src,
                segStart + at,
                segLength - at,
                edits,
                depth: depth,
              ),
            );
          }
      }
      pos = marker == 0xDA ? _skipScan(src, segEnd, end, edits) : segEnd;
    }
  } on MalformedMedia {
    // Uszkodzony pierwszy obraz: metadane sprzed miejsca błędu i tak przetwarzamy niżej.
    if (depth > 0) rethrow;
    edits.damaged = true;
    imageEnd = end;
  }
  edits.images[start] = imageEnd;
  for (final MapEntry(key: guid, value: chunks) in extended.entries) {
    guardBlock(
      edits,
      'rozszerzony XMP',
      () => Uint8List.fromList([
        for (final chunk in chunks) ...src.read(chunk.data, chunk.length),
      ]),
      () => _extended(src, guid, chunks, mainGuidAt, edits),
    );
  }
  for (final picture in pictures.take(_maxPictures)) {
    if (picture < imageEnd || picture >= end) continue;
    if (edits.images.containsKey(picture)) continue;
    guardBlock(
      edits,
      'obraz MPF',
      () => src.read(picture, 64 * 1024),
      () => removeJpegLocation(src, picture, end, edits, depth: depth + 1),
    );
  }
  return imageEnd;
}

/// Za danymi skanu: położenie następnego znacznika (bajt 0xFF, po którym nie ma 0x00,
/// znacznika RST ani wypełnienia).
int _skipScan(RandomBytes src, int from, int end, LocationEdits edits) {
  const block = 256 * 1024;
  var pos = from;
  while (pos < end - 1) {
    edits.step();
    final want = end - pos < block ? end - pos : block;
    final chunk = src.read(pos, want);
    if (chunk.length < 2) return end;
    final last = chunk.length - 1;
    for (var i = 0; i < last; i++) {
      if (chunk[i] != 0xFF) continue;
      final next = chunk[i + 1];
      if (next == 0x00 || next == 0xFF || (next >= 0xD0 && next <= 0xD7)) {
        continue;
      }
      return pos + i;
    }
    pos += last;
  }
  return end;
}

/// Początki obrazów z indeksu MPF (przesunięcia liczone od nagłówka MPF; zero to pierwszy
/// obraz).
List<int> _mpfImages(RandomBytes src, int base, int size, LocationEdits edits) {
  if (size < 8) throw const MalformedMedia('MPF: za krótki');
  final data = ByteView(src.read(base, size));
  if (data.length != size) throw const MalformedMedia('MPF poza plikiem');
  final bom = data.ascii(0, 2);
  if (bom != 'II' && bom != 'MM') throw const MalformedMedia('MPF: kolejność');
  final little = bom == 'II';
  final ifd = data.u32(4, little: little);
  final count = data.u16(ifd, little: little);
  edits.step(count);
  final out = <int>[];
  for (var i = 0; i < count; i++) {
    final at = ifd + 2 + 12 * i;
    final tag = data.u16(at, little: little);
    if (tag != 0xB002) continue;
    final length = data.u32(at + 4, little: little);
    final offset = data.u32(at + 8, little: little);
    final entries = length ~/ 16;
    edits.step(entries);
    for (var e = 0; e < entries; e++) {
      final entry = offset + 16 * e;
      final imageSize = data.u32(entry + 4, little: little);
      final imageOffset = data.u32(entry + 8, little: little);
      if (imageOffset != 0 && imageSize > 0) out.add(base + imageOffset);
    }
  }
  return out;
}

final class _ExtendedChunk {
  _ExtendedChunk(
    this.guidAt,
    this.fullLength,
    this.offset,
    this.data,
    this.length,
  );

  /// Miejsce identyfikatora (32 znaki) w pliku.
  final int guidAt;
  final int fullLength;
  final int offset;

  /// Miejsce danych tego kawałka w pliku.
  final int data;
  final int length;
}

/// Rozszerzony XMP: kawałki złożone w całość, położenie zastąpione spacjami, a identyfikator
/// (MD5 całości) policzony od nowa i wpisany w każdy kawałek i w `xmpNote:HasExtendedXMP`
/// głównego XMP. Długości się nie zmieniają.
void _extended(
  RandomBytes src,
  String guid,
  List<_ExtendedChunk> chunks,
  int? mainGuidAt,
  LocationEdits edits,
) {
  chunks.sort((a, b) => a.offset.compareTo(b.offset));
  final full = chunks.first.fullLength;
  if (full > maxMetadataBlock) throw const MalformedMedia('XMP: za duży');
  var covered = 0;
  final parts = <(int, int)>[];
  for (final chunk in chunks) {
    if (chunk.offset != covered || chunk.fullLength != full) {
      throw const MalformedMedia('XMP: niepełny rozszerzony');
    }
    parts.add((chunk.data, chunk.length));
    covered += chunk.length;
  }
  if (covered != full) throw const MalformedMedia('XMP: niepełny rozszerzony');
  final where = Extents(parts);
  final data = where.read(src);
  final scan = removeXmpLocation(data, where, edits);
  if (scan.blanks.isEmpty) return;
  final digest = asciiBytes(md5Hex(blankedXmp(data, scan)));
  for (final chunk in chunks) {
    edits.replace(chunk.guidAt, digest, LocationKind.xmp);
  }
  if (mainGuidAt != null &&
      ByteView(src.read(mainGuidAt, 32)).matches(0, asciiBytes(guid))) {
    edits.replace(mainGuidAt, digest, LocationKind.xmp);
  }
}

/// Dane za pierwszym obrazem: film MP4 albo kolejne obrazy JPEG. Każdy znaleziony fragment
/// jest przetwarzany na próbę; to, czego nie da się rozpoznać, zostaje bez zmian (ślady
/// położenia i tak wychwyci sprawdzenie wyniku).
void _trailing(RandomBytes src, int from, int end, LocationEdits edits) {
  const block = 1024 * 1024;
  var probes = 0;
  var pos = from;
  while (pos < end) {
    edits.step();
    final chunk = src.read(pos, end - pos < block ? end - pos : block);
    if (chunk.length < 8) return;
    final view = ByteView(chunk);
    final last = pos + chunk.length >= end;
    // Zakładka 12 bajtów: wzorzec na styku kawałków nie umknie.
    var next = last ? end : pos + chunk.length - 12;
    for (var i = 0; i + 8 <= chunk.length; i++) {
      final at = pos + i;
      final known = edits.images[at];
      if (known != null && known > at) {
        next = known;
        break;
      }
      if (probes >= _maxProbes) return;
      if (chunk[i] == 0xFF &&
          chunk[i + 1] == 0xD8 &&
          chunk[i + 2] == 0xFF &&
          chunk[i + 3] >= 0xC0 &&
          chunk[i + 3] != 0xFF) {
        final probe = edits.fork();
        try {
          final imageEnd = removeJpegLocation(src, at, end, probe, depth: 1);
          edits.merge(probe);
          next = imageEnd > at ? imageEnd : at + 1;
          break;
        } on MalformedMedia {
          probes++;
          continue;
        }
      }
      if (i >= 4 && view.matches(i, _ftyp)) {
        final boxStart = at - 4;
        final size = view.u32(i - 4);
        if (boxStart >= from && size >= 8 && size <= 4096) {
          final probe = edits.fork();
          try {
            final movieEnd = removeBmffLocation(
              src,
              boxStart,
              end,
              probe,
              depth: 1,
            );
            if (movieEnd > boxStart + size) {
              edits.merge(probe);
              next = movieEnd;
              break;
            }
          } on MalformedMedia {
            // Nie film; szukamy dalej.
          }
          probes++;
        }
      }
    }
    pos = next;
  }
}
