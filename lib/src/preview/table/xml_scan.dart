import 'dart:convert';
import 'dart:typed_data';

/// Źródło danych dla [XmlScanner.stream]: wpisuje do `count` bajtów do `into` od `at`,
/// zwraca ich liczbę (0 na końcu).
abstract interface class ByteSource {
  int readInto(Uint8List into, int at, int count);
}

/// Rodzaj elementu z [XmlScanner.next].
enum XmlToken { start, end, text, eof }

/// Bajty nazwy (ASCII) do porównań w [XmlScanner].
Uint8List xmlName(String name) => Uint8List.fromList(name.codeUnits);

const _pow10 = <double>[
  1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, //
  1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
];

/// Czytnik XML w UTF-8 prosto z bajtów, bez drzewa i bez napisu całego dokumentu: duże
/// części plików (arkusze, wspólne napisy, `content.xml`) mają setki megabajtów.
///
/// Rozpoznaje znaczniki, atrybuty, tekst, CDATA; pomija komentarze, instrukcje
/// przetwarzania i deklarację DOCTYPE razem z jej encjami. Zamienia tylko encje
/// wbudowane (`&lt;` …) i numeryczne, więc encje z DOCTYPE (np. „bomba miliarda śmiechów”)
/// zostają dosłownym tekstem, a zewnętrznych odwołań nic nie pobiera. Błędy składni nie
/// przerywają odczytu: koniec dokumentu albo dalszy tekst.
final class XmlScanner {
  XmlScanner(this.bytes, {int start = 0, int? end})
    : pos = start,
      end = end ?? bytes.length,
      _source = null,
      _exhausted = true;

  /// Czytnik danych podawanych kawałkami przez [source] (np. rozpakowywanych na bieżąco):
  /// w pamięci jest tylko okno wokół bieżącego elementu, a nie cały dokument.
  /// Położenia ([textStart], zakresy atrybutów) są ważne do następnego [next]; dłużej
  /// tylko zakres zapamiętany przez [pinText].
  XmlScanner.stream(ByteSource source, {int window = 1 << 20})
    : bytes = Uint8List(window),
      pos = 0,
      end = 0,
      _source = source,
      _exhausted = false;

  /// Bufor z danymi; przy czytaniu kawałkami zmienia się w [next].
  Uint8List bytes;
  int pos;
  int end;

  final ByteSource? _source;
  bool _exhausted;

  /// Zakres tekstu zachowany w buforze także po kolejnych [next] ([pinText]); -1, gdy
  /// nic nie jest zapamiętane.
  int pinStart = -1;
  int pinEnd = -1;

  /// Zapamiętuje zakres bieżącego tekstu do [unpin] (przy czytaniu kawałkami bufor
  /// przesuwa się, a z nim [pinStart] i [pinEnd]).
  void pinText() {
    pinStart = textStart;
    pinEnd = textEnd;
  }

  void unpin() {
    pinStart = -1;
    pinEnd = -1;
  }

  XmlToken token = XmlToken.eof;

  /// Nazwa bieżącego znacznika (z przedrostkiem) i początek nazwy lokalnej.
  int nameStart = 0;
  int nameEnd = 0;
  int localStart = 0;

  /// Znacznik `<a/>`: po nim [next] zwraca jeszcze koniec tego elementu.
  bool selfClosing = false;
  bool _pendingEnd = false;

  /// Tekst bieżącego elementu tekstowego (surowe bajty).
  int textStart = 0;
  int textEnd = 0;
  bool textIsCdata = false;

  /// Napotkano deklarację DOCTYPE (pominiętą).
  bool sawDoctype = false;

  var _attrs = Int32List(64);
  int attrCount = 0;

  static const _decoder = Utf8Decoder(allowMalformed: true);

  XmlToken next() {
    if (_pendingEnd) {
      _pendingEnd = false;
      selfClosing = false;
      return token = XmlToken.end;
    }
    while (true) {
      final from = pos;
      final found = _scan();
      if (pos >= end && !_exhausted) {
        // Element może ciągnąć się za końcem bufora: dociąga dane i czyta go od nowa.
        pos = from;
        _fill();
        continue;
      }
      if (found != null) return token = found;
    }
  }

  /// Jeden element od [pos]: null po pominiętym komentarzu, instrukcji albo deklaracji.
  XmlToken? _scan() {
    final b = bytes;
    if (pos < end) {
      if (b[pos] != 0x3C) {
        textStart = pos;
        while (pos < end && b[pos] != 0x3C) {
          pos++;
        }
        textEnd = pos;
        textIsCdata = false;
        return XmlToken.text;
      }
      // '<'
      if (pos + 1 >= end) {
        pos = end;
        return XmlToken.eof;
      }
      final c = b[pos + 1];
      if (c == 0x2F) {
        // </name>
        pos += 2;
        _readName();
        while (pos < end && b[pos] != 0x3E) {
          pos++;
        }
        pos++;
        return XmlToken.end;
      }
      if (c == 0x3F) {
        // <? … ?>
        pos = _skipPast(const [0x3F, 0x3E], pos + 2);
        return null;
      }
      if (c == 0x21) {
        if (_startsWith(const [0x21, 0x2D, 0x2D], pos + 1)) {
          pos = _skipPast(const [0x2D, 0x2D, 0x3E], pos + 4);
          return null;
        }
        if (_startsWith(const [
          0x21,
          0x5B,
          0x43,
          0x44,
          0x41,
          0x54,
          0x41,
          0x5B,
        ], pos + 1)) {
          // <![CDATA[ … ]]>
          textStart = pos + 9;
          final close = _indexOf(const [0x5D, 0x5D, 0x3E], textStart);
          textEnd = close < 0 ? end : close;
          pos = close < 0 ? end : close + 3;
          textIsCdata = true;
          return XmlToken.text;
        }
        // <!DOCTYPE … [ … ]> albo inna deklaracja: pomijana w całości.
        sawDoctype = true;
        pos = _skipDeclaration(pos + 2);
        return null;
      }
      pos++;
      _readName();
      attrCount = 0;
      selfClosing = false;
      while (pos < end) {
        final d = b[pos];
        if (d == 0x3E) {
          pos++;
          break;
        }
        if (d == 0x2F && pos + 1 < end && b[pos + 1] == 0x3E) {
          selfClosing = true;
          pos += 2;
          break;
        }
        if (_isSpace(d)) {
          pos++;
          continue;
        }
        _readAttribute();
      }
      _pendingEnd = selfClosing;
      return XmlToken.start;
    }
    return XmlToken.eof;
  }

  /// Przesuwa niezużyte dane (od [pos] albo [pinStart]) na początek bufora i dociąga
  /// następne; bufor rośnie, gdy jeden element się w nim nie mieści.
  void _fill() {
    final source = _source!;
    final keep = pinStart >= 0 && pinStart < pos ? pinStart : pos;
    if (keep > 0) {
      bytes.setRange(0, end - keep, bytes, keep);
      end -= keep;
      pos -= keep;
      if (pinStart >= 0) {
        pinStart -= keep;
        pinEnd -= keep;
      }
    }
    if (end == bytes.length) {
      bytes = Uint8List(bytes.length * 2)..setRange(0, end, bytes);
    }
    final read = source.readInto(bytes, end, bytes.length - end);
    if (read <= 0) {
      _exhausted = true;
    } else {
      end += read;
    }
  }

  void _readName() {
    final b = bytes;
    nameStart = pos;
    localStart = pos;
    while (pos < end) {
      final d = b[pos];
      if (_isSpace(d) || d == 0x3E || d == 0x2F) break;
      if (d == 0x3A) localStart = pos + 1;
      pos++;
    }
    nameEnd = pos;
  }

  void _readAttribute() {
    final b = bytes;
    final nameStart = pos;
    while (pos < end) {
      final d = b[pos];
      if (d == 0x3D || _isSpace(d) || d == 0x3E || d == 0x2F) break;
      pos++;
    }
    final nameEnd = pos;
    while (pos < end && _isSpace(b[pos])) {
      pos++;
    }
    if (pos >= end || b[pos] != 0x3D) {
      // Atrybut bez wartości (błąd składni): pomijany.
      if (pos == nameStart) pos++;
      return;
    }
    pos++;
    while (pos < end && _isSpace(b[pos])) {
      pos++;
    }
    if (pos >= end) return;
    final quote = b[pos];
    if (quote != 0x22 && quote != 0x27) {
      pos++;
      return;
    }
    pos++;
    final valueStart = pos;
    while (pos < end && b[pos] != quote) {
      pos++;
    }
    final valueEnd = pos;
    if (pos < end) pos++;
    if (attrCount * 4 + 4 > _attrs.length) {
      if (_attrs.length >= 1024) return;
      _attrs = Int32List(_attrs.length * 2)..setRange(0, _attrs.length, _attrs);
    }
    final i = attrCount * 4;
    _attrs[i] = nameStart;
    _attrs[i + 1] = nameEnd;
    _attrs[i + 2] = valueStart;
    _attrs[i + 3] = valueEnd;
    attrCount++;
  }

  /// Czy nazwa lokalna bieżącego znacznika to [name].
  bool isNamed(Uint8List name) => _equals(localStart, nameEnd, name);

  /// Czy przedrostek nazwy bieżącego znacznika to [prefix].
  bool hasPrefix(Uint8List prefix) =>
      localStart > nameStart && _equals(nameStart, localStart - 1, prefix);

  /// Czy pełna nazwa (z przedrostkiem) to [name].
  bool isQualified(Uint8List name) => _equals(nameStart, nameEnd, name);

  bool _equals(int start, int stop, Uint8List name) {
    if (stop - start != name.length) return false;
    for (var i = 0; i < name.length; i++) {
      if (bytes[start + i] != name[i]) return false;
    }
    return true;
  }

  /// Numer atrybutu o nazwie lokalnej [name] (bez przedrostka); -1, gdy go nie ma.
  int attributeIndex(Uint8List name, {Uint8List? prefix}) {
    for (var k = 0; k < attrCount; k++) {
      final s = _attrs[k * 4];
      final e = _attrs[k * 4 + 1];
      var local = s;
      for (var i = s; i < e; i++) {
        if (bytes[i] == 0x3A) local = i + 1;
      }
      if (!_equals(local, e, name)) continue;
      if (prefix != null) {
        if (local == s || !_equals(s, local - 1, prefix)) continue;
      } else if (local != s && _equals(s, local - 1, _xmlns)) {
        continue;
      }
      return k;
    }
    return -1;
  }

  static final _xmlns = xmlName('xmlns');

  /// Wartość atrybutu [name] (encje zamienione); null, gdy go nie ma.
  String? attribute(Uint8List name, {Uint8List? prefix}) {
    final k = attributeIndex(name, prefix: prefix);
    if (k < 0) return null;
    return decode(_attrs[k * 4 + 2], _attrs[k * 4 + 3]);
  }

  /// Wartość liczbowa atrybutu [name]; null, gdy go nie ma albo nie jest liczbą.
  int? intAttribute(Uint8List name, {Uint8List? prefix}) {
    final k = attributeIndex(name, prefix: prefix);
    if (k < 0) return null;
    return parseIntBytes(_attrs[k * 4 + 2], _attrs[k * 4 + 3]);
  }

  /// Początek i koniec surowej wartości atrybutu [name]; null, gdy go nie ma.
  (int, int)? attributeRange(Uint8List name, {Uint8List? prefix}) {
    final k = attributeIndex(name, prefix: prefix);
    if (k < 0) return null;
    return (_attrs[k * 4 + 2], _attrs[k * 4 + 3]);
  }

  /// Pełna nazwa (z przedrostkiem) atrybutu numer [k] bieżącego znacznika (od 0 do
  /// [attrCount]).
  String attributeNameAt(int k) =>
      _decoder.convert(bytes, _attrs[k * 4], _attrs[k * 4 + 1]);

  /// Wartość (encje zamienione) atrybutu numer [k] bieżącego znacznika.
  String attributeValueAt(int k) =>
      decode(_attrs[k * 4 + 2], _attrs[k * 4 + 3]);

  /// Tekst bieżącego elementu tekstowego.
  String text() => textIsCdata
      ? _decoder.convert(bytes, textStart, textEnd)
      : decode(textStart, textEnd);

  /// Liczba nieujemna zapisana cyframi w [start, end); null, gdy to nie same cyfry.
  int? parseIntBytes(int start, int stop) {
    if (start >= stop || stop - start > 15) {
      return start >= stop ? null : int.tryParse(decode(start, stop).trim());
    }
    var value = 0;
    for (var i = start; i < stop; i++) {
      final d = bytes[i] - 0x30;
      if (d < 0 || d > 9) return int.tryParse(decode(start, stop).trim());
      value = value * 10 + d;
    }
    return value;
  }

  /// Liczba z tekstu [start, end) (np. wartość `<v>`); null, gdy to nie liczba.
  double? parseDouble(int start, int stop) {
    final b = bytes;
    var i = start;
    while (i < stop && _isSpace(b[i])) {
      i++;
    }
    var e = stop;
    while (e > i && _isSpace(b[e - 1])) {
      e--;
    }
    if (i >= e) return null;
    final from = i;
    var negative = false;
    if (b[i] == 0x2D) {
      negative = true;
      i++;
    } else if (b[i] == 0x2B) {
      i++;
    }
    var mantissa = 0;
    var digits = 0;
    var scale = 0;
    var any = false;
    while (i < e && b[i] >= 0x30 && b[i] <= 0x39) {
      if (digits < 15) {
        mantissa = mantissa * 10 + (b[i] - 0x30);
        if (mantissa != 0) digits++;
      } else {
        scale++;
        digits++;
      }
      any = true;
      i++;
    }
    if (i < e && b[i] == 0x2E) {
      i++;
      while (i < e && b[i] >= 0x30 && b[i] <= 0x39) {
        if (digits < 15) {
          mantissa = mantissa * 10 + (b[i] - 0x30);
          if (mantissa != 0) digits++;
          scale--;
        } else {
          digits++;
        }
        any = true;
        i++;
      }
    }
    if (!any) return double.tryParse(decode(from, e));
    if (i < e && (b[i] == 0x45 || b[i] == 0x65)) {
      i++;
      var expNegative = false;
      if (i < e && (b[i] == 0x2D || b[i] == 0x2B)) {
        expNegative = b[i] == 0x2D;
        i++;
      }
      var exponent = 0;
      final expStart = i;
      while (i < e && b[i] >= 0x30 && b[i] <= 0x39 && exponent < 10000) {
        exponent = exponent * 10 + (b[i] - 0x30);
        i++;
      }
      if (i == expStart) return null;
      scale += expNegative ? -exponent : exponent;
    }
    if (i != e) return null;
    if (digits > 15 || scale.abs() > 22) {
      return double.tryParse(decode(from, e));
    }
    var value = mantissa.toDouble();
    value = scale >= 0 ? value * _pow10[scale] : value / _pow10[-scale];
    return negative ? -value : value;
  }

  /// Tekst z bajtów [start, end) z zamienionymi encjami wbudowanymi i numerycznymi.
  String decode(int start, int stop) {
    final b = bytes;
    var amp = -1;
    for (var i = start; i < stop; i++) {
      if (b[i] == 0x26) {
        amp = i;
        break;
      }
    }
    if (amp < 0) return _decoder.convert(b, start, stop);
    final out = StringBuffer(_decoder.convert(b, start, amp));
    var i = amp;
    while (i < stop) {
      if (b[i] != 0x26) {
        var j = i;
        while (j < stop && b[j] != 0x26) {
          j++;
        }
        out.write(_decoder.convert(b, i, j));
        i = j;
        continue;
      }
      var semi = i + 1;
      while (semi < stop && semi - i <= 12 && b[semi] != 0x3B) {
        semi++;
      }
      final replaced = semi < stop && b[semi] == 0x3B
          ? _entity(i + 1, semi)
          : null;
      if (replaced == null) {
        out.writeCharCode(0x26);
        i++;
      } else {
        out.write(replaced);
        i = semi + 1;
      }
    }
    return out.toString();
  }

  String? _entity(int start, int stop) {
    final b = bytes;
    final n = stop - start;
    if (n >= 2 && b[start] == 0x23) {
      var code = 0;
      if (b[start + 1] == 0x78 || b[start + 1] == 0x58) {
        if (n < 3) return null;
        for (var i = start + 2; i < stop; i++) {
          final d = b[i];
          final v = d >= 0x30 && d <= 0x39
              ? d - 0x30
              : d >= 0x61 && d <= 0x66
              ? d - 0x57
              : d >= 0x41 && d <= 0x46
              ? d - 0x37
              : -1;
          if (v < 0) return null;
          code = code * 16 + v;
          if (code > 0x10FFFF) return null;
        }
      } else {
        for (var i = start + 1; i < stop; i++) {
          final d = b[i] - 0x30;
          if (d < 0 || d > 9) return null;
          code = code * 10 + d;
          if (code > 0x10FFFF) return null;
        }
      }
      if (code == 0 || (code >= 0xD800 && code <= 0xDFFF)) return '\uFFFD';
      return String.fromCharCode(code);
    }
    if (_is(start, stop, 'lt')) return '<';
    if (_is(start, stop, 'gt')) return '>';
    if (_is(start, stop, 'amp')) return '&';
    if (_is(start, stop, 'quot')) return '"';
    if (_is(start, stop, 'apos')) return "'";
    return null;
  }

  bool _is(int start, int stop, String name) {
    if (stop - start != name.length) return false;
    for (var i = 0; i < name.length; i++) {
      if (bytes[start + i] != name.codeUnitAt(i)) return false;
    }
    return true;
  }

  /// Pomija bieżący element razem z zawartością (po znaczniku otwierającym).
  void skipElement() {
    if (token != XmlToken.start) return;
    if (selfClosing) {
      next();
      return;
    }
    var depth = 1;
    while (depth > 0) {
      switch (next()) {
        case XmlToken.start:
          if (!selfClosing) depth++;
          if (selfClosing) next();
        case XmlToken.end:
          depth--;
        case XmlToken.text:
          break;
        case XmlToken.eof:
          return;
      }
    }
  }

  bool _startsWith(List<int> magic, int at) {
    if (at + magic.length > end) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  int _indexOf(List<int> magic, int from) {
    final first = magic[0];
    for (var i = from; i + magic.length <= end; i++) {
      if (bytes[i] == first && _startsWith(magic, i)) return i;
    }
    return -1;
  }

  int _skipPast(List<int> magic, int from) {
    final i = _indexOf(magic, from);
    return i < 0 ? end : i + magic.length;
  }

  /// Koniec deklaracji `<!…>` z ewentualnym podzbiorem `[ … ]` (cudzysłowy i komentarze
  /// w środku mogą zawierać `>`).
  int _skipDeclaration(int from) {
    final b = bytes;
    var i = from;
    var bracket = 0;
    while (i < end) {
      final d = b[i];
      if (d == 0x22 || d == 0x27) {
        i++;
        while (i < end && b[i] != d) {
          i++;
        }
      } else if (d == 0x3C && _startsWith(const [0x3C, 0x21, 0x2D, 0x2D], i)) {
        i = _skipPast(const [0x2D, 0x2D, 0x3E], i + 4) - 1;
      } else if (d == 0x5B) {
        bracket++;
      } else if (d == 0x5D) {
        if (bracket > 0) bracket--;
      } else if (d == 0x3E && bracket == 0) {
        return i + 1;
      }
      i++;
    }
    return end;
  }

  static bool _isSpace(int d) =>
      d == 0x20 || d == 0x09 || d == 0x0A || d == 0x0D;
}
