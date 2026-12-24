import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/table/table_zip.dart';
import 'package:flutchat/src/preview/table/xml_scan.dart';

/// Najwięcej powtórzeń kolumny z treścią (`number-columns-repeated`) rozwijanych w komórki.
const _maxRepeatedColumns = 1024;

/// Najwięcej stylów komórek i stylów liczb (dalsze są pomijane).
const _maxStyles = 1 << 16;

/// Najdłuższy kod formatu złożony ze stylu liczb.
const _maxFormatCode = 1024;

/// Odczyt arkusza ods (OpenDocument): arkusze (ukryte z oznaczeniem), typy wartości
/// (liczby, procenty, waluty, daty, czas, wartości logiczne, napisy, błędy), style liczb
/// przepisane na składnię formatów Excela, scalenia i linki. Powtórzone wiersze i kolumny
/// bez treści (`number-rows-repeated` bywa rzędu miliona) tylko przesuwają licznik.
TableBook readOds(
  Uint8List bytes, {
  ZipBudget? budget,
  int? cellBudget,
  int tokenLimit = maxTableXmlTokenBytes,
}) {
  final ole = oleProblem(bytes);
  if (ole != null) throw TableProblemException(ole);
  final zip = TableZip.open(bytes);
  if (zip == null) throw const TableProblemException(TableProblem.corrupted);
  final b = budget ?? ZipBudget();
  try {
    final manifest = zip.read('META-INF/manifest.xml', b);
    if (manifest != null &&
        latin1
            .decode(manifest, allowInvalid: true)
            .contains('encryption-data')) {
      throw const TableProblemException(TableProblem.encrypted);
    }
    final reader = _OdsReader(cellBudget ?? maxTableCells);
    final styles = scanZipPart(zip, 'styles.xml', b, tokenLimit: tokenLimit);
    if (styles != null) reader.scan(styles, tables: false);
    final content = scanZipPart(zip, 'content.xml', b, tokenLimit: tokenLimit);
    if (content == null) {
      throw const TableProblemException(TableProblem.corrupted);
    }
    reader.scan(content, tables: true);
    return reader.finish();
  } on ZipLimitExceeded {
    throw const TableProblemException(TableProblem.tooLarge);
  }
}

/// Styl liczb ods w trakcie budowy: kod sekcji Excela i warunki `style:map`.
final class _DataStyle {
  _DataStyle(this.kind);

  final String kind;
  final code = StringBuffer();
  final maps = <({String condition, String style})>[];
  bool elapsedHours = false;
}

final class _CellStyle {
  _CellStyle({this.dataStyle, this.parent});

  final String? dataStyle;
  final String? parent;
}

/// Komórka wiersza czekająca na koniec wiersza (powtórzenia wiersza).
typedef _Pending = ({
  int column,
  int kind,
  int format,
  double value,
  String? link,
});

final class _OdsReader {
  _OdsReader(this.cellBudget);

  int cellBudget;
  final pool = TableStringsBuilder();
  final formatCodes = <String>[generalFormat];
  final _formatIndex = <String, int>{generalFormat: 0};
  final _dataStyles = <String, _DataStyle>{};
  final _cellStyles = <String, _CellStyle>{};
  final _hiddenTables = <String>{};
  final _resolved = <String, int>{};
  final sheets = <({String name, bool hidden, GridSheetBuilder builder})>[];

  static final _table = xmlName('table');
  static final _tableRow = xmlName('table-row');
  static final _tableCell = xmlName('table-cell');
  static final _coveredCell = xmlName('covered-table-cell');
  static final _tableColumn = xmlName('table-column');
  static final _style = xmlName('style');
  static final _tableProperties = xmlName('table-properties');
  static final _p = xmlName('p');
  static final _s = xmlName('s');
  static final _tab = xmlName('tab');
  static final _lineBreak = xmlName('line-break');
  static final _a = xmlName('a');
  static final _annotation = xmlName('annotation');
  static final _shapes = xmlName('shapes');
  static final _forms = xmlName('forms');
  static final _draw = xmlName('draw');
  static final _office = xmlName('office');
  static final _calcext = xmlName('calcext');
  static final _number = xmlName('number');
  static final _name = xmlName('name');
  static final _family = xmlName('family');
  static final _dataStyleName = xmlName('data-style-name');
  static final _parentStyleName = xmlName('parent-style-name');
  static final _display = xmlName('display');
  static final _styleName = xmlName('style-name');
  static final _defaultCellStyleName = xmlName('default-cell-style-name');
  static final _rowsRepeated = xmlName('number-rows-repeated');
  static final _columnsRepeated = xmlName('number-columns-repeated');
  static final _columnsSpanned = xmlName('number-columns-spanned');
  static final _rowsSpanned = xmlName('number-rows-spanned');
  static final _valueType = xmlName('value-type');
  static final _value = xmlName('value');
  static final _dateValue = xmlName('date-value');
  static final _timeValue = xmlName('time-value');
  static final _booleanValue = xmlName('boolean-value');
  static final _stringValue = xmlName('string-value');
  static final _currency = xmlName('currency');
  static final _href = xmlName('href');
  static final _c = xmlName('c');
  static final _truncateOnOverflow = xmlName('truncate-on-overflow');

  static const _dataStyleKinds = {
    'number-style',
    'currency-style',
    'percentage-style',
    'date-style',
    'time-style',
    'boolean-style',
    'text-style',
  };

  void scan(XmlScanner sc, {required bool tables}) {
    _DataStyle? dataStyle;
    String? dataStyleName;
    var dataStyleDepth = 0;
    String? tableStyleName;
    GridSheetBuilder? sheet;
    var row = 0;
    var columnStyles = <({int start, int end, String style})>[];
    var columnCount = 0;
    while (true) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.end) {
        if (dataStyle != null) {
          dataStyleDepth--;
          _inLiteral = false;
          if (dataStyleDepth == 0) {
            if (_dataStyles.length < _maxStyles) {
              _dataStyles[dataStyleName!] = dataStyle;
            }
            dataStyle = null;
          }
        } else if (tables &&
            sheet != null &&
            sc.isNamed(_table) &&
            !sc.hasPrefix(_style)) {
          if (sheet.full) sheet.truncated = true;
          sheet = null;
        }
        continue;
      }
      if (token == XmlToken.text) {
        if (dataStyle != null &&
            _inLiteral &&
            dataStyle.code.length < _maxFormatCode) {
          dataStyle.code.write(
            _literal(sc.text(), percent: dataStyle.kind == 'percentage-style'),
          );
        }
        continue;
      }
      // Znacznik otwierający.
      if (dataStyle != null) {
        dataStyleDepth++;
        _dataStyleChild(sc, dataStyle);
        if (sc.selfClosing) {
          sc.next();
          dataStyleDepth--;
          _inLiteral = false;
        }
        continue;
      }
      final local = _localName(sc);
      if (_dataStyleKinds.contains(local) && sc.hasPrefix(_number)) {
        final name = sc.attribute(_name);
        if (name == null || sc.selfClosing) {
          sc.skipElement();
          continue;
        }
        dataStyle = _DataStyle(local)
          ..elapsedHours =
              local == 'time-style' &&
              sc.attribute(_truncateOnOverflow) == 'false';
        dataStyleName = name;
        dataStyleDepth = 1;
        continue;
      }
      if (sc.isNamed(_style) && sc.hasPrefix(_style)) {
        final name = sc.attribute(_name);
        final family = sc.attribute(_family);
        if (name != null &&
            family == 'table-cell' &&
            (_cellStyles.length < _maxStyles ||
                _cellStyles.containsKey(name))) {
          _cellStyles[name] = _CellStyle(
            dataStyle: sc.attribute(_dataStyleName),
            parent: sc.attribute(_parentStyleName),
          );
        }
        tableStyleName = family == 'table' ? name : null;
        continue;
      }
      if (sc.isNamed(_tableProperties) && tableStyleName != null) {
        if (sc.attribute(_display) == 'false') {
          _hiddenTables.add(tableStyleName);
        }
        continue;
      }
      if (!tables) continue;
      if (sc.isNamed(_table) && sc.hasPrefix(_table)) {
        final name = sc.attribute(_name) ?? 'Sheet${sheets.length + 1}';
        final style = sc.attribute(_styleName);
        sheet = GridSheetBuilder(cellBudget: cellBudget);
        sheets.add((
          name: name,
          hidden: style != null && _hiddenTables.contains(style),
          builder: sheet,
        ));
        row = 0;
        columnStyles = [];
        columnCount = 0;
        if (sc.selfClosing) {
          sc.next();
          sheet = null;
        }
        continue;
      }
      if (sheet == null) continue;
      if ((sc.isNamed(_shapes) && sc.hasPrefix(_table)) ||
          (sc.isNamed(_forms) && sc.hasPrefix(_office)) ||
          sc.hasPrefix(_draw)) {
        // Kształty, obrazy i formularze arkusza: nie są pokazywane.
        sc.skipElement();
        continue;
      }
      if (sc.isNamed(_tableColumn)) {
        final repeat = (sc.intAttribute(_columnsRepeated) ?? 1).clamp(
          1,
          maxTableColumns,
        );
        final style = sc.attribute(_defaultCellStyleName);
        if (style != null &&
            style != 'Default' &&
            columnCount < maxTableColumns) {
          columnStyles.add((
            start: columnCount,
            end: columnCount + repeat,
            style: style,
          ));
        }
        columnCount += repeat;
        continue;
      }
      if (sc.isNamed(_tableRow)) {
        final repeat = (sc.intAttribute(_rowsRepeated) ?? 1).clamp(
          1,
          maxTableRows,
        );
        if (sc.selfClosing) {
          sc.next();
          row += repeat;
          continue;
        }
        if (sheet.full) {
          // Limit komórek wyczerpany: dalsze wiersze tylko się pomija, bez zbierania ich
          // napisów, które i tak nie trafiłyby do arkusza.
          sheet.truncated = true;
          sc.skipElement();
          continue;
        }
        final cells = _readRow(sc, sheet, row, columnStyles);
        if (cells.isNotEmpty) {
          for (var r = 0; r < repeat; r++) {
            if (row + r >= maxTableRows || sheet.full) {
              sheet.truncated = true;
              break;
            }
            for (final cell in cells) {
              if (!sheet.add(
                row + r,
                cell.column,
                cell.kind,
                cell.format,
                cell.value,
              )) {
                break;
              }
              if (cell.link case final link?) {
                sheet.addLink(row + r, cell.column, link);
              }
            }
          }
        }
        row += repeat;
        if (row >= maxTableRows) row = maxTableRows;
        cellBudget = sheet.cellBudget;
        continue;
      }
    }
    if (sheet != null) cellBudget = sheet.cellBudget;
  }

  /// Ostatni element stylu liczb to tekst dosłowny (`number:text`, `number:currency-symbol`).
  bool _inLiteral = false;

  String _localName(XmlScanner sc) =>
      latin1.decode(Uint8List.sublistView(sc.bytes, sc.localStart, sc.nameEnd));

  void _dataStyleChild(XmlScanner sc, _DataStyle style) {
    _inLiteral = false;
    if (style.code.length >= _maxFormatCode) return;
    final local = _localName(sc);
    String? attr(String name) => sc.attribute(xmlName(name));
    bool long() => attr('style') == 'long';
    final code = style.code;
    switch (local) {
      case 'number':
        // Liczby cyfr jak w arkuszach (najwyżej 30): bez tego `min-integer-digits`
        // rzędu miliarda budowało gigabajtowy kod formatu.
        final decimals = (int.tryParse(attr('decimal-places') ?? '') ?? -1)
            .clamp(-1, 30);
        final minDecimals =
            int.tryParse(attr('min-decimal-places') ?? '') ?? decimals;
        final minInteger = (int.tryParse(attr('min-integer-digits') ?? '') ?? 1)
            .clamp(0, 30);
        final grouping = attr('grouping') == 'true';
        if (decimals < 0 && minInteger <= 1 && !grouping) {
          code.write(generalFormat);
          return;
        }
        final integer = minInteger <= 0 ? '#' : '0' * minInteger;
        code.write(grouping ? '#,##$integer' : integer);
        if (decimals > 0) {
          final required = minDecimals.clamp(0, decimals);
          code
            ..write('.')
            ..write('0' * required)
            ..write('#' * (decimals - required));
        }
        // Podział przez 1000 (`#,##0,` w Excelu) zapisany jako współczynnik.
        // Najwyżej 8 razy: „Infinity” albo 1e999 to nieskończoność, która dzielona przez
        // 1000 się nie zmienia (pętla bez końca).
        var factor = double.tryParse(attr('display-factor') ?? '') ?? 1;
        for (var k = 0; k < 8 && factor >= 1000; k++) {
          code.write(',');
          factor /= 1000;
        }
      case 'scientific-number':
        final decimals = (int.tryParse(attr('decimal-places') ?? '') ?? 2)
            .clamp(0, 30);
        final exponent = int.tryParse(attr('min-exponent-digits') ?? '') ?? 2;
        // Zapis inżynierski (`##0.0E+0`): wykładnik co 3.
        final interval = (int.tryParse(attr('exponent-interval') ?? '') ?? 1)
            .clamp(1, 8);
        final sign = attr('forced-exponent-sign') == 'false' ? '-' : '+';
        code.write(
          '${'#' * (interval - 1)}0${decimals > 0 ? '.${'0' * decimals.clamp(1, 30)}' : ''}'
          'E$sign${'0' * exponent.clamp(1, 4)}',
        );
      case 'fraction':
        // Część całkowita jest, gdy jest atrybut (także „0”, czyli `#`).
        final whole = attr('min-integer-digits') != null;
        final value = attr('denominator-value');
        final numerator = int.tryParse(attr('min-numerator-digits') ?? '') ?? 1;
        final digits =
            attr('max-denominator-value')?.length ??
            int.tryParse(attr('min-denominator-digits') ?? '') ??
            1;
        final den = value ?? '?' * digits.clamp(1, 3);
        code.write('${whole ? '# ' : ''}${'?' * numerator.clamp(1, 3)}/$den');
      case 'text' || 'currency-symbol':
        _inLiteral = true;
      case 'text-content':
        code.write('@');
      case 'boolean':
        code.write(generalFormat);
      case 'day':
        code.write(long() ? 'dd' : 'd');
      case 'month':
        final textual = attr('textual') == 'true';
        code.write(textual ? (long() ? 'mmmm' : 'mmm') : (long() ? 'mm' : 'm'));
      case 'year':
        code.write(long() ? 'yyyy' : 'yy');
      case 'day-of-week':
        code.write(long() ? 'dddd' : 'ddd');
      // Czas narastający (`truncate-on-overflow="false"`) dotyczy pierwszej jednostki:
      // godzin, a bez nich minut (`[mm]:ss`) albo sekund.
      case 'hours':
        code.write(_elapsed(style) ? '[h]' : (long() ? 'hh' : 'h'));
      case 'minutes':
        // Zawsze dwie litery po godzinie: w składni Excela to minuty.
        final m = long() ? 'mm' : 'm';
        code.write(_elapsed(style) ? '[$m]' : m);
      case 'seconds':
        final s = long() ? 'ss' : 's';
        code.write(_elapsed(style) ? '[$s]' : s);
        final decimals = int.tryParse(attr('decimal-places') ?? '') ?? 0;
        if (decimals > 0) code.write('.${'0' * decimals.clamp(1, 3)}');
      case 'am-pm':
        code.write('AM/PM');
      case 'map':
        final condition = attr('condition');
        final apply = attr('apply-style-name');
        if (condition != null && apply != null) {
          style.maps.add((condition: condition, style: apply));
        }
    }
  }

  /// Czy bieżąca jednostka czasu jest narastająca (tylko pierwsza w stylu).
  static bool _elapsed(_DataStyle style) {
    if (!style.elapsedHours) return false;
    style.elapsedHours = false;
    return true;
  }

  /// Tekst dosłowny w kodzie formatu; w stylu procentów znak `%` mnoży przez 100.
  static String _literal(String text, {required bool percent}) {
    final out = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (percent && ch == '%') {
        out.write('%');
      } else if (ch == '"') {
        out.write(r'\"');
      } else {
        out.write('"$ch"');
      }
    }
    return out.toString().replaceAll('""', '');
  }

  /// Wiersz: komórki z treścią do powtórzenia, scalenia od razu.
  List<_Pending> _readRow(
    XmlScanner sc,
    GridSheetBuilder sheet,
    int row,
    List<({int start, int end, String style})> columnStyles,
  ) {
    final cells = <_Pending>[];
    var column = 0;
    while (true) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.end) {
        if (sc.isNamed(_tableRow)) break;
        continue;
      }
      if (token != XmlToken.start) continue;
      final covered = sc.isNamed(_coveredCell);
      if (!covered && !sc.isNamed(_tableCell)) {
        sc.skipElement();
        continue;
      }
      final repeat = (sc.intAttribute(_columnsRepeated) ?? 1).clamp(
        1,
        maxTableColumns,
      );
      if (covered) {
        sc.skipElement();
        column += repeat;
        continue;
      }
      final spanColumns = sc.intAttribute(_columnsSpanned) ?? 1;
      final spanRows = sc.intAttribute(_rowsSpanned) ?? 1;
      if ((spanColumns > 1 || spanRows > 1) && column < maxTableColumns) {
        sheet.addMerge(
          CellRange(
            row,
            column,
            (row + spanRows - 1).clamp(row, maxTableRows - 1),
            (column + spanColumns - 1).clamp(column, maxTableColumns - 1),
          ),
        );
      }
      final valueType =
          sc.attribute(_valueType, prefix: _office) ?? sc.attribute(_valueType);
      final error = sc.attribute(_valueType, prefix: _calcext) == 'error';
      final value = sc.attribute(_value, prefix: _office);
      final dateValue = sc.attribute(_dateValue);
      final timeValue = sc.attribute(_timeValue);
      final booleanValue = sc.attribute(_booleanValue);
      final stringValue = sc.attribute(_stringValue);
      final currency = sc.attribute(_currency);
      final styleName =
          sc.attribute(_styleName) ?? _columnStyle(columnStyles, column);
      final content = _readCellText(sc);
      final text = stringValue ?? content.text;
      if (valueType == null && text.isEmpty) {
        column += repeat;
        continue;
      }
      final cell = _cellValue(
        valueType: valueType,
        error: error,
        value: value,
        dateValue: dateValue,
        timeValue: timeValue,
        booleanValue: booleanValue,
        currency: currency,
        text: text,
        style: styleName,
      );
      if (cell != null) {
        final times = repeat > _maxRepeatedColumns
            ? _maxRepeatedColumns
            : repeat;
        for (var k = 0; k < times && column + k < maxTableColumns; k++) {
          cells.add((
            column: column + k,
            kind: cell.kind,
            format: cell.format,
            value: cell.value,
            link: content.link,
          ));
        }
        if (repeat > times) sheet.truncated = true;
      }
      column += repeat;
    }
    return cells;
  }

  /// Styl kolumny [column]. Zakresy są rosnące i rozłączne, więc szukanie połówkowe:
  /// przeglądanie po kolei przy setkach tysięcy elementów `table:table-column` (wrogi
  /// plik) mnożyło się przez liczbę komórek.
  String? _columnStyle(
    List<({int start, int end, String style})> styles,
    int column,
  ) {
    var lo = 0;
    var hi = styles.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final s = styles[mid];
      if (column < s.start) {
        hi = mid;
      } else if (column >= s.end) {
        lo = mid + 1;
      } else {
        return s.style;
      }
    }
    return null;
  }

  /// Tekst komórki: akapity `text:p` (nowy wiersz między nimi), spacje `text:s`,
  /// tabulatory, łamania wiersza i pierwszy link `text:a`; bez komentarzy i rysunków.
  ({String text, String? link}) _readCellText(XmlScanner sc) {
    if (sc.selfClosing) {
      sc.next();
      return (text: '', link: null);
    }
    final out = CellTextBuffer();
    String? link;
    var depth = 1;
    var paragraphs = 0;
    var inParagraph = 0;
    while (depth > 0) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.start) {
        if (sc.isNamed(_annotation) || sc.hasPrefix(_draw)) {
          sc.skipElement();
          continue;
        }
        if (sc.isNamed(_p)) {
          if (paragraphs > 0) out.write('\n');
          paragraphs++;
          inParagraph++;
        } else if (sc.isNamed(_s)) {
          out.write(' ' * (sc.intAttribute(_c) ?? 1).clamp(1, 1000));
        } else if (sc.isNamed(_tab)) {
          out.write('\t');
        } else if (sc.isNamed(_lineBreak)) {
          out.write('\n');
        } else if (sc.isNamed(_a)) {
          link ??= sc.attribute(_href);
        }
        if (sc.selfClosing) {
          sc.next();
        } else {
          depth++;
        }
      } else if (token == XmlToken.end) {
        depth--;
        if (sc.isNamed(_p) && inParagraph > 0) inParagraph--;
      } else if (inParagraph > 0) {
        out.write(sc.text());
      }
    }
    return (text: out.toString(), link: link);
  }

  ({int kind, int format, double value})? _cellValue({
    required String? valueType,
    required bool error,
    required String? value,
    required String? dateValue,
    required String? timeValue,
    required String? booleanValue,
    required String? currency,
    required String text,
    required String? style,
  }) {
    if (error) {
      return (
        kind: CellKind.error,
        format: 0,
        value: pool.add(text).toDouble(),
      );
    }
    final styleFormat = style == null ? null : _formatOfStyle(style);
    switch (valueType) {
      case 'float' || 'percentage' || 'currency':
        final number = double.tryParse(value ?? '');
        if (number == null) break;
        final format =
            styleFormat ??
            switch (valueType) {
              'percentage' => _format('0.##%'),
              'currency' when currency != null => _format(
                '#,##0.00 "$currency"',
              ),
              _ => 0,
            };
        return (kind: CellKind.number, format: format, value: number);
      case 'date':
        final serial = serialFromIso(dateValue ?? '', TableDates.ods);
        if (serial == null) break;
        final format =
            styleFormat != null && isDateFormatCode(formatCodes[styleFormat])
            ? styleFormat
            : _format(
                serial == serial.truncateToDouble()
                    ? localeShortDateFormat
                    : localeDateTimeFormat,
              );
        return (kind: CellKind.number, format: format, value: serial);
      case 'time':
        final days = daysFromIsoDuration(timeValue ?? '');
        if (days == null) break;
        final format =
            styleFormat != null && isDateFormatCode(formatCodes[styleFormat])
            ? styleFormat
            : _format(days >= 1 ? '[h]:mm:ss' : localeTimeFormat);
        return (kind: CellKind.number, format: format, value: days);
      case 'boolean':
        final v = (booleanValue ?? '').toLowerCase();
        return (
          kind: CellKind.boolean,
          format: 0,
          value: v == 'true' || v == '1' ? 1 : 0,
        );
    }
    if (text.isEmpty) return null;
    return (kind: CellKind.text, format: 0, value: pool.add(text).toDouble());
  }

  /// Numer formatu stylu komórki (przez styl liczb, także odziedziczony); null: ogólny.
  int? _formatOfStyle(String style) {
    final cached = _resolved[style];
    if (cached != null) return cached < 0 ? null : cached;
    String? data;
    var current = style;
    for (var depth = 0; depth < 8; depth++) {
      final s = _cellStyles[current];
      if (s == null) break;
      data = s.dataStyle;
      if (data != null || s.parent == null) break;
      current = s.parent!;
    }
    final code = data == null ? null : _codeOf(data, 0);
    final result = code == null || code.isEmpty ? -1 : _format(code);
    _resolved[style] = result;
    return result < 0 ? null : result;
  }

  /// Kod formatu Excela stylu liczb [name] razem z jego warunkami (`style:map`).
  String? _codeOf(String name, int depth) {
    final style = _dataStyles[name];
    if (style == null || depth > 3) return null;
    final own = style.code.toString();
    if (style.maps.isEmpty) return own;
    final sections = <String>[];
    var standard = true;
    final byCondition = <String, String>{};
    for (final map in style.maps) {
      final target = _codeOf(map.style, depth + 1);
      if (target == null) continue;
      byCondition[map.condition.replaceAll(' ', '')] = target.split(';').first;
    }
    if (byCondition.length == 1 && byCondition.containsKey('value()>=0')) {
      sections
        ..add(byCondition['value()>=0']!)
        ..add(own);
    } else if (byCondition.length == 2 &&
        byCondition.containsKey('value()>0') &&
        byCondition.containsKey('value()<0')) {
      sections
        ..add(byCondition['value()>0']!)
        ..add(byCondition['value()<0']!)
        ..add(own);
    } else {
      standard = false;
      byCondition.forEach((condition, code) {
        final m = RegExp(r'^value\(\)(<=|>=|<>|!=|<|>|=)(-?[\d.]+)$')
            .firstMatch(condition);
        if (m == null) return;
        final op = m[1] == '!=' ? '<>' : m[1];
        sections.add('[$op${m[2]}]$code');
      });
      sections.add(own);
    }
    if (!standard && sections.length == 1) return own;
    return sections.join(';');
  }

  int _format(String code) {
    final existing = _formatIndex[code];
    if (existing != null) return existing;
    if (formatCodes.length >= 0xFFFF) return 0;
    formatCodes.add(code);
    return _formatIndex[code] = formatCodes.length - 1;
  }

  TableBook finish() {
    if (sheets.isEmpty) {
      throw const TableProblemException(TableProblem.corrupted);
    }
    final strings = pool.build();
    final codes = List<String>.unmodifiable(formatCodes);
    final built = [
      for (final s in sheets)
        s.builder.build(
          name: s.name,
          hidden: s.hidden,
          strings: strings,
          formatCodes: codes,
        ),
    ];
    final active = built.indexWhere((s) => !s.hidden);
    return TableBook(
      sheets: built,
      active: active < 0 ? 0 : active,
      dates: TableDates.ods,
    );
  }
}
