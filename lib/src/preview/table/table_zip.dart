import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutchat/src/preview/table/xml_scan.dart';
import 'package:flutter/foundation.dart';

/// Najwięcej bajtów po rozpakowaniu wszystkich czytanych części jednego pliku (arkusz
/// 200 tys. wierszy × 20 kolumn to około 150 MB XML w xlsx i 500 MB w ods). Duże części
/// czyta [TableZip.stream] bez trzymania ich w pamięci, więc limit ogranicza czas pracy
/// nad „bombą”, a nie pamięć.
const maxUnzippedBytes = kIsWeb ? 192 << 20 : 1 << 30;

/// Najwięcej pozycji w archiwum.
const maxZipEntries = 20000;

/// Najwięcej bajtów jednego elementu XML (znacznika, tekstu albo komórki z przypiętą
/// wartością) w części arkusza czytanej kawałkami. Bufor czytnika rośnie do rozmiaru
/// elementu, więc jeden tekst 400 MB (spakowany do 400 KB) zajmował ponad gigabajt.
const maxTableXmlTokenBytes = 16 << 20;

/// Rozpakowana treść przekroczyła limit ([TableZip.read]).
final class ZipLimitExceeded implements Exception {
  const ZipLimitExceeded();
}

/// Ile bajtów jeszcze wolno rozpakować (wspólne dla całego pliku).
final class ZipBudget {
  ZipBudget([this.remaining = maxUnzippedBytes]);

  int remaining;
}

/// Archiwum zip arkusza (xlsx, ods). Czyta tylko wskazane części, a rozmiar po
/// rozpakowaniu liczy w trakcie rozpakowywania, bez ufania nagłówkom.
final class TableZip {
  TableZip._(this._files);

  final Map<String, ArchiveFile> _files;

  /// Archiwum z [bytes]; null, gdy to nie zip albo spis treści jest uszkodzony.
  static TableZip? open(Uint8List bytes) {
    if (bytes.length < 4 ||
        bytes[0] != 0x50 ||
        bytes[1] != 0x4B ||
        bytes[2] != 0x03 ||
        bytes[3] != 0x04) {
      return null;
    }
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      if (archive.length > maxZipEntries) return null;
      final files = <String, ArchiveFile>{};
      for (final file in archive.files) {
        if (!file.isFile) continue;
        files.putIfAbsent(normalizeZipPath(file.name), () => file);
      }
      return files.isEmpty ? null : TableZip._(files);
    } on Object {
      return null;
    }
  }

  bool has(String path) => _files.containsKey(normalizeZipPath(path));

  /// Rozpakowana część [path]; null, gdy jej nie ma albo jest uszkodzona. Rzuca
  /// [ZipLimitExceeded], gdy budżet [budget] się skończył.
  Uint8List? read(String path, ZipBudget budget) {
    final file = _files[normalizeZipPath(path)];
    if (file == null) return null;
    final compression = file.compression;
    if (compression != null &&
        compression != CompressionType.none &&
        compression != CompressionType.deflate) {
      return null;
    }
    final output = _LimitedOutput(budget.remaining);
    // Po nieudanym odczycie część zostaje w archiwum: za dużą czyta potem [stream]
    // (np. `content.xml` dokumentu odt ponad limit odczytu w całości).
    try {
      file.decompress(output);
    } on ZipLimitExceeded {
      budget.remaining = 0;
      rethrow;
    } on Object {
      return null;
    }
    file.clear();
    if (output.length > budget.remaining) {
      budget.remaining = 0;
      throw const ZipLimitExceeded();
    }
    budget.remaining -= output.length;
    return output.getBytes();
  }

  /// Część [path] rozpakowywana kawałkami w trakcie czytania (arkusze, wspólne napisy,
  /// `content.xml`); null, gdy jej nie ma albo jest zapisana nieobsługiwaną metodą.
  ByteSource? stream(String path, ZipBudget budget) {
    final file = _files[normalizeZipPath(path)];
    final raw = file?.rawContent;
    if (file == null || raw == null) return null;
    final compression = file.compression;
    try {
      // Strumień części jest wspólny: drugi odczyt (np. style i treść dokumentu) zaczyna
      // od początku, a nie od miejsca, w którym skończył pierwszy.
      final input = raw.getStream(decompress: false)..reset();
      if (compression == null || compression == CompressionType.none) {
        return _ZipStream(input, budget);
      }
      if (compression != CompressionType.deflate) return null;
      return _ZipStream(
        const ZLibDecoder().decodeLazy(input, raw: true),
        budget,
      );
    } on Object {
      return null;
    }
  }
}

/// Czytnik XML części [path] rozpakowywanej kawałkami, z buforem najwyżej
/// [tokenLimit] bajtów (dłuższy element rzuca [ZipLimitExceeded]); null, gdy części nie
/// ma.
XmlScanner? scanZipPart(
  TableZip zip,
  String path,
  ZipBudget budget, {
  int tokenLimit = maxTableXmlTokenBytes,
}) {
  final source = zip.stream(path, budget);
  return source == null
      ? null
      : XmlScanner.stream(_TokenLimit(source, tokenLimit));
}

/// Źródło danych, które nie pozwala buforowi czytnika XML rosnąć ponad limit (bufor
/// rośnie tylko wtedy, gdy jeden element się w nim nie mieści).
final class _TokenLimit implements ByteSource {
  _TokenLimit(this._source, this._limit);

  final ByteSource _source;
  final int _limit;

  @override
  int readInto(Uint8List into, int at, int count) {
    if (into.length > _limit) throw const ZipLimitExceeded();
    return _source.readInto(into, at, count);
  }
}

/// Rozpakowywana na bieżąco część archiwum. Bajty liczy w miarę rozpakowywania; po
/// przekroczeniu budżetu rzuca [ZipLimitExceeded]. Uszkodzone dane kończą odczyt jak
/// koniec pliku.
final class _ZipStream implements ByteSource {
  _ZipStream(this._input, this._budget);

  final InputStream _input;
  final ZipBudget _budget;
  bool _done = false;

  @override
  int readInto(Uint8List into, int at, int count) {
    if (_done || count <= 0) return 0;
    int read;
    try {
      read = _input.readInto(into, at, count);
    } on Object {
      read = 0;
    }
    if (read <= 0) {
      _done = true;
      _input.closeSync();
      return 0;
    }
    if (read > _budget.remaining) {
      _budget.remaining = 0;
      _done = true;
      _input.closeSync();
      throw const ZipLimitExceeded();
    }
    _budget.remaining -= read;
    return read;
  }
}

/// Ścieżka w archiwum bez początkowego ukośnika, z `/`, małymi literami (nazwy części
/// pakietu OPC nie rozróżniają wielkości liter).
String normalizeZipPath(String path) {
  var p = path.replaceAll(r'\', '/');
  while (p.startsWith('/')) {
    p = p.substring(1);
  }
  return p.toLowerCase();
}

/// Ścieżka [target] względem katalogu części [base] (`xl/workbook.xml` + `worksheets/a.xml`
/// → `xl/worksheets/a.xml`; `/xl/a.xml` od korzenia).
String resolveZipPath(String base, String target) {
  if (target.startsWith('/')) return normalizeZipPath(target);
  final slash = base.lastIndexOf('/');
  final parts = <String>[if (slash > 0) ...base.substring(0, slash).split('/')];
  for (final part in target.split('/')) {
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (part.isNotEmpty && part != '.') {
      parts.add(part);
    }
  }
  return normalizeZipPath(parts.join('/'));
}

/// Bufor rozpakowanej części z limitem sprawdzanym przy każdym zapisie.
final class _LimitedOutput extends OutputMemoryStream {
  _LimitedOutput(this.limit) : super(size: math.min(limit, 1 << 16) + 1);

  final int limit;

  void _check(int count) {
    if (length + count > limit) throw const ZipLimitExceeded();
  }

  @override
  void reserve(int total) => super.reserve(math.min(total, limit));

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeRange(Uint8List bytes, int start, int end) {
    _check(end - start);
    super.writeRange(bytes, start, end);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _check(count);
    super.writeBackReference(distance, count);
  }
}
