import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibEncoder, getCrc32;

/// Wpis zip do katalogu centralnego próbnego archiwum.
final class TestZipEntry {
  const TestZipEntry(
    this.name, {
    this.rawName,
    this.size = 0,
    this.flags = 0x800,
    this.method = 8,
    this.dosDate = 0x5A21, // 2025-01-01
    this.dosTime = 0x6000, // 12:00:00
    this.extra = const [],
    this.madeBy = 0x0314, // Unix
    this.external = 0x81A40000, // -rw-r--r--
    this.zip64Size = false,
  });

  final String name;

  /// Bajty nazwy (zamiast UTF-8 z [name]).
  final List<int>? rawName;
  final int size;
  final int flags;
  final int method;
  final int dosDate;
  final int dosTime;
  final List<int> extra;
  final int madeBy;
  final int external;

  /// Rozmiar w polu zip64 (w nagłówku 0xFFFFFFFF).
  final bool zip64Size;
}

/// Pole dodatkowe zip.
List<int> zipExtra(int id, List<int> body) {
  final b = ByteData(4)
    ..setUint16(0, id, Endian.little)
    ..setUint16(2, body.length, Endian.little);
  return [...b.buffer.asUint8List(), ...body];
}

/// Pole 0x7075 (ścieżka Unicode Info-ZIP) dla nazwy [raw].
List<int> unicodePathExtra(List<int> raw, String name) {
  final crc = ByteData(4)..setUint32(0, getCrc32(raw), Endian.little);
  return zipExtra(0x7075, [
    1,
    ...crc.buffer.asUint8List(),
    ...utf8.encode(name),
  ]);
}

/// Archiwum zip z samym katalogiem centralnym (lokalne nagłówki bez danych: czytnik
/// spisu ich nie czyta). [zip64]: koniec katalogu w formacie zip64. [disk]: numer
/// dysku (archiwum wieloczęściowe).
Uint8List zipListingOf(
  List<TestZipEntry> entries, {
  bool zip64 = false,
  int disk = 0,
  List<int> prefix = const [],
}) {
  final out = BytesBuilder()..add(prefix);
  final central = BytesBuilder();
  for (final e in entries) {
    final name = e.rawName ?? utf8.encode(e.name);
    final local = out.length;
    final lh = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(26, name.length, Endian.little);
    out
      ..add(lh.buffer.asUint8List())
      ..add(name);
    final extra = [
      ...e.extra,
      if (e.zip64Size)
        ...zipExtra(0x0001, [
          ...(ByteData(16)
                ..setUint32(0, e.size & 0xFFFFFFFF, Endian.little)
                ..setUint32(4, e.size ~/ 0x100000000, Endian.little)
                ..setUint32(8, e.size & 0xFFFFFFFF, Endian.little)
                ..setUint32(12, e.size ~/ 0x100000000, Endian.little))
              .buffer
              .asUint8List(),
        ]),
    ];
    final size = e.zip64Size ? 0xFFFFFFFF : e.size;
    final h = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, e.madeBy, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, e.flags, Endian.little)
      ..setUint16(10, e.method, Endian.little)
      ..setUint16(12, e.dosTime, Endian.little)
      ..setUint16(14, e.dosDate, Endian.little)
      ..setUint32(20, size, Endian.little)
      ..setUint32(24, size, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint16(30, extra.length, Endian.little)
      ..setUint32(38, e.external, Endian.little)
      ..setUint32(42, local, Endian.little);
    central
      ..add(h.buffer.asUint8List())
      ..add(name)
      ..add(extra);
  }
  final cdOffset = out.length;
  final cd = central.toBytes();
  out.add(cd);
  if (zip64) {
    final z64 = out.length;
    final r = ByteData(56)
      ..setUint32(0, 0x06064b50, Endian.little)
      ..setUint32(4, 44, Endian.little)
      ..setUint32(32, entries.length, Endian.little)
      ..setUint32(40, cd.length, Endian.little)
      ..setUint32(48, cdOffset, Endian.little);
    out.add(r.buffer.asUint8List());
    final loc = ByteData(20)
      ..setUint32(0, 0x07064b50, Endian.little)
      ..setUint32(8, z64, Endian.little)
      ..setUint32(16, 1, Endian.little);
    out.add(loc.buffer.asUint8List());
  }
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(4, disk, Endian.little)
    ..setUint16(8, zip64 ? 0xFFFF : entries.length, Endian.little)
    ..setUint16(10, zip64 ? 0xFFFF : entries.length, Endian.little)
    ..setUint32(12, zip64 ? 0xFFFFFFFF : cd.length, Endian.little)
    ..setUint32(16, zip64 ? 0xFFFFFFFF : cdOffset, Endian.little);
  out.add(end.buffer.asUint8List());
  return out.toBytes();
}

/// Nagłówek tar (512 bajtów) z sumą kontrolną. [ustar]: format POSIX (z polem
/// przedrostka), inaczej GNU.
Uint8List tarHeader(
  String name, {
  int size = 0,
  int type = 0x30,
  int mtime = 1735732800, // 2025-01-01 12:00 UTC
  String prefix = '',
  bool ustar = true,
  String link = '',
}) {
  final h = Uint8List(512);
  void put(int at, List<int> bytes, int max) {
    for (var i = 0; i < bytes.length && i < max; i++) {
      h[at + i] = bytes[i];
    }
  }

  void octal(int at, int length, int value) {
    put(
      at,
      ascii.encode(value.toRadixString(8).padLeft(length - 1, '0')),
      length - 1,
    );
  }

  put(0, utf8.encode(name), 100);
  octal(100, 8, 420);
  octal(108, 8, 1000);
  octal(116, 8, 1000);
  octal(124, 12, size);
  octal(136, 12, mtime);
  h[156] = type;
  put(157, utf8.encode(link), 100);
  if (ustar) {
    put(257, ascii.encode('ustar'), 6);
    put(263, ascii.encode('00'), 2);
    put(345, utf8.encode(prefix), 155);
  } else {
    put(257, ascii.encode('ustar  '), 8);
  }
  for (var i = 148; i < 156; i++) {
    h[i] = 0x20;
  }
  var sum = 0;
  for (final b in h) {
    sum += b;
  }
  put(148, ascii.encode('${sum.toRadixString(8).padLeft(6, '0')}\u0000 '), 8);
  return h;
}

/// Dane wpisu tar dopełnione do 512 bajtów.
Uint8List tarData(List<int> data) {
  final padded = Uint8List((data.length + 511) & ~511)
    ..setRange(0, data.length, data);
  return padded;
}

/// Rekord pax `długość klucz=wartość\n`.
String paxRecord(String key, String value) {
  final body = ' $key=$value\n';
  final n = utf8.encode(body).length;
  var length = n + 1;
  while (n + '$length'.length != length) {
    length = n + '$length'.length;
  }
  return '$length$body';
}

/// Plik gz z nagłówkiem: nazwa [name] (FNAME) i czas [mtime] w sekundach.
Uint8List gzipOf(List<int> data, {String? name, int mtime = 0}) {
  final deflated = const ZLibEncoder().encode(data);
  // Bez nagłówka i sumy zlib: surowy deflate.
  final raw = deflated.sublist(2, deflated.length - 4);
  final header = BytesBuilder()
    ..add([0x1F, 0x8B, 8, if (name == null) 0 else 8])
    ..add(
      (ByteData(4)..setUint32(0, mtime, Endian.little)).buffer.asUint8List(),
    )
    ..add([0, 3]);
  if (name != null) header.add([...latin1.encode(name), 0]);
  final crc = getCrc32(data);
  return (BytesBuilder()
        ..add(header.toBytes())
        ..add(raw)
        ..add(
          (ByteData(8)
                ..setUint32(0, crc, Endian.little)
                ..setUint32(4, data.length & 0xFFFFFFFF, Endian.little))
              .buffer
              .asUint8List(),
        ))
      .toBytes();
}
