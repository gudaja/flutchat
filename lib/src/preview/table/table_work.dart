import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/csv_table.dart';
import 'package:flutchat/src/preview/table/ods_reader.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/table/xlsx_reader.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutter/foundation.dart';

/// Rodzaj pliku tabeli.
enum TableFileKind { csv, tsv, xlsx, ods, xls }

/// Wynik otwarcia: skoroszyt albo powód, dla którego się nie da. Dla csv i tsv także
/// użyte kodowanie, BOM i separator.
typedef TableOpened = ({
  TableBook? book,
  TableProblem? problem,
  TextCharset? charset,
  int bom,
  CsvSeparator? separator,
});

/// Trafienia szukania: pary (wiersz, kolumna) w porządku wierszy.
typedef TableMatches = ({Int32List cells, bool truncated});

/// Najwięcej trafień szukania.
const maxTableMatches = 10000;

/// Najwięcej komórek kopiowanego zakresu (razem z pustymi).
const maxTableCopyCells = 2000000;

/// Najdłuższy tekst kopiowanego zakresu.
const maxTableCopyChars = 8 << 20;

/// Odczyt, szukanie i kopiowanie w osobnym wątku (`compute`; na web w tym samym).
abstract final class TableWork {
  /// Uruchamianie pracy w tle; testy widżetów podają wykonanie od razu.
  @visibleForTesting
  static ComputeImpl runner = compute;

  /// Najwięcej komórek pliku; testy podają mniej.
  @visibleForTesting
  static int cellLimit = maxTableCells;

  static Future<TableOpened> open(
    Uint8List bytes,
    TableFileKind kind, {
    required String name,
    TextCharset? charset,
    CsvSeparator? separator,
  }) => runner(_open, (
    bytes: bytes,
    kind: kind,
    name: name,
    charset: charset,
    separator: separator,
    cells: cellLimit,
  ));

  static Future<TableMatches> search(
    TableSheet sheet,
    TableLocale locale,
    String query, {
    TableDates dates = TableDates.excel1900,
  }) => runner(_search, (
    sheet: sheet,
    locale: locale,
    query: query,
    dates: dates,
  ));

  /// Zakres jako tekst z tabulatorami między kolumnami; null, gdy za długi.
  static Future<String?> copy(
    TableSheet sheet,
    TableLocale locale,
    CellRange range, {
    TableDates dates = TableDates.excel1900,
  }) =>
      runner(_copy, (sheet: sheet, locale: locale, range: range, dates: dates));
}

TableOpened openTable(
  Uint8List bytes,
  TableFileKind kind, {
  required String name,
  TextCharset? charset,
  CsvSeparator? separator,
  int cells = maxTableCells,
}) => _open((
  bytes: bytes,
  kind: kind,
  name: name,
  charset: charset,
  separator: separator,
  cells: cells,
));

TableOpened _open(
  ({
    Uint8List bytes,
    TableFileKind kind,
    String name,
    TextCharset? charset,
    CsvSeparator? separator,
    int cells,
  })
  job,
) {
  TableOpened problem(TableProblem p) =>
      (book: null, problem: p, charset: null, bom: 0, separator: null);
  try {
    switch (job.kind) {
      case TableFileKind.csv || TableFileKind.tsv:
        final detected = detectCharset(job.bytes);
        final charset = job.charset ?? detected.charset;
        final bom = charset == detected.charset ? detected.bom : 0;
        // Plik binarny pod rozszerzeniem csv; ręczne kodowanie i tak pokazuje treść.
        final sampleEnd = job.bytes.length < charsetSampleBytes
            ? job.bytes.length
            : charsetSampleBytes;
        if (job.charset == null &&
            (binarySignature(job.bytes) != null ||
                !looksLikeText(job.bytes, bom, sampleEnd, charset))) {
          return (
            book: null,
            problem: TableProblem.corrupted,
            charset: charset,
            bom: bom,
            separator: null,
          );
        }
        final separator =
            job.separator ??
            detectSeparator(
              job.bytes,
              charset,
              begin: bom,
              preferred: job.kind == TableFileKind.tsv
                  ? CsvSeparator.tab
                  : CsvSeparator.comma,
            );
        final sheet = CsvSheet.parse(
          job.bytes,
          charset: charset,
          separator: separator,
          name: job.name,
          begin: bom,
          cellBudget: job.cells,
        );
        return (
          book: TableBook(sheets: [sheet]),
          problem: null,
          charset: charset,
          bom: bom,
          separator: separator,
        );
      case TableFileKind.xlsx || TableFileKind.xls:
        if (job.kind == TableFileKind.xls && oleProblem(job.bytes) == null) {
          // Plik .xls, który jest w środku xlsx, działa; inny (HTML, SYLK) nie.
          if (job.bytes.length < 4 || job.bytes[0] != 0x50) {
            return problem(TableProblem.legacyFormat);
          }
        }
        return (
          book: readXlsx(job.bytes, cellBudget: job.cells),
          problem: null,
          charset: null,
          bom: 0,
          separator: null,
        );
      case TableFileKind.ods:
        return (
          book: readOds(job.bytes, cellBudget: job.cells),
          problem: null,
          charset: null,
          bom: 0,
          separator: null,
        );
    }
  } on TableProblemException catch (e) {
    return problem(e.problem);
  } on Object {
    return problem(TableProblem.corrupted);
  }
}

TableMatches _search(
  ({TableSheet sheet, TableLocale locale, String query, TableDates dates}) job,
) => searchSheet(
  job.sheet,
  CellFormatter(job.locale, dates: job.dates),
  job.query,
);

/// Komórki arkusza, których pokazywany tekst zawiera [query] (bez względu na wielkość
/// liter), najwyżej [maxTableMatches].
TableMatches searchSheet(TableSheet sheet, CellFormatter format, String query) {
  final needle = query.toLowerCase();
  final found = <int>[];
  var truncated = false;
  if (needle.isEmpty) return (cells: Int32List(0), truncated: false);
  try {
    sheet.forEachCell((row, column) {
      final view = sheet.cell(row, column, format);
      if (view == null) return;
      if (view.text.toLowerCase().contains(needle)) {
        if (found.length >= maxTableMatches * 2) {
          truncated = true;
          throw const _Stop();
        }
        found
          ..add(row)
          ..add(column);
      }
    });
  } on _Stop {
    // Limit trafień.
  }
  return (cells: Int32List.fromList(found), truncated: truncated);
}

final class _Stop implements Exception {
  const _Stop();
}

String? _copy(
  ({TableSheet sheet, TableLocale locale, CellRange range, TableDates dates})
  job,
) => copyRange(
  job.sheet,
  CellFormatter(job.locale, dates: job.dates),
  job.range,
);

/// Zakres [range] jako tekst: kolumny rozdzielone tabulatorem, wiersze nowym wierszem.
/// Komórka z tabulatorem, nowym wierszem albo cudzysłowem idzie w cudzysłowach (jak
/// w arkuszach). Null, gdy zakres ma więcej niż [maxTableCopyCells] komórek albo tekst
/// byłby dłuższy niż [maxTableCopyChars].
String? copyRange(TableSheet sheet, CellFormatter format, CellRange range) {
  final out = StringBuffer();
  final bottom = range.bottom < sheet.rowCount
      ? range.bottom
      : sheet.rowCount - 1;
  final right = range.right < sheet.columnCount
      ? range.right
      : sheet.columnCount - 1;
  if ((bottom - range.top + 1) * (right - range.left + 1) > maxTableCopyCells) {
    return null;
  }
  for (var r = range.top; r <= bottom; r++) {
    for (var c = range.left; c <= right; c++) {
      if (c > range.left) out.write('\t');
      final text = sheet.cell(r, c, format)?.text ?? '';
      if (text.contains(RegExp('[\t\n\r"]'))) {
        out.write('"${text.replaceAll('"', '""')}"');
      } else {
        out.write(text);
      }
    }
    if (r < bottom) out.write('\n');
    if (out.length > maxTableCopyChars) return null;
  }
  return out.toString();
}
