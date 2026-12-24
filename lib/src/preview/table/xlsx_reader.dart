import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/table/table_zip.dart';
import 'package:flutchat/src/preview/table/xml_scan.dart';
import 'package:xml/xml.dart' show XmlDocument, XmlElement, XmlFindExtension;

/// Największa część z metadanymi (skoroszyt, style, powiązania) czytana jako drzewo XML.
const _maxMetadataBytes = 16 << 20;

/// Wbudowane formaty liczb Excela (bez własnego kodu w pliku).
const _builtinFormats = <int, String>{
  0: generalFormat,
  1: '0',
  2: '0.00',
  3: '#,##0',
  4: '#,##0.00',
  5: '#,##0;-#,##0',
  6: '#,##0;[Red]-#,##0',
  7: '#,##0.00;-#,##0.00',
  8: '#,##0.00;[Red]-#,##0.00',
  9: '0%',
  10: '0.00%',
  11: '0.00E+00',
  12: '# ?/?',
  13: '# ??/??',
  14: localeShortDateFormat,
  15: 'd-mmm-yy',
  16: 'd-mmm',
  17: 'mmm-yy',
  18: 'h:mm AM/PM',
  19: 'h:mm:ss AM/PM',
  20: 'h:mm',
  21: 'h:mm:ss',
  22: localeDateTimeFormat,
  37: '#,##0 ;(#,##0)',
  38: '#,##0 ;[Red](#,##0)',
  39: '#,##0.00;(#,##0.00)',
  40: '#,##0.00;[Red](#,##0.00)',
  41: '#,##0;-#,##0',
  42: '#,##0;-#,##0',
  43: '#,##0.00;-#,##0.00',
  44: '#,##0.00;-#,##0.00',
  45: 'mm:ss',
  46: '[h]:mm:ss',
  47: 'mm:ss.0',
  48: '##0.0E+0',
  49: '@',
};

/// Wbudowany format [id]: daty dalekowschodnie (27–36, 50–58) jako krótka data języka.
String builtinFormat(int id) =>
    _builtinFormats[id] ??
    ((id >= 27 && id <= 36) || (id >= 50 && id <= 58)
        ? localeShortDateFormat
        : generalFormat);

/// Powiązanie części pakietu: rodzaj (końcówka adresu typu) i cel.
typedef _Rel = ({String type, String target, bool external});

/// Odczyt skoroszytu xlsx (Office Open XML, także Strict): arkusze (ukryte z oznaczeniem),
/// wspólne napisy (z formatowaniem częściowym: sam tekst), style liczb, wartości komórek
/// z zapisanym wynikiem formuł (formuł nie liczy), scalenia i linki zewnętrzne. Wykresów,
/// obrazów, makr i zewnętrznych połączeń nie czyta wcale.
TableBook readXlsx(
  Uint8List bytes, {
  ZipBudget? budget,
  int? cellBudget,
  int tokenLimit = maxTableXmlTokenBytes,
}) {
  final ole = oleProblem(bytes);
  if (ole != null) throw TableProblemException(ole);
  final zip = TableZip.open(bytes);
  if (zip == null) throw const TableProblemException(TableProblem.corrupted);
  final reader = _XlsxReader(
    zip,
    budget ?? ZipBudget(),
    cellBudget ?? maxTableCells,
    tokenLimit,
  );
  try {
    return reader.read();
  } on ZipLimitExceeded {
    throw const TableProblemException(TableProblem.tooLarge);
  }
}

final class _XlsxReader {
  _XlsxReader(this.zip, this.budget, this.cellBudget, this.tokenLimit);

  final TableZip zip;
  final int tokenLimit;
  final ZipBudget budget;
  int cellBudget;
  final pool = TableStringsBuilder();
  final formatCodes = <String>[generalFormat];
  final _formatIndex = <String, int>{generalFormat: 0};

  /// Numer formatu (w [formatCodes]) każdego stylu komórki `cellXfs`.
  List<int> xfFormats = const [];
  int sharedCount = 0;
  TableDates dates = TableDates.excel1900;

  TableBook read() {
    final rootRels = _rels('_rels/.rels');
    var workbookPath = 'xl/workbook.xml';
    for (final rel in rootRels.values) {
      if (rel.type.endsWith('/officeDocument') && !rel.external) {
        workbookPath = resolveZipPath('', rel.target);
      }
    }
    final workbook = _document(workbookPath);
    if (workbook == null) {
      throw const TableProblemException(TableProblem.corrupted);
    }
    final rels = _rels(_relsPathOf(workbookPath));
    if (workbook
        .findAllElements('workbookPr', namespaceUri: '*')
        .map((e) => _attr(e, 'date1904'))
        .any((v) => v == '1' || v == 'true')) {
      dates = TableDates.excel1904;
    }
    final activeTab =
        int.tryParse(
          workbook
                  .findAllElements('workbookView', namespaceUri: '*')
                  .map((e) => _attr(e, 'activeTab'))
                  .firstOrNull ??
              '',
        ) ??
        0;
    for (final rel in rels.values) {
      if (rel.external) continue;
      if (rel.type.endsWith('/styles')) {
        _readStyles(resolveZipPath(workbookPath, rel.target));
      }
    }
    for (final rel in rels.values) {
      if (rel.external) continue;
      if (rel.type.endsWith('/sharedStrings')) {
        _readSharedStrings(resolveZipPath(workbookPath, rel.target));
      }
    }
    final builders = <({String name, bool hidden, GridSheetBuilder builder})>[];
    var active = 0;
    var index = 0;
    for (final sheet in workbook.findAllElements('sheet', namespaceUri: '*')) {
      final name = _attr(sheet, 'name') ?? 'Sheet${index + 1}';
      final state = _attr(sheet, 'state');
      final id = _prefixedAttr(sheet, 'id');
      final rel = id == null ? null : rels[id];
      index++;
      if (rel == null || rel.external || !rel.type.endsWith('/worksheet')) {
        // Arkusz wykresu, okna dialogowego albo makr: bez komórek do pokazania.
        continue;
      }
      if (index - 1 == activeTab) active = builders.length;
      final path = resolveZipPath(workbookPath, rel.target);
      final builder = GridSheetBuilder(cellBudget: cellBudget);
      final scanner = scanZipPart(zip, path, budget, tokenLimit: tokenLimit);
      if (scanner != null) {
        _readSheet(scanner, builder, _rels(_relsPathOf(path)));
      }
      cellBudget = builder.cellBudget;
      builders.add((
        name: name,
        hidden: state == 'hidden' || state == 'veryHidden',
        builder: builder,
      ));
    }
    if (builders.isEmpty) {
      throw const TableProblemException(TableProblem.corrupted);
    }
    final strings = pool.build();
    final sheets = [
      for (final b in builders)
        b.builder.build(
          name: b.name,
          hidden: b.hidden,
          strings: strings,
          formatCodes: List.unmodifiable(formatCodes),
        ),
    ];
    // Ukryty arkusz nie otwiera się na start.
    if (sheets[active].hidden) {
      final visible = sheets.indexWhere((s) => !s.hidden);
      if (visible >= 0) active = visible;
    }
    return TableBook(sheets: sheets, active: active, dates: dates);
  }

  String _relsPathOf(String part) {
    final slash = part.lastIndexOf('/');
    final dir = slash < 0 ? '' : part.substring(0, slash + 1);
    final file = slash < 0 ? part : part.substring(slash + 1);
    return '${dir}_rels/$file.rels';
  }

  XmlDocument? _document(String path) {
    final data = zip.read(path, budget);
    if (data == null) return null;
    if (data.length > _maxMetadataBytes) {
      throw const TableProblemException(TableProblem.tooLarge);
    }
    try {
      return XmlDocument.parse(utf8.decode(data, allowMalformed: true));
    } on Object {
      return null;
    }
  }

  Map<String, _Rel> _rels(String path) {
    final doc = _document(path);
    if (doc == null) return const {};
    final rels = <String, _Rel>{};
    for (final rel in doc.findAllElements('Relationship', namespaceUri: '*')) {
      final id = _attr(rel, 'Id');
      final target = _attr(rel, 'Target');
      if (id == null || target == null) continue;
      rels[id] = (
        type: _attr(rel, 'Type') ?? '',
        target: target,
        external: (_attr(rel, 'TargetMode') ?? '').toLowerCase() == 'external',
      );
    }
    return rels;
  }

  int _format(String code) {
    final existing = _formatIndex[code];
    if (existing != null) return existing;
    if (formatCodes.length >= 0xFFFF) return 0;
    formatCodes.add(code);
    return _formatIndex[code] = formatCodes.length - 1;
  }

  void _readStyles(String path) {
    final doc = _document(path);
    if (doc == null) return;
    final custom = <int, String>{};
    for (final f in doc.findAllElements('numFmt', namespaceUri: '*')) {
      final id = int.tryParse(_attr(f, 'numFmtId') ?? '');
      final code = _attr(f, 'formatCode');
      if (id != null && code != null) custom[id] = code;
    }
    final cellXfs = doc
        .findAllElements('cellXfs', namespaceUri: '*')
        .firstOrNull;
    if (cellXfs == null) return;
    xfFormats = [
      for (final xf in cellXfs.findElements('xf', namespaceUri: '*'))
        () {
          final id = int.tryParse(_attr(xf, 'numFmtId') ?? '') ?? 0;
          return _format(custom[id] ?? builtinFormat(id));
        }(),
    ];
  }

  static final _si = xmlName('si');
  static final _t = xmlName('t');
  static final _rPh = xmlName('rPh');
  static final _row = xmlName('row');
  static final _c = xmlName('c');
  static final _v = xmlName('v');
  static final _is = xmlName('is');
  static final _r = xmlName('r');
  static final _s = xmlName('s');
  static final _ref = xmlName('ref');
  static final _id = xmlName('id');
  static final _mergeCell = xmlName('mergeCell');
  static final _hyperlink = xmlName('hyperlink');

  /// Wspólne napisy: tekst `<t>` z `<si>` (z przebiegami `<r>` formatowania częściowego),
  /// bez wymowy `<rPh>`.
  void _readSharedStrings(String path) {
    final sc = scanZipPart(zip, path, budget, tokenLimit: tokenLimit);
    if (sc == null) return;
    final text = CellTextBuffer();
    var inSi = false;
    var inT = false;
    var phonetic = 0;
    while (true) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.start) {
        if (sc.isNamed(_si)) {
          inSi = true;
          text.clear();
        } else if (sc.isNamed(_rPh)) {
          phonetic++;
        } else if (sc.isNamed(_t)) {
          inT = true;
        }
      } else if (token == XmlToken.end) {
        if (sc.isNamed(_si)) {
          if (inSi) pool.add(unescapeOoxml(text.toString()));
          inSi = false;
        } else if (sc.isNamed(_rPh)) {
          if (phonetic > 0) phonetic--;
        } else if (sc.isNamed(_t)) {
          inT = false;
        }
      } else if (inSi && inT && phonetic == 0) {
        text.write(sc.text());
      }
    }
    sharedCount = pool.length;
  }

  void _readSheet(XmlScanner sc, GridSheetBuilder out, Map<String, _Rel> rels) {
    var row = -1;
    var nextColumn = 0;
    while (!out.full) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token != XmlToken.start) continue;
      if (sc.isNamed(_c)) {
        nextColumn = _readCell(sc, out, row, nextColumn, (r) => row = r);
      } else if (sc.isNamed(_row)) {
        final r = sc.intAttribute(_r);
        row = r != null && r > 0 ? r - 1 : row + 1;
        nextColumn = 0;
      } else if (sc.isNamed(_mergeCell)) {
        final range = parseCellRange(sc.attribute(_ref) ?? '');
        if (range != null) out.addMerge(range);
      } else if (sc.isNamed(_hyperlink)) {
        final range = parseCellRange(sc.attribute(_ref) ?? '');
        // `r:id` (przedrostek bywa różny).
        final id = sc.attribute(_id);
        final rel = id == null ? null : rels[id];
        if (range != null && rel != null && rel.external) {
          var n = 0;
          for (var r = range.top; r <= range.bottom && n < 1000; r++) {
            for (var c = range.left; c <= range.right && n < 1000; c++) {
              out.addLink(r, c, rel.target);
              n++;
            }
          }
        }
      }
    }
    if (out.full) out.truncated = true;
  }

  /// Komórka `<c>`: zwraca następną kolumnę.
  int _readCell(
    XmlScanner sc,
    GridSheetBuilder out,
    int currentRow,
    int nextColumn,
    void Function(int) setRow,
  ) {
    var column = nextColumn;
    var row = currentRow;
    final ref = sc.attributeRange(_r);
    if (ref != null) {
      final parsed = _parseRef(sc.bytes, ref.$1, ref.$2);
      if (parsed != null) {
        column = parsed.$2;
        if (row < 0 || parsed.$1 != row) {
          row = parsed.$1;
          setRow(row);
        }
      }
    }
    if (row < 0) {
      row = 0;
      setRow(0);
    }
    final type = sc.attributeRange(xmlName('t'));
    final style = sc.intAttribute(_s) ?? 0;
    final format = style < xfFormats.length ? xfFormats[style] : 0;
    final typeCode = type == null
        ? 0x6E
        : _typeCode(sc.bytes, type.$1, type.$2);
    if (sc.selfClosing) {
      sc.next();
      return column + 1;
    }
    var depth = 1;
    var inV = false;
    var inT = false;
    var inIs = false;
    var phonetic = 0;
    // Pierwszy tekst `<v>` zostaje w buforze czytnika ([XmlScanner.pinText]).
    sc.unpin();
    CellTextBuffer? vText;
    CellTextBuffer? inline;
    while (depth > 0) {
      final token = sc.next();
      if (token == XmlToken.eof) break;
      if (token == XmlToken.start) {
        depth++;
        if (sc.isNamed(_v)) {
          inV = true;
        } else if (sc.isNamed(_is)) {
          inIs = true;
          inline ??= CellTextBuffer();
        } else if (sc.isNamed(_rPh)) {
          phonetic++;
        } else if (inIs && sc.isNamed(_t)) {
          inT = true;
        }
      } else if (token == XmlToken.end) {
        depth--;
        if (sc.isNamed(_v)) {
          inV = false;
        } else if (sc.isNamed(_is)) {
          inIs = false;
        } else if (sc.isNamed(_rPh)) {
          if (phonetic > 0) phonetic--;
        } else if (sc.isNamed(_t)) {
          inT = false;
        }
      } else if (inV) {
        // Wartość z kilku kawałków (CDATA, komentarze w środku) składana w buforze
        // z limitem: sklejanie napisów było kwadratowe.
        if (sc.pinStart >= 0 || sc.textIsCdata) {
          if (vText == null) {
            vText = CellTextBuffer();
            if (sc.pinStart >= 0) {
              vText.write(sc.decode(sc.pinStart, sc.pinEnd));
            }
          }
          vText.write(sc.text());
          sc.unpin();
        } else if (vText == null) {
          sc.pinText();
        } else {
          vText.write(sc.text());
        }
      } else if (inT && phonetic == 0) {
        inline!.write(sc.text());
      }
    }
    final vStart = sc.pinStart;
    final vEnd = sc.pinEnd;
    sc.unpin();
    final joined = vText?.toString();
    String value() {
      if (joined != null) return joined;
      if (vStart < 0) return '';
      final text = sc.decode(vStart, vEnd);
      return text.length > maxCellChars
          ? (CellTextBuffer()..write(text)).toString()
          : text;
    }

    final hasValue = joined != null || vStart >= 0;
    switch (typeCode) {
      case 0x6E: // n
        if (!hasValue) break;
        final number = joined != null
            ? double.tryParse(joined.trim())
            : sc.parseDouble(vStart, vEnd);
        if (number != null) {
          out.add(row, column, CellKind.number, format, number);
        } else {
          out.add(
            row,
            column,
            CellKind.text,
            format,
            pool.add(value()).toDouble(),
          );
        }
      case 0x73: // s
        if (!hasValue) break;
        final index = joined != null
            ? int.tryParse(joined.trim())
            : sc.parseIntBytes(vStart, vEnd);
        if (index != null && index >= 0 && index < sharedCount) {
          out.add(row, column, CellKind.text, format, index.toDouble());
        }
      case 0x53: // str (wynik formuły jako napis)
        if (!hasValue) break;
        final text = unescapeOoxml(value());
        if (text.isEmpty) break;
        out.add(row, column, CellKind.text, format, pool.add(text).toDouble());
      case 0x69: // inlineStr
        final text = unescapeOoxml(inline?.toString() ?? value());
        if (text.isEmpty) break;
        out.add(row, column, CellKind.text, format, pool.add(text).toDouble());
      case 0x62: // b
        if (!hasValue) break;
        final t = value().trim();
        out.add(
          row,
          column,
          CellKind.boolean,
          format,
          t == '1' || t.toLowerCase() == 'true' ? 1 : 0,
        );
      case 0x65: // e
        if (!hasValue) break;
        out.add(
          row,
          column,
          CellKind.error,
          format,
          pool.add(value().trim()).toDouble(),
        );
      case 0x64: // d (ISO 8601)
        if (!hasValue) break;
        final serial = serialFromIso(value(), dates);
        if (serial == null) {
          out.add(
            row,
            column,
            CellKind.text,
            format,
            pool.add(value()).toDouble(),
          );
        } else {
          final dateFormat = isDateFormatCode(formatCodes[format])
              ? format
              : _format(
                  serial == serial.truncateToDouble()
                      ? localeShortDateFormat
                      : localeDateTimeFormat,
                );
          out.add(row, column, CellKind.number, dateFormat, serial);
        }
    }
    return column + 1;
  }

  /// Kod rodzaju komórki z atrybutu `t`: pierwsza litera, „str” jako 'S'.
  static int _typeCode(Uint8List b, int start, int end) {
    if (start >= end) return 0x6E;
    if (end - start == 3 && b[start] == 0x73 && b[start + 1] == 0x74) {
      return 0x53;
    }
    return b[start];
  }

  /// Adres komórki `AB12` z bajtów: (wiersz, kolumna) od 0.
  static (int, int)? _parseRef(Uint8List b, int start, int end) {
    var i = start;
    var column = 0;
    while (i < end) {
      var c = b[i];
      if (c == 0x24) {
        i++;
        continue;
      }
      if (c >= 0x61 && c <= 0x7A) c -= 0x20;
      if (c < 0x41 || c > 0x5A) break;
      column = column * 26 + (c - 0x40);
      if (column > maxTableColumns * 2) return null;
      i++;
    }
    if (column == 0) return null;
    var row = 0;
    while (i < end) {
      final c = b[i];
      if (c == 0x24) {
        i++;
        continue;
      }
      if (c < 0x30 || c > 0x39) return null;
      row = row * 10 + (c - 0x30);
      if (row > maxTableRows * 2) return null;
      i++;
    }
    if (row == 0) return null;
    return (row - 1, column - 1);
  }
}

/// Znaki zapisane w OOXML jako `_xHHHH_` (np. `_x000D_`).
String unescapeOoxml(String text) {
  if (!text.contains('_x')) return text;
  return text.replaceAllMapped(RegExp('_x([0-9A-Fa-f]{4})_'), (m) {
    final code = int.parse(m[1]!, radix: 16);
    return String.fromCharCode(code);
  });
}

/// Atrybut o nazwie lokalnej [name] bez przedrostka.
String? _attr(XmlElement e, String name) {
  for (final a in e.attributes) {
    if (a.name.prefix == null && a.name.local == name) return a.value;
  }
  for (final a in e.attributes) {
    if (a.name.local == name && a.name.prefix != 'xmlns') return a.value;
  }
  return null;
}

/// Atrybut o nazwie lokalnej [name] z przedrostkiem (np. `r:id`).
String? _prefixedAttr(XmlElement e, String name) {
  for (final a in e.attributes) {
    if (a.name.prefix != null &&
        a.name.prefix != 'xmlns' &&
        a.name.local == name) {
      return a.value;
    }
  }
  return null;
}
