import 'dart:typed_data';

/// Rodzaj miniatury w pliku DWG.
enum DwgThumbnailKind {
  /// Obraz BMP (bez nagłówka pliku; dopisujemy go) albo PNG.
  image,

  /// Plik ma tylko miniaturę WMF, której nie pokazujemy.
  wmfOnly,

  /// Brak miniatury (wskaźnik zerowy albo pusta sekcja).
  none,

  /// Wskaźnik, wartownik albo rozmiary nie zgadzają się z plikiem.
  damaged,

  /// Wersja bez miniatury w znanym miejscu (sprzed R13).
  unsupportedVersion,
}

/// Wynik odczytu nagłówka DWG: wersja z pierwszych sześciu znaków i miniatura.
final class DwgThumbnail {
  const DwgThumbnail(this.version, this.kind, {this.image, this.png = false});

  /// Np. `AC1032`; null, gdy początek pliku nie wygląda na DWG.
  final String? version;
  final DwgThumbnailKind kind;

  /// Bajty obrazu gotowe do dekodera (BMP z nagłówkiem pliku albo PNG).
  final Uint8List? image;
  final bool png;
}

/// Wartownik początku danych obrazu (publiczna specyfikacja formatu DWG, „Image data”).
const _startSentinel = [
  0x1F, 0x25, 0x6D, 0x07, 0xD4, 0x36, 0x28, 0x28, //
  0x9D, 0x57, 0xCA, 0x3F, 0x9D, 0x44, 0x10, 0x2B,
];

/// Największa miniatura, którą przyjmiemy (wymiary BMP i PNG).
const _maxSide = 4096;

/// Wersja DWG z sześciu pierwszych bajtów; null, gdy to nie jest DWG.
String? dwgVersion(Uint8List bytes) {
  if (bytes.length < 6) return null;
  final b = bytes;
  final prefix = b[0] == 0x41 && b[1] == 0x43; // „AC”
  if (!prefix) return null;
  for (var i = 2; i < 6; i++) {
    final c = b[i];
    final ok = (c >= 0x30 && c <= 0x39) || c == 0x2E;
    if (!ok) return null;
  }
  return String.fromCharCodes(b, 0, 6);
}

/// Miniatura z pliku DWG. Od R13 (`AC1012`) adres danych obrazu jest pod 0x0D; dane zaczyna
/// wartownik, potem rozmiar, liczba wpisów i wpisy (rodzaj, położenie, rozmiar): 1 nagłówek,
/// 2 BMP, 3 WMF, 6 PNG. Każde położenie i rozmiar są sprawdzane z długością pliku.
DwgThumbnail readDwgThumbnail(Uint8List bytes) {
  final version = dwgVersion(bytes);
  if (version == null) {
    return const DwgThumbnail(null, DwgThumbnailKind.damaged);
  }
  final number = int.tryParse(version.substring(2));
  if (number == null || number < 1012) {
    return DwgThumbnail(version, DwgThumbnailKind.unsupportedVersion);
  }
  if (bytes.length < 0x11) {
    return DwgThumbnail(version, DwgThumbnailKind.damaged);
  }
  final data = ByteData.sublistView(bytes);
  final address = data.getUint32(0x0D, Endian.little);
  if (address == 0) return DwgThumbnail(version, DwgThumbnailKind.none);
  // Wartownik, rozmiar (4) i liczba wpisów (1).
  if (address < 0x11 || address + 16 + 5 > bytes.length) {
    return DwgThumbnail(version, DwgThumbnailKind.damaged);
  }
  for (var i = 0; i < 16; i++) {
    if (bytes[address + i] != _startSentinel[i]) {
      return DwgThumbnail(version, DwgThumbnailKind.damaged);
    }
  }
  var at = address + 16;
  final overall = data.getUint32(at, Endian.little);
  at += 4;
  final count = bytes[at];
  at += 1;
  if (count == 0) return DwgThumbnail(version, DwgThumbnailKind.none);
  if (overall > bytes.length || count > 16 || at + count * 9 > bytes.length) {
    return DwgThumbnail(version, DwgThumbnailKind.damaged);
  }
  Uint8List? bmp, png;
  var wmf = false;
  var damaged = false;
  for (var i = 0; i < count; i++) {
    final code = bytes[at];
    final start = data.getUint32(at + 1, Endian.little);
    final size = data.getUint32(at + 5, Endian.little);
    at += 9;
    if (code != 2 && code != 3 && code != 6) continue;
    if (size == 0) continue;
    if (start >= bytes.length || size > bytes.length - start) {
      damaged = true;
      continue;
    }
    final view = Uint8List.sublistView(bytes, start, start + size);
    switch (code) {
      case 2:
        bmp = _bmpFile(view);
        if (bmp == null) damaged = true;
      case 3:
        wmf = true;
      case 6:
        if (_isPng(view)) {
          png = Uint8List.fromList(view);
        } else {
          damaged = true;
        }
    }
  }
  if (png != null) {
    return DwgThumbnail(version, DwgThumbnailKind.image, image: png, png: true);
  }
  if (bmp != null) {
    return DwgThumbnail(version, DwgThumbnailKind.image, image: bmp);
  }
  if (damaged) return DwgThumbnail(version, DwgThumbnailKind.damaged);
  if (wmf) return DwgThumbnail(version, DwgThumbnailKind.wmfOnly);
  return DwgThumbnail(version, DwgThumbnailKind.none);
}

/// Podpis PNG i nagłówek IHDR z wymiarami w granicach [_maxSide]: obraz 16000 × 16000
/// mieści się w ćwierć megabajta pliku, a po zdekodowaniu zajmuje gigabajt.
bool _isPng(Uint8List b) {
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  // Podpis, długość i nazwa IHDR, szerokość, wysokość.
  if (b.length < 24) return false;
  for (var i = 0; i < 8; i++) {
    if (b[i] != signature[i]) return false;
  }
  if (b[12] != 0x49 || b[13] != 0x48 || b[14] != 0x44 || b[15] != 0x52) {
    return false;
  }
  final d = ByteData.sublistView(b);
  final width = d.getUint32(16);
  final height = d.getUint32(20);
  return width > 0 && width <= _maxSide && height > 0 && height <= _maxSide;
}

/// BMP z samym nagłówkiem obrazu (BITMAPINFOHEADER i dalej) jako pełny plik BMP: dopisany
/// 14-bajtowy nagłówek pliku z położeniem pikseli. null, gdy nagłówek obrazu jest błędny.
Uint8List? _bmpFile(Uint8List dib) {
  if (dib.length < 40) return null;
  final d = ByteData.sublistView(dib);
  final headerSize = d.getUint32(0, Endian.little);
  if (!const {40, 52, 56, 108, 124}.contains(headerSize) ||
      headerSize > dib.length) {
    return null;
  }
  final width = d.getInt32(4, Endian.little);
  final height = d.getInt32(8, Endian.little);
  final planes = d.getUint16(12, Endian.little);
  final bits = d.getUint16(14, Endian.little);
  final compression = d.getUint32(16, Endian.little);
  final colorsUsed = d.getUint32(32, Endian.little);
  if (planes != 1 ||
      width <= 0 ||
      width > _maxSide ||
      height == 0 ||
      height.abs() > _maxSide ||
      !const {1, 4, 8, 16, 24, 32}.contains(bits) ||
      compression > 3) {
    return null;
  }
  var palette = 0;
  if (bits <= 8) {
    palette = colorsUsed == 0 ? 1 << bits : colorsUsed;
    if (palette > 1 << bits) return null;
  }
  // Maski kolorów po krótkim nagłówku przy BI_BITFIELDS.
  final masks = compression == 3 && headerSize == 40 ? 12 : 0;
  final offset = headerSize + masks + palette * 4;
  if (offset > dib.length) return null;
  if (compression == 0 || compression == 3) {
    final stride = ((width * bits + 31) ~/ 32) * 4;
    if (offset + stride * height.abs() > dib.length) return null;
  }
  final out = Uint8List(14 + dib.length);
  final o = ByteData.sublistView(out);
  out[0] = 0x42; // „BM”
  out[1] = 0x4D;
  o
    ..setUint32(2, out.length, Endian.little)
    ..setUint32(10, 14 + offset, Endian.little);
  out.setRange(14, out.length, dib);
  return out;
}
