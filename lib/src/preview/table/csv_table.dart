import 'dart:typed_data';

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';

/// Separator pól pliku csv i tsv.
enum CsvSeparator {
  comma(0x2C),
  semicolon(0x3B),
  tab(0x09),
  pipe(0x7C);

  const CsvSeparator(this.code);

  final int code;
}

/// Ile początkowych rekordów ogląda rozpoznawanie separatora.
const _sampleRecords = 100;

/// Rozpoznaje separator po pierwszych rekordach (cudzysłowy pomijane): wygrywa ten, który
/// występuje w największej liczbie rekordów tyle samo razy (i najczęściej). Przy remisie
/// albo braku separatora: [preferred].
CsvSeparator detectSeparator(
  Uint8List bytes,
  TextCharset charset, {
  int begin = 0,
  CsvSeparator preferred = CsvSeparator.comma,
}) {
  final unit = charset.unit;
  final counts = {for (final s in CsvSeparator.values) s: <int>[]};
  final current = {for (final s in CsvSeparator.values) s: 0};
  var inQuotes = false;
  var records = 0;
  var pos = begin;
  final end = bytes.length - unit + 1;
  while (pos < end && records < _sampleRecords) {
    final u = _unitAt(bytes, pos, charset);
    pos += unit;
    if (u == 0x22) {
      inQuotes = !inQuotes;
      continue;
    }
    if (inQuotes) continue;
    if (u == 0x0A || u == 0x0D) {
      if (u == 0x0D && pos < end && _unitAt(bytes, pos, charset) == 0x0A) {
        pos += unit;
      }
      for (final s in CsvSeparator.values) {
        counts[s]!.add(current[s]!);
        current[s] = 0;
      }
      records++;
      continue;
    }
    for (final s in CsvSeparator.values) {
      if (u == s.code) current[s] = current[s]! + 1;
    }
  }
  if (records < _sampleRecords && current.values.any((c) => c > 0)) {
    for (final s in CsvSeparator.values) {
      counts[s]!.add(current[s]!);
    }
  }
  CsvSeparator? best;
  var bestScore = 0;
  for (final s in CsvSeparator.values) {
    final list = counts[s]!;
    if (list.isEmpty) continue;
    // Najczęstsza niezerowa liczba wystąpień w rekordzie i w ilu rekordach się powtarza.
    final freq = <int, int>{};
    for (final c in list) {
      if (c > 0) freq[c] = (freq[c] ?? 0) + 1;
    }
    if (freq.isEmpty) continue;
    var mode = 0;
    var modeCount = 0;
    freq.forEach((c, n) {
      if (n > modeCount || (n == modeCount && c > mode)) {
        mode = c;
        modeCount = n;
      }
    });
    // Zgodność ważniejsza niż liczba wystąpień.
    final score = modeCount * 1000 + mode.clamp(0, 999);
    if (score > bestScore || (score == bestScore && s == preferred)) {
      best = s;
      bestScore = score;
    }
  }
  return best ?? preferred;
}

int _unitAt(Uint8List bytes, int pos, TextCharset charset) => switch (charset) {
  TextCharset.utf16le => bytes[pos] | bytes[pos + 1] << 8,
  TextCharset.utf16be => bytes[pos] << 8 | bytes[pos + 1],
  _ => bytes[pos],
};

/// Plik csv albo tsv jako arkusz: bajty pliku i początki pól (4 bajty na pole), treść
/// pola dekodowana dopiero przy rysowaniu. Cudzysłowy według RFC 4180 (`""` to cudzysłów,
/// w polu w cudzysłowach może być separator i nowy wiersz).
final class CsvSheet extends TableSheet {
  CsvSheet._({
    required this.bytes,
    required this.charset,
    required this.separator,
    required this.rowFields,
    required this.fieldStarts,
    required this.rowEnds,
    required this.columnCount,
    required this.truncated,
    required this.name,
  });

  /// Dzieli [bytes] od [begin] (po BOM) na rekordy i pola. Najwięcej [cellBudget] pól
  /// i [maxTableRows] wierszy, [maxTableColumns] pól w rekordzie; dalsze są pomijane
  /// ([truncated]).
  factory CsvSheet.parse(
    Uint8List bytes, {
    required TextCharset charset,
    required CsvSeparator separator,
    required String name,
    int begin = 0,
    int cellBudget = maxTableCells,
  }) {
    final unit = charset.unit;
    final sep = separator.code;
    var fieldStarts = Uint32List(1 << 12);
    var fields = 0;
    var rowFields = Uint32List(1 << 10);
    var rowEnds = Uint32List(1 << 10);
    var rows = 0;
    var columns = 0;
    var truncated = false;
    var budget = cellBudget;
    final end = bytes.length - unit + 1;
    var pos = begin;
    var rowFieldCount = 0;
    var rowOpen = false;
    // Koniec ostatniego zapisanego pola, gdy dalsze pola wiersza są ponad limit.
    var cut = -1;

    void startField(int at) {
      if (rowFieldCount >= maxTableColumns || budget <= 0) {
        truncated = true;
        if (cut < 0) cut = at - unit;
        return;
      }
      if (fields == fieldStarts.length) {
        fieldStarts = Uint32List(fields * 2)..setRange(0, fields, fieldStarts);
      }
      fieldStarts[fields++] = at;
      rowFieldCount++;
      budget--;
    }

    void startRow(int at) {
      if (rows + 1 >= rowFields.length) {
        rowFields = Uint32List(rowFields.length * 2)
          ..setRange(0, rows, rowFields);
        rowEnds = Uint32List(rowEnds.length * 2)..setRange(0, rows, rowEnds);
      }
      rowFields[rows] = fields;
      rowFieldCount = 0;
      cut = -1;
      rowOpen = true;
      startField(at);
    }

    void endRow(int at) {
      rowEnds[rows] = cut >= 0 ? cut : at;
      if (rowFieldCount > columns) columns = rowFieldCount;
      rows++;
      rowOpen = false;
    }

    var atFieldStart = true;
    var inQuotes = false;
    while (pos < end) {
      if (!rowOpen) {
        if (rows >= maxTableRows || budget <= 0) {
          truncated = true;
          break;
        }
        startRow(pos);
        atFieldStart = true;
      }
      final u = _unitAt(bytes, pos, charset);
      if (inQuotes) {
        if (u == 0x22) {
          final next = pos + unit;
          if (next < end && _unitAt(bytes, next, charset) == 0x22) {
            pos = next + unit;
            continue;
          }
          inQuotes = false;
        }
        pos += unit;
        continue;
      }
      if (u == 0x22 && atFieldStart) {
        inQuotes = true;
        atFieldStart = false;
        pos += unit;
        continue;
      }
      if (u == sep) {
        pos += unit;
        startField(pos);
        atFieldStart = true;
        continue;
      }
      if (u == 0x0A || u == 0x0D) {
        final lineEnd = pos;
        pos += unit;
        if (u == 0x0D && pos < end && _unitAt(bytes, pos, charset) == 0x0A) {
          pos += unit;
        }
        endRow(lineEnd);
        continue;
      }
      atFieldStart = false;
      pos += unit;
    }
    if (rowOpen) {
      endRow(pos < end ? pos : bytes.length - (bytes.length - begin) % unit);
    }
    final rowFieldsOut = Uint32List(rows + 1)..setRange(0, rows, rowFields);
    rowFieldsOut[rows] = fields;
    return CsvSheet._(
      bytes: bytes,
      charset: charset,
      separator: separator,
      rowFields: rowFieldsOut,
      fieldStarts: Uint32List.fromList(
        Uint32List.sublistView(fieldStarts, 0, fields),
      ),
      rowEnds: Uint32List.fromList(Uint32List.sublistView(rowEnds, 0, rows)),
      columnCount: columns,
      truncated: truncated,
      name: name,
    );
  }

  final Uint8List bytes;
  final TextCharset charset;
  final CsvSeparator separator;

  /// Pierwsze pole każdego wiersza i na końcu liczba pól.
  final Uint32List rowFields;
  final Uint32List fieldStarts;

  /// Koniec ostatniego pola każdego wiersza (przed znakiem nowego wiersza).
  final Uint32List rowEnds;

  @override
  final String name;

  @override
  final int columnCount;

  @override
  final bool truncated;

  @override
  bool get hidden => false;

  @override
  int get rowCount => rowEnds.length;

  @override
  List<CellRange> get merges => const [];

  /// Treść pola (bez cudzysłowów); null, gdy rekord nie ma tylu pól.
  String? field(int row, int column) {
    if (row < 0 || row >= rowEnds.length) return null;
    final first = rowFields[row];
    final count = rowFields[row + 1] - first;
    if (column < 0 || column >= count) return null;
    final start = fieldStarts[first + column];
    final unit = charset.unit;
    final stop = column + 1 < count
        ? fieldStarts[first + column + 1] - unit
        : rowEnds[row];
    if (stop <= start) return '';
    final raw = decodeText(bytes, start, stop, charset);
    return raw.startsWith('"') ? _unquote(raw) : raw;
  }

  static String _unquote(String raw) {
    final out = StringBuffer();
    var i = 1;
    while (i < raw.length) {
      final c = raw.codeUnitAt(i);
      if (c == 0x22) {
        if (i + 1 < raw.length && raw.codeUnitAt(i + 1) == 0x22) {
          out.writeCharCode(0x22);
          i += 2;
          continue;
        }
        // Po cudzysłowie zamykającym reszta (błąd w pliku) zostaje dosłownie.
        out.write(raw.substring(i + 1));
        break;
      }
      out.writeCharCode(c);
      i++;
    }
    return out.toString();
  }

  @override
  CellView? cell(int row, int column, CellFormatter format) {
    final text = field(row, column);
    if (text == null || text.isEmpty) return null;
    return (
      text: text,
      align: looksLikeNumber(text) ? CellAlign.end : CellAlign.start,
    );
  }

  @override
  void forEachCell(void Function(int row, int column) visit) {
    for (var r = 0; r < rowEnds.length; r++) {
      final count = rowFields[r + 1] - rowFields[r];
      for (var c = 0; c < count; c++) {
        visit(r, c);
      }
    }
  }
}

final _number = RegExp(
  r'^[-+−]?(?:\d{1,3}(?:[ \u00A0\u202F.,’'
  "'"
  r']\d{3})+|\d+)?(?:[.,]\d+)?(?:[eE][-+]?\d+)?\s?%?$',
);

/// Czy tekst z pliku tekstowego wygląda na liczbę (wyrównanie do prawej).
bool looksLikeNumber(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 40) return false;
  if (!t.contains(RegExp(r'\d'))) return false;
  return _number.hasMatch(t);
}
