// Pliki wzorcowe do testów usuwania położenia, składane z bajtów. Współrzędne zawsze
// 0°, 0° (Zatoka Gwinejska), żadnych prawdziwych miejsc.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/md5.dart';
import 'package:flutchat/src/media/location/png.dart' show crc32;

Uint8List fixture(String name) =>
    File('test/fixtures/location/$name').readAsBytesSync();

Uint8List bytes(List<int> data) => Uint8List.fromList(data);

Uint8List ascii(String text) => Uint8List.fromList(latin1.encode(text));

Uint8List utf8Bytes(String text) => Uint8List.fromList(utf8.encode(text));

Uint8List concat(List<List<int>> parts) {
  final b = BytesBuilder(copy: false);
  for (final p in parts) {
    b.add(p);
  }
  return b.takeBytes();
}

Uint8List u16(int v, {bool little = false}) {
  final d = ByteData(2)..setUint16(0, v, little ? Endian.little : Endian.big);
  return d.buffer.asUint8List();
}

Uint8List u32(int v, {bool little = false}) {
  final d = ByteData(4)..setUint32(0, v, little ? Endian.little : Endian.big);
  return d.buffer.asUint8List();
}

/// Wpis TIFF: dane wartości albo odnośnik do innego katalogu ([ifd]) lub miniatury.
final class TiffEntry {
  TiffEntry(this.tag, this.type, this.count, this.data)
    : ifd = null,
      thumbnail = false;

  TiffEntry.ifd(this.tag, int this.ifd)
    : type = 4,
      count = 1,
      data = null,
      thumbnail = false;

  TiffEntry.thumbnail()
    : tag = 0x0201,
      type = 4,
      count = 1,
      data = null,
      ifd = null,
      thumbnail = true;

  final int tag;
  final int type;
  final int count;
  final Uint8List? data;
  final int? ifd;
  final bool thumbnail;
}

TiffEntry shortEntry(int tag, int value, {bool little = false}) => TiffEntry(
  tag,
  3,
  1,
  concat([
    u16(value, little: little),
    [0, 0],
  ]),
);

TiffEntry longEntry(int tag, int value, {bool little = false}) =>
    TiffEntry(tag, 4, 1, u32(value, little: little));

TiffEntry asciiEntry(int tag, String text) {
  final data = ascii('$text\x00');
  return TiffEntry(tag, 2, data.length, data);
}

TiffEntry rationals(int tag, List<(int, int)> values, {bool little = false}) =>
    TiffEntry(
      tag,
      5,
      values.length,
      concat([
        for (final (n, d) in values) ...[
          u32(n, little: little),
          u32(d, little: little),
        ],
      ]),
    );

/// TIFF z katalogami [ifds]; [chain] to katalogi połączone wskaźnikiem następnego (IFD0,
/// IFD1). Wartości dłuższe niż 4 bajty idą za katalogiem.
Uint8List buildTiff(
  List<List<TiffEntry>> ifds, {
  bool little = false,
  List<int> chain = const [0],
  Uint8List? thumbnail,
}) {
  final offsets = <int>[];
  var at = 8;
  for (final ifd in ifds) {
    offsets.add(at);
    at += 2 + 12 * ifd.length + 4;
    for (final e in ifd) {
      final d = e.data;
      if (d != null && d.length > 4) at += d.length + (d.length.isOdd ? 1 : 0);
    }
  }
  final thumbAt = at;
  final out = BytesBuilder()
    ..add(ascii(little ? 'II' : 'MM'))
    ..add(u16(42, little: little))
    ..add(u32(8, little: little));
  for (var i = 0; i < ifds.length; i++) {
    final ifd = [...ifds[i]]..sort((a, b) => a.tag.compareTo(b.tag));
    var valueAt = offsets[i] + 2 + 12 * ifd.length + 4;
    final values = BytesBuilder();
    out.add(u16(ifd.length, little: little));
    for (final e in ifd) {
      out
        ..add(u16(e.tag, little: little))
        ..add(u16(e.type, little: little))
        ..add(u32(e.count, little: little));
      final d = e.data;
      if (e.ifd != null) {
        out.add(u32(offsets[e.ifd!], little: little));
      } else if (e.thumbnail) {
        out.add(u32(thumbAt, little: little));
      } else if (d!.length <= 4) {
        out.add([...d, ...List.filled(4 - d.length, 0)]);
      } else {
        out.add(u32(valueAt, little: little));
        values.add(d);
        if (d.length.isOdd) values.addByte(0);
        valueAt += d.length + (d.length.isOdd ? 1 : 0);
      }
    }
    final position = chain.indexOf(i);
    final next = position >= 0 && position + 1 < chain.length
        ? offsets[chain[position + 1]]
        : 0;
    out
      ..add(u32(next, little: little))
      ..add(values.takeBytes());
  }
  if (thumbnail != null) out.add(thumbnail);
  return out.takeBytes();
}

/// EXIF z orientacją 6, aparatem i katalogiem GPS 0°, 0°; z [thumbnail] także IFD1.
Uint8List exifWithGps({
  bool little = false,
  bool gps = true,
  Uint8List? thumbnail,
}) {
  final gpsIfd = [
    TiffEntry(0x0000, 1, 4, bytes([2, 3, 0, 0])),
    asciiEntry(0x0001, 'N'),
    rationals(0x0002, [(0, 1), (0, 1), (0, 1)], little: little),
    asciiEntry(0x0003, 'E'),
    rationals(0x0004, [(0, 1), (0, 1), (0, 1)], little: little),
    asciiEntry(0x001D, '2026:12:24'),
  ];
  final ifd0 = [
    asciiEntry(0x010F, 'TestCam'),
    asciiEntry(0x0110, 'Model X'),
    shortEntry(0x0112, 6, little: little),
    TiffEntry.ifd(0x8769, 1),
    if (gps) TiffEntry.ifd(0x8825, 2),
  ];
  final exifIfd = [
    asciiEntry(0x9003, '2026:12:24 10:00:00'),
    asciiEntry(0xA431, 'SN12345'),
  ];
  final ifd1 = [
    TiffEntry.thumbnail(),
    longEntry(0x0202, thumbnail?.length ?? 0, little: little),
  ];
  return buildTiff(
    [ifd0, exifIfd, gpsIfd, if (thumbnail != null) ifd1],
    little: little,
    chain: [0, if (thumbnail != null) 3],
    thumbnail: thumbnail,
  );
}

Uint8List segment(int marker, List<int> payload) => concat([
  [0xFF, marker],
  u16(payload.length + 2),
  payload,
]);

Uint8List exifSegment(Uint8List tiff) =>
    segment(0xE1, concat([ascii('Exif\x00\x00'), tiff]));

Uint8List xmpSegment(String xmp) => segment(
  0xE1,
  concat([ascii('http://ns.adobe.com/xap/1.0/\x00'), utf8Bytes(xmp)]),
);

/// Segmenty rozszerzonego XMP pocięte na kawałki po [chunk] bajtów.
List<Uint8List> extendedXmpSegments(String xmp, {int chunk = 100}) {
  final data = utf8Bytes(xmp);
  final guid = ascii(md5Hex(data));
  return [
    for (var off = 0; off < data.length; off += chunk)
      segment(
        0xE1,
        concat([
          ascii('http://ns.adobe.com/xmp/extension/\x00'),
          guid,
          u32(data.length),
          u32(off),
          data.sublist(
            off,
            off + chunk > data.length ? data.length : off + chunk,
          ),
        ]),
      ),
  ];
}

/// Pole IPTC IIM rekordu 2.
Uint8List iptcDataset(int dataset, String value) {
  final v = utf8Bytes(value);
  return concat([
    [0x1C, 2, dataset],
    u16(v.length),
    v,
  ]);
}

/// Segment APP13 z IPTC (miasto, kraj, podpis) i skrótem IPTC.
Uint8List iptcSegment({bool digest = true}) {
  final iptc = concat([
    iptcDataset(5, 'Tytul'),
    iptcDataset(90, 'Atlantyda'),
    iptcDataset(101, 'Ocean'),
    iptcDataset(120, 'Podpis zostaje'),
  ]);
  Uint8List resource(int id, Uint8List data) => concat([
    ascii('8BIM'),
    u16(id),
    [0, 0],
    u32(data.length),
    data,
    if (data.length.isOdd) [0],
  ]);
  return segment(
    0xED,
    concat([
      ascii('Photoshop 3.0\x00'),
      resource(0x0404, iptc),
      if (digest) resource(0x0425, md5(iptc)),
    ]),
  );
}

const xmpNamespaces =
    'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" '
    'xmlns:exif="http://ns.adobe.com/exif/1.0/" '
    'xmlns:tiff="http://ns.adobe.com/tiff/1.0/" '
    'xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/" '
    'xmlns:Iptc4xmpExt="http://iptc.org/std/Iptc4xmpExt/2008-02-29/" '
    'xmlns:xmpNote="http://ns.adobe.com/xmp/note/" '
    'xmlns:dc="http://purl.org/dc/elements/1.1/"';

/// XMP z położeniem w atrybutach i elementach, orientacją i opisem, które zostają.
String xmpWithLocation({String? extendedGuid}) => [
  '<?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>',
  '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF $xmpNamespaces>',
  '<rdf:Description rdf:about="" exif:GPSLatitude="0,0.0N" ',
  'exif:GPSLongitude="0,0.0E" tiff:Orientation="6"',
  if (extendedGuid != null) ' xmpNote:HasExtendedXMP="$extendedGuid"',
  '>',
  '<photoshop:City>Atlantyda</photoshop:City>',
  '<exif:GPSAltitude>0/1</exif:GPSAltitude>',
  '<Iptc4xmpExt:LocationShown><rdf:Bag><rdf:li rdf:parseType="Resource">',
  '<Iptc4xmpExt:City>Atlantyda</Iptc4xmpExt:City></rdf:li></rdf:Bag>',
  '</Iptc4xmpExt:LocationShown>',
  '<dc:description><rdf:Alt><rdf:li xml:lang="x-default">Zażółć gęślą jaźń',
  '</rdf:li></rdf:Alt></dc:description>',
  '</rdf:Description></rdf:RDF></x:xmpmeta>',
  ' ' * 64,
  '<?xpacket end="w"?>',
].join();

/// Rozszerzony XMP z położeniem (elementy w innej przestrzeni nazw, prefiks nietypowy).
String extendedXmpWithLocation() =>
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF '
    'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
    '<rdf:Description rdf:about="" xmlns:e="http://ns.adobe.com/exif/1.0/" '
    'xmlns:GCamera="http://ns.google.com/photos/1.0/camera/">'
    '<e:GPSLatitude>0,0.0N</e:GPSLatitude>'
    '<GCamera:MicroVideo>1</GCamera:MicroVideo>'
    '${'<GCamera:Padding>${'x' * 40}</GCamera:Padding>' * 6}'
    '</rdf:Description></rdf:RDF></x:xmpmeta>';

/// Wstawia segmenty zaraz po SOI obrazu [jpeg].
Uint8List insertSegments(Uint8List jpeg, List<Uint8List> segments) =>
    concat([jpeg.sublist(0, 2), ...segments, jpeg.sublist(2)]);

/// JPEG z EXIF (GPS i miniatura z własnym GPS), XMP, rozszerzonym XMP i IPTC.
Uint8List richJpeg() {
  final base = fixture('plain.jpg');
  final thumbnail = insertSegments(base, [exifSegment(exifWithGps())]);
  final extended = extendedXmpWithLocation();
  final guid = md5Hex(utf8Bytes(extended));
  return insertSegments(base, [
    exifSegment(exifWithGps(little: true, thumbnail: thumbnail)),
    xmpSegment(xmpWithLocation(extendedGuid: guid)),
    ...extendedXmpSegments(extended),
    iptcSegment(),
  ]);
}

/// JPEG z MPF: drugi obraz (np. mapa głębi) z własnym GPS doklejony za pierwszym.
Uint8List mpfJpeg() {
  final base = fixture('plain.jpg');
  final second = insertSegments(base, [exifSegment(exifWithGps())]);
  Uint8List mpf(int secondOffset, int firstSize) {
    final entries = concat([
      u32(0x20030000),
      u32(firstSize),
      u32(0),
      u16(0),
      u16(0),
      u32(0x00000000),
      u32(second.length),
      u32(secondOffset),
      u16(0),
      u16(0),
    ]);
    final tiff = buildTiff([
      [
        TiffEntry(0xB000, 7, 4, ascii('0100')),
        longEntry(0xB001, 2),
        TiffEntry(0xB002, 7, entries.length, entries),
      ],
    ]);
    return segment(0xE2, concat([ascii('MPF\x00'), tiff]));
  }

  // Najpierw rozmiar, potem prawdziwe przesunięcia (rozmiar segmentu się nie zmienia).
  final probe = insertSegments(base, [exifSegment(exifWithGps()), mpf(0, 0)]);
  final tiffStart = 2 + exifSegment(exifWithGps()).length + 4 + 4;
  final first = insertSegments(base, [
    exifSegment(exifWithGps()),
    mpf(probe.length - tiffStart, probe.length),
  ]);
  return concat([first, second]);
}

/// „Zdjęcie w ruchu”: JPEG z GPS, a za nim film MP4 z położeniem.
Uint8List motionPhoto() => concat([
  insertSegments(fixture('plain.jpg'), [exifSegment(exifWithGps())]),
  fixture('gps.mp4'),
]);

Uint8List pngChunk(String type, List<int> data) => concat([
  u32(data.length),
  ascii(type),
  data,
  u32(crc32([...ascii(type), ...data])),
]);

/// Wstawia fragmenty PNG zaraz po IHDR.
Uint8List insertPngChunks(Uint8List png, List<Uint8List> chunks) {
  const ihdrEnd = 8 + 8 + 13 + 4;
  return concat([png.sublist(0, ihdrEnd), ...chunks, png.sublist(ihdrEnd)]);
}

Uint8List itxt(String keyword, List<int> text, {bool compressed = false}) =>
    pngChunk(
      'iTXt',
      concat([
        ascii(keyword),
        [0, if (compressed) 1 else 0, 0, 0, 0],
        if (compressed) zlib.encode(text) else text,
      ]),
    );

/// PNG z GPS w `eXIf` i położeniem w XMP (`iTXt`).
Uint8List richPng() => insertPngChunks(fixture('plain.png'), [
  pngChunk('eXIf', exifWithGps()),
  itxt('XML:com.adobe.xmp', utf8Bytes(xmpWithLocation())),
]);

/// WebP w wersji rozszerzonej (VP8X) z GPS w `EXIF` i położeniem w `XMP `.
Uint8List richWebp({bool exifPrefix = false}) {
  final plain = fixture('plain.webp');
  final image = plain.sublist(12);
  Uint8List chunk(String type, List<int> data) => concat([
    ascii(type),
    u32(data.length, little: true),
    data,
    if (data.length.isOdd) [0],
  ]);
  final exif = exifWithGps(little: true);
  final body = concat([
    chunk('VP8X', [0x0C, 0, 0, 0, 15, 0, 0, 11, 0, 0]),
    image,
    chunk('EXIF', exifPrefix ? concat([ascii('Exif\x00\x00'), exif]) : exif),
    chunk('XMP ', utf8Bytes(xmpWithLocation())),
  ]);
  return concat([
    ascii('RIFF'),
    u32(body.length + 4, little: true),
    ascii('WEBP'),
    body,
  ]);
}

Uint8List box(String type, List<int> payload) =>
    concat([u32(payload.length + 8), latin1.encode(type), payload]);

Uint8List fullBox(String type, int version, List<int> payload) => box(
  type,
  concat([
    [version, 0, 0, 0],
    payload,
  ]),
);

/// Ścieżka danych (np. GoPro `gpmd`) z dwiema próbkami w [mdatOffset].
Uint8List metadataTrak(String format, int mdatOffset, List<int> sizes) => box(
  'trak',
  box(
    'mdia',
    concat([
      fullBox(
        'hdlr',
        0,
        concat([
          [0, 0, 0, 0],
          ascii('meta'),
          List.filled(12, 0),
          [0],
        ]),
      ),
      box(
        'minf',
        box(
          'stbl',
          concat([
            fullBox(
              'stsd',
              0,
              concat([u32(1), box(format, List.filled(8, 0))]),
            ),
            fullBox(
              'stsc',
              0,
              concat([u32(1), u32(1), u32(sizes.length), u32(1)]),
            ),
            fullBox(
              'stsz',
              0,
              concat([
                u32(0),
                u32(sizes.length),
                for (final s in sizes) u32(s),
              ]),
            ),
            fullBox('stco', 0, concat([u32(1), u32(mdatOffset)])),
          ]),
        ),
      ),
    ]),
  ),
);

/// Film MP4 złożony z bajtów: `©xyz` i `loci` w `udta`, klucze QuickTime z położeniem
/// w `meta`, XMP w `uuid` i ścieżka `gpmd`; [telemetry] to dane jej próbek w `mdat`.
Uint8List syntheticMovie({required List<int> telemetry}) {
  final keys = fullBox(
    'keys',
    0,
    concat([
      u32(2),
      box('mdta', ascii('com.apple.quicktime.location.ISO6709')),
      box('mdta', ascii('com.apple.quicktime.make')),
    ]),
  );
  Uint8List item(int index, String value) => concat([
    u32(8 + 16 + value.length),
    u32(index),
    box('data', concat([u32(1), u32(0), ascii(value)])),
  ]);
  final meta = box(
    'meta',
    concat([
      fullBox(
        'hdlr',
        0,
        concat([
          [0, 0, 0, 0],
          ascii('mdta'),
          List.filled(12, 0),
          [0],
        ]),
      ),
      keys,
      box('ilst', concat([item(1, '+00.0000+000.0000/'), item(2, 'TestCam')])),
    ]),
  );
  final udta = box(
    'udta',
    concat([
      box('©xyz', concat([u16(18), u16(0x15C7), ascii('+00.0000+000.0000/')])),
      fullBox(
        'loci',
        0,
        concat([
          u16(0x15C7),
          ascii('Ocean\x00'),
          [0],
          List.filled(12, 0),
          ascii('Earth\x00\x00'),
        ]),
      ),
      box('©mak', concat([u16(7), u16(0x15C7), ascii('TestCam')])),
    ]),
  );
  final xmp = box(
    'uuid',
    concat([
      [
        0xBE,
        0x7A,
        0xCF,
        0xCB,
        0x97,
        0xA9,
        0x42,
        0xE8,
        0x9C,
        0x71,
        0x99,
        0x94,
        0x91,
        0xE3,
        0xAF,
        0xAC,
      ],
      utf8Bytes(xmpWithLocation()),
    ]),
  );
  final ftyp = box('ftyp', concat([ascii('isom'), u32(0), ascii('isommp41')]));
  // Przesunięcie danych ścieżki zależy od rozmiaru moov: najpierw próbnie.
  Uint8List moov(int offset) => box(
    'moov',
    concat([
      udta,
      meta,
      metadataTrak('gpmd', offset, [
        telemetry.length ~/ 2,
        telemetry.length - telemetry.length ~/ 2,
      ]),
    ]),
  );
  final size = ftyp.length + moov(0).length + xmp.length + 8;
  return concat([ftyp, moov(size), xmp, box('mdat', telemetry)]);
}

/// HEIF (`heic`) złożony z bajtów: pozycja `Exif` w dwóch zakresach pliku i XMP w `idat`.
Uint8List syntheticHeif() {
  final exif = concat([u32(6), ascii('Exif\x00\x00'), exifWithGps()]);
  final xmp = utf8Bytes(xmpWithLocation());
  final half = exif.length ~/ 2;
  final ftyp = box('ftyp', concat([ascii('heic'), u32(0), ascii('mif1heic')]));
  Uint8List meta(int mdatData) {
    final iinf = fullBox(
      'iinf',
      0,
      concat([
        u16(2),
        fullBox(
          'infe',
          2,
          concat([
            u16(1),
            u16(0),
            ascii('Exif'),
            [0],
          ]),
        ),
        fullBox(
          'infe',
          2,
          concat([
            u16(2),
            u16(0),
            ascii('mime'),
            [0],
            ascii('application/rdf+xml\x00'),
          ]),
        ),
      ]),
    );
    final iloc = fullBox(
      'iloc',
      1,
      concat([
        [0x44, 0x00],
        u16(2),
        // Exif: metoda 0, dwa zakresy w mdat w odwrotnej kolejności niż w pliku.
        u16(1), u16(0), u16(0), u16(2),
        u32(mdatData + 100), u32(half),
        u32(mdatData + 100 + half + 50), u32(exif.length - half),
        // XMP: metoda 1 (idat).
        u16(2), u16(1), u16(0), u16(1),
        u32(0), u32(xmp.length),
      ]),
    );
    return fullBox(
      'meta',
      0,
      concat([
        fullBox(
          'hdlr',
          0,
          concat([
            [0, 0, 0, 0],
            ascii('pict'),
            List.filled(12, 0),
            [0],
          ]),
        ),
        iinf,
        iloc,
        box('idat', xmp),
      ]),
    );
  }

  final mdatData = ftyp.length + meta(0).length + 8;
  final payload = Uint8List(100 + exif.length + 50 + 10)
    ..setRange(100, 100 + half, exif)
    ..setRange(100 + half + 50, 100 + exif.length + 50, exif, half);
  return concat([ftyp, meta(mdatData), box('mdat', payload)]);
}
