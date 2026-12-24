import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutchat/src/room/content/frame_image.dart';
import 'package:flutter_test/flutter_test.dart';

const _red = (255, 0, 0);
const _blue = (0, 0, 255);
const _green = (0, 255, 0);
const _white = (255, 255, 255);

/// Obraz BGR0 z wierszami [stride] bajtów (jak `screenshot-raw` mpv).
Uint8List _bgra(List<List<(int, int, int)>> rows, {required int stride}) {
  final bytes = Uint8List(stride * rows.length);
  for (var y = 0; y < rows.length; y++) {
    for (var x = 0; x < rows[y].length; x++) {
      final (r, g, b) = rows[y][x];
      bytes.setAll(y * stride + x * 4, [b, g, r, 0]);
    }
  }
  return bytes;
}

/// Rozmiar i piksele (r, g, b) obrazu PNG.
Future<(int, int, List<List<(int, int, int)>>)> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final pixels = [
    for (var y = 0; y < image.height; y++)
      [
        for (var x = 0; x < image.width; x++)
          (
            data.getUint8((y * image.width + x) * 4),
            data.getUint8((y * image.width + x) * 4 + 1),
            data.getUint8((y * image.width + x) * 4 + 2),
          ),
      ],
  ];
  return (image.width, image.height, pixels);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // R R B B
  // G G W W
  final source = _bgra([
    [_red, _red, _blue, _blue],
    [_green, _green, _white, _white],
  ], stride: 20);

  Future<(int, int, List<List<(int, int, int)>>)> frame(
    int rotate, {
    int maxWidth = 640,
    int maxHeight = 360,
  }) => _decode(
    framePng(
      source,
      width: 4,
      height: 2,
      stride: 20,
      rotate: rotate,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    )!,
  );

  test(
    'bez obrotu: te same piksele, wiersze z wyrównaniem pominięte',
    () async {
      final (w, h, p) = await frame(0);
      expect((w, h), (4, 2));
      expect(p, [
        [_red, _red, _blue, _blue],
        [_green, _green, _white, _white],
      ]);
    },
  );

  test('obrót z metadanych filmu, zgodnie z ruchem wskazówek zegara', () async {
    final (w90, h90, p90) = await frame(90);
    expect((w90, h90), (2, 4));
    expect(
      [p90[0], p90[3]],
      [
        [_green, _red],
        [_white, _blue],
      ],
    );

    final (_, _, p180) = await frame(180);
    expect(p180[0], [_white, _white, _green, _green]);

    final (w270, h270, p270) = await frame(270);
    expect((w270, h270), (2, 4));
    expect(
      [p270[0], p270[3]],
      [
        [_blue, _white],
        [_red, _green],
      ],
    );
  });

  test('zmniejszenie do prostokąta po obrocie, ze średnią pikseli', () async {
    final (w, h, p) = await frame(0, maxWidth: 2, maxHeight: 2);
    expect((w, h), (2, 1));
    expect(p[0][0], (127, 127, 0));
    expect(p[0][1], (127, 127, 255));

    // Pionowy po obrocie: ogranicza wysokość.
    final (wr, hr, _) = await frame(90, maxHeight: 2);
    expect((wr, hr), (1, 2));
  });

  test('bajty krótsze niż obraz: bez klatki', () {
    expect(
      framePng(
        Uint8List(10),
        width: 4,
        height: 2,
        stride: 16,
        rotate: 0,
        maxWidth: 640,
        maxHeight: 360,
      ),
      isNull,
    );
  });
}
