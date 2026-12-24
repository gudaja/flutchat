// Pliki próbne to RTF sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/rtf_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ostatni krok czytnika (gotowy dokument) i liczba kroków.
({DocDocument doc, int steps}) _run(Uint8List bytes) {
  DocDocument? last;
  var steps = 0;
  for (final step in rtfSteps(bytes)) {
    steps++;
    if (step != null) {
      expect(last, isNull, reason: 'tylko jeden gotowy dokument');
      last = step;
    }
  }
  expect(last, isNotNull);
  return (doc: last!, steps: steps);
}

DocDocument _readBytes(Uint8List bytes) => _run(bytes).doc;

/// Dokument z tekstu RTF: znaki do U+00FF jako bajty, dalsze jako `\uN?`.
DocDocument _read(String rtf) {
  final out = <int>[];
  for (final unit in rtf.codeUnits) {
    if (unit <= 0xFF) {
      out.add(unit);
    } else {
      out.addAll(latin1.encode('\\u${unit.toSigned(16)}?'));
    }
  }
  return _readBytes(Uint8List.fromList(out));
}

/// Treść w RTF z nagłówkiem i tablicą czcionek.
DocDocument _body(String body, {String header = r'\ansi\ansicpg1252\deff0'}) =>
    _read(
      '{\\rtf1$header{\\fonttbl{\\f0\\fswiss Arial;}'
      '{\\f1\\fcharset204 Arial Cyr;}{\\f2\\fcharset2 Symbol;}'
      '{\\f3\\fcharset128 MS Mincho;}{\\f4\\fcharset238 Arial CE;}}$body}',
    );

List<DocParagraph> _paras(DocDocument doc) =>
    doc.blocks.whereType<DocParagraph>().toList();

String _text(DocDocument doc) =>
    [for (final b in doc.blocks) ...blockTexts(b)].join('\n');

/// Bajty PNG 1×1 (nagłówek wystarcza do rozpoznania formatu i rozmiaru).
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, //
  0, 0, 0, 1, 0, 0, 0, 1, //
  8, 2, 0, 0, 0, 0x90, 0x77, 0x53, 0xDE, //
  0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('rozpoznanie pliku', () {
    test('nie RTF to uszkodzony plik', () {
      for (final s in ['', 'hello', '{\\rt', '<html>', '{\\urtf1 x}']) {
        final doc = _read(s);
        expect(doc.problem, DocProblem.corrupted, reason: s);
      }
    });

    test('BOM i odstępy przed {\\rtf', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        0x0D,
        0x0A,
        0x20,
        ...latin1.encode(r'{\rtf1 Hello\par}'),
      ]);
      final doc = _readBytes(bytes);
      expect(doc.problem, isNull);
      expect(_text(doc), 'Hello');
    });

    test('duży dokument oddaje wątek po drodze', () {
      final body = StringBuffer();
      for (var i = 0; i < 5000; i++) {
        body.write('{\\b Akapit} numer $i\\par ');
      }
      final run = _run(Uint8List.fromList(latin1.encode('{\\rtf1 $body}')));
      expect(run.steps, greaterThan(3));
      expect(_paras(run.doc), hasLength(5000));
    });

    test('duża pomijana grupa też oddaje wątek', () {
      final run = _run(
        Uint8List.fromList(
          latin1.encode(
            '{\\rtf1{\\*\\datastore ${'0' * (4 << 20)}}Koniec\\par}',
          ),
        ),
      );
      expect(run.steps, greaterThan(4));
      expect(_text(run.doc), 'Koniec');
    });
  });

  group('formatowanie znaków', () {
    test('pogrubienie, kursywa, podkreślenie, przekreślenie, indeksy', () {
      final doc = _body(
        r'\pard A{\b B}{\i C}{\ul D\ulnone E}{\strike F}{\super G}'
        r'{\sub H}{\up6 I}{\dn4 J}{\b\i K\plain L}{\striked1 M}{\uldb N}\par',
      );
      final runs = _paras(doc).single.runs;
      int styleOf(String s) => runs.firstWhere((r) => r.text == s).style;
      expect(styleOf('A'), 0);
      expect(styleOf('B'), DocStyle.bold);
      expect(styleOf('C'), DocStyle.italic);
      expect(styleOf('D'), DocStyle.underline);
      expect(styleOf('F'), DocStyle.strike);
      expect(styleOf('G'), DocStyle.superscript);
      expect(styleOf('H'), DocStyle.subscript);
      expect(styleOf('I'), DocStyle.superscript);
      expect(styleOf('J'), DocStyle.subscript);
      expect(styleOf('K'), DocStyle.bold | DocStyle.italic);
      expect(styleOf('M'), DocStyle.strike);
      expect(styleOf('N'), DocStyle.underline);
      // E i L bez formatowania łączą się z sąsiadami albo są osobno bez stylu.
      expect(_paras(doc).single.text, 'ABCDEFGHIJKLMN');
      expect(
        runs.where((r) => r.text.contains('E') || r.text.contains('L')),
        everyElement(predicate<DocRun>((r) => r.style == 0)),
      );
    });

    test('znaki specjalne', () {
      final doc = _body(
        r'\pard a\~b\-c\_d\emdash\endash\lquote x\rquote\ldblquote y\rdblquote'
        r'\bullet\emspace\enspace\{\}\\\tab e\line f'
        '\r\ng\\par',
      );
      expect(
        _paras(doc).single.text,
        'a\u00A0bc\u2011d\u2014\u2013\u2018x\u2019\u201Cy\u201D\u2022'
        '\u2003\u2002{}\\\te\nfg',
      );
    });

    test('ukryty i usunięty tekst pominięty', () {
      final doc = _body(r'\pard A{\v ukryty}B{\deleted usuni}C\par');
      expect(_paras(doc).single.text, 'ABC');
      expect(doc.notices, contains(DocNotice.trackedDeletions));
    });
  });

  group('kodowanie', () {
    test(r"\ansicpg1250 i \'hh oraz bajty dosłowne", () {
      final doc = _read(
        r"{\rtf1\ansi\ansicpg1250 Za\'bf\'f3\'b3\'e6 g\'ea\'9cl\'b9 ja\'9f\'f1\par}",
      );
      expect(_text(doc), 'Zażółć gęślą jaźń');
      final literal = _readBytes(
        Uint8List.fromList([
          ...latin1.encode(r'{\rtf1\ansi\ansicpg1250 '),
          0xB9,
          0x9C,
          ...latin1.encode(r'\par}'),
        ]),
      );
      expect(_text(literal), 'ąś');
    });

    test(r'czcionka z \fcharset (\fN, \deffN, \plain)', () {
      final doc = _body(r"\pard{\f1 \'cf\'f0\'e8\'e2\'e5\'f2} \'e9\par");
      expect(_text(doc), 'Привет é');
      final deff = _body(
        r"\pard\'c0\f0\'c0\plain\'c0\par",
        header: r'\ansi\deff1',
      );
      expect(_text(deff), 'АÀА');
      final pl = _body(r"\pard\f4\'b9\par");
      expect(_text(pl), 'ą');
    });

    test('tablice stron kodowych', () {
      String decode(int cp, int byte) {
        final doc = _read(
          '{\\rtf1\\ansi\\ansicpg$cp \\\'${byte.toRadixString(16)}\\par}',
        );
        return _text(doc);
      }

      expect(decode(1250, 0xA3), 'Ł');
      expect(decode(1251, 0xC0), 'А');
      expect(decode(1251, 0xB8), 'ё');
      expect(decode(1252, 0x80), '€');
      expect(decode(1252, 0xE9), 'é');
      expect(decode(1253, 0xC1), 'Α');
      expect(decode(1254, 0xD0), 'Ğ');
      expect(decode(1255, 0xE0), 'א');
      expect(decode(1256, 0xC7), 'ا');
      expect(decode(1257, 0xE0), 'ą');
      expect(decode(1258, 0xD0), 'Đ');
      expect(decode(874, 0xA1), 'ก');
      expect(decode(437, 0x82), 'é');
      expect(decode(850, 0x9B), 'ø');
      expect(decode(866, 0x80), 'А');
      // Nieznana strona: Windows-1252.
      expect(decode(12345, 0xE9), 'é');
      final mac = _read(r"{\rtf1\mac \'8a\par}");
      expect(_text(mac), 'ä');
    });

    test(r'\uN z \ucN, zasięg \uc w grupie, surogaty, poza zakresem', () {
      expect(_text(_body(r'\pard \u322?\u-3913?\par')), 'ł\uF0B7');
      expect(_text(_body(r"\pard\uc2 \u322\'b3\'b3x\par")), 'łx');
      expect(_text(_body(r"\pard{\uc2 \u322\'aa\'bb}\u322?\par")), 'łł');
      // Pominięcie liczy też słowa-znaki; zwykłe słowo sterujące je kończy.
      expect(_text(_body(r'\pard\uc1 \u8212\emdash x\par')), '\u2014x');
      expect(_text(_body(r'\pard \u-10179?\u-8704?\par')), '😀');
      expect(_text(_body(r'\pard \u-10179?x\par')), '\uFFFDx');
      // LibreOffice: \uc między połówkami pary surogatów.
      expect(_text(_body(r"\pard\uc0 \u-10179\uc1 \u-8704\'3f\par")), '😀');
      expect(_text(_body(r'\pard \u99999?\u-99999?\par')), '\uFFFD\uFFFD');
      expect(_text(_body(r'\pard\uc0 \u322\par')), 'ł');
      // Ogromne \uc: pomija tylko do końca grupy.
      expect(_text(_body(r'\pard{\uc999999999 \u322 abc}d\par')), 'łd');
    });

    test('dwubajtowe strony kodowe: para bajtów to jeden znak', () {
      final doc = _body(r"\pard{\f3 \'82\'a0\'b1x\'82}y\par");
      expect(_text(doc), '\uFFFD\uFF71x\uFFFDy');
      // Word: znak Unicode z dwubajtowym zastępstwem.
      expect(_text(_body(r"\pard{\f3\uc2 \u12354\'82\'a0}\par")), 'あ');
    });

    test('czcionka Symbol', () {
      expect(_text(_body(r"\pard{\f2 \'b7}\par")), '•');
    });
  });

  group('struktura', () {
    test('nagłówki z arkusza stylów, tytuł z informacji', () {
      final doc = _read(
        r'{\rtf1\ansi\ansicpg1250{\stylesheet{\ql Normal;}{\s1\outlinelevel0 heading 1;}'
        r'{\s2 heading 2;}{\*\cs10 Default Paragraph Font;}{\s3\outlinelevel9 Body;}}'
        r"{\info{\title M\'f3j tytu\'b3}{\author Kto\'9c}}"
        r"\pard\s1 Rozdzia\'b3\par\pard\s2 Sekcja\par\pard\s3 Tekst\par"
        r'\pard\outlinelevel2 Trzeci\par\pard Zwykły\par}',
      );
      final paras = _paras(doc);
      expect(paras.map((p) => p.heading), [1, 2, 0, 3, 0]);
      expect(paras.first.text, 'Rozdział');
      expect(doc.title, 'Mój tytuł');
      expect(doc.outline.map((e) => e.title), ['Rozdział', 'Sekcja', 'Trzeci']);
    });

    test(r'listy: znacznik z \listtext i \pntext, poziom z \ilvl', () {
      final doc = _body(
        r"{\listtext\pard\plain\f2 \'b7\tab}\pard\ls1\ilvl0 Pierwszy\par"
        r'{\listtext\pard\plain 2.\tab}\pard\ls2\ilvl1 Drugi\par'
        r'{\pntext\pard\plain a)\tab}\pard Stary\par'
        r'\pard\ls3 Bez znacznika\par'
        r'\pard Zwykły\par',
      );
      final paras = _paras(doc);
      expect(paras[0].listLabel, '•');
      expect(paras[0].listLevel, 0);
      expect(paras[0].text, 'Pierwszy');
      expect(paras[1].listLabel, '2.');
      expect(paras[1].listLevel, 1);
      expect(paras[2].listLabel, 'a)');
      expect(paras[2].listLevel, 0);
      expect(paras[3].isListItem, isTrue);
      expect(paras[3].listLabel, isNull);
      expect(paras[4].isListItem, isFalse);
    });

    test('nagłówek z pustym znacznikiem listy nie jest listą', () {
      final doc = _read(
        r'{\rtf1{\stylesheet{\s1\outlinelevel0 heading 1;}}'
        r'{\listtext\tab}\pard\s1\ls1\ilvl0 Tytuł\par'
        r'{\listtext 1.1\tab}\pard\s1\ls1\ilvl1 Numerowany\par}',
      );
      final paras = _paras(doc);
      expect(paras[0].heading, 1);
      expect(paras[0].isListItem, isFalse);
      expect(paras[1].heading, 1);
      expect(paras[1].listLabel, '1.1');
    });

    test('wyrównanie, kierunek, wcięcie', () {
      final doc = _body(
        r'\pard\qc Środek\par\pard\qr Prawo\par\pard\qj Wyjustowany\par'
        r'\pard\rtlpar\qr RTL\par\pard\rtlpar Domyślny\par\pard\li1440 Wcięty\par',
      );
      final paras = _paras(doc);
      expect(paras[0].align, DocAlign.center);
      expect(paras[1].align, DocAlign.end);
      expect(paras[2].align, DocAlign.justify);
      expect(paras[3].rtl, isTrue);
      expect(paras[3].align, DocAlign.start);
      expect(paras[4].rtl, isTrue);
      expect(paras[4].align, DocAlign.start);
      expect(paras[5].indent, 2);
      expect(paras[5].rtl, isFalse);
    });

    test('pomijane grupy', () {
      final doc = _read(
        r'{\rtf1\ansi{\fonttbl{\f0 Arial;}}{\colortbl;\red255\green0\blue0;}'
        r'{\*\generator Gen;}{\header Nagłówek strony\par}{\footerr Stopka\par}'
        r'{\*\themedata 0102}{\*\nieznane cokolwiek {zagnieżdżone}}'
        r'{\*\datastore 01\bin3 }}}abc}'
        r'{\*\latentstyles x}{\*\rsidtbl \rsid1}{\*\xmlnstbl x}'
        r'{\listtable{\list x}}{\listoverridetable x}'
        r'\pard Treść\par}',
      );
      expect(_text(doc), 'Treść');
    });

    test(r'podział strony: \page i \pagebb', () {
      final doc = _body(
        r'\pard Pierwsza\par\page\pard Druga\par\pard\pagebb Trzecia\par',
      );
      expect(doc.blocks.map((b) => b.runtimeType.toString()), [
        'DocParagraph',
        'DocPageBreak',
        'DocParagraph',
        'DocPageBreak',
        'DocParagraph',
      ]);
    });

    test('urwany plik daje przeczytany początek', () {
      final doc = _body(r'\pard Pierwszy\par\pard Drugi {\b pogr');
      expect(_paras(doc).map((p) => p.text), ['Pierwszy', 'Drugi pogr']);
    });
  });

  group('tabele', () {
    test('wiersze, komórki, koniec tabeli przy akapicie bez \\intbl', () {
      final doc = _body(
        r'\pard Przed\par'
        r'\trowd\cellx2000\cellx4000\pard\intbl A1\cell B1\par druga\cell\row'
        r'\trowd\cellx2000\cellx4000\pard\intbl A2\cell B2\cell\row'
        r'\pard Po\par',
      );
      expect(doc.blocks, hasLength(3));
      final table = doc.blocks[1] as DocTable;
      expect(table.columnCount, 2);
      expect(table.rows, hasLength(2));
      String cell(int r, int c) => table.rows[r].cells[c].blocks
          .map(blockTexts)
          .expand((t) => t)
          .join('|');
      expect(cell(0, 0), 'A1');
      expect(cell(0, 1), 'B1|druga');
      expect(cell(1, 1), 'B2');
      expect(_text(doc).split('\n').last, 'Po');
    });

    test(r'scalenia: \clmgf/\clmrg, \clvmgf/\clvmrg, szersza komórka', () {
      final doc = _body(
        r'\trowd\clmgf\cellx2000\clmrg\cellx4000\cellx6000'
        r'\pard\intbl AB\cell\cell C\cell\row'
        r'\trowd\clvmgf\cellx2000\cellx4000\cellx6000'
        r'\pard\intbl V\cell X\cell Y\cell\row'
        r'\trowd\clvmrg\cellx2000\cellx4000\cellx6000'
        r'\pard\intbl ukryte\cell X2\cell Y2\cell\row'
        r'\trowd\cellx4000\cellx6000\pard\intbl Szeroka\cell Z\cell\row'
        r'\pard Po\par',
      );
      final table = doc.blocks.first as DocTable;
      expect(table.columnCount, 3);
      final rows = table.rows;
      expect(rows[0].cells.map((c) => c.colSpan), [2, 1]);
      expect(rows[1].cells.first.rowSpan, 2);
      expect(rows[2].cells, hasLength(2));
      expect(_text(doc), isNot(contains('ukryte')));
      expect(rows[3].cells.map((c) => c.colSpan), [2, 1]);
    });

    test('tabela zagnieżdżona spłaszczona do komórki', () {
      final doc = _body(
        r'\trowd\cellx3000\cellx6000\pard\intbl Zewn\par'
        r'\pard\intbl\itap2 W1\nestcell W2\nestcell'
        r'{\*\nesttableprops\trowd\cellx1000\cellx2000\nestrow}{\nonesttables W1 W2\par}'
        r'\pard\intbl\itap1 \cell Druga\cell\row\pard Po\par',
      );
      final table = doc.blocks.first as DocTable;
      expect(table.rows.single.cells, hasLength(2));
      expect(
        table.rows.single.cells.first.blocks.map(blockTexts).expand((t) => t),
        ['Zewn', 'W1', 'W2'],
      );
      expect(_text(doc).split('W1'), hasLength(2));
    });

    test(
      'tabela jak z Worda: komórki w grupach, definicja wiersza na końcu',
      () {
        final doc = _body(
          r'\trowd\irow0\cellx3000\cellx6000\pard\plain\ql\intbl\itap1 {\b A}{\cell }'
          r'{B}{\cell }\pard\plain\intbl{\trowd\irow0\cellx3000\cellx6000\row }'
          r'\trowd\irow1\cellx6000\pard\plain\intbl {Szeroka\cell }'
          r'\pard\plain\intbl{\trowd\irow1\cellx6000\row }\pard\plain Po\par',
        );
        final table = doc.blocks.first as DocTable;
        expect(table.rows.map((r) => r.cells.length), [2, 1]);
        expect(table.rows[1].cells.single.colSpan, 2);
        expect(blockTexts(table), ['A', 'B', 'Szeroka']);
        expect(_paras(doc).single.text, 'Po');
      },
    );

    test('tabela na końcu dokumentu i bez \\row', () {
      final doc = _body(
        r'\trowd\cellx2000\pard\intbl A\cell\row\pard\intbl B\cell',
      );
      final tables = doc.blocks.whereType<DocTable>().toList();
      expect(tables.single.rows, hasLength(2));
    });

    test(r'wiersz nagłówka (\trhdr)', () {
      final doc = _body(
        r'\trowd\trhdr\cellx2000\pard\intbl H\cell\row'
        r'\trowd\cellx2000\pard\intbl D\cell\row\pard x\par',
      );
      final rows = (doc.blocks.first as DocTable).rows;
      expect(rows.map((r) => r.header), [true, false]);
    });

    test(r'RTL wiersz (\rtlrow) daje tabelę od prawej', () {
      final doc = _body(
        r'\trowd\rtlrow\cellx2000\pard\intbl A\cell\row\pard x\par',
      );
      expect((doc.blocks.first as DocTable).rtl, isTrue);
    });
  });

  group('obrazy', () {
    test(r'PNG szesnastkowo, \shppict zamiast \nonshppict', () {
      final hex = _hex(_png);
      final split = '${hex.substring(0, 20)}\r\n ${hex.substring(20)}';
      final doc = _body(
        '\\pard Przed {\\*\\shppict{\\pict{\\*\\picprop{\\sp{\\sn x}{\\sv 1}}}'
        '\\picw1\\pich1\\pngblip $split}}'
        '{\\nonshppict{\\pict\\wmetafile8 0100090000}} po\\par',
      );
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images, hasLength(1));
      expect(images.single.bytes, _png);
      expect(images.single.width, 1);
      expect(images.single.formatName, 'PNG');
      expect(_text(doc), 'Przed\npo');
      expect(doc.notices, isEmpty);
    });

    test(r'obraz z \binN', () {
      final bytes = Uint8List.fromList([
        ...latin1.encode('{\\rtf1 {\\pict\\pngblip\\bin${_png.length} '),
        ..._png,
        ...latin1.encode(r'}\par}'),
      ]);
      final doc = _readBytes(bytes);
      expect(doc.blocks.whereType<DocImage>().single.bytes, _png);
    });

    test('WMF i EMF: nieobsługiwany format z uwagą', () {
      final doc = _body(
        r'\pard{\pict\wmetafile8\picw10 0100090000037a0000}'
        r'{\pict\emfblip 01000000}\par',
      );
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images.map((i) => i.formatName), ['WMF', 'EMF']);
      expect(
        images.map((i) => i.issue),
        everyElement(DocImageIssue.unsupported),
      );
      expect(doc.notices, contains(DocNotice.unsupportedImages));
    });

    test('obraz w kształcie bez powtórzenia z \\shprslt', () {
      final doc = _body(
        '\\pard{\\shp{\\*\\shpinst{\\sp{\\sn pib}{\\sv {\\pict\\pngblip '
        '${_hex(_png)}}}}}{\\shprslt{\\pict\\wmetafile8 01}}}\\par',
      );
      expect(doc.blocks.whereType<DocImage>().single.formatName, 'PNG');
    });

    test('obraz kształtu jak z LibreOffice (pib i fillBlip) pokazany raz', () {
      final png = _hex(_png);
      final doc = _body(
        '\\pard Obraz: {\\field{\\*\\fldinst SHAPE }{\\fldrslt{\\shp{\\*\\shpinst'
        '\\shpleft0\\shptop-567{\\sp{\\sn shapeType}{\\sv 75}}'
        '{\\sp{\\sn pib}{\\sv {\\pict\\pngblip\\picw1\\pich1 $png}}}'
        '{\\sp{\\sn fillType}{\\sv 3}}{\\sp{\\sn fillBlip}{\\sv {\\pict\\pngblip $png}}}'
        '{\\sp{\\sn wzName}{\\sv Obraz1}}}}}}{\n za obrazem.}\\par',
      );
      expect(doc.blocks.whereType<DocImage>(), hasLength(1));
      expect(_paras(doc).map((p) => p.text), ['Obraz:', 'za obrazem.']);
    });

    test('pole tekstowe w kształcie: dalszy tekst bez odstępu, wcięcie '
        'zwykłego akapitu zostaje', () {
      final doc = _body(
        r'\pard Przed {\shp{\*\shpinst{\sp{\sn shapeType}{\sv 202}}'
        r'{\shptxt \pard W polu\par}}}{ po polu.}\par'
        r'\pard {    wcięty kod}\par',
      );
      expect(_paras(doc).map((p) => p.text), [
        'Przed W polu',
        'po polu.',
        '    wcięty kod',
      ]);
    });
  });

  group('pola, zakładki, przypisy', () {
    test('odnośnik do adresu i do zakładki', () {
      final doc = _body(
        r'\pard{\*\bkmkstart cel}{\*\bkmkend cel}Cel\par'
        r'\pard Zobacz {\field{\*\fldinst {HYPERLINK "https://example.com/a" }}'
        r'{\fldrslt {\ul stronę}}} i '
        r'{\field{\*\fldinst HYPERLINK \\l "cel" }{\fldrslt tam}}.'
        r'{\field{\*\fldinst PAGE }{\fldrslt 7}}\par',
      );
      final runs = _paras(doc)[1].runs;
      final link = runs.firstWhere((r) => r.text == 'stronę');
      expect(link.link, 'https://example.com/a');
      expect(link.style, DocStyle.underline);
      expect(runs.firstWhere((r) => r.text == 'tam').link, '#cel');
      expect(_paras(doc)[1].text, 'Zobacz stronę i tam.7');
      expect(doc.anchors['cel'], 0);
    });

    test('INCLUDEPICTURE: tylko adres, bez pobierania', () {
      final doc = _body(
        r'\pard{\field{\*\fldinst INCLUDEPICTURE "http://example.com/x.png" \\* MERGEFORMATINET }'
        r'{\fldrslt {\pict\pngblip 89504e47}}}\par',
      );
      final image = doc.blocks.whereType<DocImage>().single;
      expect(image.url, 'http://example.com/x.png');
      expect(image.issue, DocImageIssue.external);
      expect(image.bytes, isNull);
      expect(doc.notices, contains(DocNotice.externalImages));
    });

    test('przypis i przypis końcowy', () {
      final doc = _body(
        r'\pard Tekst{\super\chftn}{\footnote\pard\plain{\super\chftn}\tab Treść przypisu.}'
        r' dalej{\super\chftn}{\footnote\ftnalt\pard\plain\chftn Końcowy.}.\par',
      );
      final paras = _paras(doc);
      expect(paras, hasLength(1));
      expect(paras.single.text, 'Tekst1 daleji.');
      final ref = paras.single.runs.firstWhere((r) => r.text == '1');
      expect(ref.style, DocStyle.noteRef | DocStyle.superscript);
      expect(ref.link, '#rtf-note-1');
      final notes = doc.blocks.whereType<DocNote>().toList();
      expect(notes.map((n) => n.label), ['1', 'i']);
      expect(notes.first.anchor, 'rtf-note-1');
      expect(notes.first.blocks.single.text, 'Treść przypisu.');
      expect(notes.last.blocks.single.text, 'Końcowy.');
      expect(doc.anchors['rtf-note-1'], doc.blocks.indexOf(notes.first));
    });

    test('przypis w komórce tabeli nie kończy tabeli', () {
      final doc = _body(
        r'\trowd\cellx2000\cellx4000\pard\intbl A{\footnote\pard\plain Uwaga\par}'
        r' B\cell C\cell\row\pard Po\par',
      );
      final table = doc.blocks.first as DocTable;
      expect(table.rows.single.cells, hasLength(2));
      expect(blockTexts(table), ['A1 B', 'C']);
    });
  });

  group('wrogie pliki', () {
    test('100000 otwartych grup', () {
      final watch = Stopwatch()..start();
      final doc = _read('{\\rtf1 a${'{' * 100000}b${'}' * 100000}c\\par}');
      expect(_text(doc), 'abc');
      final open = _read('{\\rtf1 x${'{\\b ' * 100000}y');
      expect(_text(open), 'xy');
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('losowe bajty i pocięte poprawne pliki nie rzucają', () {
      final random = math.Random(16);
      for (var i = 0; i < 300; i++) {
        final bytes = Uint8List.fromList([
          ...latin1.encode(r'{\rtf1 '),
          for (var j = 0; j < 400; j++) random.nextInt(256),
        ]);
        _readBytes(bytes);
      }
      const tokens = [
        '{', '}', r'\par ', r'\cell ', r'\row ', r'\trowd', r'\cellx1000', //
        r'\intbl ', r'\itap2 ', r'\nestcell ', r'{\pict\pngblip ', '89504e47',
        r'{\footnote ', r'{\field{\*\fldinst HYPERLINK "x"}{\fldrslt ',
        r'{\listtext ', r'\u-10179', r"\'82", r'\f3 ', r'\uc5 ', r'\bin9 ',
        r'{\*\shppict', r'{\*\x ', r'\clvmrg', r'\clmrg', 'tekst ', r'\page ',
        r'{\stylesheet{\s1\outlinelevel0 h;}', r'{\shp{\*\shpinst{\shptxt ',
        r'{\upr{\*\ud ', r'\bkmkstart', r'\-', r'\\', '\r\n',
      ];
      for (var i = 0; i < 500; i++) {
        final s = StringBuffer(r'{\rtf1{\fonttbl{\f3\fcharset128 M;}}');
        for (var j = 0; j < 60; j++) {
          s.write(tokens[random.nextInt(tokens.length)]);
        }
        final doc = _read(s.toString());
        expect(doc.problem, isNull);
      }
    });

    test('każde ucięcie przykładowego pliku', () {
      final sample = latin1.encode(
        '{\\rtf1\\ansi\\ansicpg1250{\\fonttbl{\\f0 A;}}{\\stylesheet{\\s1\\outlinelevel0 h;}}'
        '{\\info{\\title T}}\\pard\\s1 Tytu\\\'b3\\par'
        '{\\listtext 1.\\tab}\\pard\\ls1 Lista\\u322?\\par'
        '\\trowd\\clvmgf\\cellx1000\\cellx2000\\pard\\intbl A\\cell B\\cell\\row'
        '\\trowd\\clvmrg\\cellx1000\\cellx2000\\pard\\intbl \\cell C\\cell\\row'
        '\\pard{\\pict\\pngblip ${_hex(_png)}}'
        '{\\field{\\*\\fldinst HYPERLINK "u"}{\\fldrslt L}}'
        '{\\footnote \\pard P}\\page\\par}',
      );
      for (var n = 0; n <= sample.length; n++) {
        final doc = _readBytes(Uint8List.sublistView(sample, 0, n));
        if (n >= 5) expect(doc.problem, isNull);
      }
    });

    test(r'ogromne \binN, \cellx, \uN i liczby', () {
      final doc = _read(r'{\rtf1 a\bin999999999999 bcd}');
      expect(_text(doc), 'a');
      final cells = StringBuffer(r'{\rtf1\trowd');
      for (var i = 0; i < 20000; i++) {
        cells.write('\\cellx${i * 10}');
      }
      for (var i = 0; i < 2000; i++) {
        cells.write(r'\pard\intbl x\cell');
      }
      cells.write(r'\row\pard Po\par}');
      final table = _read(cells.toString());
      expect(
        table.blocks.whereType<DocTable>().single.columnCount,
        lessThanOrEqualTo(64),
      );
      final numbers = _read(
        r'{\rtf1\li99999999999999999999\u99999999999999999999 x\fs-99999999999 y\par}',
      );
      expect(_text(numbers), contains('y'));
    });

    test('2000 stron tekstu czyta się szybko', () {
      final body = StringBuffer(
        r'{\rtf1\ansi\ansicpg1250\deff0{\fonttbl{\f0 Times;}}',
      );
      const line =
          r'\pard\plain\ql\li0\ri0\sa120 Lorem ipsum dolor sit amet, {\b consectetur} '
          r"adipiscing elit, \'b9\'e6\'ea sed do eiusmod tempor incididunt ut labore "
          r'et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation'
          r' ullamco laboris nisi ut aliquip ex ea commodo consequat.\par'
          '\r\n';
      while (body.length < 6 << 20) {
        body.write(line);
      }
      body.write('}');
      final bytes = Uint8List.fromList(latin1.encode(body.toString()));
      final watch = Stopwatch()..start();
      final doc = _readBytes(bytes);
      watch.stop();
      expect(_paras(doc).length, greaterThan(20000));
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}
