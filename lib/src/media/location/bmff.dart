import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/guard.dart';
import 'package:flutchat/src/media/location/tiff.dart';
import 'package:flutchat/src/media/location/xmp.dart';

/// Pudełka, którymi zaczyna się plik ISOBMFF albo QuickTime.
const _firstBoxes = {
  'ftyp',
  'styp',
  'moov',
  'mdat',
  'free',
  'skip',
  'wide',
  'pnot',
};

/// Pudełka zawierające inne pudełka, w które schodzimy.
const _containers = {
  'moov',
  'trak',
  'mdia',
  'minf',
  'stbl',
  'udta',
  'moof',
  'traf',
  'edts',
};

/// Pudełka z położeniem: `©xyz` (QuickTime, Android) i `loci` (3GPP).
const _locationBoxes = {'©xyz', 'loci'};

/// Formaty próbek ścieżek danych, które niosą położenie (GoPro GPMF, Google CAMM).
const _locationTracks = {'gpmd', 'camm'};

final _xmpUuid = Uint8List.fromList([
  0xBE, 0x7A, 0xCF, 0xCB, 0x97, 0xA9, 0x42, 0xE8, //
  0x9C, 0x71, 0x99, 0x94, 0x91, 0xE3, 0xAF, 0xAC, //
]);

/// Głębokość zagnieżdżenia pudełek.
const _maxDepth = 24;

/// Pudełko: nazwa, początek, początek treści i koniec.
final class _Box {
  _Box(this.type, this.start, this.payload, this.end);

  final String type;
  final int start;
  final int payload;
  final int end;

  int get payloadLength => end - payload;
}

/// Nagłówek pudełka w [pos] (nie dalej niż [end]); null, gdy jest niepoprawny.
_Box? _readBox(RandomBytes src, int pos, int end) {
  if (pos + 8 > end) return null;
  final head = ByteView(src.read(pos, 16));
  if (head.length < 8) return null;
  var size = head.u32(0);
  final type = head.ascii(4, 4);
  var header = 8;
  if (size == 1) {
    if (head.length < 16) return null;
    try {
      size = head.u64(8);
    } on MalformedMedia {
      return null;
    }
    header = 16;
  } else if (size == 0) {
    size = end - pos;
  }
  if (size < header || pos + size > end) return null;
  return _Box(type, pos, pos + header, pos + size);
}

/// Czy plik w [src] wygląda na ISOBMFF albo QuickTime (MP4, MOV, 3GP, HEIC, AVIF).
bool looksLikeBmff(RandomBytes src) {
  final box = _readBox(src, 0, src.length);
  return box != null && _firstBoxes.contains(box.type);
}

/// Usuwa położenie z pliku ISOBMFF albo QuickTime zaczynającego się w [start]. Wszystko
/// w miejscu, bez zmiany długości, więc przesunięcia `stco`/`co64` i `iloc` zostają ważne:
/// - `©xyz` i `loci` zamieniają się w `free` z wyzerowaną treścią;
/// - klucze `com.apple.quicktime.location.*` (i inne z „location” albo „gps” w nazwie):
///   ich wartości w `ilst` jak wyżej, a nazwy kluczy zamazane;
/// - XMP w `uuid` i `XMP_`;
/// - HEIF i AVIF: pozycje `Exif` (katalog GPS) i XMP (`mime`, `application/rdf+xml`);
/// - ścieżki danych z położeniem (`gpmd`, `camm`, `mebx` z kluczem położenia): wyzerowane
///   próbki.
///
/// Zwraca koniec ostatniego poprawnego pudełka najwyższego poziomu. Rzuca [MalformedMedia],
/// gdy już pierwsze pudełko nie pasuje.
int removeBmffLocation(
  RandomBytes src,
  int start,
  int end,
  LocationEdits edits, {
  required int depth,
}) {
  final first = _readBox(src, start, end);
  if (first == null || !_firstBoxes.contains(first.type)) {
    throw const MalformedMedia('ISOBMFF: nieznany początek');
  }
  final walker = _Walker(src, edits, depth, start);
  var pos = start;
  while (pos + 8 <= end) {
    edits.step();
    final box = _readBox(src, pos, end);
    if (box == null) {
      // Za ostatnim pudełkiem mogą być zera albo dane innego formatu (np. stopka Samsunga).
      if (src.read(pos, 64).any((b) => b != 0)) edits.damaged = true;
      break;
    }
    walker.box(box, 0, null);
    pos = box.end;
  }
  // W filmie pofragmentowanym próbki są opisane w `moof`, nie w tabelach `moov`, więc
  // zerowanie ich nie obejmuje: ścieżka z położeniem zostałaby po cichu.
  if (walker.fragmented && walker.locationTrack) {
    edits.problems.add('ścieżka położenia w pofragmentowanym filmie');
  }
  return pos;
}

final class _Track {
  String? handler;
  String? format;
  bool locationKeys = false;
  _Box? stsz;
  _Box? stsc;
  _Box? stco;
}

final class _Walker {
  _Walker(this.src, this.edits, this.depth, this.origin);

  final RandomBytes src;
  final LocationEdits edits;
  final int depth;

  /// Początek filmu w pliku: przesunięcia `stco`/`co64` i `iloc` liczy się od niego (film
  /// doklejony do zdjęcia w ruchu zaczyna się za obrazem JPEG).
  final int origin;

  /// Film ma fragmenty (`moof`, `mvex`).
  bool fragmented = false;

  /// Film ma ścieżkę danych z położeniem.
  bool locationTrack = false;

  Uint8List _payload(_Box box) {
    if (box.payloadLength > maxMetadataBlock) {
      throw const MalformedMedia('ISOBMFF: pudełko za duże');
    }
    final data = src.read(box.payload, box.payloadLength);
    if (data.length != box.payloadLength) {
      throw const MalformedMedia('ISOBMFF: pudełko poza plikiem');
    }
    return data;
  }

  void box(_Box box, int level, _Track? track) {
    edits.step();
    if (level > _maxDepth) throw const MalformedMedia('ISOBMFF: za głęboko');
    final type = box.type;
    if (type == 'moof' || type == 'mvex') fragmented = true;
    if (_locationBoxes.contains(type)) {
      _neutralize(box);
      return;
    }
    switch (type) {
      case 'trak':
        final own = _Track();
        _children(box.payload, box.end, level, own);
        _finishTrack(own);
      case _ when _containers.contains(type):
        _children(box.payload, box.end, level, track);
      case 'meta':
        _meta(box, level);
      case 'uuid':
        if (box.payloadLength > 16 &&
            ByteView(src.read(box.payload, 16)).matches(0, _xmpUuid)) {
          _xmp(box.payload + 16, box.end - box.payload - 16);
        }
      case 'XMP_':
        _xmp(box.payload, box.payloadLength);
      case 'hdlr' when track != null && box.payloadLength >= 12:
        track.handler = ByteView(src.read(box.payload + 8, 4)).ascii(0, 4);
      case 'stsd' when track != null:
        _stsd(box, track);
      case 'stsz' || 'stz2' when track != null:
        track.stsz = box;
      case 'stsc' when track != null:
        track.stsc = box;
      case 'stco' || 'co64' when track != null:
        track.stco = box;
    }
  }

  void _children(int from, int end, int level, _Track? track) {
    var pos = from;
    while (pos + 8 <= end) {
      final child = _readBox(src, pos, end);
      if (child == null) {
        // Terminator QuickTime (cztery zera) albo uszkodzenie.
        if (src.read(pos, end - pos < 64 ? end - pos : 64).any((b) => b != 0)) {
          edits.damaged = true;
        }
        return;
      }
      box(child, level + 1, track);
      pos = child.end;
    }
  }

  /// Zamienia pudełko w `free` z wyzerowaną treścią.
  void _neutralize(_Box box) {
    edits
      ..replace(box.start + 4, asciiBytes('free'), LocationKind.quickTime)
      ..fill(box.payload, box.payloadLength, LocationKind.quickTime);
  }

  void _xmp(int offset, int length) {
    if (length <= 0) return;
    Uint8List data() => src.read(offset, length);
    guardBlock(edits, 'XMP w filmie', data, () {
      if (length > maxMetadataBlock) {
        throw const MalformedMedia('XMP za duży');
      }
      removeXmpLocation(data(), Extents.single(offset, length), edits);
    });
  }

  /// `meta`: pełne pudełko ISO (wersja i flagi przed treścią) albo QuickTime (bez nich).
  void _meta(_Box box, int level) {
    final peek = ByteView(src.read(box.payload, 12));
    var from = box.payload + 4;
    if (peek.length >= 8 && peek.ascii(4, 4) == 'hdlr') from = box.payload;
    final children = <_Box>[];
    var pos = from;
    while (pos + 8 <= box.end) {
      edits.step();
      final child = _readBox(src, pos, box.end);
      if (child == null) break;
      children.add(child);
      pos = child.end;
    }
    final byType = <String, _Box>{
      for (final child in children.reversed) child.type: child,
    };
    final keys = byType['keys'];
    final ilst = byType['ilst'];
    if (keys != null || ilst != null) {
      guardBlock(
        edits,
        'metadane QuickTime',
        () => keys == null ? Uint8List(0) : src.read(keys.payload, 64 * 1024),
        () {
          final locationKeys = keys == null ? const <int>{} : _keys(keys);
          if (ilst != null) _ilst(ilst, locationKeys);
        },
      );
    }
    final iinf = byType['iinf'];
    final iloc = byType['iloc'];
    if (iinf != null && iloc != null) {
      guardBlock(
        edits,
        'HEIF',
        () => Uint8List(0),
        () => _items(iinf, iloc, byType['idat']),
      );
    }
    for (final child in children) {
      if (const {'XMP_', 'uuid'}.contains(child.type) ||
          _locationBoxes.contains(child.type)) {
        this.box(child, level + 1, null);
      }
    }
  }

  /// Klucze QuickTime z położeniem: nazwy zamazane, zwraca ich numery (od 1).
  Set<int> _keys(_Box keys) {
    final data = ByteView(_payload(keys));
    final count = data.u32(4);
    edits.step(count);
    final out = <int>{};
    var pos = 8;
    for (var index = 1; index <= count; index++) {
      if (pos + 8 > data.length) break;
      final size = data.u32(pos);
      if (size < 8 || pos + size > data.length) {
        throw const MalformedMedia('keys: zły wpis');
      }
      final name = data.ascii(pos + 8, size - 8);
      if (_isLocationKey(name)) {
        out.add(index);
        edits.fill(
          keys.payload + pos + 8,
          size - 8,
          LocationKind.quickTime,
          fill: 0x78,
        );
      }
      pos += size;
    }
    return out;
  }

  static bool _isLocationKey(String name) {
    final lower = name.toLowerCase();
    return lower.contains('location') ||
        lower.contains('gps') ||
        lower.contains('iso6709') ||
        name == '©xyz';
  }

  void _ilst(_Box ilst, Set<int> locationKeys) {
    var pos = ilst.payload;
    while (pos + 8 <= ilst.end) {
      edits.step();
      final item = _readBox(src, pos, ilst.end);
      if (item == null) break;
      final index = ByteView(src.read(item.start + 4, 4)).u32(0);
      if (locationKeys.contains(index) || _locationBoxes.contains(item.type)) {
        _neutralize(item);
      }
      pos = item.end;
    }
  }

  /// Pozycje HEIF i AVIF: `Exif` i XMP. Dane pozycji czytane do pamięci (najwyżej
  /// [maxMetadataBlock]), zmiany przenoszone z powrotem na jej zakresy w pliku.
  void _items(_Box iinf, _Box iloc, _Box? idat) {
    final exif = <int>{};
    final xmp = <int>{};
    final info = ByteView(_payload(iinf));
    final version = info.u8(0);
    final count = version == 0 ? info.u16(4) : info.u32(4);
    edits.step(count);
    var pos = version == 0 ? 6 : 8;
    for (var i = 0; i < count && pos + 8 <= info.length; i++) {
      final size = info.u32(pos);
      if (size < 12 || pos + size > info.length) {
        throw const MalformedMedia('iinf: zły wpis');
      }
      if (info.ascii(pos + 4, 4) == 'infe') {
        final entry = ByteView(
          Uint8List.sublistView(info.bytes, pos + 8, pos + size),
        );
        final v = entry.u8(0);
        if (v >= 2) {
          final id = v == 2 ? entry.u16(4) : entry.u32(4);
          final typeAt = v == 2 ? 8 : 10;
          final itemType = entry.ascii(typeAt, 4);
          if (itemType == 'Exif') exif.add(id);
          if (itemType == 'mime') {
            final strings = _cStrings(entry.bytes, typeAt + 4);
            if (strings.length >= 2 &&
                strings[1].trim() == 'application/rdf+xml' &&
                (strings.length < 3 || strings[2].isEmpty)) {
              xmp.add(id);
            }
          }
        }
      }
      pos += size;
    }
    if (exif.isEmpty && xmp.isEmpty) return;
    final locations = _locations(iloc, idat);
    for (final id in exif) {
      final where = locations[id];
      if (where == null) continue;
      final data = where.read(src);
      guardBlock(edits, 'EXIF w HEIF', () => data, () {
        final tiff = 4 + ByteView(data).u32(0);
        final sub = edits.fork();
        removeTiffLocation(
          MemoryBytes(data),
          tiff,
          data.length - tiff,
          sub,
          depth: depth + 1,
        );
        _mapBack(sub, where);
      });
    }
    for (final id in xmp) {
      final where = locations[id];
      if (where == null) continue;
      final data = where.read(src);
      guardBlock(
        edits,
        'XMP w HEIF',
        () => data,
        () => removeXmpLocation(data, where, edits),
      );
    }
  }

  /// Zmiany policzone na danych pozycji w pamięci, przeniesione na zakresy w pliku.
  void _mapBack(LocationEdits sub, Extents where) {
    for (final patch in sub.patches) {
      final kind = sub.found.firstOrNull ?? LocationKind.exifGps;
      final bytes = patch.bytes;
      if (bytes == null) {
        where.fill(edits, patch.offset, patch.length, kind, fill: patch.fill);
      } else {
        where.replace(edits, patch.offset, bytes, kind);
      }
    }
    for (final (start, end) in sub.benign) {
      where.benign(edits, start, end - start);
    }
    edits
      ..found.addAll(sub.found)
      ..problems.addAll(sub.problems);
  }

  static List<String> _cStrings(Uint8List data, int from) {
    final out = <String>[];
    var start = from;
    for (var i = from; i < data.length; i++) {
      if (data[i] == 0) {
        out.add(String.fromCharCodes(data, start, i));
        start = i + 1;
      }
    }
    if (start < data.length) out.add(String.fromCharCodes(data, start));
    return out;
  }

  /// `iloc`: zakresy w pliku każdej pozycji (metoda 0: przesunięcia w pliku, 1: w `idat`).
  Map<int, Extents> _locations(_Box iloc, _Box? idat) {
    final data = ByteView(_payload(iloc));
    final version = data.u8(0);
    final sizes = data.u8(4);
    final offsetSize = sizes >> 4;
    final lengthSize = sizes & 0xF;
    final more = data.u8(5);
    final baseSize = more >> 4;
    final indexSize = version == 1 || version == 2 ? more & 0xF : 0;
    var pos = 6;
    final count = version < 2 ? data.u16(pos) : data.u32(pos);
    pos += version < 2 ? 2 : 4;
    edits.step(count);
    final out = <int, Extents>{};
    for (var i = 0; i < count; i++) {
      final id = version < 2 ? data.u16(pos) : data.u32(pos);
      pos += version < 2 ? 2 : 4;
      var method = 0;
      if (version == 1 || version == 2) {
        method = data.u16(pos) & 0xF;
        pos += 2;
      }
      pos += 2; // data_reference_index
      final base = data.uN(pos, baseSize);
      pos += baseSize;
      final extents = data.u16(pos);
      pos += 2;
      edits.step(extents);
      final parts = <(int, int)>[];
      for (var e = 0; e < extents; e++) {
        pos += indexSize;
        final offset = data.uN(pos, offsetSize);
        pos += offsetSize;
        var length = data.uN(pos, lengthSize);
        pos += lengthSize;
        final int at;
        if (method == 0) {
          at = origin + base + offset;
          if (length == 0) length = src.length - at;
        } else if (method == 1 && idat != null) {
          at = idat.payload + base + offset;
          if (length == 0) length = idat.end - at;
        } else {
          parts.clear();
          break;
        }
        if (at < 0 || length < 0 || at + length > src.length) {
          throw const MalformedMedia('iloc: zakres poza plikiem');
        }
        parts.add((at, length));
      }
      if (parts.isNotEmpty) out[id] = Extents(parts);
    }
    return out;
  }

  /// Opis próbek ścieżki: format pierwszego wpisu i klucze `mebx` z położeniem.
  void _stsd(_Box stsd, _Track track) {
    final head = ByteView(src.read(stsd.payload, 16));
    if (head.length < 16) return;
    final entry = _readBox(src, stsd.payload + 8, stsd.end);
    if (entry == null) return;
    track.format = entry.type;
    if (entry.type == 'mebx' && entry.payloadLength > 8) {
      // Wpis próbki: 6 bajtów zarezerwowanych i numer odnośnika, potem pudełka `keys`
      // z kluczami w `keyd`.
      _mebxKeys(entry.payload + 8, entry.end, track, 0);
    }
  }

  void _mebxKeys(int from, int end, _Track track, int level) {
    if (level > 4) return;
    var pos = from;
    while (pos + 8 <= end) {
      edits.step();
      final child = _readBox(src, pos, end);
      if (child == null) return;
      if (child.type == 'keyd' && child.payloadLength > 4) {
        final name = ByteView(_payload(child))
            .ascii(4, child.payloadLength - 4);
        if (_isLocationKey(name)) {
          track.locationKeys = true;
          edits.fill(
            child.payload + 4,
            child.payloadLength - 4,
            LocationKind.timedMetadata,
            fill: 0x78,
          );
        }
      } else if (child.type != 'dtyp') {
        _mebxKeys(child.payload, child.end, track, level + 1);
      }
      pos = child.end;
    }
  }

  /// Ścieżka danych z położeniem: zerowanie wszystkich jej próbek (tabele `stsz`, `stsc`,
  /// `stco`/`co64`).
  void _finishTrack(_Track track) {
    final carries =
        _locationTracks.contains(track.format) ||
        (track.format == 'mebx' && track.locationKeys);
    if (!carries) return;
    locationTrack = true;
    final stsz = track.stsz;
    final stsc = track.stsc;
    final stco = track.stco;
    if (stsz == null || stsc == null || stco == null) {
      edits.problems.add('ścieżka położenia bez tabel próbek');
      return;
    }
    try {
      _zeroSamples(stsz, stsc, stco);
    } on MalformedMedia {
      // Ścieżka na pewno niesie położenie, więc bez usunięcia plik nie może pójść po cichu.
      edits.problems.add('ścieżka położenia');
    }
  }

  void _zeroSamples(_Box stszBox, _Box stscBox, _Box stcoBox) {
    final sizesData = ByteView(_payload(stszBox));
    final int count;
    final int Function(int) sizeOf;
    final int fixed;
    if (stszBox.type == 'stsz') {
      fixed = sizesData.u32(4);
      count = sizesData.u32(8);
      if (fixed == 0 && 12 + 4 * count > sizesData.length) {
        throw const MalformedMedia('stsz: za krótkie');
      }
      sizeOf = (i) => fixed != 0 ? fixed : sizesData.u32(12 + 4 * i);
    } else {
      fixed = 0;
      final field = sizesData.u8(7);
      count = sizesData.u32(8);
      if (field != 4 && field != 8 && field != 16) {
        throw const MalformedMedia('stz2: zły rozmiar pola');
      }
      if (12 + (count * field + 7) ~/ 8 > sizesData.length) {
        throw const MalformedMedia('stz2: za krótkie');
      }
      sizeOf = (i) => switch (field) {
        4 => (sizesData.u8(12 + i ~/ 2) >> (i.isEven ? 4 : 0)) & 0xF,
        8 => sizesData.u8(12 + i),
        _ => sizesData.u16(12 + 2 * i),
      };
    }
    final chunksData = ByteView(_payload(stcoBox));
    final chunkCount = chunksData.u32(4);
    final wide = stcoBox.type == 'co64';
    if (8 + chunkCount * (wide ? 8 : 4) > chunksData.length) {
      throw const MalformedMedia('stco: za krótkie');
    }
    final runsData = ByteView(_payload(stscBox));
    final runCount = runsData.u32(4);
    if (8 + 12 * runCount > runsData.length) {
      throw const MalformedMedia('stsc: za krótkie');
    }
    edits.step(chunkCount + runCount);
    var sample = 0;
    var run = 0;
    for (var chunk = 0; chunk < chunkCount && sample < count; chunk++) {
      while (run + 1 < runCount &&
          runsData.u32(8 + 12 * (run + 1)) <= chunk + 1) {
        run++;
      }
      if (runCount == 0) break;
      final perChunk = runsData.u32(8 + 12 * run + 4);
      var offset =
          origin +
          (wide
              ? chunksData.u64(8 + 8 * chunk)
              : chunksData.u32(8 + 4 * chunk));
      final chunkStart = offset;
      for (var s = 0; s < perChunk && sample < count; s++, sample++) {
        edits.step();
        offset += sizeOf(sample);
      }
      final length = offset - chunkStart;
      if (chunkStart >= 0 && offset <= src.length && length > 0) {
        edits.fill(chunkStart, length, LocationKind.timedMetadata);
      }
    }
  }
}
