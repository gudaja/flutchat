import 'dart:typed_data';

import 'package:flutchat/src/preview/text/text_charset.dart';

/// Szerokość tabulatora w kolumnach.
const tabColumns = 4;

/// Najdłuższy wiersz bez zawijania: dłuższy wiersz pliku (np. 10 MB w jednym wierszu) dzieli
/// się na kolejne wiersze ekranu po tyle kolumn, więc żaden tekst do narysowania nie jest
/// ogromny.
const maxRowColumns = 1000;

/// Najwięcej wierszy ekranu: indeks to 8 bajtów na wiersz, więc plik z samych końców
/// wiersza (64 MB to 64 mln wierszy) zająłby pół gigabajta. Dalsza część pliku nie jest
/// pokazywana ([TextRows.truncated]). O jeden mniej niż potęga dwójki: początki wierszy
/// razem z końcem pliku mieszczą się w tablicy bez podwajania.
const maxTextRows = (1 << 22) - 1;

/// Ile kolumn zajmuje znak w czcionce o stałej szerokości: znaki łączące i niewidoczne 0,
/// szerokie (CJK, emoji) 2, reszta 1.
int charColumns(int cp) {
  if (cp < 0x300) return 1;
  if (cp <= 0x36F ||
      (cp >= 0x200B && cp <= 0x200F) ||
      (cp >= 0xFE00 && cp <= 0xFE0F) ||
      (cp >= 0x1AB0 && cp <= 0x1AFF) ||
      (cp >= 0x20D0 && cp <= 0x20FF)) {
    return 0;
  }
  if ((cp >= 0x1100 && cp <= 0x115F) ||
      (cp >= 0x2E80 && cp <= 0xA4CF) ||
      (cp >= 0xAC00 && cp <= 0xD7A3) ||
      (cp >= 0xF900 && cp <= 0xFAFF) ||
      (cp >= 0xFE30 && cp <= 0xFE4F) ||
      (cp >= 0xFF00 && cp <= 0xFF60) ||
      (cp >= 0xFFE0 && cp <= 0xFFE6) ||
      (cp >= 0x1F300 && cp <= 0x1F64F) ||
      (cp >= 0x1F900 && cp <= 0x1F9FF) ||
      (cp >= 0x20000 && cp <= 0x3FFFD)) {
    return 2;
  }
  return 1;
}

/// Wiersze ekranu pliku tekstowego: początki w bajtach, numer wiersza pliku każdego z nich
/// i (na żądanie) początek w znakach UTF-16 całego tekstu (do kolorowania składni).
final class TextRows {
  const TextRows({
    required this.starts,
    required this.lines,
    required this.lineCount,
    required this.widest,
    this.charStarts,
    this.truncated = false,
  });

  /// Początek każdego wiersza w bajtach i na końcu długość pliku (wierszy + 1).
  final Uint32List starts;

  /// Numer wiersza pliku (od 0) dla każdego wiersza ekranu.
  final Uint32List lines;

  /// Liczba wierszy pliku.
  final int lineCount;

  /// Najszerszy wiersz ekranu w kolumnach.
  final int widest;

  /// Początek każdego wiersza w jednostkach UTF-16 tekstu od [TextRows.starts] pierwszego.
  final Uint32List? charStarts;

  /// Plik ma więcej wierszy ekranu niż limit: widać tylko początek.
  final bool truncated;

  int get length => lines.length;

  /// Czy wiersz ekranu [row] zaczyna wiersz pliku (dostaje numer).
  bool startsLine(int row) => row == 0 || lines[row] != lines[row - 1];

  /// Pierwszy wiersz ekranu wiersza pliku [line] (od 0); ostatni, gdy takiego nie ma.
  int rowOfLine(int line) {
    var lo = 0;
    var hi = length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid] < line) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}

/// Rosnąca tablica liczb bez list z obiektami (milion wierszy to 4 MB).
final class _Uint32Builder {
  Uint32List _data = Uint32List(1024);
  int length = 0;

  void add(int value) {
    if (length == _data.length) {
      final bigger = Uint32List(_data.length * 2)..setRange(0, length, _data);
      _data = bigger;
    }
    _data[length++] = value;
  }

  Uint32List take() => Uint32List.sublistView(_data, 0, length);
}

/// Dzieli tekst z [bytes] (od [begin], czyli za BOM) na wiersze ekranu o najwyżej [columns]
/// kolumnach. Koniec wiersza to LF, CRLF albo samo CR; końcowy znak nowego wiersza nie
/// tworzy pustego wiersza na końcu. Z [withChars] liczy też [TextRows.charStarts]. Po
/// [maxRows] wierszach ekranu podział się kończy ([TextRows.truncated]).
TextRows buildRows(
  Uint8List bytes,
  TextCharset charset,
  int columns, {
  int begin = 0,
  bool withChars = false,
  int maxRows = maxTextRows,
}) {
  final limit = columns < 1 ? 1 : columns;
  final end = bytes.length;
  final starts = _Uint32Builder();
  final lines = _Uint32Builder();
  final chars = withChars ? _Uint32Builder() : null;
  final reader = CharReader(bytes, charset, begin, end);
  var line = 0;
  var col = 0;
  var widest = 0;
  var unitsSoFar = 0;
  var lastLine = 0;
  int? cut;
  bool startRow(int at) {
    if (starts.length >= maxRows) {
      cut = at;
      return false;
    }
    starts.add(at);
    lines.add(line);
    lastLine = line;
    chars?.add(unitsSoFar);
    return true;
  }

  startRow(begin);
  while (reader.hasMore) {
    final at = reader.pos;
    final cp = reader.next();
    unitsSoFar += cp > 0xFFFF ? 2 : 1;
    if (cp == 0x0A || cp == 0x0D) {
      if (cp == 0x0D && reader.hasMore) {
        final save = reader.pos;
        if (reader.next() == 0x0A) {
          unitsSoFar++;
        } else {
          reader.pos = save;
        }
      }
      if (col > widest) widest = col;
      col = 0;
      line++;
      if (reader.hasMore && !startRow(reader.pos)) break;
      continue;
    }
    var width = cp == 0x09 ? tabColumns - col % tabColumns : charColumns(cp);
    if (col > 0 && col + width > limit) {
      if (col > widest) widest = col;
      col = 0;
      // Znak przechodzi do nowego wiersza ekranu: liczony od jego początku.
      unitsSoFar -= cp > 0xFFFF ? 2 : 1;
      if (!startRow(at)) break;
      unitsSoFar += cp > 0xFFFF ? 2 : 1;
      if (cp == 0x09) width = tabColumns;
    }
    col += width;
  }
  if (col > widest) widest = col;
  final truncated = cut != null;
  starts.add(cut ?? end);
  return TextRows(
    starts: starts.take(),
    lines: lines.take(),
    lineCount: truncated
        ? lastLine + 1
        : line + (end > begin && !_endsWithNewline(bytes, charset) ? 1 : 0),
    widest: widest,
    charStarts: chars?.take(),
    truncated: truncated,
  );
}

bool _endsWithNewline(Uint8List bytes, TextCharset charset) {
  final n = bytes.length;
  if (charset.unit == 2) {
    if (n < 2) return false;
    final unit = charset == TextCharset.utf16le
        ? bytes[n - 2] | bytes[n - 1] << 8
        : bytes[n - 2] << 8 | bytes[n - 1];
    return unit == 0x0A || unit == 0x0D;
  }
  return n > 0 && (bytes[n - 1] == 0x0A || bytes[n - 1] == 0x0D);
}

/// Fragment wiersza ekranu: tekst do narysowania i rodzaj kolorowania (-1: zwykły tekst).
typedef RowSegment = ({String text, int kind});

/// Tekst wiersza ekranu od [start] do [end] (bajty) tak, jak go widać: bez końca wiersza,
/// tabulatory jako spacje do następnej kolumny tabulatora, znaki sterujące jako U+FFFD.
///
/// Z [runs] (trójki: początek, koniec w znakach UTF-16 całego tekstu, rodzaj) i [charStart]
/// (początek wiersza w tych samych znakach) dzieli tekst na fragmenty według rodzaju.
List<RowSegment> rowSegments(
  Uint8List bytes,
  TextCharset charset,
  int start,
  int end, {
  int charStart = 0,
  Int32List? runs,
}) {
  final reader = CharReader(bytes, charset, start, end);
  final segments = <RowSegment>[];
  final buffer = StringBuffer();
  var kind = -1;
  var col = 0;
  var unit = charStart;
  var run = runs == null ? -1 : _firstRun(runs, charStart);
  int kindAt(int pos) {
    if (runs == null) return -1;
    while (run * 3 < runs.length && runs[run * 3 + 1] <= pos) {
      run++;
    }
    if (run * 3 >= runs.length) return -1;
    return runs[run * 3] <= pos ? runs[run * 3 + 2] : -1;
  }

  while (reader.hasMore) {
    final cp = reader.next();
    if (cp == 0x0A || cp == 0x0D) break;
    final k = kindAt(unit);
    unit += cp > 0xFFFF ? 2 : 1;
    if (k != kind && buffer.isNotEmpty) {
      segments.add((text: buffer.toString(), kind: kind));
      buffer.clear();
    }
    kind = k;
    if (cp == 0x09) {
      final width = tabColumns - col % tabColumns;
      buffer.write(' ' * width);
      col += width;
      continue;
    }
    final shown = cp < 0x20 || (cp >= 0x7F && cp < 0xA0) ? replacementChar : cp;
    buffer.writeCharCode(shown);
    col += charColumns(shown);
  }
  if (buffer.isNotEmpty) segments.add((text: buffer.toString(), kind: kind));
  return segments;
}

int _firstRun(Int32List runs, int pos) {
  var lo = 0;
  var hi = runs.length ~/ 3;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (runs[mid * 3 + 1] <= pos) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// Tekst wiersza ekranu bez podziału na rodzaje.
String rowText(Uint8List bytes, TextCharset charset, int start, int end) =>
    rowSegments(bytes, charset, start, end).map((s) => s.text).join();

/// Wynik szukania: trójki (wiersz ekranu, początek, długość w tekście wiersza z
/// [rowText]) i czy wyników było więcej niż limit.
typedef TextMatches = ({Int32List matches, bool truncated});

/// Szuka [query] bez względu na wielkość liter w każdym wierszu ekranu (trafienie na granicy
/// dwóch wierszy ekranu bardzo długiego wiersza pliku nie jest znajdowane). Najwyżej
/// [maxMatches] wyników.
TextMatches searchRows(
  Uint8List bytes,
  TextCharset charset,
  TextRows rows,
  String query, {
  int maxMatches = 10000,
}) {
  if (query.isEmpty) return (matches: Int32List(0), truncated: false);
  final pattern = RegExp(
    RegExp.escape(query),
    caseSensitive: false,
    unicode: true,
  );
  final found = <int>[];
  var truncated = false;
  final lower = query.toLowerCase();
  final asciiOnly = !query.codeUnits.any((u) => u > 0x7F);
  for (var row = 0; row < rows.length; row++) {
    final text = rowText(
      bytes,
      charset,
      rows.starts[row],
      rows.starts[row + 1],
    );
    if (text.length < query.length) continue;
    // Szybkie odrzucenie wierszy bez trafienia dla zapytań ASCII.
    if (asciiOnly && !text.toLowerCase().contains(lower)) continue;
    for (final match in pattern.allMatches(text)) {
      if (match.end == match.start) continue;
      if (found.length ~/ 3 >= maxMatches) {
        truncated = true;
        break;
      }
      found
        ..add(row)
        ..add(match.start)
        ..add(match.end - match.start);
    }
    if (truncated) break;
  }
  return (matches: Int32List.fromList(found), truncated: truncated);
}
