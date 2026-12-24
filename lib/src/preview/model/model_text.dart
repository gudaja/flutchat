import 'dart:typed_data';

/// Co ile elementów czytniki oddają postęp (na web wtedy wraca na chwilę interfejs).
const readerStep = 8192;

/// Czytanie tekstowych formatów (STL tekstowy, OBJ, PLY tekstowy) wprost z bajtów,
/// bez dekodowania całego pliku do napisu.
final class ByteScanner {
  ByteScanner(this.bytes, [this.pos = 0, int? end]) : end = end ?? bytes.length;

  final Uint8List bytes;
  int pos;
  final int end;

  /// Początek i koniec ostatniego tokenu z [nextToken].
  int tokenStart = 0;
  int tokenEnd = 0;

  bool get atEnd => pos >= end;

  /// Pomija spacje i tabulatory (nie koniec wiersza).
  void skipSpaces() {
    final b = bytes;
    while (pos < end) {
      final c = b[pos];
      if (c != 0x20 && c != 0x09 && c != 0x0D && c != 0x0C) break;
      pos++;
    }
  }

  /// Przechodzi za najbliższy koniec wiersza.
  void skipLine() {
    final b = bytes;
    while (pos < end && b[pos] != 0x0A) {
      pos++;
    }
    if (pos < end) pos++;
  }

  /// Czy dalej w wierszu nie ma już nic poza odstępami.
  bool atLineEnd() {
    skipSpaces();
    return pos >= end || bytes[pos] == 0x0A;
  }

  /// Następny token w wierszu; false na końcu wiersza (nie przechodzi do następnego).
  bool nextTokenInLine() {
    skipSpaces();
    final b = bytes;
    if (pos >= end || b[pos] == 0x0A) return false;
    tokenStart = pos;
    while (pos < end) {
      final c = b[pos];
      if (c <= 0x20) break;
      pos++;
    }
    tokenEnd = pos;
    return true;
  }

  /// Następny token, także w kolejnych wierszach; false na końcu pliku.
  bool nextToken() {
    final b = bytes;
    while (pos < end && b[pos] <= 0x20) {
      pos++;
    }
    if (pos >= end) return false;
    tokenStart = pos;
    while (pos < end && b[pos] > 0x20) {
      pos++;
    }
    tokenEnd = pos;
    return true;
  }

  /// Czy ostatni token to dokładnie [word] (małe litery ASCII; wielkość liter bez znaczenia).
  bool tokenIs(String word) {
    if (tokenEnd - tokenStart != word.length) return false;
    for (var i = 0; i < word.length; i++) {
      if (_lower(bytes[tokenStart + i]) != word.codeUnitAt(i)) return false;
    }
    return true;
  }

  double tokenDouble() => parseAsciiDouble(bytes, tokenStart, tokenEnd);

  /// Liczba całkowita z tokenu; null, gdy to nie liczba.
  int? tokenInt() => parseAsciiInt(bytes, tokenStart, tokenEnd);

  String tokenString() => String.fromCharCodes(bytes, tokenStart, tokenEnd);
}

/// Mała litera ASCII (inne bajty bez zmian).
int _lower(int c) => c >= 0x41 && c <= 0x5A ? c | 0x20 : c;

const _pow10 = [
  1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, //
  1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
];

/// Liczba dziesiętna z bajtów [start, end) (np. `-1.5e3`, `nan`, `inf`); NaN, gdy to nie
/// liczba. Zwykły przypadek (do 15 cyfr i wykładnik do 22) liczy jednym dzieleniem albo
/// mnożeniem przez dokładną potęgę dziesięciu, więc wynik jest poprawnie zaokrąglony.
double parseAsciiDouble(Uint8List b, int start, int end) {
  var i = start;
  if (i >= end) return double.nan;
  var negative = false;
  if (b[i] == 0x2D || b[i] == 0x2B) {
    negative = b[i] == 0x2D;
    i++;
  }
  var mantissa = 0;
  var significant = 0;
  var exponent = 0;
  var digits = false;
  var exact = true;
  while (i < end) {
    final d = b[i] - 0x30;
    if (d < 0 || d > 9) break;
    digits = true;
    if (mantissa != 0 || d != 0) {
      if (significant < 15) {
        mantissa = mantissa * 10 + d;
        significant++;
      } else {
        exact = false;
      }
    }
    i++;
  }
  if (i < end && b[i] == 0x2E) {
    i++;
    while (i < end) {
      final d = b[i] - 0x30;
      if (d < 0 || d > 9) break;
      digits = true;
      if (mantissa != 0 || d != 0) {
        if (significant < 15) {
          mantissa = mantissa * 10 + d;
          significant++;
          exponent--;
        } else {
          exact = false;
        }
      } else {
        exponent--;
      }
      i++;
    }
  }
  if (!digits) return _special(b, i, end, negative);
  if (i < end && (b[i] | 0x20) == 0x65) {
    i++;
    var expNegative = false;
    if (i < end && (b[i] == 0x2D || b[i] == 0x2B)) {
      expNegative = b[i] == 0x2D;
      i++;
    }
    var e = 0;
    var expDigits = false;
    while (i < end) {
      final d = b[i] - 0x30;
      if (d < 0 || d > 9) break;
      expDigits = true;
      if (e < 100000) e = e * 10 + d;
      i++;
    }
    if (!expDigits) return double.nan;
    exponent += expNegative ? -e : e;
  }
  if (i != end) return double.nan;
  if (!exact || exponent < -22 || exponent > 22) {
    return double.tryParse(String.fromCharCodes(b, start, end)) ?? double.nan;
  }
  var value = mantissa.toDouble();
  if (exponent < 0) {
    value /= _pow10[-exponent];
  } else if (exponent > 0) {
    value *= _pow10[exponent];
  }
  return negative ? -value : value;
}

double _special(Uint8List b, int i, int end, bool negative) {
  bool word(String w) {
    if (end - i != w.length) return false;
    for (var k = 0; k < w.length; k++) {
      if (_lower(b[i + k]) != w.codeUnitAt(k)) return false;
    }
    return true;
  }

  if (word('nan')) return double.nan;
  if (word('inf') || word('infinity')) {
    return negative ? double.negativeInfinity : double.infinity;
  }
  return double.nan;
}

/// Liczba całkowita ze znakiem z bajtów [start, end); null, gdy to nie liczba albo jest
/// za duża.
int? parseAsciiInt(Uint8List b, int start, int end) {
  var i = start;
  if (i >= end) return null;
  var negative = false;
  if (b[i] == 0x2D || b[i] == 0x2B) {
    negative = b[i] == 0x2D;
    i++;
  }
  if (i >= end) return null;
  var value = 0;
  while (i < end) {
    final d = b[i] - 0x30;
    if (d < 0 || d > 9) return null;
    value = value * 10 + d;
    if (value > 0x7fffffff) return null;
    i++;
  }
  return negative ? -value : value;
}

/// Czy początek pliku (po znaczniku BOM UTF-8 i odstępach) to słowo [word] (wielkość
/// liter bez znaczenia).
bool startsWithWord(Uint8List b, String word) {
  // Edytory i programy z Windows często zaczynają plik tekstowy od BOM.
  var i = b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF ? 3 : 0;
  while (i < b.length && i < 512 && b[i] <= 0x20) {
    i++;
  }
  if (b.length - i < word.length) return false;
  for (var k = 0; k < word.length; k++) {
    if (_lower(b[i + k]) != word.codeUnitAt(k)) return false;
  }
  return true;
}

/// Wielokąt [polygon] (indeksy wierzchołków, współrzędne z [coordinate]) na trójkąty
/// przez obcinanie uszu w rzucie na płaszczyznę wielokąta, także wklęsły. Gdy się nie da
/// (zdegenerowany), reszta idzie wachlarzem. Wynik: po trzy indeksy w [out].
void triangulatePolygon(
  List<int> polygon,
  double Function(int vertex, int axis) coordinate,
  void Function(int a, int b, int c) out,
) {
  final n = polygon.length;
  if (n < 3) return;
  if (n == 3) {
    out(polygon[0], polygon[1], polygon[2]);
    return;
  }
  // Normalna Newella wyznacza płaszczyznę rzutu.
  var nx = 0.0, ny = 0.0, nz = 0.0;
  for (var i = 0; i < n; i++) {
    final a = polygon[i], b = polygon[(i + 1) % n];
    final ax = coordinate(a, 0), ay = coordinate(a, 1), az = coordinate(a, 2);
    final bx = coordinate(b, 0), by = coordinate(b, 1), bz = coordinate(b, 2);
    nx += (ay - by) * (az + bz);
    ny += (az - bz) * (ax + bx);
    nz += (ax - bx) * (ay + by);
  }
  final anx = nx.abs(), any = ny.abs(), anz = nz.abs();
  // Odrzucamy oś o największej składowej normalnej.
  final (u, v, sign) = anz >= anx && anz >= any
      ? (0, 1, nz)
      : anx >= any
      ? (1, 2, nx)
      : (2, 0, ny);
  if (!(sign.abs() > 0) || n > 1024) {
    for (var i = 1; i < n - 1; i++) {
      out(polygon[0], polygon[i], polygon[i + 1]);
    }
    return;
  }
  final xs = Float64List(n), ys = Float64List(n);
  for (var i = 0; i < n; i++) {
    xs[i] = coordinate(polygon[i], u);
    ys[i] = coordinate(polygon[i], v);
  }
  final ccw = sign > 0;
  final ring = List<int>.generate(n, (i) => i);
  double cross(int a, int b, int c) =>
      (xs[b] - xs[a]) * (ys[c] - ys[a]) - (ys[b] - ys[a]) * (xs[c] - xs[a]);
  bool inside(int p, int a, int b, int c) {
    final d1 = cross(a, b, p), d2 = cross(b, c, p), d3 = cross(c, a, p);
    return ccw ? d1 >= 0 && d2 >= 0 && d3 >= 0 : d1 <= 0 && d2 <= 0 && d3 <= 0;
  }

  var guard = 0;
  var i = 0;
  while (ring.length > 3 && guard < ring.length) {
    final m = ring.length;
    final a = ring[(i + m - 1) % m], b = ring[i % m], c = ring[(i + 1) % m];
    final turn = cross(a, b, c);
    var ear = ccw ? turn > 0 : turn < 0;
    if (ear) {
      for (final p in ring) {
        if (p == a || p == b || p == c) continue;
        if (inside(p, a, b, c)) {
          ear = false;
          break;
        }
      }
    }
    if (ear) {
      out(polygon[a], polygon[b], polygon[c]);
      ring.removeAt(i % m);
      guard = 0;
      if (i >= ring.length) i = 0;
    } else {
      i = (i + 1) % m;
      guard++;
    }
  }
  if (ring.length == 3) {
    out(polygon[ring[0]], polygon[ring[1]], polygon[ring[2]]);
  } else {
    for (var k = 1; k < ring.length - 1; k++) {
      out(polygon[ring[0]], polygon[ring[k]], polygon[ring[k + 1]]);
    }
  }
}

/// Kolor 0xFFRRGGBB z kanałów 0–1.
int rgbColor(double r, double g, double b) {
  int channel(double v) => v.isNaN ? 0 : (v.clamp(0.0, 1.0) * 255).round();
  return 0xFF000000 | channel(r) << 16 | channel(g) << 8 | channel(b);
}

/// Średni kolor wierzchołków ściany; 0 (kolor z motywu), gdy któryś nie ma koloru.
int averageColor(List<int> colors) {
  if (colors.isEmpty || colors.contains(0)) return 0;
  var r = 0, g = 0, b = 0;
  for (final c in colors) {
    r += (c >> 16) & 0xFF;
    g += (c >> 8) & 0xFF;
    b += c & 0xFF;
  }
  final n = colors.length;
  return 0xFF000000 | (r ~/ n) << 16 | (g ~/ n) << 8 | (b ~/ n);
}
