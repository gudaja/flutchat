// Przegląd f44: przypadki z prawdziwych układów plików, które wcześniej szły po cichu
// z położeniem, psuły plik albo zmieniały plik bez położenia.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/location_scrubber_stub.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutter_test/flutter_test.dart';

import 'readers.dart';
import 'samples.dart';

MemoryStripResult strip(Uint8List data, String name) =>
    stripLocationInMemory(data, name: name);

const _gpsXmp =
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF '
    'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
    '<rdf:Description rdf:about="" xmlns:exif="http://ns.adobe.com/exif/1.0/" '
    'exif:GPSLatitude="0,0.0N" exif:GPSLongitude="0,0.0E"/></rdf:RDF></x:xmpmeta>';

/// Tekst w UTF-16 z BOM ([little] albo big endian) albo w UTF-32 LE.
Uint8List wide(String text, {bool little = true, int width = 2}) {
  final out = BytesBuilder();
  for (final c in [0xFEFF, ...text.codeUnits]) {
    final unit = [for (var k = width - 1; k >= 0; k--) (c >> (8 * k)) & 0xFF];
    out.add(little ? unit.reversed.toList() : unit);
  }
  return out.takeBytes();
}

Uint8List jpegWithXmp(List<int> packet) => insertSegments(
  fixture('plain.jpg'),
  [
    segment(0xE1, concat([ascii('http://ns.adobe.com/xap/1.0/\x00'), packet])),
  ],
);

/// Film pofragmentowany (`moof`): ścieżka `gpmd` opisana w `moov` bez próbek, próbka
/// z położeniem we fragmencie.
Uint8List fragmentedTelemetry() {
  final ftyp = box('ftyp', concat([ascii('isom'), u32(0), ascii('iso6')]));
  final trak = box(
    'trak',
    box(
      'mdia',
      box(
        'minf',
        box(
          'stbl',
          concat([
            fullBox(
              'stsd',
              0,
              concat([u32(1), box('gpmd', List.filled(8, 0))]),
            ),
            fullBox('stsc', 0, u32(0)),
            fullBox('stsz', 0, concat([u32(0), u32(0)])),
            fullBox('stco', 0, u32(0)),
          ]),
        ),
      ),
    ),
  );
  final moov = box(
    'moov',
    concat([
      trak,
      box(
        'mvex',
        fullBox('trex', 0, concat([u32(1), u32(1), u32(0), u32(0), u32(0)])),
      ),
    ]),
  );
  final sample = concat([ascii('DEVC'), ascii('GPS5'), List.filled(24, 7)]);
  final moof = box(
    'moof',
    box(
      'traf',
      concat([
        fullBox('tfhd', 0, u32(1)),
        box(
          'trun',
          concat([
            [0, 0, 2, 1],
            u32(1),
            u32(0),
            u32(sample.length),
          ]),
        ),
      ]),
    ),
  );
  return concat([ftyp, moov, moof, box('mdat', sample)]);
}

/// Najprostszy MKV: nagłówek EBML i znacznik z nazwą [tag] i wartością.
Uint8List matroska(String tag) {
  final name = ascii(tag);
  return concat([
    [0x1A, 0x45, 0xDF, 0xA3, 0x84, 0x42, 0x82, 0x81, 0x01],
    [0x67, 0xC8, 0x80 | (name.length + 2 + 2 + 18)],
    [0x45, 0xA3, 0x80 | name.length],
    name,
    [0x44, 0x87, 0x80 | 18],
    ascii('+00.0000+000.0000/'),
  ]);
}

void main() {
  group('położenie, które szło po cichu', () {
    test('XMP w UTF-16 i UTF-32: zatrzymanie zamiast wysłania', () {
      for (final packet in [
        wide(_gpsXmp),
        wide(_gpsXmp, little: false),
        wide(_gpsXmp, width: 4),
        wide(_gpsXmp, little: false, width: 4),
      ]) {
        final result = strip(jpegWithXmp(packet), 'a.jpg');
        expect(result.status, LocationStripStatus.failed);
      }
      final tiff = buildTiff([
        [
          asciiEntry(0x010F, 'TestCam'),
          TiffEntry(700, 1, wide(_gpsXmp).length, wide(_gpsXmp)),
        ],
      ]);
      expect(strip(tiff, 'a.tif').status, LocationStripStatus.failed);
    });

    test('film pofragmentowany ze ścieżką położenia: zatrzymanie', () {
      final result = strip(fragmentedTelemetry(), 'a.mp4');
      expect(result.status, LocationStripStatus.failed);
      expect(result.reason, contains('pofragmentowanym'));
    });

    test('MKV ze znacznikiem LOCATION: zatrzymanie; bez niego bez zmian', () {
      expect(
        strip(matroska('LOCATION'), 'a.mkv').status,
        LocationStripStatus.failed,
      );
      expect(
        strip(matroska('TITLE'), 'a.webm').status,
        LocationStripStatus.unchanged,
      );
    });

    test('zdjęcie w ruchu ze ścieżką danych: próbki doklejonego filmu '
        'wyzerowane, reszta filmu jak po oczyszczeniu samego filmu', () {
      final photo = insertSegments(fixture('plain.jpg'), [
        exifSegment(exifWithGps()),
      ]);
      final movie = syntheticMovie(telemetry: List.filled(40, 9));
      final result = strip(concat([photo, movie]), 'a.jpg');
      expect(result.status, LocationStripStatus.cleaned);
      final out = result.bytes!;
      final alone = strip(movie, 'a.mp4').bytes!;
      expect(out.sublist(photo.length), alone);
      expect(out.sublist(out.length - 40), everyElement(0));
    });
  });

  group('plik bez położenia zostaje bajt w bajt', () {
    test('katalog GPS bez współrzędnych (wersja, stan odbiornika)', () {
      for (final little in [false, true]) {
        final gps = [
          TiffEntry(0, 1, 4, bytes([2, 3, 0, 0])),
          asciiEntry(9, 'V'),
          asciiEntry(18, 'WGS-84'),
        ];
        final tiff = buildTiff([
          [
            asciiEntry(0x010F, 'TestCam'),
            shortEntry(0x0112, 6, little: little),
            TiffEntry.ifd(0x8825, 1),
          ],
          gps,
        ], little: little);
        final jpeg = insertSegments(fixture('plain.jpg'), [exifSegment(tiff)]);
        expect(strip(jpeg, 'a.jpg').status, LocationStripStatus.unchanged);
        expect(
          strip(
            insertPngChunks(fixture('plain.png'), [pngChunk('eXIf', tiff)]),
            'a.png',
          ).status,
          LocationStripStatus.unchanged,
        );
      }
    });

    test('puste właściwości położenia w XMP (eksport z GIMP-a)', () {
      final gimp = [
        '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF ',
        'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">',
        '<rdf:Description rdf:about="" ',
        'xmlns:iptcExt="http://iptc.org/std/Iptc4xmpExt/2008-02-29/" ',
        'xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/" photoshop:City="">',
        '<iptcExt:LocationCreated> <rdf:Bag/> </iptcExt:LocationCreated>',
        '<iptcExt:LocationShown>\n <rdf:Bag/>\n </iptcExt:LocationShown>',
        '</rdf:Description></rdf:RDF></x:xmpmeta>',
      ].join();
      final jpeg = insertSegments(fixture('plain.jpg'), [xmpSegment(gimp)]);
      expect(strip(jpeg, 'a.jpg').status, LocationStripStatus.unchanged);
      // Ta sama właściwość z wartością nadal znika.
      final filled = gimp.replaceFirst(
        '<rdf:Bag/> </iptcExt:LocationCreated>',
        [
          '<rdf:Bag><rdf:li rdf:parseType="Resource"><iptcExt:City>Ocean',
          '</iptcExt:City></rdf:li></rdf:Bag></iptcExt:LocationCreated>',
        ].join(),
      );
      final result = strip(
        insertSegments(fixture('plain.jpg'), [xmpSegment(filled)]),
        'a.jpg',
      );
      expect(result.status, LocationStripStatus.cleaned);
      expect(containsText(result.bytes!, 'Ocean'), isFalse);
    });
  });

  group('przeglądarka', () {
    test('wersja kawałkami daje ten sam wynik', () async {
      for (final (data, name) in [
        (richJpeg(), 'a.jpg'),
        (fixture('plain.jpg'), 'a.jpg'),
        (syntheticMovie(telemetry: List.filled(20, 3)), 'a.mp4'),
        (jpegWithXmp(wide(_gpsXmp)), 'a.jpg'),
      ]) {
        final sync = strip(data, name);
        final async = await stripLocationInMemoryAsync(
          data,
          name: name,
          chunk: 100,
        );
        expect(async.status, sync.status);
        expect(async.bytes, sync.bytes);
      }
    });

    test('duży film: szukanie śladów oddaje pętlę zdarzeń', () async {
      final movie = Uint8List(24 * 1024 * 1024);
      final head = syntheticMovie(telemetry: const []);
      movie.setRange(0, head.length, head);
      var ticks = 0;
      var running = true;
      void tick() {
        ticks++;
        if (running) Timer.run(tick);
      }

      Timer.run(tick);
      final result = await MemoryLocationScrubber().scrub(
        BytesMediaSource('a.mp4', movie),
      );
      running = false;
      expect(result, isA<LocationRemoved>());
      expect(ticks, greaterThan(10));
    });
  });
}
