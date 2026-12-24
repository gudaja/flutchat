import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';

/// Rozpakowuje strumień zlib (RFC 1950/1951), np. skompresowany tekst PNG. Czysty Dart, bo
/// `dart:io` nie działa w przeglądarce. Wynik większy niż [limit] albo uszkodzone dane:
/// [MalformedMedia].
Uint8List inflateZlib(Uint8List data, {int limit = maxMetadataBlock}) {
  if (data.length < 2) throw const MalformedMedia('zlib: za krótki');
  final cmf = data[0];
  final flg = data[1];
  if (cmf & 0x0F != 8 || (cmf * 256 + flg) % 31 != 0 || flg & 0x20 != 0) {
    throw const MalformedMedia('zlib: zły nagłówek');
  }
  return _Inflater(data, 2, limit).run();
}

final class _Huffman {
  _Huffman(List<int> lengths) {
    for (final l in lengths) {
      counts[l]++;
    }
    counts[0] = 0;
    final offsets = Int32List(16);
    for (var i = 1; i < 16; i++) {
      offsets[i] = offsets[i - 1] + counts[i - 1];
    }
    symbols = Int32List(lengths.length);
    for (var s = 0; s < lengths.length; s++) {
      final l = lengths[s];
      if (l != 0) symbols[offsets[l]++] = s;
    }
  }

  final counts = Int32List(16);
  late final Int32List symbols;
}

const _lengthBase = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, //
  35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258, //
];
const _lengthExtra = [
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, //
  3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0, //
];
const _distBase = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, //
  257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, //
  8193, 12289, 16385, 24577, //
];
const _distExtra = [
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, //
  7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, //
];
const _order = [
  16,
  17,
  18,
  0,
  8,
  7,
  9,
  6,
  10,
  5,
  11,
  4,
  12,
  3,
  13,
  2,
  14,
  1,
  15,
];

final class _Inflater {
  _Inflater(this.data, this.pos, this.limit);

  final Uint8List data;
  int pos;
  final int limit;
  int _bitBuffer = 0;
  int _bitCount = 0;
  final _out = BytesBuilder(copy: false);
  Uint8List _window = Uint8List(64 * 1024);
  int _length = 0;

  int bits(int need) {
    while (_bitCount < need) {
      if (pos >= data.length) throw const MalformedMedia('zlib: koniec danych');
      _bitBuffer |= data[pos++] << _bitCount;
      _bitCount += 8;
    }
    final value = _bitBuffer & ((1 << need) - 1);
    _bitBuffer >>= need;
    _bitCount -= need;
    return value;
  }

  int decode(_Huffman h) {
    var code = 0;
    var first = 0;
    var index = 0;
    for (var len = 1; len < 16; len++) {
      code |= bits(1);
      final count = h.counts[len];
      if (code - count < first) return h.symbols[index + (code - first)];
      index += count;
      first += count;
      first <<= 1;
      code <<= 1;
    }
    throw const MalformedMedia('zlib: zły kod');
  }

  void emit(int byte) {
    if (_length >= limit) throw const MalformedMedia('zlib: za duży wynik');
    if (_length == _window.length) {
      final grown = Uint8List(_window.length * 2)
        ..setRange(0, _length, _window);
      _window = grown;
    }
    _window[_length++] = byte;
  }

  Uint8List run() {
    var last = 0;
    while (last == 0) {
      last = bits(1);
      final type = bits(2);
      switch (type) {
        case 0:
          _bitBuffer = 0;
          _bitCount = 0;
          if (pos + 4 > data.length) throw const MalformedMedia('zlib: blok');
          final len = data[pos] | data[pos + 1] << 8;
          final nlen = data[pos + 2] | data[pos + 3] << 8;
          pos += 4;
          if (len != (~nlen & 0xFFFF) || pos + len > data.length) {
            throw const MalformedMedia('zlib: zły blok');
          }
          for (var i = 0; i < len; i++) {
            emit(data[pos + i]);
          }
          pos += len;
        case 1:
          _block(_fixedLit, _fixedDist);
        case 2:
          _dynamic();
        default:
          throw const MalformedMedia('zlib: zły typ bloku');
      }
    }
    _out.add(Uint8List.sublistView(_window, 0, _length));
    return _out.takeBytes();
  }

  void _dynamic() {
    final hlit = bits(5) + 257;
    final hdist = bits(5) + 1;
    final hclen = bits(4) + 4;
    final codeLengths = List<int>.filled(19, 0);
    for (var i = 0; i < hclen; i++) {
      codeLengths[_order[i]] = bits(3);
    }
    final codes = _Huffman(codeLengths);
    final lengths = <int>[];
    while (lengths.length < hlit + hdist) {
      final sym = decode(codes);
      if (sym < 16) {
        lengths.add(sym);
      } else {
        var repeat = 0;
        var value = 0;
        if (sym == 16) {
          if (lengths.isEmpty) throw const MalformedMedia('zlib: powtórzenie');
          value = lengths.last;
          repeat = 3 + bits(2);
        } else if (sym == 17) {
          repeat = 3 + bits(3);
        } else {
          repeat = 11 + bits(7);
        }
        if (lengths.length + repeat > hlit + hdist) {
          throw const MalformedMedia('zlib: za dużo długości');
        }
        lengths.addAll(List.filled(repeat, value));
      }
    }
    _block(_Huffman(lengths.sublist(0, hlit)), _Huffman(lengths.sublist(hlit)));
  }

  void _block(_Huffman lit, _Huffman dist) {
    while (true) {
      final sym = decode(lit);
      if (sym < 256) {
        emit(sym);
      } else if (sym == 256) {
        return;
      } else {
        final i = sym - 257;
        if (i >= _lengthBase.length) {
          throw const MalformedMedia('zlib: długość');
        }
        final length = _lengthBase[i] + bits(_lengthExtra[i]);
        final d = decode(dist);
        if (d >= _distBase.length) {
          throw const MalformedMedia('zlib: odległość');
        }
        final distance = _distBase[d] + bits(_distExtra[d]);
        if (distance > _length) throw const MalformedMedia('zlib: odległość');
        for (var k = 0; k < length; k++) {
          emit(_window[_length - distance]);
        }
      }
    }
  }
}

final _fixedLit = _Huffman([
  for (var i = 0; i < 144; i++) 8,
  for (var i = 144; i < 256; i++) 9,
  for (var i = 256; i < 280; i++) 7,
  for (var i = 280; i < 288; i++) 8,
]);
final _fixedDist = _Huffman(List.filled(30, 5));
