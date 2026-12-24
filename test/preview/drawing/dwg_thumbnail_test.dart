import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutchat/src/preview/drawing/dwg_thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/dwg_writer.dart';

/// Najmniejszy poprawny PNG (1 × 1).
final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  test('wersja z pierwszych sześciu znaków', () {
    Uint8List b(String s) => Uint8List.fromList([...latin1.encode(s), 0, 0]);
    expect(dwgVersion(b('AC1032')), 'AC1032');
    expect(dwgVersion(b('AC1.50')), 'AC1.50');
    expect(dwgVersion(b('AC10')), isNull);
    expect(dwgVersion(b('MZ\x90\x00\x03\x00')), isNull);
    expect(dwgVersion(b('ACAD18')), isNull);
    expect(readDwgThumbnail(b('PK\x03\x04ab')).kind, DwgThumbnailKind.damaged);
  });

  testWidgets('BMP: dopisany nagłówek pliku, obraz się dekoduje', (
    tester,
  ) async {
    final t = readDwgThumbnail(testDwg(bmp: testDib(90, 60)));
    expect(t.version, 'AC1032');
    expect(t.kind, DwgThumbnailKind.image);
    expect(t.png, isFalse);
    final image = t.image!;
    expect(ascii.decode(image.sublist(0, 2)), 'BM');
    expect(
      ByteData.sublistView(image).getUint32(2, Endian.little),
      image.length,
    );
    expect(
      ByteData.sublistView(image).getUint32(10, Endian.little),
      14 + 40 + 1024,
    );
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(image);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 90);
      expect(frame.image.height, 60);
      // Lewy górny piksel to obrys w kolorze 1 palety (czerwony).
      final data = (await frame.image.toByteData())!;
      expect(
        [data.getUint8(0), data.getUint8(1), data.getUint8(2)],
        [200, 0, 0],
      );
      frame.image.dispose();
      codec.dispose();
    });
  });

  test('PNG ma pierwszeństwo przed BMP (nowsze wersje)', () {
    final t = readDwgThumbnail(testDwg(bmp: testDib(8, 8), png: _png));
    expect(t.kind, DwgThumbnailKind.image);
    expect(t.png, isTrue);
    expect(t.image, _png);
  });

  test('PNG o ogromnych wymiarach: uszkodzona, nie do dekodera', () {
    // Nagłówek IHDR mówi 16000 × 16000: gigabajt pikseli z małego pliku.
    final huge = Uint8List.fromList(_png);
    ByteData.sublistView(huge)
      ..setUint32(16, 16000)
      ..setUint32(20, 16000);
    final t = readDwgThumbnail(testDwg(png: huge));
    expect(t.kind, DwgThumbnailKind.damaged);
    expect(t.image, isNull);
    // Z poprawną miniaturą BMP obok pokazujemy BMP.
    final both = readDwgThumbnail(testDwg(bmp: testDib(8, 8), png: huge));
    expect(both.kind, DwgThumbnailKind.image);
    expect(both.png, isFalse);
  });

  test('tylko WMF, brak obrazu, wskaźnik zerowy', () {
    expect(readDwgThumbnail(testDwg(wmf: true)).kind, DwgThumbnailKind.wmfOnly);
    expect(readDwgThumbnail(testDwg()).kind, DwgThumbnailKind.none);
    expect(
      readDwgThumbnail(testDwg(header: false)).kind,
      DwgThumbnailKind.none,
    );
    expect(
      readDwgThumbnail(testDwg(bmp: testDib(8, 8), address: 0)).kind,
      DwgThumbnailKind.none,
    );
  });

  test('stare wersje bez miniatury w znanym miejscu', () {
    final t = readDwgThumbnail(testDwg(version: 'AC1009', bmp: testDib(8, 8)));
    expect(t.kind, DwgThumbnailKind.unsupportedVersion);
    expect(t.version, 'AC1009');
  });

  test(
    'uszkodzone: wartownik, adres poza plikiem, rozmiar poza plikiem, zły BMP',
    () {
      expect(
        readDwgThumbnail(testDwg(bmp: testDib(8, 8), breakSentinel: true)).kind,
        DwgThumbnailKind.damaged,
      );
      expect(
        readDwgThumbnail(testDwg(bmp: testDib(8, 8), address: 0x7FFFFFF0)).kind,
        DwgThumbnailKind.damaged,
      );
      expect(
        readDwgThumbnail(testDwg(bmp: testDib(8, 8), address: 0xFFFFFFFF)).kind,
        DwgThumbnailKind.damaged,
      );
      expect(
        readDwgThumbnail(testDwg(bmp: testDib(8, 8), bmpSizeOverride: 1 << 30))
            .kind,
        DwgThumbnailKind.damaged,
      );
      final dib = testDib(8, 8);
      ByteData.sublistView(dib)
          .setUint16(14, 7, Endian.little); // 7 bitów na piksel
      expect(
        readDwgThumbnail(testDwg(bmp: dib)).kind,
        DwgThumbnailKind.damaged,
      );
      final huge = testDib(8, 8);
      ByteData.sublistView(huge).setInt32(4, 100000, Endian.little);
      expect(
        readDwgThumbnail(testDwg(bmp: huge)).kind,
        DwgThumbnailKind.damaged,
      );
      // Nagłówek mówi 8 × 8, pikseli za mało.
      expect(
        readDwgThumbnail(
          testDwg(bmp: Uint8List.sublistView(testDib(8, 8), 0, 40 + 1024 + 20)),
        ).kind,
        DwgThumbnailKind.damaged,
      );
    },
  );

  test('ucięty w każdym miejscu i losowe bajty: bez wyjątków', () {
    final full = testDwg(bmp: testDib(16, 16), png: _png, wmf: true);
    for (var cut = 0; cut <= full.length; cut++) {
      final t = readDwgThumbnail(Uint8List.sublistView(full, 0, cut));
      if (t.kind == DwgThumbnailKind.image) {
        expect(t.image!.length, lessThanOrEqualTo(14 + cut));
      }
    }
    final random = math.Random(5);
    for (var i = 0; i < 3000; i++) {
      final bytes = Uint8List.fromList(full);
      for (var k = 0; k < 1 + random.nextInt(8); k++) {
        bytes[6 + random.nextInt(bytes.length - 6)] = random.nextInt(256);
      }
      readDwgThumbnail(bytes);
    }
    for (var i = 0; i < 2000; i++) {
      final bytes = Uint8List.fromList([
        ...ascii.encode('AC1018'),
        ...List.generate(random.nextInt(600), (_) => random.nextInt(256)),
      ]);
      readDwgThumbnail(bytes);
    }
  });
}
