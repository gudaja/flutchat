import 'dart:typed_data';

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutter/foundation.dart';

/// Najwięcej komórek z treścią w jednym pliku (wszystkie arkusze razem). Komórka to
/// 13 bajtów, więc 6 mln to około 80 MB; na web praca idzie w wątku interfejsu.
const maxTableCells = kIsWeb ? 1000000 : 6000000;

/// Najwięcej wierszy arkusza (jak w Excelu i LibreOffice).
const maxTableRows = 1 << 20;

/// Najwięcej kolumn arkusza (XFD w Excelu i LibreOffice).
const maxTableColumns = 1 << 14;

/// Najwięcej scaleń w arkuszu; dalsze są pomijane.
const maxTableMerges = 20000;

/// Najwięcej linków w arkuszu; dalsze są pomijane.
const maxTableLinks = 20000;

/// Najdłuższy tekst jednej komórki (Excel mieści 32 767 znaków); dłuższy jest ucinany
/// z wielokropkiem. Bez limitu jedna komórka ods z milionami `<text:s text:c="1000"/>`
/// (pół megabajta pliku) zajmowała kilkanaście gigabajtów pamięci.
const maxCellChars = 1 << 15;

/// Najwięcej znaków wszystkich napisów pliku (wspólnych i z komórek).
const maxTableChars = kIsWeb ? 32 << 20 : 128 << 20;

/// Najwięcej napisów w pliku (np. pustych `<si/>` we wspólnych napisach xlsx).
const maxTableStrings = kIsWeb ? 2 << 20 : 16 << 20;

/// Tekst jednej komórki składany z kawałków, najwyżej [maxCellChars] znaków.
final class CellTextBuffer {
  final _buffer = StringBuffer();
  bool _cut = false;

  bool get isEmpty => _buffer.isEmpty;

  void write(String text) {
    if (_cut || text.isEmpty) return;
    final room = maxCellChars - _buffer.length;
    if (text.length <= room) {
      _buffer.write(text);
      return;
    }
    var end = room;
    // Bez połowy pary zastępczej na końcu.
    if (end > 0 && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
    _buffer.write(text.substring(0, end));
    _cut = true;
  }

  void clear() {
    _buffer.clear();
    _cut = false;
  }

  @override
  String toString() => _cut ? '$_buffer…' : _buffer.toString();
}

/// Rodzaj komórki.
abstract final class CellKind {
  static const empty = 0;
  static const number = 1;
  static const text = 2;
  static const boolean = 3;
  static const error = 4;
}

/// Wyrównanie komórki: liczby do prawej, wartości logiczne i błędy do środka.
enum CellAlign { start, end, center }

/// Komórka do pokazania.
typedef CellView = ({String text, CellAlign align});

/// Prostokąt komórek od [top], [left] do [bottom], [right] włącznie (od 0).
@immutable
final class CellRange {
  const CellRange(this.top, this.left, this.bottom, this.right);

  final int top;
  final int left;
  final int bottom;
  final int right;

  bool contains(int row, int column) =>
      row >= top && row <= bottom && column >= left && column <= right;

  bool get isSingle => top == bottom && left == right;

  @override
  bool operator ==(Object other) =>
      other is CellRange &&
      other.top == top &&
      other.left == left &&
      other.bottom == bottom &&
      other.right == right;

  @override
  int get hashCode => Object.hash(top, left, bottom, right);

  @override
  String toString() =>
      '${cellAddress(top, left)}:${cellAddress(bottom, right)}';
}

/// Nazwa kolumny jak w arkuszu: 0 → A, 25 → Z, 26 → AA.
String columnName(int column) {
  final codes = <int>[];
  var n = column + 1;
  while (n > 0) {
    final rest = (n - 1) % 26;
    codes.add(0x41 + rest);
    n = (n - 1) ~/ 26;
  }
  return String.fromCharCodes(codes.reversed);
}

/// Adres komórki, np. B3.
String cellAddress(int row, int column) => '${columnName(column)}${row + 1}';

/// Adres jak `B3` albo `$B$3` (bez arkusza) na (wiersz, kolumna) od 0; null, gdy błędny.
(int, int)? parseCellAddress(String text, [int start = 0, int? end]) {
  final stop = end ?? text.length;
  var i = start;
  if (i < stop && text.codeUnitAt(i) == 0x24) i++;
  var column = 0;
  final letters = i;
  while (i < stop) {
    var c = text.codeUnitAt(i);
    if (c >= 0x61 && c <= 0x7A) c -= 0x20;
    if (c < 0x41 || c > 0x5A) break;
    column = column * 26 + (c - 0x40);
    if (column > maxTableColumns) return null;
    i++;
  }
  if (i == letters) return null;
  if (i < stop && text.codeUnitAt(i) == 0x24) i++;
  var row = 0;
  final digits = i;
  while (i < stop) {
    final c = text.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) return null;
    row = row * 10 + (c - 0x30);
    if (row > maxTableRows) return null;
    i++;
  }
  if (i == digits || row == 0) return null;
  return (row - 1, column - 1);
}

/// Zakres `A1:B2` (albo pojedyncza komórka) na [CellRange]; null, gdy błędny.
CellRange? parseCellRange(String text) {
  final colon = text.indexOf(':');
  final a = parseCellAddress(text, 0, colon < 0 ? null : colon);
  if (a == null) return null;
  final b = colon < 0 ? a : parseCellAddress(text, colon + 1);
  if (b == null) return null;
  return CellRange(
    a.$1 < b.$1 ? a.$1 : b.$1,
    a.$2 < b.$2 ? a.$2 : b.$2,
    a.$1 > b.$1 ? a.$1 : b.$1,
    a.$2 > b.$2 ? a.$2 : b.$2,
  );
}

/// Arkusz do pokazania. Komórki odczytuje się tylko dla widocznego obszaru.
abstract class TableSheet {
  String get name;

  /// Arkusz ukryty w pliku (pokazywany z oznaczeniem).
  bool get hidden;

  /// Wiersze od pierwszego do ostatniego z treścią albo scaleniem.
  int get rowCount;

  int get columnCount;

  /// Arkusz był większy niż limit: widać tylko jego początek.
  bool get truncated;

  /// Komórka do pokazania; null, gdy pusta.
  CellView? cell(int row, int column, CellFormatter format);

  /// Scalenia komórek (najwyżej [maxTableMerges]).
  List<CellRange> get merges;

  /// Adres linku komórki (zewnętrzny, z pliku); null, gdy go nie ma.
  String? link(int row, int column) => null;

  /// Kolejne komórki z treścią (wiersz, kolumna) w porządku wierszy, do szukania.
  void forEachCell(void Function(int row, int column) visit);
}

/// Skoroszyt: arkusze, arkusz na start i system dat.
@immutable
final class TableBook {
  const TableBook({
    required this.sheets,
    this.active = 0,
    this.dates = TableDates.excel1900,
  });

  final List<TableSheet> sheets;

  /// Arkusz otwarty na początku.
  final int active;

  /// Od którego dnia liczone są daty w komórkach.
  final TableDates dates;
}

/// Napisy wszystkich komórek w jednym ciągu znaków (bez obiektu na komórkę).
final class TableStrings {
  TableStrings(this._data, this._offsets);

  final String _data;
  final Uint32List _offsets;

  int get length => _offsets.length - 1;

  String operator [](int index) =>
      _data.substring(_offsets[index], _offsets[index + 1]);
}

/// Budowa [TableStrings].
final class TableStringsBuilder {
  /// Limity napisów; testy podają mniejsze.
  @visibleForTesting
  static int charLimit = maxTableChars;
  @visibleForTesting
  static int stringLimit = maxTableStrings;

  final _buffer = StringBuffer();
  var _offsets = Uint32List(1024);
  var _count = 0;
  var _chars = 0;

  int get length => _count;

  /// Dodaje napis i zwraca jego numer. Rzuca [TableProblemException] (za duży plik),
  /// gdy napisów albo znaków jest więcej niż [maxTableStrings] i [maxTableChars].
  int add(String text) {
    if (_count >= stringLimit || _chars + text.length > charLimit) {
      throw const TableProblemException(TableProblem.tooLarge);
    }
    if (_count + 1 >= _offsets.length) {
      _offsets = _grow32(_offsets, _offsets.length * 2);
    }
    _buffer.write(text);
    _chars += text.length;
    _count++;
    _offsets[_count] = _chars;
    return _count - 1;
  }

  TableStrings build() => TableStrings(
    _buffer.toString(),
    Uint32List.fromList(Uint32List.sublistView(_offsets, 0, _count + 1)),
  );
}

Uint32List _grow32(Uint32List list, int length) =>
    Uint32List(length)..setRange(0, list.length, list);

/// Arkusz z komórkami w zwartych tablicach (xlsx, ods): wiersze z treścią po kolei, w każdym
/// komórki po kolumnach. Komórka to kolumna (2 bajty), rodzaj (1), format (2) i wartość (8):
/// liczba albo numer napisu w [TableStrings].
final class GridSheet extends TableSheet {
  GridSheet({
    required this.name,
    required this.hidden,
    required this.rowCount,
    required this.columnCount,
    required this.truncated,
    required this.rowNumbers,
    required this.rowStarts,
    required this.columns,
    required this.kinds,
    required this.formats,
    required this.values,
    required this.strings,
    required this.formatCodes,
    required this.merges,
    required this.links,
  });

  @override
  final String name;
  @override
  final bool hidden;
  @override
  final int rowCount;
  @override
  final int columnCount;
  @override
  final bool truncated;

  /// Numery wierszy z treścią (od 0, rosnąco).
  final Int32List rowNumbers;

  /// Pierwsza komórka każdego wiersza z [rowNumbers] i na końcu liczba komórek.
  final Int32List rowStarts;
  final Uint16List columns;
  final Uint8List kinds;

  /// Numer formatu w [formatCodes].
  final Uint16List formats;
  final Float64List values;
  final TableStrings strings;
  final List<String> formatCodes;
  @override
  final List<CellRange> merges;

  /// Linki: klucz [linkKey] → adres.
  final Map<int, String> links;

  int get cellCount => kinds.length;

  /// Indeks komórki albo -1.
  int indexOf(int row, int column) {
    var lo = 0;
    var hi = rowNumbers.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (rowNumbers[mid] < row) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= rowNumbers.length || rowNumbers[lo] != row) return -1;
    var a = rowStarts[lo];
    var b = rowStarts[lo + 1];
    while (a < b) {
      final mid = (a + b) >> 1;
      final c = columns[mid];
      if (c < column) {
        a = mid + 1;
      } else if (c > column) {
        b = mid;
      } else {
        return mid;
      }
    }
    return -1;
  }

  @override
  CellView? cell(int row, int column, CellFormatter format) {
    final i = indexOf(row, column);
    if (i < 0) return null;
    return viewAt(i, format);
  }

  CellView? viewAt(int i, CellFormatter format) {
    switch (kinds[i]) {
      case CellKind.number:
        final code = formatCodes[formats[i]];
        final text = format.number(values[i], code);
        return (text: text, align: CellAlign.end);
      case CellKind.text:
        final text = strings[values[i].toInt()];
        final code = formatCodes[formats[i]];
        return (text: format.text(text, code), align: CellAlign.start);
      case CellKind.boolean:
        return (
          text: values[i] != 0
              ? format.locale.trueText
              : format.locale.falseText,
          align: CellAlign.center,
        );
      case CellKind.error:
        return (text: strings[values[i].toInt()], align: CellAlign.center);
    }
    return null;
  }

  @override
  String? link(int row, int column) => links[linkKey(row, column)];

  @override
  void forEachCell(void Function(int row, int column) visit) {
    for (var r = 0; r < rowNumbers.length; r++) {
      final row = rowNumbers[r];
      for (var i = rowStarts[r]; i < rowStarts[r + 1]; i++) {
        visit(row, columns[i]);
      }
    }
  }
}

/// Klucz komórki w mapie linków.
int linkKey(int row, int column) => row * maxTableColumns + column;

/// Budowa [GridSheet] w kolejności odczytu: wiersze rosnąco, w wierszu kolumny rosnąco
/// (inna kolejność w pliku jest porządkowana na końcu).
final class GridSheetBuilder {
  GridSheetBuilder({required this.cellBudget});

  /// Ile komórek jeszcze wolno dodać (wspólne dla skoroszytu).
  int cellBudget;

  var _rowNumbers = Int32List(256);
  var _rowStarts = Int32List(257);
  var _rows = 0;
  var _columns = Uint16List(4096);
  var _kinds = Uint8List(4096);
  var _formats = Uint16List(4096);
  var _values = Float64List(4096);
  var _cells = 0;
  var _maxColumn = -1;
  var _maxRow = -1;
  var _sorted = true;
  var _lastRow = -1;
  var _lastColumn = -1;

  /// Komórki albo wiersze ponad limit zostały pominięte.
  bool truncated = false;
  final merges = <CellRange>[];
  final links = <int, String>{};

  bool get full => cellBudget <= 0;

  /// Dodaje komórkę; false, gdy limit komórek albo wierszy się skończył.
  bool add(int row, int column, int kind, int format, double value) {
    if (row >= maxTableRows || column >= maxTableColumns) {
      truncated = true;
      return false;
    }
    if (cellBudget <= 0) {
      truncated = true;
      return false;
    }
    cellBudget--;
    if (row != _lastRow) {
      if (row < _lastRow) _sorted = false;
      if (_rows + 1 >= _rowNumbers.length) {
        _rowNumbers = _growI32(_rowNumbers, _rowNumbers.length * 2);
        _rowStarts = _growI32(_rowStarts, _rowStarts.length * 2);
      }
      _rowNumbers[_rows] = row;
      _rowStarts[_rows] = _cells;
      _rows++;
      _lastRow = row;
      _lastColumn = -1;
    }
    if (column <= _lastColumn) _sorted = false;
    _lastColumn = column;
    if (_cells == _kinds.length) {
      final n = _kinds.length * 2;
      _columns = Uint16List(n)..setRange(0, _cells, _columns);
      _kinds = Uint8List(n)..setRange(0, _cells, _kinds);
      _formats = Uint16List(n)..setRange(0, _cells, _formats);
      _values = Float64List(n)..setRange(0, _cells, _values);
    }
    _columns[_cells] = column;
    _kinds[_cells] = kind;
    _formats[_cells] = format;
    _values[_cells] = value;
    _cells++;
    if (column > _maxColumn) _maxColumn = column;
    if (row > _maxRow) _maxRow = row;
    return true;
  }

  void addMerge(CellRange range) {
    if (range.isSingle) return;
    if (merges.length >= maxTableMerges) return;
    merges.add(range);
  }

  void addLink(int row, int column, String target) {
    if (links.length >= maxTableLinks) return;
    links[linkKey(row, column)] = target;
  }

  GridSheet build({
    required String name,
    required bool hidden,
    required TableStrings strings,
    required List<String> formatCodes,
  }) {
    if (!_sorted) _sort();
    var rows = _maxRow + 1;
    var columns = _maxColumn + 1;
    for (final m in merges) {
      if (m.bottom + 1 > rows) rows = m.bottom + 1;
      if (m.right + 1 > columns) columns = m.right + 1;
    }
    if (rows > maxTableRows) rows = maxTableRows;
    if (columns > maxTableColumns) columns = maxTableColumns;
    final rowStarts = Int32List(_rows + 1)
      ..setRange(0, _rows, _rowStarts)
      ..[_rows] = _cells;
    return GridSheet(
      name: name,
      hidden: hidden,
      rowCount: rows,
      columnCount: columns,
      truncated: truncated,
      rowNumbers: Int32List.fromList(
        Int32List.sublistView(_rowNumbers, 0, _rows),
      ),
      rowStarts: rowStarts,
      columns: Uint16List.fromList(Uint16List.sublistView(_columns, 0, _cells)),
      kinds: Uint8List.fromList(Uint8List.sublistView(_kinds, 0, _cells)),
      formats: Uint16List.fromList(Uint16List.sublistView(_formats, 0, _cells)),
      values: Float64List.fromList(Float64List.sublistView(_values, 0, _cells)),
      strings: strings,
      formatCodes: formatCodes,
      merges: List.unmodifiable(merges),
      links: links,
    );
  }

  /// Porządkuje komórki po (wiersz, kolumna); powtórzona komórka: zostaje ostatnia.
  void _sort() {
    final cellRow = Int32List(_cells);
    for (var r = 0; r < _rows; r++) {
      final end = r + 1 < _rows ? _rowStarts[r + 1] : _cells;
      for (var i = _rowStarts[r]; i < end; i++) {
        cellRow[i] = _rowNumbers[r];
      }
    }
    final order = List<int>.generate(_cells, (i) => i)
      ..sort((a, b) {
        final byRow = cellRow[a] - cellRow[b];
        if (byRow != 0) return byRow;
        final byColumn = _columns[a] - _columns[b];
        return byColumn != 0 ? byColumn : a - b;
      });
    final columns = Uint16List(_cells);
    final kinds = Uint8List(_cells);
    final formats = Uint16List(_cells);
    final values = Float64List(_cells);
    final rowNumbers = <int>[];
    final rowStarts = <int>[];
    var n = 0;
    for (var k = 0; k < order.length; k++) {
      final i = order[k];
      final row = cellRow[i];
      final column = _columns[i];
      if (n > 0 && rowNumbers.last == row && columns[n - 1] == column) {
        n--; // ta sama komórka drugi raz: wygrywa późniejsza
      } else if (rowNumbers.isEmpty || rowNumbers.last != row) {
        rowNumbers.add(row);
        rowStarts.add(n);
      }
      columns[n] = column;
      kinds[n] = _kinds[i];
      formats[n] = _formats[i];
      values[n] = _values[i];
      n++;
    }
    _columns = columns;
    _kinds = kinds;
    _formats = formats;
    _values = values;
    _cells = n;
    _rows = rowNumbers.length;
    _rowNumbers = Int32List.fromList([...rowNumbers, 0]);
    _rowStarts = Int32List.fromList([...rowStarts, n]);
    _sorted = true;
  }
}

Int32List _growI32(Int32List list, int length) =>
    Int32List(length)..setRange(0, list.length, list);

/// Dlaczego pliku nie da się pokazać jako tabeli.
enum TableProblem {
  /// Stary format binarny (xls) albo inny nieobsługiwany.
  legacyFormat,

  /// Plik zabezpieczony hasłem.
  encrypted,

  /// Uszkodzony albo to nie jest arkusz.
  corrupted,

  /// Po rozpakowaniu większy niż limit (np. bomba zip).
  tooLarge,
}

/// Błąd odczytu arkusza z powodem dla użytkownika.
final class TableProblemException implements Exception {
  const TableProblemException(this.problem);

  final TableProblem problem;

  @override
  String toString() => 'TableProblemException(${problem.name})';
}

/// Pliki OLE (Compound File Binary): stary xls albo zaszyfrowany xlsx (Office szyfruje
/// pliki OOXML do kontenera OLE ze strumieniem `EncryptedPackage`).
TableProblem? oleProblem(Uint8List bytes) {
  const magic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
  if (bytes.length < magic.length) return null;
  for (var i = 0; i < magic.length; i++) {
    if (bytes[i] != magic[i]) return null;
  }
  // Nazwa strumienia w katalogu OLE jest w UTF-16 LE.
  final name = 'EncryptedPackage'.codeUnits;
  final limit = bytes.length - name.length * 2;
  outer:
  for (var i = 0; i <= limit; i++) {
    for (var k = 0; k < name.length; k++) {
      if (bytes[i + k * 2] != name[k] || bytes[i + k * 2 + 1] != 0) {
        continue outer;
      }
    }
    return TableProblem.encrypted;
  }
  return TableProblem.legacyFormat;
}
