// Próba MED-21 (f55): czytnik składni STEP (ISO 10303-21). Nie jest zarejestrowany
// w podglądzie; opis i pomiary w docs/raporty/f55-proba-step.md.
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/drawing/dxf_codepages.g.dart';

/// Odwołanie do encji: `#12`.
final class StepRef {
  const StepRef(this.id);

  final int id;

  @override
  bool operator ==(Object other) => other is StepRef && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => '#$id';
}

/// Wartość wyliczeniowa, np. `.T.` (bez kropek).
final class StepEnum {
  const StepEnum(this.name);

  final String name;

  @override
  bool operator ==(Object other) => other is StepEnum && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => '.$name.';
}

/// Parametr z nazwą typu, np. `LENGTH_MEASURE(1.5)`.
final class StepTyped {
  const StepTyped(this.type, this.value);

  final String type;
  final Object? value;

  @override
  String toString() => '$type($value)';
}

/// `*`: wartość wyprowadzona z innych atrybutów.
final class StepDerived {
  const StepDerived._();

  static const instance = StepDerived._();

  @override
  String toString() => '*';
}

/// Napis binarny `"0A1F"` (cyfry szesnastkowe bez zmian).
final class StepBinary {
  const StepBinary(this.hex);

  final String hex;
}

/// Lista wierszy liczb tej samej długości (np. `((0.,0.,0.),(1.,0.,0.))`) w jednej płaskiej
/// tablicy. Element to widok wiersza; [flat] i [width] pozwalają czytać bez widoków.
final class StepRows extends ListBase<Object?> {
  StepRows(this.flat, this.width);

  final Float64List flat;
  final int width;

  @override
  int get length => flat.length ~/ width;

  @override
  set length(int value) => throw UnsupportedError('StepRows');

  @override
  Float64List operator [](int index) =>
      Float64List.sublistView(flat, index * width, index * width + width);

  @override
  void operator []=(int index, Object? value) =>
      throw UnsupportedError('StepRows');
}

/// Encja: prosta (`NAZWA(parametry)`) albo złożona (`(A(...) B(...))`), wtedy [type] jest
/// pusty, a części są w [parts]. Parametry to: `int`, `double`, `String`, [StepRef],
/// [StepEnum], [StepTyped], [StepDerived], [StepBinary], `null` (`$`) i listy. Lista samych
/// liczb jest `Float64List`, a lista wierszy liczb tej samej długości [StepRows] (mniej
/// pamięci przy długich listach współrzędnych).
final class StepEntity {
  StepEntity(this.type, this.params) : parts = null;

  StepEntity.complex(List<StepEntity> this.parts)
    : type = '',
      params = const [];

  final String type;
  final List<Object?> params;
  final List<StepEntity>? parts;

  /// Czy encja (albo jedna z jej części) ma typ [name].
  bool isA(String name) => part(name) != null;

  /// Część o typie [name]: sama encja prosta albo część encji złożonej.
  StepEntity? part(String name) {
    if (type == name) return this;
    final p = parts;
    if (p == null) return null;
    for (final e in p) {
      if (e.type == name) return e;
    }
    return null;
  }

  /// Wszystkie typy (jeden dla encji prostej).
  Iterable<String> get types => parts?.map((p) => p.type) ?? [type];

  @override
  String toString() => parts == null ? '$type$params' : '(${parts!.join(' ')})';
}

/// Plik STEP po indeksowaniu: nagłówek i położenie każdej encji w bajtach. Encje są
/// rozbierane dopiero na żądanie ([entity]), więc pamięć indeksu to ok. 28 bajtów na encję
/// niezależnie od długości jej parametrów.
///
/// Odporność:
/// - plik obcięty (bez `END-ISO-10303-21;` albo z niedokończonym rekordem): indeks kończy się
///   na ostatnim pełnym rekordzie, a [truncated] to prawda;
/// - rekord, którego nie da się rozebrać, liczy się w [malformed] i daje `null`;
/// - powtórzony numer encji: zostaje pierwsza, druga trafia do [malformed];
/// - zagnieżdżenie list głębsze niż [maxNesting] to rekord uszkodzony (bez przepełnienia
///   stosu);
/// - cykle odwołań są sprawą odbiorcy: [entity] nigdy nie idzie za odwołaniem sam.
final class StepFile {
  StepFile._(this.bytes);

  /// Indeksowanie od razu (testy, narzędzia).
  factory StepFile.parse(Uint8List bytes) {
    final file = StepFile._(bytes);
    for (final _ in file._indexing()) {}
    return file;
  }

  /// Indeksowanie krokami: oddaje postęp 0–1 co ok. 1 MB, a po ostatnim kroku plik jest
  /// gotowy w [result].
  static Iterable<double> indexing(
    Uint8List bytes,
    void Function(StepFile) result,
  ) sync* {
    final file = StepFile._(bytes);
    yield* file._indexing();
    result(file);
  }

  static const maxNesting = 64;

  final Uint8List bytes;

  /// Nazwy schematów z `FILE_SCHEMA`, np. `AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }`.
  final List<String> schemas = [];

  bool truncated = false;
  int malformed = 0;
  bool _ended = false;

  Int32List _ids = Int32List(1024);
  Int32List _starts = Int32List(1024);
  Int32List _ends = Int32List(1024);
  int _count = 0;

  /// Tablica mieszająca numer → indeks + 1 (0: puste).
  Int32List _keys = Int32List(2048);

  /// Liczba encji w sekcji DATA.
  int get count => _count;

  /// Numer [i]-tej encji w kolejności z pliku.
  int idAt(int i) => _ids[i];

  /// Typ encji prostej albo pusty napis dla złożonej, bez rozbierania parametrów.
  String typeAt(int i) {
    var p = _skip(_starts[i], _ends[i]);
    if (p >= _ends[i] || bytes[p] == 0x28) return '';
    final start = p;
    while (p < _ends[i] && _isIdent(bytes[p])) {
      p++;
    }
    return String.fromCharCodes(bytes, start, p);
  }

  /// Wszystkie typy encji [i] (dla złożonej: nazwy części), bez rozbierania parametrów.
  List<String> typesAt(int i) {
    final end = _ends[i];
    var p = _skip(_starts[i], end);
    if (p < end && bytes[p] != 0x28) return [typeAt(i)];
    final out = <String>[];
    p++;
    var depth = 0;
    while (p < end) {
      final b = bytes[p];
      if (b == 0x27) {
        p = _skipString(p, end);
        continue;
      }
      if (b == 0x28) depth++;
      if (b == 0x29) depth--;
      if (depth == 0 && _isLetter(b)) {
        final start = p;
        while (p < end && _isIdent(bytes[p])) {
          p++;
        }
        out.add(String.fromCharCodes(bytes, start, p));
        continue;
      }
      p++;
    }
    return out;
  }

  /// Indeks encji o numerze [id] albo -1.
  int indexOf(int id) {
    final mask = _keys.length - 1;
    var slot = _hash(id) & mask;
    while (true) {
      final k = _keys[slot];
      if (k == 0) return -1;
      if (_ids[k - 1] == id) return k - 1;
      slot = (slot + 1) & mask;
    }
  }

  /// Encja [id] rozebrana na parametry; `null`: nie ma jej albo rekord jest uszkodzony.
  StepEntity? entity(int id) {
    final i = indexOf(id);
    if (i < 0) return null;
    return entityAt(i);
  }

  StepEntity? entityAt(int i) {
    try {
      return _RecordParser(bytes, _starts[i], _ends[i]).record();
    } on FormatException {
      malformed++;
      return null;
    }
  }

  Iterable<double> _indexing() sync* {
    final b = bytes;
    final n = b.length;
    var p = 0;
    var inData = false;
    var nextYield = 1 << 20;
    while (true) {
      p = _skip(p, n);
      if (p >= n) break;
      if (p >= nextYield) {
        nextYield = p + (1 << 20);
        yield p / n;
      }
      final c = b[p];
      if (c == 0x23 && inData) {
        // #numer = rekord ;
        var q = p + 1;
        var id = 0;
        final digits = q;
        while (q < n && b[q] >= 0x30 && b[q] <= 0x39 && id < 0x7FFFFFF) {
          id = id * 10 + b[q] - 0x30;
          q++;
        }
        final valid = q > digits && (q >= n || !_isDigit(b[q]));
        q = _skip(q, n);
        final end = _recordEnd(q, n);
        if (end < 0) {
          truncated = true;
          break;
        }
        if (!valid || q >= n || b[q] != 0x3D) {
          malformed++;
        } else {
          _add(id, q + 1, end);
        }
        p = end + 1;
        continue;
      }
      // Słowo kluczowe sekcji albo encja nagłówka.
      final start = p;
      while (p < n && (_isIdent(b[p]) || b[p] == 0x2D)) {
        p++;
      }
      final word = String.fromCharCodes(b, start, p);
      final end = _recordEnd(p, n);
      if (end < 0) {
        truncated = true;
        break;
      }
      switch (word) {
        case 'DATA':
          inData = true;
        case 'ENDSEC':
          inData = false;
        case 'END-ISO-10303-21':
          _ended = true;
        case 'FILE_SCHEMA':
          try {
            final e = _RecordParser(b, start, end).record();
            final list = e.params.firstOrNull;
            if (list is List) schemas.addAll(list.whereType<String>());
          } on FormatException {
            malformed++;
          }
      }
      p = end + 1;
      if (_ended) break;
    }
    if (!_ended) truncated = true;
  }

  /// Koniec rekordu: indeks średnika poza napisami i komentarzami, albo -1 (koniec pliku).
  int _recordEnd(int from, int n) {
    var p = from;
    final b = bytes;
    while (p < n) {
      final c = b[p];
      if (c == 0x3B) return p;
      if (c == 0x27) {
        p = _skipString(p, n);
        if (p > n) return -1;
      } else if (c == 0x22) {
        p++;
        while (p < n && b[p] != 0x22) {
          p++;
        }
        if (p >= n) return -1;
        p++;
      } else if (c == 0x2F && p + 1 < n && b[p + 1] == 0x2A) {
        p = _skipComment(p, n);
        if (p > n) return -1;
      } else {
        p++;
      }
    }
    return -1;
  }

  /// Za napisem zaczynającym się w [from] (apostrof); n + 1, gdy napis się nie kończy.
  int _skipString(int from, int n) {
    var p = from;
    final b = bytes;
    p++;
    while (p < n) {
      if (b[p] == 0x27) {
        if (p + 1 < n && b[p + 1] == 0x27) {
          p += 2;
          continue;
        }
        return p + 1;
      }
      p++;
    }
    return n + 1;
  }

  int _skipComment(int from, int n) {
    var p = from;
    final b = bytes;
    p += 2;
    while (p + 1 < n) {
      if (b[p] == 0x2A && b[p + 1] == 0x2F) return p + 2;
      p++;
    }
    return n + 1;
  }

  /// Za białymi znakami i komentarzami.
  int _skip(int from, int n) {
    var p = from;
    final b = bytes;
    while (p < n) {
      final c = b[p];
      if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 || c == 0x0C) {
        p++;
      } else if (c == 0x2F && p + 1 < n && b[p + 1] == 0x2A) {
        p = _skipComment(p, n);
      } else {
        break;
      }
    }
    return p;
  }

  void _add(int id, int start, int end) {
    if (indexOf(id) >= 0) {
      malformed++;
      return;
    }
    if (_count == _ids.length) {
      _ids = _grow(_ids);
      _starts = _grow(_starts);
      _ends = _grow(_ends);
    }
    _ids[_count] = id;
    _starts[_count] = start;
    _ends[_count] = end;
    _count++;
    if (_count * 2 > _keys.length) {
      final keys = Int32List(_keys.length * 2);
      final mask = keys.length - 1;
      for (var i = 0; i < _count; i++) {
        var slot = _hash(_ids[i]) & mask;
        while (keys[slot] != 0) {
          slot = (slot + 1) & mask;
        }
        keys[slot] = i + 1;
      }
      _keys = keys;
    } else {
      final mask = _keys.length - 1;
      var slot = _hash(id) & mask;
      while (_keys[slot] != 0) {
        slot = (slot + 1) & mask;
      }
      _keys[slot] = _count;
    }
  }

  /// Pamięć indeksu w bajtach (do pomiarów).
  int get indexBytes =>
      _ids.lengthInBytes +
      _starts.lengthInBytes +
      _ends.lengthInBytes +
      _keys.lengthInBytes;
}

Float64List _grownFlat(Float64List list, int minLength) {
  var capacity = list.length * 2;
  while (capacity < minLength) {
    capacity *= 2;
  }
  return Float64List(capacity)..setAll(0, list);
}

Int32List _grow(Int32List list) => Int32List(list.length * 2)..setAll(0, list);

int _hash(int id) {
  final h = (id * 0x9E3779B1) & 0x3fffffff;
  return h ^ (h >> 15);
}

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _isLetter(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;

bool _isIdent(int c) => _isLetter(c) || _isDigit(c) || c == 0x21;

/// Potęgi dziesięciu dokładne w double (szybka ścieżka liczb).
const _pow10 = <double>[
  1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, //
  1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
];

/// Rozbiór jednego rekordu (od znaku po `=` do średnika).
final class _RecordParser {
  _RecordParser(this.b, this.p, this.end);

  final Uint8List b;
  int p;
  final int end;
  int _depth = 0;

  StepEntity record() {
    _ws();
    if (p < end && b[p] == 0x28) {
      p++;
      final parts = <StepEntity>[];
      while (true) {
        _ws();
        if (p >= end) throw const FormatException('złożona encja bez końca');
        if (b[p] == 0x29) {
          p++;
          break;
        }
        parts.add(_simple());
      }
      if (parts.isEmpty) throw const FormatException('pusta encja złożona');
      return StepEntity.complex(parts);
    }
    return _simple();
  }

  StepEntity _simple() {
    final name = _ident();
    if (name.isEmpty) throw const FormatException('brak nazwy encji');
    _ws();
    if (p >= end || b[p] != 0x28) throw const FormatException('brak nawiasu');
    return StepEntity(name, _list());
  }

  String _ident() {
    final start = p;
    while (p < end && _isIdent(b[p])) {
      p++;
    }
    return String.fromCharCodes(b, start, p);
  }

  void _ws() {
    while (p < end) {
      final c = b[p];
      if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 || c == 0x0C) {
        p++;
      } else if (c == 0x2F && p + 1 < end && b[p + 1] == 0x2A) {
        p += 2;
        while (p + 1 < end && !(b[p] == 0x2A && b[p + 1] == 0x2F)) {
          p++;
        }
        p += 2;
      } else {
        break;
      }
    }
  }

  /// Lista od `(` do `)`. Same liczby dają `Float64List`.
  List<Object?> _list() {
    if (++_depth > StepFile.maxNesting) {
      throw const FormatException('za głębokie zagnieżdżenie');
    }
    p++; // (
    // Tryby: same liczby (płaska tablica), wiersze liczb o tej samej długości (też płaska
    // tablica, np. współrzędne), a przy czymkolwiek innym zwykła lista.
    var flat = Float64List(8);
    var flatCount = 0;
    var width = 0; // 0: liczby, >0: wiersze tej szerokości, -1: zwykła lista
    List<Object?>? values;
    Map<int, int>? ints;
    _ws();
    if (p < end && b[p] == 0x29) {
      p++;
      _depth--;
      return const [];
    }
    var count = 0;
    while (true) {
      _ws();
      final v = _value();
      if (width == 0 && v is num) {
        if (flatCount == flat.length) flat = _grownFlat(flat, flatCount + 1);
        flat[flatCount++] = v.toDouble();
        if (v is int && count < 16) (ints ??= <int, int>{})[count] = v;
      } else if (v is Float64List &&
          v.isNotEmpty &&
          (width == v.length || (width == 0 && count == 0))) {
        width = v.length;
        if (flatCount + width > flat.length) {
          flat = _grownFlat(flat, flatCount + width);
        }
        flat.setAll(flatCount, v);
        flatCount += width;
      } else {
        if (width >= 0) {
          // Lista mieszana (np. `(13, (#1, #2), .T.)`): liczby całkowite wracają do int.
          values = width == 0
              ? <Object?>[
                  for (var i = 0; i < flatCount; i++) ints?[i] ?? flat[i],
                ]
              : <Object?>[
                  for (var i = 0; i < flatCount; i += width)
                    Float64List.sublistView(flat, i, i + width),
                ];
          width = -1;
        }
        values!.add(v);
      }
      count++;
      _ws();
      if (p >= end) throw const FormatException('lista bez końca');
      final c = b[p++];
      if (c == 0x29) break;
      if (c != 0x2C) throw const FormatException('brak przecinka');
    }
    _depth--;
    if (width == 0) return Float64List.sublistView(flat, 0, flatCount);
    if (width > 0) {
      return StepRows(Float64List.sublistView(flat, 0, flatCount), width);
    }
    return values!;
  }

  Object? _value() {
    if (p >= end) throw const FormatException('brak wartości');
    final c = b[p];
    switch (c) {
      case 0x23: // #
        p++;
        var id = 0;
        final start = p;
        while (p < end && _isDigit(b[p]) && id < 0x7FFFFFF) {
          id = id * 10 + b[p] - 0x30;
          p++;
        }
        if (p == start || (p < end && _isDigit(b[p]))) {
          throw const FormatException('zły numer');
        }
        return StepRef(id);
      case 0x24: // $
        p++;
        return null;
      case 0x2A: // *
        p++;
        return StepDerived.instance;
      case 0x27: // '
        return _string();
      case 0x22: // "
        final start = ++p;
        while (p < end && b[p] != 0x22) {
          p++;
        }
        if (p >= end) throw const FormatException('napis binarny bez końca');
        return StepBinary(String.fromCharCodes(b, start, p++));
      case 0x28: // (
        return _list();
      case 0x2E: // .
        if (p + 1 < end && _isDigit(b[p + 1])) return _number();
        final start = ++p;
        while (p < end && b[p] != 0x2E) {
          p++;
        }
        if (p >= end) throw const FormatException('wyliczenie bez końca');
        return StepEnum(String.fromCharCodes(b, start, p++));
      case 0x40: // @ (stała): nieobsługiwana, traktowana jak brak wartości
        p++;
        _ident();
        return null;
    }
    if (_isDigit(c) || c == 0x2B || c == 0x2D) return _number();
    if (_isLetter(c)) {
      final name = _ident();
      _ws();
      if (p >= end || b[p] != 0x28) throw const FormatException('brak nawiasu');
      final inner = _list();
      return StepTyped(name, inner.length == 1 ? inner[0] : inner);
    }
    throw const FormatException('nieznany znak');
  }

  num _number() {
    final start = p;
    var negative = false;
    if (b[p] == 0x2B || b[p] == 0x2D) {
      negative = b[p] == 0x2D;
      p++;
    }
    var mantissa = 0;
    var digits = 0;
    var exp10 = 0;
    var real = false;
    var any = false;
    while (p < end && _isDigit(b[p])) {
      any = true;
      if (digits < 15) {
        if (mantissa != 0 || b[p] != 0x30) {
          mantissa = mantissa * 10 + b[p] - 0x30;
          digits++;
        }
      } else {
        digits++;
        exp10++;
      }
      p++;
    }
    if (p < end && b[p] == 0x2E) {
      real = true;
      p++;
      while (p < end && _isDigit(b[p])) {
        any = true;
        if (digits < 15) {
          if (mantissa != 0 || b[p] != 0x30) {
            mantissa = mantissa * 10 + b[p] - 0x30;
            digits++;
          }
          exp10--;
        } else {
          digits++;
        }
        p++;
      }
    }
    if (!any) throw const FormatException('zła liczba');
    if (p < end && (b[p] == 0x45 || b[p] == 0x65)) {
      real = true;
      p++;
      var expNegative = false;
      if (p < end && (b[p] == 0x2B || b[p] == 0x2D)) {
        expNegative = b[p] == 0x2D;
        p++;
      }
      var e = 0;
      final expStart = p;
      while (p < end && _isDigit(b[p])) {
        if (e < 100000) e = e * 10 + b[p] - 0x30;
        p++;
      }
      if (p == expStart) throw const FormatException('zły wykładnik');
      exp10 += expNegative ? -e : e;
    }
    if (!real) {
      if (digits > 15) return _slowNumber(start);
      return negative ? -mantissa : mantissa;
    }
    if (digits <= 15) {
      double v;
      if (exp10 == 0) {
        v = mantissa.toDouble();
      } else if (exp10 > 0 && exp10 <= 22) {
        v = mantissa * _pow10[exp10];
      } else if (exp10 < 0 && exp10 >= -22) {
        v = mantissa / _pow10[-exp10];
      } else {
        return _slowNumber(start);
      }
      return negative ? -v : v;
    }
    return _slowNumber(start);
  }

  /// Liczby z więcej niż 15 cyframi albo dużym wykładnikiem: dokładnie przez double.parse
  /// (napis znormalizowany, bo `1.E3` nie jest dla Darta liczbą).
  double _slowNumber(int start) {
    final s = StringBuffer();
    for (var i = start; i < p; i++) {
      final c = b[i];
      s.writeCharCode(c);
      if (c == 0x2E && (i + 1 >= p || !_isDigit(b[i + 1]))) s.write('0');
    }
    return double.parse(s.toString());
  }

  /// Napis z apostrofami: `''` to apostrof, końce wierszy wewnątrz są pomijane, a dyrektywy
  /// `\X\hh`, `\X2\…\X0\`, `\X4\…\X0\`, `\S\c`, `\Px\` i `\\` są dekodowane. Bajty powyżej
  /// 127 (niedozwolone w normie, ale spotykane) czytam jako UTF-8, a gdy to nie UTF-8, jako
  /// Latin-1.
  String _string() {
    p++;
    final raw = <int>[];
    while (true) {
      if (p >= end) throw const FormatException('napis bez końca');
      final c = b[p++];
      if (c == 0x27) {
        if (p < end && b[p] == 0x27) {
          raw.add(0x27);
          p++;
          continue;
        }
        break;
      }
      if (c == 0x0A || c == 0x0D) continue;
      raw.add(c);
    }
    return decodeStepString(raw);
  }
}

/// Dekodowanie treści napisu STEP (bez apostrofów, z `''` już zamienionym na `'`).
String decodeStepString(List<int> raw) {
  var simple = true;
  for (final c in raw) {
    if (c == 0x5C || c >= 0x80) {
      simple = false;
      break;
    }
  }
  if (simple) return String.fromCharCodes(raw);
  final out = StringBuffer();
  var page = dxfCodepages['iso8859-1']!;
  final pending = <int>[];
  void flushRaw() {
    if (pending.isEmpty) return;
    try {
      out.write(utf8.decode(pending));
    } on FormatException {
      out.write(latin1.decode(pending));
    }
    pending.clear();
  }

  int hex(int from, int count) {
    if (from + count > raw.length) return -1;
    var v = 0;
    for (var k = from; k < from + count; k++) {
      final c = raw[k];
      final d = switch (c) {
        >= 0x30 && <= 0x39 => c - 0x30,
        >= 0x41 && <= 0x46 => c - 0x37,
        >= 0x61 && <= 0x66 => c - 0x57,
        _ => -1,
      };
      if (d < 0) return -1;
      v = v * 16 + d;
    }
    return v;
  }

  bool at(int i, String s) {
    if (i + s.length > raw.length) return false;
    for (var k = 0; k < s.length; k++) {
      if (raw[i + k] != s.codeUnitAt(k)) return false;
    }
    return true;
  }

  void writeCode(int code) {
    if (code < 0 || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF)) {
      out.writeCharCode(0xFFFD);
    } else {
      out.writeCharCode(code);
    }
  }

  var i = 0;
  while (i < raw.length) {
    final c = raw[i];
    if (c >= 0x80) {
      pending.add(c);
      i++;
      continue;
    }
    flushRaw();
    if (c != 0x5C) {
      out.writeCharCode(c);
      i++;
      continue;
    }
    if (at(i, r'\\')) {
      out.write(r'\');
      i += 2;
    } else if (at(i, r'\X\')) {
      final v = hex(i + 3, 2);
      writeCode(v < 0 ? 0xFFFD : v);
      i += v < 0 ? 3 : 5;
    } else if (at(i, r'\X2\') || at(i, r'\X4\')) {
      final width = raw[i + 2] == 0x32 ? 4 : 8;
      i += 4;
      final units = <int>[];
      while (i < raw.length && !at(i, r'\X0\')) {
        final v = hex(i, width);
        if (v < 0) {
          // Uszkodzona dyrektywa: znak zastępczy i dalej od następnego znaku.
          units.add(0xFFFD);
          i++;
          continue;
        }
        units.add(v);
        i += width;
      }
      if (i < raw.length) i += 4;
      if (width == 4) {
        // UTF-16: pary zastępcze składam, samotne zamieniam na znak zastępczy.
        for (var k = 0; k < units.length; k++) {
          final u = units[k];
          if (u >= 0xD800 && u <= 0xDBFF && k + 1 < units.length) {
            final low = units[k + 1];
            if (low >= 0xDC00 && low <= 0xDFFF) {
              writeCode(0x10000 + ((u - 0xD800) << 10) + (low - 0xDC00));
              k++;
              continue;
            }
          }
          writeCode(u);
        }
      } else {
        units.forEach(writeCode);
      }
    } else if (at(i, r'\S\') && i + 3 < raw.length) {
      final code = raw[i + 3] + 0x80;
      writeCode(code < 0x100 ? page[code - 0x80] : 0xFFFD);
      i += 4;
    } else if (raw.length > i + 3 && raw[i + 1] == 0x50 && raw[i + 3] == 0x5C) {
      // \PA\ … \PI\: strony ISO 8859-1 … -9; nieznane dają znak zastępczy przy \S\.
      page = switch (raw[i + 2]) {
        0x41 => dxfCodepages['iso8859-1']!,
        0x42 => dxfCodepages['iso8859-2']!,
        0x45 => dxfCodepages['iso8859-5']!,
        0x47 => dxfCodepages['iso8859-7']!,
        0x49 => dxfCodepages['iso8859-9']!,
        _ => List.filled(128, 0xFFFD),
      };
      i += 4;
    } else {
      out.write(r'\');
      i++;
    }
  }
  flushRaw();
  return out.toString();
}
