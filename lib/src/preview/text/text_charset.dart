import 'dart:typed_data';

/// Kodowanie pliku tekstowego w podglądzie (MED-13).
enum TextCharset {
  utf8,
  utf16le,
  utf16be,

  /// Windows-1250 (Europa Środkowa, Windows).
  windows1250,

  /// ISO-8859-2 (Latin-2).
  iso88592;

  /// Ile bajtów ma najkrótszy znak (granice wierszy w UTF-16 są parzyste).
  int get unit => this == utf16le || this == utf16be ? 2 : 1;
}

/// Rozpoznane kodowanie i długość znacznika BOM na początku pliku (0, gdy go nie ma).
typedef DetectedCharset = ({TextCharset charset, int bom});

/// Ile bajtów z początku pliku ogląda rozpoznawanie kodowania.
const charsetSampleBytes = 1 << 20;

/// Rozpoznaje kodowanie po znaczniku BOM, a bez niego po treści: UTF-16 (dużo zer na co
/// drugim bajcie), poprawne UTF-8, a w pozostałych przypadkach Windows-1250 albo ISO-8859-2
/// według liter, które w tych kodowaniach mają różne bajty. Przy remisie Windows-1250.
DetectedCharset detectCharset(Uint8List bytes) {
  final n = bytes.length;
  if (n >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
    return (charset: TextCharset.utf8, bom: 3);
  }
  if (n >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return (charset: TextCharset.utf16le, bom: 2);
  }
  if (n >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return (charset: TextCharset.utf16be, bom: 2);
  }
  final end = n < charsetSampleBytes ? n : charsetSampleBytes;
  final utf16 = _guessUtf16(bytes, end);
  if (utf16 != null) return (charset: utf16, bom: 0);
  if (isValidUtf8(bytes, 0, end, allowTruncatedEnd: end < n)) {
    return (charset: TextCharset.utf8, bom: 0);
  }
  return (charset: _guessSingleByte(bytes, end), bom: 0);
}

/// Tekst UTF-16 bez BOM: znaki ASCII mają zero na jednym z dwóch bajtów.
TextCharset? _guessUtf16(Uint8List bytes, int end) {
  final pairs = end ~/ 2;
  if (pairs < 2) return null;
  var evenZeros = 0;
  var oddZeros = 0;
  for (var i = 0; i + 1 < end; i += 2) {
    if (bytes[i] == 0) evenZeros++;
    if (bytes[i + 1] == 0) oddZeros++;
  }
  // Zera prawie tylko po jednej stronie: tekst binarny ma je rozrzucone.
  if (oddZeros > pairs * 0.3 && evenZeros < pairs * 0.05) {
    return TextCharset.utf16le;
  }
  if (evenZeros > pairs * 0.3 && oddZeros < pairs * 0.05) {
    return TextCharset.utf16be;
  }
  return null;
}

/// Bajty polskich liter w Windows-1250, których ISO-8859-2 tak nie zapisuje (ą Ą ś Ś ź Ź),
/// i odwrotnie. Ł, ł, Ż, ż, ó, ę, ć, ń mają w obu te same bajty.
const _windowsLetters = {0xB9, 0xA5, 0x9C, 0x8C, 0x9F, 0x8F};
const _isoLetters = {0xB1, 0xA1, 0xB6, 0xA6, 0xBC, 0xAC};

TextCharset _guessSingleByte(Uint8List bytes, int end) {
  var windows = 0;
  var iso = 0;
  for (var i = 0; i < end; i++) {
    final b = bytes[i];
    if (b < 0x80) continue;
    if (_windowsLetters.contains(b)) {
      windows++;
    } else if (_isoLetters.contains(b)) {
      iso++;
    } else if (b < 0xA0) {
      // 0x80–0x9F to w ISO-8859-2 znaki sterujące, w Windows-1250 litery i interpunkcja.
      windows++;
    }
  }
  return iso > windows ? TextCharset.iso88592 : TextCharset.windows1250;
}

/// Czy bajty [start, end) to poprawne UTF-8 (bez nadmiarowych zapisów, surogatów i znaków
/// ponad U+10FFFF). Z [allowTruncatedEnd] znak urwany na końcu próbki nie jest błędem.
bool isValidUtf8(
  Uint8List bytes,
  int start,
  int end, {
  bool allowTruncatedEnd = false,
}) {
  var i = start;
  while (i < end) {
    final b = bytes[i];
    if (b < 0x80) {
      i++;
      continue;
    }
    final len = _utf8Length(b);
    if (len == 0) return false;
    if (i + len > end) return allowTruncatedEnd && _validPrefix(bytes, i, end);
    if (_utf8At(bytes, i, len) < 0) return false;
    i += len;
  }
  return true;
}

bool _validPrefix(Uint8List bytes, int i, int end) {
  for (var j = i + 1; j < end; j++) {
    if (bytes[j] & 0xC0 != 0x80) return false;
  }
  return true;
}

/// Długość znaku UTF-8 po pierwszym bajcie; 0 dla bajtu, który nie może zaczynać znaku.
int _utf8Length(int b) {
  if (b < 0x80) return 1;
  if (b >= 0xC2 && b <= 0xDF) return 2;
  if (b >= 0xE0 && b <= 0xEF) return 3;
  if (b >= 0xF0 && b <= 0xF4) return 4;
  return 0;
}

/// Znak UTF-8 o długości [len] od [i]; -1, gdy zapis jest błędny.
int _utf8At(Uint8List bytes, int i, int len) {
  final b = bytes[i];
  switch (len) {
    case 2:
      final c1 = bytes[i + 1];
      if (c1 & 0xC0 != 0x80) return -1;
      return (b & 0x1F) << 6 | (c1 & 0x3F);
    case 3:
      final c1 = bytes[i + 1];
      final c2 = bytes[i + 2];
      if (c1 & 0xC0 != 0x80 || c2 & 0xC0 != 0x80) return -1;
      final cp = (b & 0x0F) << 12 | (c1 & 0x3F) << 6 | (c2 & 0x3F);
      if (cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF)) return -1;
      return cp;
    case 4:
      final c1 = bytes[i + 1];
      final c2 = bytes[i + 2];
      final c3 = bytes[i + 3];
      if (c1 & 0xC0 != 0x80 || c2 & 0xC0 != 0x80 || c3 & 0xC0 != 0x80) {
        return -1;
      }
      final cp =
          (b & 0x07) << 18 | (c1 & 0x3F) << 12 | (c2 & 0x3F) << 6 | (c3 & 0x3F);
      if (cp < 0x10000 || cp > 0x10FFFF) return -1;
      return cp;
  }
  return -1;
}

/// Znak zastępczy dla błędnych bajtów.
const replacementChar = 0xFFFD;

/// Odczytuje kolejne znaki z bajtów jednym sposobem dla podglądu, szukania i kolorowania:
/// każdy błędny bajt UTF-8 to jeden znak zastępczy, niesparowany surogat UTF-16 też.
final class CharReader {
  CharReader(this.bytes, this.charset, this.pos, this.end);

  final Uint8List bytes;
  final TextCharset charset;
  int pos;
  final int end;

  bool get hasMore => pos + charset.unit - 1 < end;

  /// Następny znak (punkt kodowy); przesuwa [pos].
  int next() {
    final b = bytes[pos];
    switch (charset) {
      case TextCharset.utf8:
        if (b < 0x80) {
          pos++;
          return b;
        }
        final len = _utf8Length(b);
        if (len == 0 || pos + len > end) {
          pos++;
          return replacementChar;
        }
        final cp = _utf8At(bytes, pos, len);
        if (cp < 0) {
          pos++;
          return replacementChar;
        }
        pos += len;
        return cp;
      case TextCharset.utf16le:
      case TextCharset.utf16be:
        final unit = _unit(pos);
        pos += 2;
        if (unit >= 0xD800 && unit <= 0xDBFF && pos + 1 < end) {
          final low = _unit(pos);
          if (low >= 0xDC00 && low <= 0xDFFF) {
            pos += 2;
            return 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00);
          }
        }
        if (unit >= 0xD800 && unit <= 0xDFFF) return replacementChar;
        return unit;
      case TextCharset.windows1250:
        pos++;
        return b < 0x80 ? b : windows1250High[b - 0x80];
      case TextCharset.iso88592:
        pos++;
        return b < 0xA0 ? b : iso88592High[b - 0xA0];
    }
  }

  int _unit(int i) => charset == TextCharset.utf16le
      ? bytes[i] | bytes[i + 1] << 8
      : bytes[i] << 8 | bytes[i + 1];
}

/// Tekst z bajtów [start, end) w kodowaniu [charset] (błędne bajty jako U+FFFD).
String decodeText(Uint8List bytes, int start, int end, TextCharset charset) {
  final reader = CharReader(bytes, charset, start, end);
  final codes = <int>[];
  while (reader.hasMore) {
    codes.add(reader.next());
  }
  return String.fromCharCodes(codes);
}

/// Windows-1250, bajty 0x80–0xFF. Bajty bez znaku (0x81, 0x83, 0x88, 0x90, 0x98) to U+FFFD.
const windows1250High = <int>[
  // 0x80
  0x20AC, 0xFFFD, 0x201A, 0xFFFD, 0x201E, 0x2026, 0x2020, 0x2021,
  0xFFFD, 0x2030, 0x0160, 0x2039, 0x015A, 0x0164, 0x017D, 0x0179,
  // 0x90
  0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0xFFFD, 0x2122, 0x0161, 0x203A, 0x015B, 0x0165, 0x017E, 0x017A,
  // 0xA0
  0x00A0, 0x02C7, 0x02D8, 0x0141, 0x00A4, 0x0104, 0x00A6, 0x00A7,
  0x00A8, 0x00A9, 0x015E, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x017B,
  // 0xB0
  0x00B0, 0x00B1, 0x02DB, 0x0142, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x0105, 0x015F, 0x00BB, 0x013D, 0x02DD, 0x013E, 0x017C,
  // 0xC0
  0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7,
  0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
  // 0xD0
  0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7,
  0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
  // 0xE0
  0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7,
  0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
  // 0xF0
  0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7,
  0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
];

/// ISO-8859-2, bajty 0xA0–0xFF (0x80–0x9F to znaki sterujące C1, jak w Latin-1).
const iso88592High = <int>[
  // 0xA0
  0x00A0, 0x0104, 0x02D8, 0x0141, 0x00A4, 0x013D, 0x015A, 0x00A7,
  0x00A8, 0x0160, 0x015E, 0x0164, 0x0179, 0x00AD, 0x017D, 0x017B,
  // 0xB0
  0x00B0, 0x0105, 0x02DB, 0x0142, 0x00B4, 0x013E, 0x015B, 0x02C7,
  0x00B8, 0x0161, 0x015F, 0x0165, 0x017A, 0x02DD, 0x017E, 0x017C,
  // 0xC0
  0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7,
  0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
  // 0xD0
  0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7,
  0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
  // 0xE0
  0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7,
  0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
  // 0xF0
  0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7,
  0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
];

/// Czy próbka wygląda na tekst w [charset]: bez zera (poza UTF-16) i z niewielką liczbą
/// znaków sterujących innych niż tabulator, nowy wiersz, powrót karetki, nowa strona i ESC.
/// Plik binarny (obraz, archiwum) pod rozszerzeniem `.txt` nie trafia do podglądu tekstu.
bool looksLikeText(Uint8List bytes, int start, int end, TextCharset charset) {
  final reader = CharReader(bytes, charset, start, end);
  var count = 0;
  var control = 0;
  var replaced = 0;
  while (reader.hasMore && count < 65536) {
    final cp = reader.next();
    count++;
    if (cp == 0) return false;
    if (cp < 0x20 && cp != 0x09 && cp != 0x0A && cp != 0x0D && cp != 0x0C) {
      if (cp != 0x1B) control++;
    } else if (cp >= 0x80 && cp < 0xA0) {
      control++;
    } else if (cp == replacementChar) {
      replaced++;
    }
  }
  if (count == 0) return true;
  return control * 100 <= count && replaced * 20 <= count;
}
