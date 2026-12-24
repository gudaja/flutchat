import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutchat/src/media/location/inflate.dart';
import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/location/md5.dart';
import 'package:flutter_test/flutter_test.dart';

import 'readers.dart';
import 'samples.dart';

MemoryStripResult strip(Uint8List data, [String name = 'plik.jpg']) =>
    stripLocationInMemory(data, name: name);

Uint8List cleaned(Uint8List data, [String name = 'plik.jpg']) {
  final result = strip(data, name);
  expect(result.status, LocationStripStatus.cleaned, reason: result.reason);
  final out = result.bytes!;
  expect(out.length, data.length, reason: 'zmiany tylko w miejscu');
  return out;
}

/// Zmienione bajty pliku poza zakresami metadanych muszą zostać.
void expectOnlyChangedWithin(
  Uint8List before,
  Uint8List after,
  bool Function(int offset) allowed,
) {
  for (var i = 0; i < before.length; i++) {
    if (before[i] != after[i] && !allowed(i)) {
      fail('bajt $i zmieniony poza metadanymi');
    }
  }
}

Future<Uint8List> pixels(WidgetTester tester, Uint8List encoded) async {
  final data = await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(encoded);
    final frame = await codec.getNextFrame();
    final rgba = await frame.image.toByteData();
    frame.image.dispose();
    codec.dispose();
    return rgba!.buffer.asUint8List();
  });
  return data!;
}

void expectNoGpsPointer(Uint8List data) {
  final blocks = tiffHeaders(data);
  expect(blocks, isNotEmpty);
  for (final base in blocks) {
    expect(tiffTags(data, base).containsKey(0x8825), isFalse);
  }
}

void main() {
  group('JPEG', () {
    test('EXIF GPS, miniatura, XMP, rozszerzony XMP i IPTC: położenie znika, '
        'reszta zostaje', () {
      final input = richJpeg();
      final out = cleaned(input);
      expect(exifBlocks(out), hasLength(2), reason: 'główny EXIF i miniatura');
      expectNoGpsPointer(out);
      final main = tiffTags(out, exifBlocks(out).first);
      expect(main[0x0112], 6, reason: 'orientacja zostaje');
      expect(main[0x010F], 'TestCam');
      expect(main[0x0110], 'Model X');
      expect(main[0x9003], '2026:12:24 10:00:00', reason: 'data zostaje');
      expect(main[0xA431], 'SN12345', reason: 'numer seryjny zostaje');
      expect(containsText(out, 'Atlantyda'), isFalse);
      expect(containsText(out, 'Ocean'), isFalse);
      expect(containsText(out, 'GPSLatitude'), isFalse);
      expect(containsText(out, 'GPSAltitude'), isFalse);
      expect(containsText(out, 'LocationShown'), isFalse);
      expect(containsText(out, 'Podpis zostaje'), isTrue);
      expect(containsText(out, 'Zażółć gęślą jaźń'), isTrue);
      expect(containsText(out, 'tiff:Orientation="6"'), isTrue);
      expect(containsText(out, 'GCamera:MicroVideo>1<'), isTrue);
      expect(jpegScanData(out), jpegScanData(input), reason: 'obraz bez zmian');
      expect(strip(out).status, LocationStripStatus.unchanged);
      expect(strip(input).found, containsAll(LocationKind.values.take(3)));
    });

    test('identyfikator rozszerzonego XMP i skrót IPTC liczone od nowa', () {
      final out = cleaned(richJpeg());
      final text = String.fromCharCodes(out);
      final guid = RegExp('xmpNote:HasExtendedXMP="([0-9A-F]{32})"')
          .firstMatch(text)!
          .group(1)!;
      // Kawałki rozszerzonego XMP: identyfikator i dane z każdego segmentu.
      final marker = 'http://ns.adobe.com/xmp/extension/\x00';
      final full = <int>[];
      var at = text.indexOf(marker);
      while (at >= 0) {
        final segLength = out[at - 2] << 8 | out[at - 1];
        expect(
          text.substring(at + marker.length, at + marker.length + 32),
          guid,
        );
        full.addAll(out.sublist(at + marker.length + 40, at - 2 + segLength));
        at = text.indexOf(marker, at + 1);
      }
      expect(md5Hex(full), guid);
      expect(String.fromCharCodes(full), isNot(contains('GPSLatitude')));
      // Skrót IPTC (zasób 0x0425) zgadza się z danymi IPTC po zmianie.
      final iptcAt = text.indexOf('8BIM\x04\x04');
      final iptcLength =
          out[iptcAt + 8] << 24 |
          out[iptcAt + 9] << 16 |
          out[iptcAt + 10] << 8 |
          out[iptcAt + 11];
      final iptc = out.sublist(iptcAt + 12, iptcAt + 12 + iptcLength);
      final digestAt = text.indexOf('8BIM\x04\x25');
      expect(out.sublist(digestAt + 12, digestAt + 28), md5(iptc));
    });

    testWidgets('obraz po zdekodowaniu identyczny piksel w piksel', (
      tester,
    ) async {
      final input = richJpeg();
      final out = cleaned(input);
      expect(await pixels(tester, out), await pixels(tester, input));
    });

    test('MPF: drugi obraz też traci GPS', () {
      final input = mpfJpeg();
      final out = cleaned(input);
      expect(exifBlocks(out), hasLength(2));
      expectNoGpsPointer(out);
      for (final base in exifBlocks(out)) {
        expect(tiffTags(out, base)[0x0112], 6);
      }
    });

    test('zdjęcie w ruchu: GPS zdjęcia i położenie doklejonego filmu', () {
      final input = motionPhoto();
      final out = cleaned(input);
      expectNoGpsPointer(out);
      final movie = fixture('gps.mp4');
      expect(boxTypes(movie, ['moov', 'udta']), contains('loci'));
      final outMovie = out.sublist(out.length - movie.length);
      expect(boxTypes(outMovie, ['moov', 'udta']), isNot(contains('loci')));
      expect(boxTypes(outMovie, ['moov', 'udta']), contains('free'));
    });

    test('plik z aparatu (Pillow) z GPS', () {
      final out = cleaned(fixture('gps.jpg'));
      expectNoGpsPointer(out);
      expect(tiffTags(out, exifBlocks(out).first)[0x0112], 6);
    });

    test('bez położenia: plik bez zmian', () {
      expect(strip(fixture('plain.jpg')).status, LocationStripStatus.unchanged);
      final noGps = insertSegments(fixture('plain.jpg'), [
        exifSegment(exifWithGps(gps: false)),
      ]);
      expect(strip(noGps).status, LocationStripStatus.unchanged);
    });
  });

  group('PNG', () {
    testWidgets('eXIf i XMP w iTXt; sumy CRC poprawne, obraz ten sam', (
      tester,
    ) async {
      final input = richPng();
      final out = cleaned(input, 'a.png');
      expectNoGpsPointer(out);
      expect(tiffTags(out, 8 + 25 + 8)[0x0112], 6);
      expect(containsText(out, 'Atlantyda'), isFalse);
      expect(containsText(out, 'Zażółć gęślą jaźń'), isTrue);
      expect(pngChunks(out).every((c) => c.$2), isTrue);
      expect(await pixels(tester, out), await pixels(tester, input));
    });

    test('skompresowany XMP z położeniem: cały fragment zastąpiony', () {
      final input = insertPngChunks(fixture('plain.png'), [
        itxt(
          'XML:com.adobe.xmp',
          utf8Bytes(xmpWithLocation()),
          compressed: true,
        ),
      ]);
      final out = cleaned(input, 'a.png');
      final types = [for (final c in pngChunks(out)) c.$1];
      expect(types, isNot(contains('iTXt')));
      expect(types, contains('fcRm'));
      expect(pngChunks(out).every((c) => c.$2), isTrue);
    });

    test('skompresowany XMP bez położenia zostaje', () {
      final input = insertPngChunks(fixture('plain.png'), [
        itxt('XML:com.adobe.xmp', utf8Bytes('<x:xmpmeta/>'), compressed: true),
      ]);
      expect(strip(input, 'a.png').status, LocationStripStatus.unchanged);
    });
  });

  group('WebP', () {
    for (final prefix in [false, true]) {
      testWidgets('EXIF${prefix ? ' z przedrostkiem Exif' : ''} i XMP', (
        tester,
      ) async {
        final input = richWebp(exifPrefix: prefix);
        expect(await pixels(tester, input), isNotEmpty);
        final out = cleaned(input, 'a.webp');
        expect(containsText(out, 'Atlantyda'), isFalse);
        expect(await pixels(tester, out), await pixels(tester, input));
      });
    }
  });

  test('TIFF: katalog GPS usunięty, orientacja zostaje', () {
    final input = exifWithGps();
    final out = cleaned(input, 'skan.tif');
    expect(tiffTags(out, 0).containsKey(0x8825), isFalse);
    expect(tiffTags(out, 0)[0x0112], 6);
  });

  group('HEIF i AVIF', () {
    test('AVIF z ImageMagick: GPS z pozycji Exif', () {
      final input = fixture('gps.avif');
      final out = cleaned(input, 'a.avif');
      expectNoGpsPointer(out);
    });

    test('HEIC: Exif w dwóch zakresach pliku i XMP w idat', () {
      final input = syntheticHeif();
      final out = cleaned(input, 'a.heic');
      expect(containsText(out, 'Atlantyda'), isFalse);
      expect(containsText(out, 'GPSLatitude'), isFalse);
      // Zakresy Exif sklejone z powrotem: bez wskaźnika GPS, orientacja zostaje.
      final mdat = String.fromCharCodes(out).lastIndexOf('mdat') + 4;
      final exifLength = 10 + exifWithGps().length;
      final half = exifLength ~/ 2;
      final exif = concat([
        out.sublist(mdat + 100, mdat + 100 + half),
        out.sublist(mdat + 150 + half, mdat + 150 + exifLength),
      ]);
      expect(tiffTags(exif, 10).containsKey(0x8825), isFalse);
      expect(tiffTags(exif, 10)[0x0112], 6);
    });
  });

  group('filmy', () {
    for (final name in ['gps.mp4', 'gps.3gp']) {
      test('$name (loci)', () {
        final input = fixture(name);
        expect(boxTypes(input, ['moov', 'udta']), contains('loci'));
        final out = cleaned(input, name);
        expect(boxTypes(out, ['moov', 'udta']), isNot(contains('loci')));
        expect(strip(out, name).status, LocationStripStatus.unchanged);
      });
    }

    for (final (name, kind) in [('xyz.mov', '©xyz'), ('gps.mov', 'ISO6709')]) {
      test('$name ($kind)', () {
        final input = fixture(name);
        expect(containsText(input, '+00.0000'), isTrue);
        final out = cleaned(input, name);
        expect(containsText(out, '+00.0000'), isFalse);
        expect(containsText(out, 'ISO6709'), isFalse);
        expect(strip(out, name).status, LocationStripStatus.unchanged);
      });
    }

    test('gps.mov: inne klucze QuickTime zostają', () {
      final out = cleaned(fixture('gps.mov'), 'a.mov');
      expect(containsText(out, 'com.apple.quicktime.make'), isTrue);
      expect(containsText(out, 'TestCam'), isTrue);
    });

    test('MP4 z bajtów: ©xyz, loci, klucze, XMP i próbki ścieżki gpmd', () {
      final telemetry = List.generate(40, (i) => i + 1);
      final input = syntheticMovie(telemetry: telemetry);
      final result = strip(input, 'a.mp4');
      expect(result.status, LocationStripStatus.cleaned);
      expect(
        result.found,
        containsAll([
          LocationKind.quickTime,
          LocationKind.xmp,
          LocationKind.timedMetadata,
        ]),
      );
      final out = result.bytes!;
      expect(boxTypes(out, ['moov', 'udta']), ['free', 'free', '©mak']);
      expect(containsText(out, 'TestCam'), isTrue);
      expect(containsText(out, 'Atlantyda'), isFalse);
      expect(out.sublist(out.length - 40), everyElement(0));
      expectOnlyChangedWithin(input, out, (i) => true);
    });

    test('film bez położenia: bez zmian', () {
      final input = syntheticMovie(telemetry: const []);
      final plain = concat([
        box('ftyp', concat([ascii('isom'), u32(0), ascii('isom')])),
        box('moov', box('udta', box('©mak', ascii('TestCam')))),
        box('mdat', List.filled(100, 7)),
      ]);
      expect(strip(plain, 'a.mp4').status, LocationStripStatus.unchanged);
      expect(strip(input, 'a.mp4').status, LocationStripStatus.cleaned);
    });
  });

  group('awaria', () {
    test(
      'EXIF nie do odczytania, ale ze śladem GPS: nie wysyłamy po cichu',
      () {
        final tiff = exifWithGps();
        // Zła wersja TIFF (43 to BigTIFF bez obsługi), wskaźnik GPS dalej w bajtach.
        tiff[3] = 43;
        final input = insertSegments(fixture('plain.jpg'), [exifSegment(tiff)]);
        final result = strip(input);
        expect(result.status, LocationStripStatus.failed);
        expect(result.bytes, isNull);
      },
    );

    test('nieznana budowa z XMP z położeniem: zatrzymanie', () {
      final gif = concat([
        ascii('GIF89a'),
        List.filled(20, 0),
        ascii('XMP DataXMP'),
        utf8Bytes(xmpWithLocation()),
      ]);
      expect(strip(gif, 'a.gif').status, LocationStripStatus.failed);
    });

    test('nieznana budowa bez położenia i nie zdjęcie: bez zmian', () {
      expect(
        strip(ascii('GIF89a${'x' * 100}'), 'a.gif').status,
        LocationStripStatus.unchanged,
      );
      expect(
        strip(ascii('%PDF-1.7 GPSLatitude'), 'a.pdf').status,
        LocationStripStatus.unchanged,
        reason: 'tylko zdjęcia i filmy',
      );
    });

    test('ucięty JPEG z GPS przed miejscem ucięcia: usunięte', () {
      final input = richJpeg();
      final cut = input.sublist(0, input.length - 200);
      final result = strip(cut);
      expect(result.status, LocationStripStatus.cleaned);
      expect(containsText(result.bytes!, 'Atlantyda'), isFalse);
    });

    test('zapętlone IFD, ogromne długości i liczniki kończą się szybko', () {
      final looped = exifWithGps();
      // Wskaźnik następnego IFD0 na samego siebie.
      final count = looped[8] << 8 | looped[9];
      final next = 8 + 2 + 12 * count;
      looped.setRange(next, next + 4, u32(8));
      final cases = <Uint8List>[
        insertSegments(fixture('plain.jpg'), [exifSegment(looped)]),
        concat([
          box('ftyp', ascii('isom')),
          u32(0xFFFFFFFF),
          ascii('moov'),
          List.filled(32, 0),
        ]),
        concat([
          box('ftyp', ascii('isom')),
          box('moov', concat([u32(1), ascii('udta'), u32(0x7FFFFFFF), u32(0)])),
        ]),
        concat([
          fixture('plain.png').sublist(0, 33),
          u32(0x7FFFFFF0),
          ascii('eXIf'),
        ]),
        insertSegments(fixture('plain.jpg'), [
          segment(
            0xE1,
            concat([ascii('Exif\x00\x00MM'), u16(42), u32(0xFFFFFFF0)]),
          ),
        ]),
        stripTestXmpBomb(),
      ];
      for (final input in cases) {
        final watch = Stopwatch()..start();
        final plan = planLocationRemoval(MemoryBytes(input), name: 'x.jpg');
        expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
        for (final patch in plan.patches) {
          expect(patch.end, lessThanOrEqualTo(input.length));
        }
      }
    });
  });

  test(
    'losowo uszkodzone pliki: bez zawieszenia, wyjątku i zmian poza plikiem',
    () {
      final samples = <(String, Uint8List)>[
        ('a.jpg', richJpeg()),
        ('a.jpg', mpfJpeg()),
        ('a.jpg', motionPhoto()),
        ('a.png', richPng()),
        ('a.webp', richWebp()),
        ('a.heic', syntheticHeif()),
        ('a.mp4', syntheticMovie(telemetry: List.filled(64, 9))),
        ('a.avif', fixture('gps.avif')),
        ('a.mov', fixture('gps.mov')),
        ('a.tif', exifWithGps()),
      ];
      final random = Random(44);
      final watch = Stopwatch()..start();
      var runs = 0;
      for (final (name, sample) in samples) {
        for (var round = 0; round < 150; round++) {
          final data = Uint8List.fromList(sample);
          final mutations = 1 + random.nextInt(6);
          for (var m = 0; m < mutations; m++) {
            final at = random.nextInt(data.length);
            switch (random.nextInt(4)) {
              case 0:
                data[at] = random.nextInt(256);
              case 1:
                data[at] ^= 1 << random.nextInt(8);
              case 2:
                final v = [0xFF, 0x7F, 0x00][random.nextInt(3)];
                for (var k = 0; k < 4 && at + k < data.length; k++) {
                  data[at + k] = k == 0 ? v : (v == 0x7F ? 0xFF : v);
                }
              default:
                data[at] = 0;
            }
          }
          final input = random.nextInt(5) == 0
              ? data.sublist(0, random.nextInt(data.length) + 1)
              : data;
          final result = stripLocationInMemory(input, name: name);
          runs++;
          if (result.status == LocationStripStatus.cleaned) {
            expect(result.bytes!.length, input.length);
            expect(containsLocationMarker(result.bytes!), isFalse);
          }
        }
      }
      expect(runs, samples.length * 150);
      expect(watch.elapsed, lessThan(const Duration(minutes: 2)));
    },
  );

  group('pomocnicze', () {
    test('MD5: wektory z RFC 1321', () {
      expect(md5Hex(<int>[]), 'D41D8CD98F00B204E9800998ECF8427E');
      expect(md5Hex(ascii('abc')), '900150983CD24FB0D6963F7D28E17F72');
      expect(
        md5Hex(ascii('1234567890' * 8)),
        '57EDF4A22BE3C955AC49DA2E2107B67A',
      );
    });

    test('inflate: to samo co zlib', () {
      final random = Random(1);
      for (final size in [0, 1, 100, 70000]) {
        final data = Uint8List.fromList([
          for (var i = 0; i < size; i++) random.nextInt(4) + 0x61,
        ]);
        expect(inflateZlib(Uint8List.fromList(zlib.encode(data))), data);
      }
      expect(
        () => inflateZlib(
          Uint8List.fromList(zlib.encode(List.filled(5000, 1))),
          limit: 100,
        ),
        throwsA(isA<Object>()),
      );
    });
  });
}

/// XMP z głęboko zagnieżdżonymi elementami (ponad limit głębokości).
Uint8List stripTestXmpBomb() => insertSegments(fixture('plain.jpg'), [
  xmpSegment('<a>${'<b>' * 5000}GPSLatitude${'</b>' * 5000}</a>'),
]);
