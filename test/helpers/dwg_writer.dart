import 'dart:typed_data';

/// Nagłówek DWG z sekcją obrazu (publiczna specyfikacja: adres danych obrazu pod 0x0D,
/// wartownik, rozmiar, liczba wpisów, wpisy: rodzaj, położenie, rozmiar). Reszta pliku to
/// zera: podgląd i tak czyta tylko miniaturę.
Uint8List testDwg({
  String version = 'AC1032',
  Uint8List? bmp,
  Uint8List? png,
  bool wmf = false,
  bool header = true,
  int? address,
  bool breakSentinel = false,
  int? bmpSizeOverride,
}) {
  final entries = <(int, Uint8List)>[
    if (header) (1, Uint8List(80)),
    if (bmp != null) (2, bmp),
    if (wmf) (3, Uint8List(64)),
    if (png != null) (6, png),
  ];
  const imageAt = 0x100;
  final tableSize = 16 + 4 + 1 + entries.length * 9;
  var dataAt = imageAt + tableSize;
  final out = BytesBuilder()..add(version.codeUnits);
  final head = Uint8List(imageAt - 6);
  final hd = ByteData.sublistView(head);
  // 0x0D w pliku to 0x07 w tej tablicy (po sześciu znakach wersji).
  hd.setUint32(
    0x0D - 6,
    address ?? (entries.isEmpty && !header ? 0 : imageAt),
    Endian.little,
  );
  out.add(head);
  final table = BytesBuilder()
    ..add([
      0x1F, 0x25, 0x6D, 0x07, 0xD4, 0x36, 0x28, 0x28, //
      0x9D, 0x57, 0xCA, 0x3F, 0x9D, 0x44, 0x10, if (breakSentinel) 0 else 0x2B,
    ]);
  final total = entries.fold(0, (a, e) => a + e.$2.length);
  final size = ByteData(4)..setUint32(0, tableSize + total, Endian.little);
  table
    ..add(size.buffer.asUint8List())
    ..addByte(entries.length);
  for (final (code, data) in entries) {
    final e = ByteData(9)
      ..setUint8(0, code)
      ..setUint32(1, dataAt, Endian.little)
      ..setUint32(
        5,
        code == 2 && bmpSizeOverride != null ? bmpSizeOverride : data.length,
        Endian.little,
      );
    table.add(e.buffer.asUint8List());
    dataAt += data.length;
  }
  out.add(table.takeBytes());
  for (final (_, data) in entries) {
    out.add(data);
  }
  // Ogon pliku (sekcje rysunku, których nie czytamy).
  out.add(Uint8List(256));
  return out.takeBytes();
}

/// Obraz BMP 8-bitowy z paletą, bez 14-bajtowego nagłówka pliku (tak jak w DWG): biały
/// prostokąt z obrysem, przekątną i okręgiem w kolorze 1 palety.
Uint8List testDib(int width, int height) {
  final stride = (width + 3) & ~3;
  const palette = 256;
  final out = Uint8List(40 + palette * 4 + stride * height);
  final d = ByteData.sublistView(out)
    ..setUint32(0, 40, Endian.little)
    ..setInt32(4, width, Endian.little)
    ..setInt32(8, height, Endian.little)
    ..setUint16(12, 1, Endian.little)
    ..setUint16(14, 8, Endian.little)
    ..setUint32(16, 0, Endian.little)
    ..setUint32(20, stride * height, Endian.little)
    ..setUint32(32, 0, Endian.little);
  // Paleta BGRA: 0 biały, 1 czerwony, 2 niebieski.
  void color(int i, int r, int g, int b) {
    d
      ..setUint8(40 + i * 4, b)
      ..setUint8(41 + i * 4, g)
      ..setUint8(42 + i * 4, r);
  }

  color(0, 255, 255, 255);
  color(1, 200, 0, 0);
  color(2, 0, 60, 200);
  const pixels = 40 + 256 * 4;
  final cx = width / 2, cy = height / 2, r = height / 3;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final border = x < 2 || y < 2 || x >= width - 2 || y >= height - 2;
      final diagonal = (x * height / width - y).abs() < 1.2;
      final dist = (x - cx) * (x - cx) + (y - cy) * (y - cy);
      final ring = (dist - r * r).abs() < r * 2.2;
      out[pixels + y * stride + x] = border || diagonal ? 1 : (ring ? 2 : 0);
    }
  }
  return out;
}
