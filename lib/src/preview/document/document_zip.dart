import 'dart:math' as math;

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/table/table_zip.dart';
import 'package:flutchat/src/preview/table/xml_scan.dart';
import 'package:flutter/foundation.dart';

export 'package:flutchat/src/preview/table/table_zip.dart'
    show ZipLimitExceeded, normalizeZipPath, resolveZipPath;
export 'package:flutchat/src/preview/table/xml_scan.dart';

/// Najwięcej bajtów po rozpakowaniu wszystkich części dokumentu (treść, style, obrazy).
const maxDocUnzippedBytes = kIsWeb ? 128 << 20 : 512 << 20;

/// Najwięcej bajtów małej części czytanej w całości (style, numeracja, spis epub).
const maxDocPartBytes = 16 << 20;

/// Najwięcej bajtów jednego elementu XML (znacznika albo tekstu) w części czytanej
/// kawałkami. Bufor czytnika rośnie do rozmiaru elementu, więc kilkaset megabajtów
/// jednego tekstu (spakowanych do kilkuset kilobajtów) zajęłoby ponad gigabajt pamięci.
const maxDocXmlTokenBytes = 64 << 20;

/// Archiwum dokumentu (docx, odt, epub) ze wspólnym limitem rozpakowania. Czyta tylko
/// wskazane części; rozmiar po rozpakowaniu liczy w trakcie, bez ufania nagłówkom.
final class DocZip {
  DocZip._(this._zip);

  final TableZip _zip;
  final ZipBudget budget = ZipBudget(unzippedLimit);

  /// Limit rozpakowania; testy podają mniejszy.
  @visibleForTesting
  static int unzippedLimit = maxDocUnzippedBytes;

  /// Limit jednego elementu XML czytanego kawałkami; testy podają mniejszy.
  @visibleForTesting
  static int tokenLimit = maxDocXmlTokenBytes;

  /// Archiwum z [bytes]; null, gdy to nie zip albo spis treści jest uszkodzony.
  static DocZip? open(Uint8List bytes) {
    final zip = TableZip.open(bytes);
    return zip == null ? null : DocZip._(zip);
  }

  bool has(String path) => _zip.has(path);

  /// Części już rozpakowane: archiwum oddaje każdą tylko raz, a ten sam obraz bywa
  /// użyty w dokumencie wiele razy.
  final Map<String, Uint8List?> _parts = {};
  final Map<String, DocImage> _images = {};

  /// Mała część w całości (najwyżej [maxDocPartBytes]); null, gdy jej nie ma, jest
  /// uszkodzona albo za duża. Rzuca [ZipLimitExceeded], gdy skończył się budżet całego
  /// pliku.
  Uint8List? read(String path, {int limit = maxDocPartBytes}) {
    final key = normalizeZipPath(path);
    if (_parts.containsKey(key)) return _parts[key];
    return _parts[key] = _read(path, limit);
  }

  Uint8List? _read(String path, int limit) {
    if (!_zip.has(path)) return null;
    final part = ZipBudget(math.min(limit, budget.remaining));
    try {
      final bytes = _zip.read(path, part);
      budget.remaining -= bytes?.length ?? 0;
      return bytes;
    } on ZipLimitExceeded {
      if (budget.remaining <= limit) {
        budget.remaining = 0;
        rethrow;
      }
      budget.remaining -= limit;
      return null;
    }
  }

  /// Duża część czytana kawałkami (treść dokumentu); null, gdy jej nie ma. Element
  /// dłuższy niż [tokenLimit] przerywa odczyt jak przekroczony budżet
  /// ([ZipLimitExceeded]).
  XmlScanner? scan(String path) {
    final source = _zip.stream(path, budget);
    return source == null
        ? null
        : XmlScanner.stream(_TokenLimit(source, tokenLimit));
  }

  /// Obraz z części [path]: za duży albo uszkodzony dostaje powód zamiast bajtów, a bomba
  /// zip w obrazie nie zatrzymuje reszty dokumentu.
  DocImage image(String path, {String alt = ''}) {
    final key = normalizeZipPath(path);
    final known = _images[key];
    if (known != null) {
      return DocImage(
        bytes: known.bytes,
        url: known.url,
        alt: alt,
        width: known.width,
        height: known.height,
        issue: known.issue,
        formatName: known.formatName,
      );
    }
    return _images[key] = _image(path, alt);
  }

  DocImage _image(String path, String alt) {
    if (!_zip.has(path)) {
      return DocImage(alt: alt, issue: DocImageIssue.missing);
    }
    final part = ZipBudget(math.min(maxDocImageFileBytes, budget.remaining));
    final start = part.remaining;
    try {
      final bytes = _zip.read(path, part);
      budget.remaining -= start - part.remaining;
      return docImageFrom(bytes, alt: alt);
    } on ZipLimitExceeded {
      budget.remaining -= start;
      return DocImage(alt: alt, issue: DocImageIssue.tooLarge);
    }
  }
}

/// Źródło danych dla czytnika XML, które nie pozwala jego buforowi rosnąć ponad limit
/// (bufor rośnie tylko wtedy, gdy jeden element się w nim nie mieści).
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
