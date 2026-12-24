// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/table/cell_format.dart';
import 'package:flutchat/src/preview/table/csv_table.dart';
import 'package:flutchat/src/preview/table/ods_reader.dart';
import 'package:flutchat/src/preview/table/table_data.dart';
import 'package:flutchat/src/preview/table/table_work.dart';
import 'package:flutchat/src/preview/table/table_zip.dart';
import 'package:flutchat/src/preview/table/xlsx_reader.dart';
import 'package:flutchat/src/preview/table/xml_scan.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutter_test/flutter_test.dart';

import 'table_fixtures.dart';

final _format = CellFormatter(
  TableLocale.of('pl', trueText: 'PRAWDA', falseText: 'FAŁSZ'),
);
const _nbsp = '\u00A0';

String? _text(TableSheet sheet, String address, [CellFormatter? format]) {
  final (row, column) = parseCellAddress(address)!;
  return sheet.cell(row, column, format ?? _format)?.text;
}

CellAlign? _align(TableSheet sheet, String address) {
  final (row, column) = parseCellAddress(address)!;
  return sheet.cell(row, column, _format)?.align;
}

void main() {
  group('adresy', () {
    test('nazwy kolumn i adresy', () {
      expect(columnName(0), 'A');
      expect(columnName(25), 'Z');
      expect(columnName(26), 'AA');
      expect(columnName(16383), 'XFD');
      expect(parseCellAddress(r'$B$3'), (2, 1));
      expect(parseCellAddress('XFD1048576'), (1048575, 16383));
      expect(parseCellAddress('A0'), isNull);
      expect(parseCellRange('C3:A1'), const CellRange(0, 0, 2, 2));
    });
  });

  group('csv i tsv', () {
    CsvSheet parse(
      String text, {
      CsvSeparator? separator,
      TextCharset charset = TextCharset.utf8,
      int cellBudget = maxTableCells,
    }) {
      final bytes = Uint8List.fromList(utf8.encode(text));
      return CsvSheet.parse(
        bytes,
        charset: charset,
        separator: separator ?? detectSeparator(bytes, charset),
        name: 'plik.csv',
        cellBudget: cellBudget,
      );
    }

    test('rozpoznanie separatora', () {
      Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
      const text = TextCharset.utf8;
      expect(detectSeparator(b('a,b,c\n1,2,3\n'), text), CsvSeparator.comma);
      expect(
        detectSeparator(b('nazwa;cena\n"Jan, Kowalski";1,5\nx;2,5\n'), text),
        CsvSeparator.semicolon,
      );
      expect(detectSeparator(b('a\tb\n1\t2\n'), text), CsvSeparator.tab);
      expect(detectSeparator(b('a|b|c\n1|2|3\n'), text), CsvSeparator.pipe);
      // Jedna kolumna: separator z rozszerzenia.
      expect(
        detectSeparator(
          b('jedna\nkolumna\n'),
          text,
          preferred: CsvSeparator.tab,
        ),
        CsvSeparator.tab,
      );
    });

    test('cudzysłowy, separator i nowy wiersz w polu, CRLF', () {
      final sheet = parse(
        'imię,opis,kwota\r\n'
        '"Kowalski, Jan","pierwszy\r\ndrugi wiersz",12.5\r\n'
        '"cytat ""w środku""",,-3\r\n'
        'bez końca wiersza,x,1 234,5',
      );
      expect(sheet.rowCount, 4);
      expect(sheet.columnCount, 4);
      expect(_text(sheet, 'A2'), 'Kowalski, Jan');
      expect(_text(sheet, 'B2'), 'pierwszy\r\ndrugi wiersz');
      expect(_text(sheet, 'C2'), '12.5');
      expect(_align(sheet, 'C2'), CellAlign.end);
      expect(_text(sheet, 'A3'), 'cytat "w środku"');
      expect(_text(sheet, 'B3'), isNull);
      expect(_text(sheet, 'C3'), '-3');
      expect(_text(sheet, 'A4'), 'bez końca wiersza');
      expect(_text(sheet, 'D4'), '5');
      expect(_align(sheet, 'A2'), CellAlign.start);
    });

    test('ręczny separator', () {
      final sheet = parse('a;b,c\n', separator: CsvSeparator.comma);
      expect(_text(sheet, 'A1'), 'a;b');
      expect(_text(sheet, 'B1'), 'c');
    });

    test('pusty wiersz i pusty plik', () {
      final sheet = parse('a\n\nb\n');
      expect(sheet.rowCount, 3);
      expect(_text(sheet, 'A2'), isNull);
      expect(_text(sheet, 'A3'), 'b');
      expect(parse('').rowCount, 0);
    });

    test('Windows-1250 i UTF-16 z BOM', () {
      final cp1250 = Uint8List.fromList([
        ...'miasto;kwota\n'.codeUnits,
        0xA3, 0xF3, 0x64, 0x9F, ...';5\n'.codeUnits, // Łódź
      ]);
      final opened = openTable(cp1250, TableFileKind.csv, name: 'a.csv');
      expect(opened.charset, TextCharset.windows1250);
      expect(opened.separator, CsvSeparator.semicolon);
      expect(_text(opened.book!.sheets.single, 'A2'), 'Łódź');

      final utf16 = Uint8List.fromList([
        0xFF,
        0xFE,
        for (final unit in 'a\tż\n1\t2\n'.codeUnits) ...[
          unit & 0xFF,
          unit >> 8,
        ],
      ]);
      final u = openTable(utf16, TableFileKind.tsv, name: 'a.tsv');
      expect(u.charset, TextCharset.utf16le);
      expect(u.separator, CsvSeparator.tab);
      expect(_text(u.book!.sheets.single, 'B1'), 'ż');
      expect(_text(u.book!.sheets.single, 'B2'), '2');
    });

    test('limit komórek: początek pliku i informacja', () {
      final sheet = parse('a,b\nc,d\ne,f\n', cellBudget: 3);
      expect(sheet.truncated, isTrue);
      expect(sheet.rowCount, 2);
      expect(_text(sheet, 'A2'), 'c');
      expect(_text(sheet, 'B2'), isNull);
    });

    test('liczby do prawej', () {
      for (final n in [
        '12',
        '-3,5',
        '1 234,56',
        '1,234.56',
        '12%',
        '1e5',
        '+7',
      ]) {
        expect(looksLikeNumber(n), isTrue, reason: n);
      }
      for (final t in ['abc', '12a', '2024-01-05', '', '1,2,3,4']) {
        expect(looksLikeNumber(t), isFalse, reason: t);
      }
    });
  });

  group('xlsx', () {
    test(
      'arkusze, ukryty, aktywny, wspólne napisy z formatowaniem częściowym',
      () {
        final bytes = xlsxOf(
          sheets: const [
            XSheet(
              'Dane',
              '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>',
            ),
            XSheet(
              'Ukryty',
              '<row r="1"><c r="A1"><v>1</v></c></row>',
              state: 'hidden',
            ),
            XSheet(
              'Bardzo',
              '<row r="1"><c r="A1"><v>2</v></c></row>',
              state: 'veryHidden',
            ),
          ],
          sharedXml:
              '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
              '<si><r><rPr><b/></rPr><t>Pogrubione</t></r><r><t xml:space="preserve"> i zwykłe</t></r>'
              '<rPh sb="0" eb="1"><t>FONETYKA</t></rPh></si>'
              '<si><t>wiersz_x000D_\ndrugi &amp; &lt;trzeci&gt;</t></si></sst>',
          activeTab: 1,
        );
        final book = readXlsx(bytes);
        expect(book.sheets.map((s) => s.name), ['Dane', 'Ukryty', 'Bardzo']);
        expect(book.sheets.map((s) => s.hidden), [false, true, true]);
        // Aktywny arkusz jest ukryty: na start pierwszy widoczny.
        expect(book.active, 0);
        final sheet = book.sheets.first;
        expect(_text(sheet, 'A1'), 'Pogrubione i zwykłe');
        expect(_text(sheet, 'B1'), 'wiersz\r\ndrugi & <trzeci>');
      },
    );

    test(
      'liczby, daty, procenty, waluty, wartości logiczne, błędy, wyniki formuł',
      () {
        final styles = xlsxStyles(
          {164: '#,##0.00\\ "zł"', 165: 'yyyy-mm-dd hh:mm', 166: '0.0%'},
          [0, 164, 14, 165, 166, 4, 49],
        );
        final bytes = xlsxOf(
          styles: styles,
          sheets: const [
            XSheet(
              'Typy',
              '<row r="1">'
                  '<c r="A1"><v>1234.5</v></c>'
                  '<c r="B1" s="1"><v>1234.5</v></c>'
                  '<c r="C1" s="2"><v>45296</v></c>'
                  '<c r="D1" s="3"><v>45296.5729166667</v></c>'
                  '<c r="E1" s="4"><v>0.1234</v></c>'
                  '<c r="F1" t="b"><v>1</v></c>'
                  '<c r="G1" t="e"><v>#DIV/0!</v></c>'
                  '<c r="H1" t="str"><f>CONCAT("a";"b")</f><v>ab</v></c>'
                  '<c r="I1" s="5"><f>SUM(A1:B1)</f><v>2469</v></c>'
                  '<c r="J1" t="inlineStr"><is><t>wpisany</t></is></c>'
                  '<c r="K1" t="d"><v>2024-01-05T12:00:00</v></c>'
                  '<c r="L1" s="3"><v>60</v></c>'
                  '<c r="M1" s="6"><v>007</v></c>'
                  '<c r="N1" s="1"/>'
                  '</row>',
            ),
          ],
        );
        final sheet = readXlsx(bytes).sheets.single;
        expect(_text(sheet, 'A1'), '1234,5');
        expect(_align(sheet, 'A1'), CellAlign.end);
        expect(_text(sheet, 'B1'), '1${_nbsp}234,50 zł');
        expect(_text(sheet, 'C1'), '5.01.2024');
        expect(_text(sheet, 'D1'), '2024-01-05 13:45');
        expect(_text(sheet, 'E1'), '12,3%');
        expect(_text(sheet, 'F1'), 'PRAWDA');
        expect(_align(sheet, 'F1'), CellAlign.center);
        expect(_text(sheet, 'G1'), '#DIV/0!');
        expect(_text(sheet, 'H1'), 'ab');
        expect(_text(sheet, 'I1'), '2${_nbsp}469,00');
        expect(_text(sheet, 'J1'), 'wpisany');
        expect(_text(sheet, 'K1'), '5.01.2024 12:00');
        expect(_text(sheet, 'L1'), '1900-02-29 00:00');
        expect(_text(sheet, 'M1'), '7');
        expect(_text(sheet, 'N1'), isNull);
      },
    );

    test('system dat 1904', () {
      final bytes = xlsxOf(
        date1904: true,
        styles: xlsxStyles({164: 'yyyy-mm-dd'}, [164]),
        sheets: const [
          XSheet('A', '<row r="1"><c r="A1" s="0"><v>43834</v></c></row>'),
        ],
      );
      final book = readXlsx(bytes);
      expect(book.dates, TableDates.excel1904);
      final mac = CellFormatter(_format.locale, dates: TableDates.excel1904);
      expect(_text(book.sheets.single, 'A1', mac), '2024-01-05');
    });

    test(
      'scalenia, linki zewnętrzne, komórki bez adresu, wiersze nie po kolei',
      () {
        final bytes = xlsxOf(
          sheets: const [
            XSheet(
              'A',
              '<row r="3"><c r="B3"><v>3</v></c></row>'
                  '<row r="1"><c><v>1</v></c><c><v>2</v></c><c r="E1"><v>5</v></c><c><v>6</v></c></row>',
              tail:
                  '<mergeCells count="1"><mergeCell ref="A5:C6"/></mergeCells>'
                  '<hyperlinks><hyperlink ref="B3" r:id="rIdL"/><hyperlink ref="A1" location="A!B3"/></hyperlinks>',
              rels: '<Relationship Id="rIdL" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com/raport" TargetMode="External"/>',
            ),
          ],
        );
        final sheet = readXlsx(bytes).sheets.single;
        expect(_text(sheet, 'A1'), '1');
        expect(_text(sheet, 'B1'), '2');
        expect(_text(sheet, 'E1'), '5');
        expect(_text(sheet, 'F1'), '6');
        expect(_text(sheet, 'B3'), '3');
        expect(sheet.merges, [const CellRange(4, 0, 5, 2)]);
        expect(sheet.rowCount, 6);
        expect(sheet.columnCount, 6);
        expect(sheet.link(2, 1), 'https://example.com/raport');
        expect(sheet.link(0, 0), isNull);
      },
    );

    test('jedna komórka w wierszu 1048576', () {
      final bytes = xlsxOf(
        sheets: const [
          XSheet('A', '<row r="1048576"><c r="XFD1048576"><v>1</v></c></row>'),
        ],
      );
      final sheet = readXlsx(bytes).sheets.single as GridSheet;
      expect(sheet.rowCount, 1048576);
      expect(sheet.columnCount, 16384);
      expect(sheet.cellCount, 1);
      expect(_text(sheet, 'XFD1048576'), '1');
      expect(
        copyRange(sheet, _format, const CellRange(0, 0, 1048575, 16383)),
        isNull,
      );
    });

    test('przedrostki przestrzeni nazw (x:row) i wartość w CDATA', () {
      final bytes = zipOf({
        '_rels/.rels':
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="r1" Type="http://purl.oclc.org/ooxml/officeDocument/relationships/officeDocument" Target="/xl/workbook.xml"/></Relationships>',
        'xl/workbook.xml':
            '<x:workbook xmlns:x="http://purl.oclc.org/ooxml/spreadsheetml/main" xmlns:r="http://purl.oclc.org/ooxml/officeDocument/relationships">'
            '<x:sheets><x:sheet name="Strict" sheetId="1" r:id="s1"/></x:sheets></x:workbook>',
        'xl/_rels/workbook.xml.rels':
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="s1" Type="http://purl.oclc.org/ooxml/officeDocument/relationships/worksheet" Target="worksheets/s.xml"/></Relationships>',
        'xl/worksheets/s.xml':
            '<x:worksheet xmlns:x="http://purl.oclc.org/ooxml/spreadsheetml/main"><x:sheetData>'
            '<x:row r="1"><x:c r="A1"><x:v><![CDATA[42]]></x:v></x:c><x:c r="B1" t="inlineStr"><x:is><x:t>tak</x:t></x:is></x:c></x:row>'
            '</x:sheetData></x:worksheet>',
      });
      final sheet = readXlsx(bytes).sheets.single;
      expect(sheet.name, 'Strict');
      expect(_text(sheet, 'A1'), '42');
      expect(_text(sheet, 'B1'), 'tak');
    });

    test('encje z DOCTYPE nie są rozwijane, zewnętrzne nie są pobierane', () {
      const doctype =
          '<!DOCTYPE lolz [<!ENTITY lol "lol"><!ENTITY lol2 "&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;">'
          '<!ENTITY lol3 "&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;">'
          '<!ENTITY xxe SYSTEM "http://127.0.0.1:9/zewnetrzny">]>';
      final bytes = xlsxOf(
        sheets: const [
          XSheet(
            'A',
            '<row r="1"><c r="A1" t="inlineStr"><is><t>&lol3;&xxe;</t></is></c></row>',
          ),
        ],
        extra: {
          'xl/worksheets/sheet1.xml':
              '<?xml version="1.0"?>$doctype<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
              '<sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>&lol3;&xxe;</t></is></c></row></sheetData></worksheet>',
        },
      );
      final sheet = readXlsx(bytes).sheets.single;
      expect(_text(sheet, 'A1'), '&lol3;&xxe;');
      final scanner = XmlScanner(
        Uint8List.fromList(utf8.encode('$doctype<a b="&lol3;">x</a>')),
      );
      expect(scanner.next(), XmlToken.start);
      expect(scanner.sawDoctype, isTrue);
      expect(scanner.attribute(xmlName('b')), '&lol3;');
    });

    test('bomba zip: limit liczony w trakcie rozpakowywania', () {
      // 64 MB zer to około 64 KB po spakowaniu.
      final zeros = Uint8List(64 << 20);
      final bytes = xlsxOf(
        sheets: const [XSheet('A', '<row r="1"><c r="A1"><v>1</v></c></row>')],
        extra: {'xl/worksheets/sheet1.xml': zeros},
      );
      expect(bytes.length, lessThan(1 << 20));
      expect(
        () => readXlsx(bytes, budget: ZipBudget(8 << 20)),
        throwsA(
          isA<TableProblemException>().having(
            (e) => e.problem,
            'problem',
            TableProblem.tooLarge,
          ),
        ),
      );
    });

    test('nagłówek zip z fałszywym rozmiarem nie zwiększa limitu', () {
      final bytes = xlsxOf(
        sheets: const [XSheet('A', '<row r="1"><c r="A1"><v>1</v></c></row>')],
        extra: {'xl/worksheets/sheet1.xml': Uint8List(4 << 20)},
      );
      // Rozmiar po rozpakowaniu w nagłówkach (lokalnym i centralnym) ustawiony na 1 GB.
      final patched = Uint8List.fromList(bytes);
      final data = ByteData.sublistView(patched);
      for (var i = 0; i + 30 < patched.length; i++) {
        final sig = data.getUint32(i, Endian.little);
        final nameLength = sig == 0x04034b50
            ? data.getUint16(i + 26, Endian.little)
            : sig == 0x02014b50
            ? data.getUint16(i + 28, Endian.little)
            : -1;
        if (nameLength < 0) continue;
        final nameAt = sig == 0x04034b50 ? i + 30 : i + 46;
        final name = latin1.decode(
          patched.sublist(nameAt, nameAt + nameLength),
        );
        if (name == 'xl/worksheets/sheet1.xml') {
          data.setUint32(
            sig == 0x04034b50 ? i + 22 : i + 24,
            1 << 30,
            Endian.little,
          );
        }
      }
      expect(
        () => readXlsx(patched, budget: ZipBudget(1 << 20)),
        throwsA(isA<TableProblemException>()),
      );
    });

    test('limit komórek i wierszy', () {
      final rows = StringBuffer();
      for (var r = 1; r <= 100; r++) {
        rows.write(
          '<row r="$r"><c r="A$r"><v>$r</v></c><c r="B$r"><v>$r</v></c></row>',
        );
      }
      final book = readXlsx(
        xlsxOf(
          sheets: [
            XSheet('A', rows.toString()),
            const XSheet('B', '<row r="1"><c r="A1"><v>1</v></c></row>'),
          ],
        ),
        cellBudget: 50,
      );
      final sheet = book.sheets.first as GridSheet;
      expect(sheet.cellCount, 50);
      expect(sheet.truncated, isTrue);
      expect(sheet.rowCount, 25);
      expect(book.sheets[1].truncated, isTrue);
    });

    test('stary xls, zaszyfrowany xlsx, uszkodzony plik', () {
      final ole = Uint8List(1024)
        ..setAll(0, [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
      expect(
        openTable(ole, TableFileKind.xls, name: 'a.xls').problem,
        TableProblem.legacyFormat,
      );
      final encrypted = Uint8List.fromList(ole)
        ..setAll(512, [
          for (final c in 'EncryptedPackage'.codeUnits) ...[c, 0],
        ]);
      expect(
        openTable(encrypted, TableFileKind.xlsx, name: 'a.xlsx').problem,
        TableProblem.encrypted,
      );
      expect(
        openTable(
          Uint8List.fromList(utf8.encode('<html>')),
          TableFileKind.xls,
          name: 'a.xls',
        ).problem,
        TableProblem.legacyFormat,
      );
      final good = xlsxOf(
        sheets: const [XSheet('A', '<row r="1"><c r="A1"><v>1</v></c></row>')],
      );
      expect(
        openTable(
          Uint8List.sublistView(good, 0, good.length ~/ 2),
          TableFileKind.xlsx,
          name: 'a.xlsx',
        ).problem,
        TableProblem.corrupted,
      );
      expect(
        openTable(
          Uint8List.fromList(List.generate(4096, (i) => i * 7 % 256)),
          TableFileKind.xlsx,
          name: 'a.xlsx',
        ).problem,
        TableProblem.corrupted,
      );
      // Prawdziwy xlsx pod nazwą .xls.
      expect(openTable(good, TableFileKind.xls, name: 'a.xls').book, isNotNull);
    });

    test('uszkodzony XML arkusza nie przerywa odczytu', () {
      final bytes = xlsxOf(
        sheets: const [
          XSheet(
            'A',
            '<row r="1"><c r="A1"><v>1</v></c><c r="B1"><v>2</v><c r=',
          ),
        ],
      );
      final sheet = readXlsx(bytes).sheets.single;
      expect(_text(sheet, 'A1'), '1');
    });
  });

  group('ods', () {
    const numberStyles =
        '<number:number-style style:name="N2"><number:number number:decimal-places="2" number:min-decimal-places="2" number:min-integer-digits="1" number:grouping="true"/></number:number-style>'
        '<number:percentage-style style:name="N3"><number:number number:decimal-places="1" number:min-decimal-places="1" number:min-integer-digits="1"/><number:text>%</number:text></number:percentage-style>'
        '<number:currency-style style:name="N4P0" style:volatile="true"><number:number number:decimal-places="2" number:min-decimal-places="2" number:min-integer-digits="1" number:grouping="true"/><number:text> </number:text><number:currency-symbol number:language="pl" number:country="PL">zł</number:currency-symbol></number:currency-style>'
        '<number:currency-style style:name="N4"><style:text-properties fo:color="#ff0000"/><number:text>-</number:text><number:number number:decimal-places="2" number:min-decimal-places="2" number:min-integer-digits="1" number:grouping="true"/><number:text> </number:text><number:currency-symbol>zł</number:currency-symbol><style:map style:condition="value()&gt;=0" style:apply-style-name="N4P0"/></number:currency-style>'
        '<number:date-style style:name="N5"><number:day number:style="long"/><number:text>.</number:text><number:month number:style="long"/><number:text>.</number:text><number:year number:style="long"/></number:date-style>'
        '<number:date-style style:name="N6"><number:day/><number:text> </number:text><number:month number:textual="true" number:style="long"/><number:text> </number:text><number:year number:style="long"/></number:date-style>'
        '<number:time-style style:name="N7" number:truncate-on-overflow="false"><number:hours/><number:text>:</number:text><number:minutes number:style="long"/></number:time-style>'
        '<style:style style:name="ce1" style:family="table-cell" style:data-style-name="N2"/>'
        '<style:style style:name="ce2" style:family="table-cell" style:data-style-name="N3"/>'
        '<style:style style:name="ce3" style:family="table-cell" style:data-style-name="N4"/>'
        '<style:style style:name="ce4" style:family="table-cell" style:data-style-name="N5"/>'
        '<style:style style:name="ce5" style:family="table-cell" style:data-style-name="N6"/>'
        '<style:style style:name="ce6" style:family="table-cell" style:data-style-name="N7"/>'
        '<style:style style:name="ta1" style:family="table"><style:table-properties table:display="true"/></style:style>'
        '<style:style style:name="ta2" style:family="table"><style:table-properties table:display="false"/></style:style>';

    test('typy wartości i style liczb', () {
      final bytes = odsOf(
        styles: numberStyles,
        body:
            '<table:table table:name="Typy" table:style-name="ta1">'
            '<table:table-column table:number-columns-repeated="10"/>'
            '<table:table-row>'
            '<table:table-cell office:value-type="float" office:value="1234.5" table:style-name="ce1"><text:p>1 234,50</text:p></table:table-cell>'
            '<table:table-cell office:value-type="percentage" office:value="0.125" table:style-name="ce2"><text:p>12,5%</text:p></table:table-cell>'
            '<table:table-cell office:value-type="currency" office:currency="PLN" office:value="-1234.5" table:style-name="ce3"><text:p>-1 234,50 zł</text:p></table:table-cell>'
            '<table:table-cell office:value-type="currency" office:currency="PLN" office:value="10" table:style-name="ce3"><text:p>10,00 zł</text:p></table:table-cell>'
            '<table:table-cell office:value-type="date" office:date-value="2024-01-05" table:style-name="ce4"><text:p>05.01.2024</text:p></table:table-cell>'
            '<table:table-cell office:value-type="date" office:date-value="2024-01-05" table:style-name="ce5"><text:p>5 stycznia 2024</text:p></table:table-cell>'
            '<table:table-cell office:value-type="time" office:time-value="PT36H30M00S" table:style-name="ce6"><text:p>36:30</text:p></table:table-cell>'
            '<table:table-cell office:value-type="boolean" office:boolean-value="false"><text:p>FAŁSZ</text:p></table:table-cell>'
            '<table:table-cell office:value-type="string"><text:p>dwa<text:s text:c="2"/>odstępy</text:p><text:p>drugi <text:span>akapit</text:span></text:p>'
            '<office:annotation><text:p>komentarz</text:p></office:annotation></table:table-cell>'
            '<table:table-cell table:formula="of:=1/0" office:value-type="float" office:value="0" calcext:value-type="error"><text:p>#DIV/0!</text:p></table:table-cell>'
            '</table:table-row></table:table>',
      );
      final book = readOds(bytes);
      final sheet = book.sheets.single;
      expect(sheet.name, 'Typy');
      expect(_text(sheet, 'A1'), '1${_nbsp}234,50');
      expect(_text(sheet, 'B1'), '12,5%');
      expect(_text(sheet, 'C1'), '-1${_nbsp}234,50 zł');
      expect(_text(sheet, 'D1'), '10,00 zł');
      expect(_text(sheet, 'E1'), '05.01.2024');
      expect(_text(sheet, 'F1'), '5 stycznia 2024');
      expect(_text(sheet, 'G1'), '36:30');
      expect(_text(sheet, 'H1'), 'FAŁSZ');
      expect(_text(sheet, 'I1'), 'dwa  odstępy\ndrugi akapit');
      expect(_text(sheet, 'J1'), '#DIV/0!');
      expect(_align(sheet, 'J1'), CellAlign.center);
    });

    test('daty sprzed 1900, ułamki i dzielnik tysięcy jak w LibreOffice', () {
      const styles =
          '<number:date-style style:name="D"><number:year number:style="long"/><number:text>-</number:text><number:month number:style="long"/><number:text>-</number:text><number:day number:style="long"/><number:text> </number:text><number:hours number:style="long"/><number:text>:</number:text><number:minutes number:style="long"/></number:date-style>'
          '<number:number-style style:name="F"><number:fraction number:min-integer-digits="0" number:min-numerator-digits="1" loext:max-numerator-digits="1" number:min-denominator-digits="1" number:max-denominator-value="9"/></number:number-style>'
          '<number:number-style style:name="K"><number:number number:decimal-places="0" number:min-decimal-places="0" number:min-integer-digits="1" number:grouping="true" number:display-factor="1000"/></number:number-style>'
          '<style:style style:name="cd" style:family="table-cell" style:data-style-name="D"/>'
          '<style:style style:name="cf" style:family="table-cell" style:data-style-name="F"/>'
          '<style:style style:name="ck" style:family="table-cell" style:data-style-name="K"/>';
      String cell(String style, String attrs) =>
          '<table:table-cell table:style-name="$style" $attrs><text:p>x</text:p></table:table-cell>';
      final book = readOds(
        odsOf(
          styles: styles,
          body:
              '<table:table table:name="A"><table:table-row>'
              '${cell('cd', 'office:value-type="date" office:date-value="1896-08-12T12:00:00"')}'
              '${cell('cd', 'office:value-type="date" office:date-value="1899-12-31T00:00:00"')}'
              '${cell('cd', 'office:value-type="date" office:date-value="1900-02-28T06:00:00"')}'
              '${cell('cd', 'office:value-type="float" office:value="0"')}'
              '${cell('cf', 'office:value-type="float" office:value="1234.5678"')}'
              '${cell('cf', 'office:value-type="float" office:value="0.125"')}'
              '${cell('ck', 'office:value-type="float" office:value="1234567.8"')}'
              '</table:table-row></table:table>',
        ),
      );
      expect(book.dates, TableDates.ods);
      final format = CellFormatter(_format.locale, dates: book.dates);
      final sheet = book.sheets.single;
      expect(_text(sheet, 'A1', format), '1896-08-12 12:00');
      expect(_text(sheet, 'B1', format), '1899-12-31 00:00');
      expect(_text(sheet, 'C1', format), '1900-02-28 06:00');
      expect(_text(sheet, 'D1', format), '1899-12-30 00:00');
      expect(_text(sheet, 'E1', format), '1234 4/7');
      expect(_text(sheet, 'F1', format), '1/8');
      expect(_text(sheet, 'G1', format), '1${_nbsp}235');
    });

    test('powtórzone wiersze i kolumny bez rozwijania pustych', () {
      final sw = Stopwatch()..start();
      final bytes = odsOf(
        styles: numberStyles,
        body:
            '<table:table table:name="A">'
            '<table:table-column table:number-columns-repeated="16384"/>'
            '<table:table-row><table:table-cell office:value-type="string"><text:p>x</text:p></table:table-cell>'
            '<table:table-cell table:number-columns-repeated="3"/>'
            '<table:table-cell office:value-type="float" office:value="7" table:number-columns-repeated="2"><text:p>7</text:p></table:table-cell>'
            '<table:table-cell table:number-columns-repeated="16378"/></table:table-row>'
            '<table:table-row table:number-rows-repeated="3"><table:table-cell office:value-type="float" office:value="1"><text:p>1</text:p></table:table-cell></table:table-row>'
            '<table:table-row table:number-rows-repeated="1048570"><table:table-cell table:number-columns-repeated="16384"/></table:table-row>'
            '</table:table>'
            '<table:table table:name="Ukryty" table:style-name="ta2"><table:table-row><table:table-cell office:value-type="string"><text:p>u</text:p></table:table-cell></table:table-row></table:table>',
      );
      final book = readOds(bytes);
      final sheet = book.sheets.first as GridSheet;
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      expect(sheet.rowCount, 4);
      expect(sheet.columnCount, 6);
      expect(sheet.cellCount, 1 + 2 + 3);
      expect(_text(sheet, 'E1'), '7');
      expect(_text(sheet, 'F1'), '7');
      expect(_text(sheet, 'A4'), '1');
      expect(book.sheets[1].hidden, isTrue);
      expect(book.active, 0);
    });

    test('scalenia i linki', () {
      final bytes = odsOf(
        body:
            '<table:table table:name="A"><table:table-row>'
            '<table:table-cell table:number-columns-spanned="2" table:number-rows-spanned="2" office:value-type="string"><text:p><text:a xlink:href="https://example.com/a">strona</text:a></text:p></table:table-cell>'
            '<table:covered-table-cell/><table:table-cell office:value-type="string"><text:p>C</text:p></table:table-cell>'
            '</table:table-row><table:table-row><table:covered-table-cell table:number-columns-repeated="2"/><table:table-cell office:value-type="string"><text:p>C2</text:p></table:table-cell></table:table-row>'
            '</table:table>',
      );
      final sheet = readOds(bytes).sheets.single;
      expect(sheet.merges, [const CellRange(0, 0, 1, 1)]);
      expect(_text(sheet, 'A1'), 'strona');
      expect(sheet.link(0, 0), 'https://example.com/a');
      expect(_text(sheet, 'C1'), 'C');
      expect(_text(sheet, 'C2'), 'C2');
    });

    test('rysunki i formularze arkusza są pomijane', () {
      final bytes = odsOf(
        body:
            '<table:table table:name="A"><table:shapes><draw:frame><draw:image xlink:href="https://example.com/x.png"/><text:p>podpis</text:p></draw:frame></table:shapes>'
            '<table:table-row><table:table-cell office:value-type="string"><draw:frame><text:p>w ramce</text:p></draw:frame><text:p>tekst</text:p></table:table-cell></table:table-row></table:table>',
      );
      final sheet = readOds(bytes).sheets.single;
      expect(_text(sheet, 'A1'), 'tekst');
      expect(sheet.rowCount, 1);
    });

    test('zaszyfrowany i uszkodzony', () {
      final encrypted = odsOf(
        body: '',
        manifest: '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"><manifest:file-entry manifest:full-path="content.xml"><manifest:encryption-data/></manifest:file-entry></manifest:manifest>',
      );
      expect(
        openTable(encrypted, TableFileKind.ods, name: 'a.ods').problem,
        TableProblem.encrypted,
      );
      expect(
        openTable(
          zipOf({'mimetype': 'x'}),
          TableFileKind.ods,
          name: 'a.ods',
        ).problem,
        TableProblem.corrupted,
      );
    });
  });

  group('przegląd f54: wartości jak w LibreOffice', () {
    test('ods: minuty narastające, zapis inżynierski, ujemny czas', () {
      const styles =
          '<number:time-style style:name="M" number:truncate-on-overflow="false"><number:minutes number:style="long"/><number:text>:</number:text><number:seconds number:style="long"/></number:time-style>'
          '<number:time-style style:name="H" number:truncate-on-overflow="false"><number:hours/><number:text>:</number:text><number:minutes number:style="long"/><number:text>:</number:text><number:seconds number:style="long"/></number:time-style>'
          '<number:number-style style:name="E"><number:scientific-number number:decimal-places="1" number:min-decimal-places="1" number:min-integer-digits="1" number:min-exponent-digits="1" number:exponent-interval="3" number:forced-exponent-sign="true"/></number:number-style>'
          '<number:number-style style:name="P"><number:fraction number:min-integer-digits="0" number:min-numerator-digits="1" number:min-denominator-digits="3" number:denominator-value="100"/></number:number-style>'
          '<style:style style:name="cm" style:family="table-cell" style:data-style-name="M"/>'
          '<style:style style:name="ch" style:family="table-cell" style:data-style-name="H"/>'
          '<style:style style:name="ce" style:family="table-cell" style:data-style-name="E"/>'
          '<style:style style:name="cp" style:family="table-cell" style:data-style-name="P"/>';
      String cell(String style, String value) =>
          '<table:table-cell table:style-name="$style" office:value-type="float" office:value="$value"><text:p>x</text:p></table:table-cell>';
      final book = readOds(
        odsOf(
          styles: styles,
          body:
              '<table:table table:name="A"><table:table-row>'
              '${cell('cm', '0.5')}${cell('ch', '-0.01')}${cell('ce', '12.345')}'
              '${cell('ce', '1E+15')}${cell('cp', '4.35')}'
              '</table:table-row></table:table>',
        ),
      );
      final format = CellFormatter(_format.locale, dates: book.dates);
      final sheet = book.sheets.single;
      expect(_text(sheet, 'A1', format), '720:00');
      expect(_text(sheet, 'B1', format), '-0:14:24');
      expect(_text(sheet, 'C1', format), '12,3E+0');
      expect(_text(sheet, 'D1', format), '1,0E+15');
      expect(_text(sheet, 'E1', format), '4 35/100');
    });
  });

  group('przegląd f54: wrogie pliki', () {
    const big = 1 << 16;

    test('ods: miliony spacji text:s w komórce nie zajmują gigabajtów', () {
      final spaces = List.filled(20000, '<text:s text:c="1000"/>').join();
      final sheet = readOds(
        odsOf(
          body:
              '<table:table table:name="A"><table:table-row>'
              '<table:table-cell office:value-type="string"><text:p>a$spaces</text:p></table:table-cell>'
              '</table:table-row></table:table>',
        ),
      ).sheets.single;
      final text = _text(sheet, 'A1')!;
      expect(text.length, maxCellChars + 1);
      expect(text, startsWith('a   '));
      expect(text, endsWith('…'));
    });

    test('ods: nieskończony dzielnik tysięcy i ogromne liczby cyfr', () {
      const styles =
          '<number:number-style style:name="K"><number:number number:decimal-places="0" number:min-integer-digits="1" number:grouping="true" number:display-factor="Infinity"/></number:number-style>'
          '<number:number-style style:name="Z"><number:number number:decimal-places="2000000000" number:min-integer-digits="2000000000"/></number:number-style>'
          '<style:style style:name="ck" style:family="table-cell" style:data-style-name="K"/>'
          '<style:style style:name="cz" style:family="table-cell" style:data-style-name="Z"/>';
      final sw = Stopwatch()..start();
      final sheet = readOds(
        odsOf(
          styles: styles,
          body:
              '<table:table table:name="A"><table:table-row>'
              '<table:table-cell table:style-name="ck" office:value-type="float" office:value="5"/>'
              '<table:table-cell table:style-name="cz" office:value-type="float" office:value="5"/>'
              '</table:table-row></table:table>',
        ),
      ).sheets.single;
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
      expect(_text(sheet, 'A1'), isNotNull);
      expect(_text(sheet, 'B1')!.length, lessThan(100));
    });

    test('ods: wiele kolumn ze stylem bez kwadratowego szukania', () {
      final columns = List.filled(
        16384,
        '<table:table-column table:default-cell-style-name="ce1"/>',
      ).join();
      final row =
          '<table:table-row><table:table-cell table:number-columns-repeated="16000"/>'
          '${List.filled(300, '<table:table-cell office:value-type="float" office:value="1"/>').join()}'
          '</table:table-row>';
      final bytes = odsOf(
        body:
            '<table:table table:name="A">$columns'
            '${List.filled(300, row).join()}</table:table>',
      );
      final sw = Stopwatch()..start();
      final sheet = readOds(bytes).sheets.single as GridSheet;
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
      expect(sheet.cellCount, 300 * 300);
    });

    test('ods: wiersze ponad limit komórek nie zbierają napisów', () {
      final rows = List.filled(
        2000,
        '<table:table-row><table:table-cell office:value-type="string"><text:p>tekst komórki</text:p></table:table-cell></table:table-row>',
      ).join();
      final limit = TableStringsBuilder.charLimit;
      TableStringsBuilder.charLimit = 1000;
      addTearDown(() => TableStringsBuilder.charLimit = limit);
      final sheet = readOds(
        odsOf(body: '<table:table table:name="A">$rows</table:table>'),
        cellBudget: 10,
      ).sheets.single;
      expect(sheet.truncated, isTrue);
      expect(sheet.rowCount, 10);
    });

    test(
      'xlsx: jeden ogromny element XML to „za duży”, nie gigabajt bufora',
      () {
        final shared = xlsxOf(
          sheets: [
            const XSheet('A', '<row r="1"><c r="A1" t="s"><v>0</v></c></row>'),
          ],
          sharedXml: '<sst><si><t>${'a' * (4 * big)}</t></si></sst>',
        );
        expect(
          () => readXlsx(shared, tokenLimit: big),
          throwsA(
            isA<TableProblemException>().having(
              (e) => e.problem,
              'problem',
              TableProblem.tooLarge,
            ),
          ),
        );
        // Wartość komórki przypięta w buforze i za nią setki tysięcy elementów.
        final pinned = xlsxOf(
          sheets: [
            XSheet(
              'A',
              '<row r="1"><c r="A1"><v>1</v>${'<x/>' * (big ~/ 2)}</c></row>',
            ),
          ],
        );
        expect(
          () => readXlsx(pinned, tokenLimit: big),
          throwsA(isA<TableProblemException>()),
        );
        // Ten sam plik w zwykłym limicie: wartość komórki zostaje.
        expect(_text(readXlsx(pinned).sheets.single, 'A1'), '1');
      },
    );

    test('xlsx: długi wspólny napis ucięty, miliony pustych napisów „za duże”', () {
      final long = xlsxOf(
        sheets: [
          const XSheet('A', '<row r="1"><c r="A1" t="s"><v>0</v></c></row>'),
        ],
        sharedXml:
            '<sst><si>${'<r><t>abcdefghij</t></r>' * (maxCellChars ~/ 5)}</si></sst>',
      );
      final text = _text(readXlsx(long).sheets.single, 'A1')!;
      expect(text.length, maxCellChars + 1);
      expect(text, endsWith('…'));
      final limit = TableStringsBuilder.stringLimit;
      TableStringsBuilder.stringLimit = 1000;
      addTearDown(() => TableStringsBuilder.stringLimit = limit);
      final empty = xlsxOf(
        sheets: [
          const XSheet('A', '<row r="1"><c r="A1" t="s"><v>0</v></c></row>'),
        ],
        sharedXml: '<sst>${'<si/>' * 5000}</sst>',
      );
      expect(
        openTable(empty, TableFileKind.xlsx, name: 'a.xlsx').problem,
        TableProblem.tooLarge,
      );
    });

    test('xlsx: wartość z tysięcy kawałków składana liniowo', () {
      // Komentarze dzielą tekst <v> na osobne kawałki; sklejanie napisów było kwadratowe.
      final pieces = 'abcdefgh<!---->' * 200000;
      final bytes = xlsxOf(
        sheets: [
          XSheet('A', '<row r="1"><c r="A1" t="str"><v>$pieces</v></c></row>'),
        ],
      );
      final sw = Stopwatch()..start();
      final text = _text(readXlsx(bytes).sheets.single, 'A1')!;
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
      expect(text.length, maxCellChars + 1);
    });
  });

  group('szukanie i kopiowanie', () {
    test('trafienia w pokazywanym tekście, kopiowanie z tabulatorami', () {
      final sheet = readXlsx(
        xlsxOf(
          styles: xlsxStyles({}, [0, 10]),
          sheets: const [
            XSheet(
              'A',
              '<row r="1"><c r="A1" t="inlineStr"><is><t>Ala</t></is></c><c r="B1" s="1"><v>0.5</v></c></row>'
                  '<row r="2"><c r="A2" t="inlineStr"><is><t>ma "kota"\tw</t></is></c><c r="B2"><v>50</v></c></row>',
            ),
          ],
        ),
      ).sheets.single;
      final found = searchSheet(sheet, _format, '50');
      expect(found.cells, [0, 1, 1, 1]);
      expect(searchSheet(sheet, _format, 'ala').cells, [0, 0]);
      expect(
        copyRange(sheet, _format, const CellRange(0, 0, 1, 1)),
        'Ala\t50,00%\n"ma ""kota""\tw"\t50',
      );
    });
  });

  group('czytanie kawałkami', () {
    List<String> tokens(XmlScanner sc) {
      final out = <String>[];
      while (true) {
        switch (sc.next()) {
          case XmlToken.start:
            out.add(
              'S:${sc.decode(sc.nameStart, sc.nameEnd)} '
              '${sc.attribute(xmlName('a'))} ${sc.attribute(xmlName('b'))}',
            );
          case XmlToken.end:
            out.add('E:${sc.decode(sc.nameStart, sc.nameEnd)}');
          case XmlToken.text:
            out.add('T:${sc.text()}');
          case XmlToken.eof:
            return out;
        }
      }
    }

    const document =
        '<?xml version="1.0"?><!DOCTYPE x [<!ENTITY a "b>c">]>'
        '<r a="1" b=\'x&amp;y\'><!-- c > d --><t>Ala &lt;ma&gt; kota żółw</t>'
        '<e a="długa wartość atrybutu"/><![CDATA[<raw>]]>koniec</r>';

    test('te same elementy co z całego bufora', () {
      final bytes = Uint8List.fromList(utf8.encode(document));
      final whole = tokens(XmlScanner(bytes));
      expect(whole, contains('T:Ala <ma> kota żółw'));
      for (final chunk in [1, 2, 3, 7, 64]) {
        expect(
          tokens(XmlScanner.stream(_Chunks(bytes, chunk), window: 8)),
          whole,
          reason: 'kawałki po $chunk B',
        );
      }
    });

    test('zapamiętany tekst przeżywa przesunięcie bufora', () {
      final bytes = Uint8List.fromList(
        utf8.encode('<c><v>12345</v><x a="${'a' * 100}"/></c>'),
      );
      final sc = XmlScanner.stream(_Chunks(bytes, 3), window: 8);
      while (sc.next() != XmlToken.text) {}
      sc.pinText();
      while (sc.next() != XmlToken.eof) {}
      expect(sc.decode(sc.pinStart, sc.pinEnd), '12345');
    });

    test('arkusze większe od okna czytnika: wszystkie wartości', () {
      const rows = 60000;
      final xml = StringBuffer();
      final ods = StringBuffer();
      for (var r = 1; r <= rows; r++) {
        xml.write(
          '<row r="$r"><c r="A$r"><v>${r * 7}</v></c>'
          '<c r="B$r" t="s"><v>${r % 3}</v></c>'
          '<c r="C$r" t="str"><v>w$r</v></c></row>',
        );
        ods.write(
          '<table:table-row><table:table-cell office:value-type="float" '
          'office:value="${r * 7}"><text:p>${r * 7}</text:p></table:table-cell>'
          '<table:table-cell office:value-type="string"><text:p>w$r</text:p>'
          '</table:table-cell></table:table-row>',
        );
      }
      expect(xml.length, greaterThan(3 << 20));
      final sheet = readXlsx(
        xlsxOf(
          sheets: [XSheet('A', xml.toString())],
          shared: const ['zero', 'jeden', 'dwa'],
        ),
      ).sheets.single;
      final odsSheet = readOds(
        odsOf(body: '<table:table table:name="A">$ods</table:table>'),
      ).sheets.single;
      expect(sheet.rowCount, rows);
      expect(odsSheet.rowCount, rows);
      const names = ['zero', 'jeden', 'dwa'];
      final plain = CellFormatter(
        TableLocale.of('en', trueText: 'TRUE', falseText: 'FALSE'),
      );
      for (var r = 0; r < rows; r++) {
        final n = (r + 1) * 7;
        expect(sheet.cell(r, 0, plain)?.text, '$n');
        expect(sheet.cell(r, 1, plain)?.text, names[(r + 1) % 3]);
        expect(sheet.cell(r, 2, plain)?.text, 'w${r + 1}');
        expect(odsSheet.cell(r, 0, plain)?.text, '$n');
        expect(odsSheet.cell(r, 1, plain)?.text, 'w${r + 1}');
      }
    });
  });

  test('ścieżki w archiwum', () {
    expect(
      resolveZipPath('xl/workbook.xml', 'worksheets/a.xml'),
      'xl/worksheets/a.xml',
    );
    expect(resolveZipPath('xl/workbook.xml', '/xl/b.xml'), 'xl/b.xml');
    expect(resolveZipPath('xl/worksheets/a.xml', '../c.xml'), 'xl/c.xml');
    expect(normalizeZipPath(r'\XL\A.xml'), 'xl/a.xml');
  });
}

/// Źródło oddające dane po [chunk] bajtów (jak rozpakowywanie na bieżąco).
final class _Chunks implements ByteSource {
  _Chunks(this.bytes, this.chunk);

  final Uint8List bytes;
  final int chunk;
  int _at = 0;

  @override
  int readInto(Uint8List into, int at, int count) {
    final n = [
      count,
      chunk,
      bytes.length - _at,
    ].reduce((a, b) => a < b ? a : b);
    into.setRange(at, at + n, bytes, _at);
    _at += n;
    return n;
  }
}
