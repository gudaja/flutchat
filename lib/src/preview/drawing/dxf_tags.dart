import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/dxf_codepages.g.dart';

/// Początek binarnego DXF (22 bajty, razem z `\r\n\x1a\0`).
const dxfBinarySentinel = 'AutoCAD Binary DXF\r\n\x1a\x00';

/// Rodzaj wartości grupy DXF (publiczna dokumentacja DXF, „Group code value types”).
enum DxfValueKind { string, real, int16, int32, int64, boolean, binary }

/// Rodzaj wartości kodu grupy [code]; null dla kodu spoza dokumentacji.
DxfValueKind? dxfValueKind(int code) {
  if (code < 0) return null;
  if (code <= 9) return DxfValueKind.string;
  if (code <= 59) return DxfValueKind.real;
  if (code <= 79) return DxfValueKind.int16;
  if (code <= 89) return null;
  if (code <= 99) return DxfValueKind.int32;
  if (code == 100 || code == 101 || code == 102 || code == 105) {
    return DxfValueKind.string;
  }
  if (code < 110) return null;
  if (code <= 149) return DxfValueKind.real;
  if (code < 160) return null;
  if (code <= 169) return DxfValueKind.int64;
  if (code <= 179) return DxfValueKind.int16;
  if (code < 210) return null;
  if (code <= 239) return DxfValueKind.real;
  if (code < 270) return null;
  if (code <= 289) return DxfValueKind.int16;
  if (code <= 299) return DxfValueKind.boolean;
  if (code <= 309) return DxfValueKind.string;
  if (code <= 319) return DxfValueKind.binary;
  if (code <= 369) return DxfValueKind.string;
  if (code <= 389) return DxfValueKind.int16;
  if (code <= 399) return DxfValueKind.string;
  if (code <= 409) return DxfValueKind.int16;
  if (code <= 419) return DxfValueKind.string;
  if (code <= 429) return DxfValueKind.int32;
  if (code <= 439) return DxfValueKind.string;
  if (code <= 459) return DxfValueKind.int32;
  if (code <= 469) return DxfValueKind.real;
  if (code <= 481) return DxfValueKind.string;
  if (code == 999) return DxfValueKind.string;
  if (code < 1000) return null;
  if (code == 1004) return DxfValueKind.binary;
  if (code <= 1009) return DxfValueKind.string;
  if (code <= 1059) return DxfValueKind.real;
  if (code <= 1070) return DxfValueKind.int16;
  if (code == 1071) return DxfValueKind.int32;
  return null;
}

/// Czy [bytes] to binarny DXF.
bool isBinaryDxf(Uint8List bytes) {
  if (bytes.length < dxfBinarySentinel.length) return false;
  for (var i = 0; i < dxfBinarySentinel.length; i++) {
    if (bytes[i] != dxfBinarySentinel.codeUnitAt(i)) return false;
  }
  return true;
}

/// Czy [bytes] wyglądają na DXF: binarny początek albo tekstowy, w którym pierwsza grupa
/// to `0` z `SECTION` (przed nią mogą być komentarze `999`).
bool looksLikeDxf(Uint8List bytes) {
  if (isBinaryDxf(bytes)) return true;
  final tags = DxfTokenizer(
    bytes.length > 4096 ? Uint8List.sublistView(bytes, 0, 4096) : bytes,
  );
  for (var i = 0; i < 64 && tags.next(); i++) {
    if (tags.code == 999) continue;
    return tags.code == 0 && tags.stringEquals('SECTION');
  }
  return false;
}

/// Grupy pliku DXF po kolei, bez kopiowania: [code], liczba w [number] (dla wartości
/// liczbowych) i położenie tekstu w [bytes] ([start]…[end]). Działa dla DXF tekstowego
/// (wiersze `\n`, `\r\n` albo `\r`) i binarnego (kody 1- albo 2-bajtowe).
final class DxfTokenizer {
  DxfTokenizer(this.bytes) : binary = isBinaryDxf(bytes) {
    if (binary) {
      pos = dxfBinarySentinel.length;
      // R12 ma kody jednobajtowe: po wartownikach od razu `0` i `S` z „SECTION”.
      _wideCodes =
          bytes.length > pos + 1 && bytes[pos] == 0 && bytes[pos + 1] == 0;
    } else if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      pos = 3;
    }
  }

  final Uint8List bytes;
  final bool binary;
  bool _wideCodes = true;

  /// Położenie następnej grupy w [bytes].
  int pos = 0;

  int code = -1;

  /// Wartość liczbowa grupy (NaN dla tekstu albo nieczytelnej liczby).
  double number = double.nan;
  int start = 0;
  int end = 0;

  /// Plik urwał się w środku grupy albo ma nieczytelny kod grupy.
  bool broken = false;

  bool get atEnd => pos >= bytes.length;

  /// Następna grupa; false na końcu pliku albo przy uszkodzeniu ([broken]).
  bool next() {
    if (broken || pos >= bytes.length) return false;
    return binary ? _nextBinary() : _nextText();
  }

  /// Wartość jako liczba całkowita (0, gdy jej nie ma).
  int get integer => number.isFinite ? number.truncate() : 0;

  bool stringEquals(String text) {
    var e = end;
    var s = start;
    // Tekstowe wartości mogą mieć spacje na brzegach (np. ` SECTION`).
    while (s < e && bytes[s] == 0x20) {
      s++;
    }
    while (e > s && (bytes[e - 1] == 0x20 || bytes[e - 1] == 0x09)) {
      e--;
    }
    if (e - s != text.length) return false;
    for (var i = 0; i < text.length; i++) {
      var b = bytes[s + i];
      // Bez rozróżniania wielkości liter (nazwy sekcji i typów bywają małymi).
      if (b >= 0x61 && b <= 0x7A) b -= 0x20;
      var t = text.codeUnitAt(i);
      if (t >= 0x61 && t <= 0x7A) t -= 0x20;
      if (b != t) return false;
    }
    return true;
  }

  /// Tekst ASCII grupy (nazwy sekcji, typów, zmiennych nagłówka) wielkimi literami.
  String upperAscii() {
    var s = start;
    var e = end;
    while (s < e && bytes[s] == 0x20) {
      s++;
    }
    while (e > s && (bytes[e - 1] == 0x20 || bytes[e - 1] == 0x09)) {
      e--;
    }
    final codes = Uint8List(e - s);
    for (var i = 0; i < codes.length; i++) {
      var b = bytes[s + i];
      if (b >= 0x61 && b <= 0x7A) b -= 0x20;
      codes[i] = b < 0x80 ? b : 0x3F;
    }
    return String.fromCharCodes(codes);
  }

  bool _nextText() {
    final n = bytes.length;
    var i = pos;
    // Kod grupy: liczba ze spacjami.
    while (i < n && (bytes[i] == 0x20 || bytes[i] == 0x09)) {
      i++;
    }
    if (i >= n) {
      pos = n;
      return false;
    }
    var negative = false;
    if (bytes[i] == 0x2D) {
      negative = true;
      i++;
    }
    var value = 0;
    var digits = 0;
    while (i < n && bytes[i] >= 0x30 && bytes[i] <= 0x39) {
      value = value * 10 + bytes[i] - 0x30;
      if (value > 100000) break;
      digits++;
      i++;
    }
    while (i < n && (bytes[i] == 0x20 || bytes[i] == 0x09)) {
      i++;
    }
    if (digits == 0 || (i < n && bytes[i] != 0x0A && bytes[i] != 0x0D)) {
      broken = true;
      return false;
    }
    i = _skipNewline(i);
    if (i >= n) {
      // Kod bez wartości: plik urwany.
      broken = true;
      pos = n;
      return false;
    }
    code = negative ? -value : value;
    start = i;
    while (i < n && bytes[i] != 0x0A && bytes[i] != 0x0D) {
      i++;
    }
    end = i;
    pos = _skipNewline(i);
    final kind = dxfValueKind(code);
    number =
        kind == null ||
            kind == DxfValueKind.string ||
            kind == DxfValueKind.binary
        ? double.nan
        : parseAsciiNumber(bytes, start, end);
    return true;
  }

  int _skipNewline(int at) {
    final n = bytes.length;
    var i = at;
    if (i < n && bytes[i] == 0x0D) i++;
    if (i < n && bytes[i] == 0x0A) i++;
    return i;
  }

  bool _nextBinary() {
    final n = bytes.length;
    var i = pos;
    int c;
    if (_wideCodes) {
      if (i + 2 > n) return _cut();
      c = bytes[i] | bytes[i + 1] << 8;
      i += 2;
    } else {
      if (i + 1 > n) return _cut();
      c = bytes[i++];
      if (c == 255) {
        if (i + 2 > n) return _cut();
        c = bytes[i] | bytes[i + 1] << 8;
        i += 2;
      }
    }
    if (c >= 0x8000) c -= 0x10000;
    final kind = dxfValueKind(c);
    if (kind == null) {
      broken = true;
      return false;
    }
    code = c;
    number = double.nan;
    final data = ByteData.sublistView(bytes);
    switch (kind) {
      case DxfValueKind.string:
        start = i;
        while (i < n && bytes[i] != 0) {
          i++;
        }
        if (i >= n) return _cut();
        end = i;
        i++;
      case DxfValueKind.real:
        if (i + 8 > n) return _cut();
        number = data.getFloat64(i, Endian.little);
        i += 8;
      case DxfValueKind.int16:
        if (i + 2 > n) return _cut();
        // Kody 280-289 bywają zapisane jednym bajtem: wtedy dwa bajty dałyby nieznany
        // następny kod grupy.
        if (c >= 280 &&
            c <= 289 &&
            !_validNextCode(i + 2) &&
            _validNextCode(i + 1)) {
          number = bytes[i].toDouble();
          i += 1;
        } else {
          number = data.getInt16(i, Endian.little).toDouble();
          i += 2;
        }
      case DxfValueKind.int32:
        if (i + 4 > n) return _cut();
        number = data.getInt32(i, Endian.little).toDouble();
        i += 4;
      case DxfValueKind.int64:
        if (i + 8 > n) return _cut();
        // Dokładność double wystarcza: to liczniki i znaczniki.
        number =
            data.getUint32(i, Endian.little) +
            data.getInt32(i + 4, Endian.little) * 4294967296.0;
        i += 8;
      case DxfValueKind.boolean:
        if (i + 1 > n) return _cut();
        // Zwykle jeden bajt; niektóre programy piszą dwa.
        if (!_validNextCode(i + 1) && _validNextCode(i + 2)) {
          number = (bytes[i] | bytes[i + 1] << 8).toDouble();
          i += 2;
        } else {
          number = bytes[i].toDouble();
          i += 1;
        }
      case DxfValueKind.binary:
        if (i + 1 > n) return _cut();
        final length = bytes[i];
        i++;
        if (i + length > n) return _cut();
        start = i;
        end = i + length;
        i += length;
    }
    pos = i;
    return true;
  }

  bool _validNextCode(int at) {
    final n = bytes.length;
    if (at >= n) return true;
    int c;
    if (_wideCodes) {
      if (at + 2 > n) return false;
      c = bytes[at] | bytes[at + 1] << 8;
    } else {
      c = bytes[at];
      if (c == 255) {
        if (at + 3 > n) return false;
        c = bytes[at + 1] | bytes[at + 2] << 8;
      }
    }
    if (c >= 0x8000) c -= 0x10000;
    return dxfValueKind(c) != null;
  }

  bool _cut() {
    broken = true;
    pos = bytes.length;
    return false;
  }
}

/// Liczba z tekstu ASCII `[start, end)` (spacje na brzegach, wykładnik `e`/`E`, przecinek nie);
/// NaN, gdy to nie jest liczba.
double parseAsciiNumber(Uint8List bytes, int start, int end) {
  var i = start;
  while (i < end && (bytes[i] == 0x20 || bytes[i] == 0x09)) {
    i++;
  }
  var e = end;
  while (e > i && (bytes[e - 1] == 0x20 || bytes[e - 1] == 0x09)) {
    e--;
  }
  if (i >= e) return double.nan;
  var negative = false;
  if (bytes[i] == 0x2D || bytes[i] == 0x2B) {
    negative = bytes[i] == 0x2D;
    i++;
  }
  var mantissa = 0;
  var digits = 0;
  var scale = 0;
  var any = false;
  while (i < e && bytes[i] >= 0x30 && bytes[i] <= 0x39) {
    if (digits < 17) {
      mantissa = mantissa * 10 + bytes[i] - 0x30;
      if (mantissa != 0) digits++;
    } else {
      scale++;
    }
    any = true;
    i++;
  }
  if (i < e && bytes[i] == 0x2E) {
    i++;
    while (i < e && bytes[i] >= 0x30 && bytes[i] <= 0x39) {
      if (digits < 17) {
        mantissa = mantissa * 10 + bytes[i] - 0x30;
        if (mantissa != 0) digits++;
        scale--;
      }
      any = true;
      i++;
    }
  }
  if (!any) return _slowNumber(bytes, start, end);
  if (i < e && (bytes[i] == 0x65 || bytes[i] == 0x45)) {
    i++;
    var expNegative = false;
    if (i < e && (bytes[i] == 0x2D || bytes[i] == 0x2B)) {
      expNegative = bytes[i] == 0x2D;
      i++;
    }
    var exp = 0;
    var expDigits = 0;
    while (i < e && bytes[i] >= 0x30 && bytes[i] <= 0x39) {
      if (exp < 100000) exp = exp * 10 + bytes[i] - 0x30;
      expDigits++;
      i++;
    }
    if (expDigits == 0) return double.nan;
    scale += expNegative ? -exp : exp;
  }
  if (i != e) return _slowNumber(bytes, start, end);
  double value;
  if (scale == 0) {
    value = mantissa.toDouble();
  } else if (scale > 0 && scale <= 22 && digits <= 15) {
    value = mantissa * _pow10[scale];
  } else if (scale < 0 && scale >= -22 && digits <= 15) {
    // Dzielenie przez dokładną potęgę 10 daje poprawnie zaokrąglony wynik.
    value = mantissa / _pow10[-scale];
  } else {
    return _slowNumber(bytes, start, end);
  }
  return negative ? -value : value;
}

final _pow10 = [for (var i = 0, v = 1.0; i <= 22; i++, v *= 10) v];

double _slowNumber(Uint8List bytes, int start, int end) {
  final text = latin1.decode(Uint8List.sublistView(bytes, start, end)).trim();
  return double.tryParse(text) ?? double.nan;
}

/// Zamiana bajtów tekstu z pliku na napis: UTF-8 od AutoCAD 2007 (`AC1021`), wcześniej
/// strona kodowa z `$DWGCODEPAGE`. Sekwencje `\U+XXXX` (znaki spoza strony kodowej) są
/// zamieniane zawsze.
final class DxfTextDecoder {
  DxfTextDecoder._(this._utf8, this._table, this.unsupported);

  /// Dekoder dla wersji [acadVersion] (np. `AC1015`) i strony kodowej [codepage].
  factory DxfTextDecoder.forFile({String? acadVersion, String? codepage}) {
    final version = _versionNumber(acadVersion);
    if (version >= 1021) return DxfTextDecoder._(true, null, false);
    final name = codepage?.trim().toLowerCase().replaceAll(' ', '');
    if (name == null || name.isEmpty) {
      // Bez nagłówka (np. minimalny DXF): poprawny UTF-8 albo Windows-1252.
      return DxfTextDecoder._(false, null, false);
    }
    if (name == 'utf8' || name == 'utf-8') {
      return DxfTextDecoder._(true, null, false);
    }
    final table = dxfCodepages[name] ?? dxfCodepages[_aliases[name] ?? ''];
    if (table != null) return DxfTextDecoder._(false, table, false);
    return DxfTextDecoder._(false, null, true);
  }

  static const _aliases = {
    'ansi_28591': 'iso8859-1',
    'ansi_28592': 'iso8859-2',
    'ansi_28595': 'iso8859-5',
    'ansi_28597': 'iso8859-7',
    'ansi_28599': 'iso8859-9',
    'cp1250': 'ansi_1250',
    'cp1251': 'ansi_1251',
    'cp1252': 'ansi_1252',
  };

  static int _versionNumber(String? version) {
    if (version == null || version.length < 6) return 0;
    return int.tryParse(version.substring(2, 6)) ?? 0;
  }

  final bool _utf8;
  final List<int>? _table;

  /// Strona kodowa z pliku jest nieznana (np. wielobajtowa): znaki spoza ASCII mogą być
  /// błędne.
  final bool unsupported;

  /// Czy wystąpił znak, którego nie dało się odczytać.
  bool sawInvalid = false;

  String decode(Uint8List bytes, int start, int end) {
    var ascii = true;
    var backslash = false;
    for (var i = start; i < end; i++) {
      final b = bytes[i];
      if (b >= 0x80) {
        ascii = false;
        break;
      }
      if (b == 0x5C) backslash = true;
    }
    String text;
    if (ascii) {
      text = String.fromCharCodes(bytes, start, end);
    } else if (_utf8) {
      text = utf8.decode(
        Uint8List.sublistView(bytes, start, end),
        allowMalformed: true,
      );
    } else if (_table case final table?) {
      final codes = Uint16List(end - start);
      for (var i = start; i < end; i++) {
        final b = bytes[i];
        codes[i - start] = b < 0x80 ? b : table[b - 0x80];
      }
      text = String.fromCharCodes(codes);
    } else {
      // Nieznana strona kodowa albo jej brak: poprawny UTF-8, inaczej Windows-1252.
      final view = Uint8List.sublistView(bytes, start, end);
      try {
        text = utf8.decode(view);
      } on FormatException {
        final table = dxfCodepages['ansi_1252']!;
        text = String.fromCharCodes(
          view.map((b) => b < 0x80 ? b : table[b - 0x80]),
        );
      }
    }
    if (!ascii && text.contains('�')) sawInvalid = true;
    if (!ascii) backslash = text.contains(r'\');
    return backslash ? unescapeDxfUnicode(text) : text;
  }
}

/// Zamienia `\U+XXXX` na znak (cztery cyfry szesnastkowe) i `\M+nXXXX` (znak wielobajtowej
/// strony kodowej, której nie obsługujemy) na znak zastępczy.
String unescapeDxfUnicode(String text) {
  if (!text.contains(r'\U+') &&
      !text.contains(r'\u+') &&
      !text.contains(r'\M+')) {
    return text;
  }
  final out = StringBuffer();
  var i = 0;
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c == 0x5C && i + 2 < text.length) {
      final kind = text[i + 1];
      if ((kind == 'U' || kind == 'u') &&
          text[i + 2] == '+' &&
          i + 7 <= text.length) {
        final value = int.tryParse(text.substring(i + 3, i + 7), radix: 16);
        if (value != null && _isHex(text, i + 3, i + 7)) {
          out.writeCharCode(value);
          i += 7;
          continue;
        }
      }
      if (kind == 'M' && text[i + 2] == '+' && i + 8 <= text.length) {
        if (_isHex(text, i + 4, i + 8)) {
          out.writeCharCode(0xFFFD);
          i += 8;
          continue;
        }
      }
    }
    out.writeCharCode(c);
    i++;
  }
  return out.toString();
}

bool _isHex(String text, int start, int end) {
  for (var i = start; i < end; i++) {
    final c = text.codeUnitAt(i);
    final ok =
        (c >= 0x30 && c <= 0x39) ||
        (c >= 0x41 && c <= 0x46) ||
        (c >= 0x61 && c <= 0x66);
    if (!ok) return false;
  }
  return true;
}
