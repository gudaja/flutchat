import 'dart:convert';
import 'dart:typed_data';

/// Plik do odczytu w dowolnym miejscu. Parsery położenia czytają tylko nagłówki i metadane,
/// więc duży film nie trafia do pamięci.
abstract interface class RandomBytes {
  int get length;

  /// Do [count] bajtów od [offset]; mniej na końcu pliku, pusto poza nim.
  Uint8List read(int offset, int count);
}

/// Plik w pamięci (web, testy, małe fragmenty).
final class MemoryBytes implements RandomBytes {
  MemoryBytes(this.data);

  final Uint8List data;

  @override
  int get length => data.length;

  @override
  Uint8List read(int offset, int count) {
    if (offset < 0 || count <= 0 || offset >= data.length) return Uint8List(0);
    final end = count > data.length - offset ? data.length : offset + count;
    return Uint8List.sublistView(data, offset, end);
  }
}

/// Budowa pliku jest zła albo wychodzi poza dozwolone granice (długość spoza pliku,
/// zapętlenie, zbyt wiele elementów).
final class MalformedMedia implements Exception {
  const MalformedMedia(this.message);

  final String message;

  @override
  String toString() => 'MalformedMedia: $message';
}

/// Najwięcej bajtów jednego bloku metadanych czytanego do pamięci (EXIF, XMP, IPTC).
const maxMetadataBlock = 16 * 1024 * 1024;

/// Zmiana pliku w miejscu: [length] bajtów od [offset] zastąpionych [bytes] albo, bez
/// [bytes], bajtem [fill]. Długość pliku się nie zmienia, więc żadne przesunięcie w pliku
/// (`stco`, MPF, położenie filmu w „zdjęciu w ruchu”) nie traci ważności.
final class Patch {
  Patch(this.offset, Uint8List this.bytes) : length = bytes.length, fill = 0;

  Patch.fill(this.offset, this.length, {this.fill = 0}) : bytes = null;

  final int offset;
  final int length;
  final Uint8List? bytes;
  final int fill;

  int get end => offset + length;

  /// Nakłada zmianę na [chunk] zaczynający się w pliku od [chunkOffset].
  void applyTo(Uint8List chunk, int chunkOffset) {
    final start = offset > chunkOffset ? offset : chunkOffset;
    final stop = end < chunkOffset + chunk.length
        ? end
        : chunkOffset + chunk.length;
    if (start >= stop) return;
    final data = bytes;
    if (data == null) {
      chunk.fillRange(start - chunkOffset, stop - chunkOffset, fill);
    } else {
      chunk.setRange(
        start - chunkOffset,
        stop - chunkOffset,
        data,
        start - offset,
      );
    }
  }

  /// Czy zmiana zmieni któryś bajt [chunk] (kawałek pliku od [chunkOffset]).
  bool differs(Uint8List chunk, int chunkOffset) {
    final start = offset > chunkOffset ? offset : chunkOffset;
    final stop = end < chunkOffset + chunk.length
        ? end
        : chunkOffset + chunk.length;
    final data = bytes;
    for (var i = start; i < stop; i++) {
      final value = data == null ? fill : data[i - offset];
      if (chunk[i - chunkOffset] != value) return true;
    }
    return false;
  }

  @override
  String toString() => 'Patch($offset, $length)';
}

/// Zmiany w kolejności przesunięć, do nakładania na kolejne kawałki pliku.
List<Patch> sortPatches(Iterable<Patch> patches) =>
    [...patches]..sort((a, b) => a.offset.compareTo(b.offset));

/// Nakłada zmiany na kopię [data] (plik w pamięci).
Uint8List applyPatches(Uint8List data, List<Patch> patches) {
  final out = Uint8List.fromList(data);
  for (final patch in patches) {
    patch.applyTo(out, 0);
  }
  return out;
}

/// Odczyt liczb z bufora z kontrolą granic.
extension type const ByteView(Uint8List bytes) {
  int get length => bytes.length;

  int u8(int at) {
    _check(at, 1);
    return bytes[at];
  }

  int u16(int at, {bool little = false}) {
    _check(at, 2);
    return little
        ? bytes[at] | bytes[at + 1] << 8
        : bytes[at] << 8 | bytes[at + 1];
  }

  int u32(int at, {bool little = false}) {
    _check(at, 4);
    return little
        ? bytes[at] |
              bytes[at + 1] << 8 |
              bytes[at + 2] << 16 |
              bytes[at + 3] * 0x1000000
        : bytes[at] * 0x1000000 |
              bytes[at + 1] << 16 |
              bytes[at + 2] << 8 |
              bytes[at + 3];
  }

  /// 64-bitowa liczba bez znaku; powyżej 2^53 (więcej niż jakikolwiek plik) jako błąd budowy.
  int u64(int at) {
    final high = u32(at);
    if (high >= 0x200000) throw const MalformedMedia('liczba 64-bitowa');
    return high * 0x100000000 + u32(at + 4);
  }

  /// Liczba bez znaku zapisana na [size] bajtach (0, 4 albo 8, big-endian).
  int uN(int at, int size) => switch (size) {
    0 => 0,
    2 => u16(at),
    4 => u32(at),
    8 => u64(at),
    _ => throw MalformedMedia('rozmiar pola $size'),
  };

  String ascii(int at, int count) {
    _check(at, count);
    return String.fromCharCodes(bytes, at, at + count);
  }

  bool matches(int at, List<int> pattern) {
    if (at < 0 || at + pattern.length > bytes.length) return false;
    for (var i = 0; i < pattern.length; i++) {
      if (bytes[at + i] != pattern[i]) return false;
    }
    return true;
  }

  void _check(int at, int count) {
    if (at < 0 || count < 0 || at + count > bytes.length) {
      throw const MalformedMedia('odczyt poza danymi');
    }
  }
}

/// Bajty tekstu ASCII (wzorce i znaczniki).
Uint8List asciiBytes(String text) => Uint8List.fromList(latin1.encode(text));

/// Pierwsze położenie [pattern] w [data] od [from]; -1, gdy go nie ma.
int indexOfBytes(Uint8List data, List<int> pattern, [int from = 0]) {
  if (pattern.isEmpty) return from;
  final first = pattern[0];
  final last = data.length - pattern.length;
  outer:
  for (var i = from < 0 ? 0 : from; i <= last; i++) {
    if (data[i] != first) continue;
    for (var j = 1; j < pattern.length; j++) {
      if (data[i + j] != pattern[j]) continue outer;
    }
    return i;
  }
  return -1;
}
