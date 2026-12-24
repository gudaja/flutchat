import 'dart:convert';
import 'dart:typed_data';

/// Znaki 0x80–0xFF strony kodowej 437 (nazwy w zip bez znacznika UTF-8).
const _cp437 =
    'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬'
    '╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';

/// Znaki 0x80–0xFF strony kodowej 852 (DOS i Windows po polsku i w Europie Środkowej).
const _cp852 =
    'ÇüéâäůćçłëŐőîŹÄĆÉĹĺôöĽľŚśÖÜŤťŁ×čáíóúĄąŽžĘę¬źČş«»░▒▓│┤ÁÂĚŞ╣║╗╝Żż┐'
    '└┴┬├─┼Ăă╚╔╩╦╠═╬¤đĐĎËďŇÍÎě┘┌█▄ŢŮ▀ÓßÔŃńňŠšŔÚŕŰýÝţ´\u00AD˝˛ˇ˘§÷¸°¨˙űŘř■\u00A0';

/// Nazwa wpisu zip bez znacznika UTF-8: według specyfikacji to CP437, ale wiele
/// programów (macOS, 7-Zip na Linuksie) zapisuje UTF-8 bez znacznika. Poprawny UTF-8
/// ze znakami spoza ASCII jest więc czytany jako UTF-8, reszta w stronie kodowej DOS:
/// CP437, a przy [cp852] (polski interfejs) CP852. Tak zapisują nazwy Eksplorator
/// i 7-Zip w polskim Windows, i tak pokazuje je `unzip -l` w polskim systemie.
String zipLegacyName(Uint8List raw, {bool cp852 = false}) {
  var ascii = true;
  for (final b in raw) {
    if (b >= 0x80) {
      ascii = false;
      break;
    }
  }
  if (ascii) return latin1.decode(raw);
  try {
    return utf8.decode(raw);
  } on FormatException {
    return cp852 ? cp852Decode(raw) : cp437Decode(raw);
  }
}

/// Tekst z bajtów w stronie kodowej 437.
String cp437Decode(Uint8List raw) => _oemDecode(raw, _cp437);

/// Tekst z bajtów w stronie kodowej 852.
String cp852Decode(Uint8List raw) => _oemDecode(raw, _cp852);

String _oemDecode(Uint8List raw, String table) {
  final out = StringBuffer();
  for (final b in raw) {
    out.writeCharCode(b < 0x80 ? b : table.codeUnitAt(b - 0x80));
  }
  return out.toString();
}

/// Ścieżka wpisu podzielona na części: `absolute` to początek ścieżki bezwzględnej
/// (`/`, `C:` albo ukośnik odwrotny), pokazywany jako osobny folder; części `.`
/// i puste są pominięte.
typedef ArchivePath = ({String? absolute, List<String> segments});

ArchivePath splitArchivePath(String path) {
  String? absolute;
  var rest = path;
  if (rest.startsWith('/')) {
    absolute = '/';
  } else if (rest.startsWith(r'\')) {
    absolute = r'\';
  } else if (RegExp(r'^[A-Za-z]:([/\\]|$)').hasMatch(rest)) {
    absolute = rest.substring(0, 2);
    rest = rest.substring(2);
  }
  final segments = [
    for (final s in rest.split('/'))
      if (s.isNotEmpty && s != '.') s,
  ];
  return (absolute: absolute, segments: segments);
}

/// Czy znak jest sterujący (C0, DEL, C1).
bool _isControl(int c) => c < 0x20 || (c >= 0x7F && c <= 0x9F);

/// Znaki zmieniające kierunek tekstu albo niewidoczne: mogą ukryć prawdziwe
/// rozszerzenie (znak U+202E przed „fdp.exe” pokazuje „exe.pdf”).
bool _isFormat(int c) =>
    (c >= 0x202A && c <= 0x202E) ||
    (c >= 0x2066 && c <= 0x2069) ||
    c == 0x200E ||
    c == 0x200F ||
    c == 0x061C ||
    (c >= 0x200B && c <= 0x200D) ||
    c == 0x2060 ||
    c == 0xFEFF;

/// Czy część ścieżki jest podejrzana: `..`, znaki sterujące albo kierunku tekstu,
/// a z ukośnikiem odwrotnym (separator w Windows) także `..\` albo dysk.
bool isUnsafeSegment(String segment) {
  if (segment == '..') return true;
  for (final c in segment.runes) {
    if (_isControl(c) || _isFormat(c)) return true;
  }
  if (segment.contains(r'\')) {
    final parts = segment.split(r'\');
    if (parts.contains('..') || segment.startsWith(r'\')) return true;
    if (RegExp(r'^[A-Za-z]:').hasMatch(segment)) return true;
  }
  return false;
}

/// Nazwa do pokazania: znaki sterujące jako ich symbole (␛, ␀), znaki kierunku
/// i niewidoczne jako kod w nawiasach (⟨U+202E⟩). Nic z nazwy nie zmienia układu
/// tekstu wokół niej.
String visibleName(String name) {
  var plain = true;
  for (final c in name.runes) {
    if (_isControl(c) || _isFormat(c)) {
      plain = false;
      break;
    }
  }
  if (plain) return name;
  final out = StringBuffer();
  for (final c in name.runes) {
    if (c < 0x20) {
      out.writeCharCode(0x2400 + c);
    } else if (c == 0x7F) {
      out.writeCharCode(0x2421);
    } else if (_isControl(c) || _isFormat(c)) {
      out.write('⟨U+${c.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩');
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}
