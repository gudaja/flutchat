import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Kod QR (ISO/IEC 18004) w trybie bajtowym z poziomem korekcji M, w najmniejszej wersji,
/// która mieści [text]. Wynik: wiersze modułów, `true` to moduł ciemny. Bez biblioteki, bo
/// potrzebny jest tylko do adresu `otpauth://` przy włączaniu TOTP.
///
/// Według opisu i algorytmu Project Nayuki (dopasowanie maski z karą za wzory). [mask]
/// wymusza maskę (testy); rzuca [ArgumentError], gdy tekst się nie mieści.
List<List<bool>> encodeQr(String text, {@visibleForTesting int? mask}) {
  final data = utf8.encode(text);
  var version = 1;
  while (_dataBits(data.length, version) > _dataCodewords(version) * 8) {
    if (++version > 40) throw ArgumentError.value(text, 'text', 'za długi');
  }
  final qr = _Qr(version);
  qr.drawFunctionPatterns();
  qr.drawCodewords(_codewords(data, version));
  var best = mask ?? 0;
  if (mask == null) {
    var minPenalty = -1;
    for (var m = 0; m < 8; m++) {
      qr
        ..applyMask(m)
        ..drawFormatBits(m);
      final penalty = qr.penalty();
      if (minPenalty < 0 || penalty < minPenalty) {
        best = m;
        minPenalty = penalty;
      }
      qr.applyMask(m);
    }
  }
  qr
    ..applyMask(best)
    ..drawFormatBits(best);
  return qr.modules;
}

// Liczba kodów korekcji na blok i liczba bloków dla poziomu M, wersje 1–40 (indeks 0 pusty).
const _eccPerBlock = [
  -1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, //
  26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
  28, 28, 28,
];
const _eccBlocks = [
  -1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, //
  17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49,
];

int _dataBits(int bytes, int version) =>
    4 + (version < 10 ? 8 : 16) + bytes * 8;

int _rawModules(int version) {
  var result = (16 * version + 128) * version + 64;
  if (version >= 2) {
    final align = version ~/ 7 + 2;
    result -= (25 * align - 10) * align - 55;
    if (version >= 7) result -= 36;
  }
  return result;
}

int _dataCodewords(int version) =>
    _rawModules(version) ~/ 8 - _eccPerBlock[version] * _eccBlocks[version];

/// Dane z nagłówkiem trybu, wypełnieniem i przeplecionymi blokami korekcji.
List<int> _codewords(List<int> data, int version) {
  final bits = <bool>[];
  void append(int value, int length) {
    for (var i = length - 1; i >= 0; i--) {
      bits.add((value >> i) & 1 == 1);
    }
  }

  final capacity = _dataCodewords(version) * 8;
  append(4, 4);
  append(data.length, version < 10 ? 8 : 16);
  for (final byte in data) {
    append(byte, 8);
  }
  append(0, math.min(4, capacity - bits.length));
  append(0, (8 - bits.length % 8) % 8);
  for (var pad = 0xEC; bits.length < capacity; pad ^= 0xEC ^ 0x11) {
    append(pad, 8);
  }
  final bytes = [
    for (var i = 0; i < bits.length; i += 8)
      bits
          .sublist(i, i + 8)
          .fold<int>(0, (value, bit) => value << 1 | (bit ? 1 : 0)),
  ];

  final blocks = _eccBlocks[version];
  final eccLength = _eccPerBlock[version];
  final raw = _rawModules(version) ~/ 8;
  final shortBlocks = blocks - raw % blocks;
  final shortLength = raw ~/ blocks;
  final divisor = _rsDivisor(eccLength);
  final all = <List<int>>[];
  var k = 0;
  for (var i = 0; i < blocks; i++) {
    final length = shortLength - eccLength + (i < shortBlocks ? 0 : 1);
    final block = bytes.sublist(k, k + length);
    k += length;
    final ecc = _rsRemainder(block, divisor);
    // Krótszy blok dostaje miejsce na brakujący bajt, żeby przeplot szedł równo.
    if (i < shortBlocks) block.add(0);
    all.add([...block, ...ecc]);
  }
  return [
    for (var i = 0; i < all.first.length; i++)
      for (var j = 0; j < all.length; j++)
        if (i != shortLength - eccLength || j >= shortBlocks) all[j][i],
  ];
}

int _gfMultiply(int x, int y) {
  var z = 0;
  for (var i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >> 7) * 0x11D);
    z ^= ((y >> i) & 1) * x;
  }
  return z;
}

List<int> _rsDivisor(int degree) {
  final result = List.filled(degree, 0)..[degree - 1] = 1;
  var root = 1;
  for (var i = 0; i < degree; i++) {
    for (var j = 0; j < degree; j++) {
      result[j] = _gfMultiply(result[j], root);
      if (j + 1 < degree) result[j] ^= result[j + 1];
    }
    root = _gfMultiply(root, 0x02);
  }
  return result;
}

List<int> _rsRemainder(List<int> data, List<int> divisor) {
  final result = List.filled(divisor.length, 0, growable: true);
  for (final byte in data) {
    final factor = byte ^ result.removeAt(0);
    result.add(0);
    for (var i = 0; i < divisor.length; i++) {
      result[i] ^= _gfMultiply(divisor[i], factor);
    }
  }
  return result;
}

class _Qr {
  _Qr(this.version) : size = version * 4 + 17 {
    modules = List.generate(size, (_) => List.filled(size, false));
    _function = List.generate(size, (_) => List.filled(size, false));
  }

  final int version;
  final int size;
  late final List<List<bool>> modules;
  late final List<List<bool>> _function;

  void _set(int x, int y, bool dark) {
    modules[y][x] = dark;
    _function[y][x] = true;
  }

  void drawFunctionPatterns() {
    for (var i = 0; i < size; i++) {
      _set(6, i, i.isEven);
      _set(i, 6, i.isEven);
    }
    _finder(3, 3);
    _finder(size - 4, 3);
    _finder(3, size - 4);
    final positions = _alignmentPositions();
    final n = positions.length;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final corner =
            (i == 0 && j == 0) ||
            (i == 0 && j == n - 1) ||
            (i == n - 1 && j == 0);
        if (!corner) _alignment(positions[i], positions[j]);
      }
    }
    drawFormatBits(0);
    _drawVersion();
  }

  void _finder(int x, int y) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final distance = math.max(dx.abs(), dy.abs());
        final xx = x + dx;
        final yy = y + dy;
        if (xx >= 0 && xx < size && yy >= 0 && yy < size) {
          _set(xx, yy, distance != 2 && distance != 4);
        }
      }
    }
  }

  void _alignment(int x, int y) {
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        _set(x + dx, y + dy, math.max(dx.abs(), dy.abs()) != 1);
      }
    }
  }

  List<int> _alignmentPositions() {
    if (version == 1) return const [];
    final n = version ~/ 7 + 2;
    final step = (version * 8 + n * 3 + 5) ~/ (n * 4 - 4) * 2;
    return [6, for (var i = n - 2; i >= 0; i--) size - 7 - i * step];
  }

  /// Poziom M (bity 00) i maska, z kodem BCH.
  void drawFormatBits(int mask) {
    final data = mask;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    }
    final bits = (data << 10 | rem) ^ 0x5412;
    bool bit(int i) => (bits >> i) & 1 == 1;
    for (var i = 0; i <= 5; i++) {
      _set(8, i, bit(i));
    }
    _set(8, 7, bit(6));
    _set(8, 8, bit(7));
    _set(7, 8, bit(8));
    for (var i = 9; i < 15; i++) {
      _set(14 - i, 8, bit(i));
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, bit(i));
    }
    for (var i = 8; i < 15; i++) {
      _set(8, size - 15 + i, bit(i));
    }
    _set(8, size - 8, true);
  }

  void _drawVersion() {
    if (version < 7) return;
    var rem = version;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
    }
    final bits = version << 12 | rem;
    for (var i = 0; i < 18; i++) {
      final dark = (bits >> i) & 1 == 1;
      final a = size - 11 + i % 3;
      final b = i ~/ 3;
      _set(a, b, dark);
      _set(b, a, dark);
    }
  }

  void drawCodewords(List<int> data) {
    var i = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var vert = 0; vert < size; vert++) {
        for (var j = 0; j < 2; j++) {
          final x = right - j;
          final upward = (right + 1) & 2 == 0;
          final y = upward ? size - 1 - vert : vert;
          if (!_function[y][x] && i < data.length * 8) {
            modules[y][x] = (data[i >> 3] >> (7 - (i & 7))) & 1 == 1;
            i++;
          }
        }
      }
    }
  }

  /// Maska jest swoją odwrotnością: drugie wywołanie ją zdejmuje.
  void applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final invert = switch (mask) {
          0 => (x + y).isEven,
          1 => y.isEven,
          2 => x % 3 == 0,
          3 => (x + y) % 3 == 0,
          4 => (x ~/ 3 + y ~/ 2).isEven,
          5 => x * y % 2 + x * y % 3 == 0,
          6 => (x * y % 2 + x * y % 3).isEven,
          _ => ((x + y) % 2 + x * y % 3).isEven,
        };
        if (invert && !_function[y][x]) modules[y][x] = !modules[y][x];
      }
    }
  }

  int penalty() {
    var result = 0;
    for (final vertical in [false, true]) {
      for (var a = 0; a < size; a++) {
        var color = false;
        var run = 0;
        final history = List.filled(7, 0, growable: true);
        for (var b = 0; b < size; b++) {
          final dark = vertical ? modules[b][a] : modules[a][b];
          if (dark == color) {
            run++;
            if (run == 5) {
              result += 3;
            } else if (run > 5) {
              result++;
            }
          } else {
            _addHistory(run, history);
            if (!color) result += _finderLike(history) * 40;
            color = dark;
            run = 1;
          }
        }
        if (color) {
          _addHistory(run, history);
          run = 0;
        }
        _addHistory(run + size, history);
        result += _finderLike(history) * 40;
      }
    }
    for (var y = 0; y < size - 1; y++) {
      for (var x = 0; x < size - 1; x++) {
        final c = modules[y][x];
        if (c == modules[y][x + 1] &&
            c == modules[y + 1][x] &&
            c == modules[y + 1][x + 1]) {
          result += 3;
        }
      }
    }
    final dark = modules.fold<int>(
      0,
      (sum, row) => sum + row.where((m) => m).length,
    );
    final total = size * size;
    return result +
        ((dark * 20 - total * 10).abs() + total - 1) ~/ total * 10 -
        10;
  }

  /// Pierwszy odcinek w wierszu zaczyna się od jasnego marginesu.
  void _addHistory(int run, List<int> history) {
    final first = history.first == 0;
    history
      ..removeLast()
      ..insert(0, first ? run + size : run);
  }

  int _finderLike(List<int> h) {
    final n = h[1];
    final core = n > 0 && h[2] == n && h[3] == n * 3 && h[4] == n && h[5] == n;
    return (core && h[0] >= n * 4 && h[6] >= n ? 1 : 0) +
        (core && h[6] >= n * 4 && h[0] >= n ? 1 : 0);
  }
}

/// Kod QR [data] w barwach do skanowania (ciemne moduły na jasnym tle w każdym motywie),
/// z marginesem czterech modułów. Dla czytników ekranu: [semanticLabel].
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    required this.data,
    required this.size,
    required this.semanticLabel,
    super.key,
  });

  final String data;
  final double size;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Semantics(
      image: true,
      label: semanticLabel,
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrPainter(encodeQr(data), c.fontPureBlack, c.fontPureWhite),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.modules, this.dark, this.light);

  final List<List<bool>> modules;
  final Color dark;
  final Color light;

  /// Cicha strefa wymagana przez normę, w modułach.
  static const _quiet = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = light);
    final count = modules.length + 2 * _quiet;
    final module = size.width / count;
    final paint = Paint()
      ..color = dark
      ..isAntiAlias = false;
    for (var y = 0; y < modules.length; y++) {
      for (var x = 0; x < modules.length; x++) {
        if (modules[y][x]) {
          canvas.drawRect(
            Rect.fromLTWH(
              (x + _quiet) * module,
              (y + _quiet) * module,
              module,
              module,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) =>
      !identical(old.modules, modules) ||
      old.dark != dark ||
      old.light != light;
}
