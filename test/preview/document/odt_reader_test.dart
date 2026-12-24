// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutter_test/flutter_test.dart';

import 'document_fixtures.dart';

DocDocument _read(Uint8List bytes) => readDocument(bytes, DocFileKind.odt);

const _named =
    '<style:style style:name="Standard" style:family="paragraph"/>'
    '<style:style style:name="Mocny" style:family="paragraph" style:parent-style-name="Standard">'
    '<style:text-properties fo:font-weight="bold"/></style:style>'
    '<style:style style:name="Naglowek" style:family="paragraph" style:default-outline-level="2"/>'
    '<style:style style:name="Wazne" style:family="text"><style:text-properties fo:font-style="italic"/></style:style>'
    '<text:outline-style style:name="Outline">'
    '<text:outline-level-style text:level="1" style:num-format="1" style:num-suffix="."/>'
    '<text:outline-level-style text:level="2" style:num-format="1" text:display-levels="2"/>'
    '</text:outline-style>'
    '<text:list-style style:name="Numery">'
    '<text:list-level-style-number text:level="1" style:num-format="1" style:num-suffix="."/>'
    '<text:list-level-style-number text:level="2" style:num-format="a" style:num-suffix=")"/>'
    '<text:list-level-style-number text:level="3" style:num-format="1" text:display-levels="3" style:num-suffix="."/>'
    '</text:list-style>'
    '<text:list-style style:name="Kropki">'
    '<text:list-level-style-bullet text:level="1" text:bullet-char="•"/>'
    '<text:list-level-style-bullet text:level="2" text:bullet-char="◦"/>'
    '</text:list-style>';

const _auto =
    '<style:style style:name="P1" style:family="paragraph" style:parent-style-name="Mocny">'
    '<style:paragraph-properties fo:text-align="center"/><style:text-properties fo:font-style="italic"/></style:style>'
    '<style:style style:name="P2" style:family="paragraph"><style:paragraph-properties style:writing-mode="rl-tb"/></style:style>'
    '<style:style style:name="P3" style:family="paragraph"><style:paragraph-properties fo:break-before="page" fo:margin-left="1.27cm"/></style:style>'
    '<style:style style:name="T1" style:family="text"><style:text-properties style:text-underline-style="solid"/></style:style>'
    '<style:style style:name="T2" style:family="text"><style:text-properties style:text-position="super 58%"/></style:style>'
    '<style:style style:name="T3" style:family="text"><style:text-properties style:text-line-through-style="solid" fo:font-weight="normal"/></style:style>';

void main() {
  test('style automatyczne i nazwane z dziedziczeniem, kierunek, wcięcie', () {
    final d = _read(
      odtOf(
        styles: _named,
        autoStyles: _auto,
        '<text:p text:style-name="P1">Środek <text:span text:style-name="T1">podkreślony</text:span>'
        '<text:span text:style-name="T3">zwykły</text:span></text:p>'
        '<text:p text:style-name="Standard">a<text:span text:style-name="Wazne">b<text:span text:style-name="T2">2</text:span></text:span></text:p>'
        '<text:p text:style-name="P2">שלום</text:p>'
        '<text:p text:style-name="P3">Nowa strona</text:p>',
      ),
    );
    final first = d.blocks[0] as DocParagraph;
    expect(first.align, DocAlign.center);
    expect(first.runs.map((r) => (r.text, r.style)), [
      ('Środek ', DocStyle.bold | DocStyle.italic),
      ('podkreślony', DocStyle.bold | DocStyle.italic | DocStyle.underline),
      ('zwykły', DocStyle.italic | DocStyle.strike),
    ]);
    final second = d.blocks[1] as DocParagraph;
    expect(second.runs.map((r) => (r.text, r.style)), [
      ('a', 0),
      ('b', DocStyle.italic),
      ('2', DocStyle.italic | DocStyle.superscript),
    ]);
    expect((d.blocks[2] as DocParagraph).rtl, isTrue);
    expect(d.blocks[3], isA<DocPageBreak>());
    expect((d.blocks[4] as DocParagraph).indent, 1);
  });

  test('nagłówki z numeracją konspektu', () {
    final d = _read(
      odtOf(
        styles: _named,
        '<text:h text:outline-level="1">Wstęp</text:h>'
        '<text:h text:outline-level="2">Cel</text:h>'
        '<text:h text:style-name="Naglowek">Zakres</text:h>'
        '<text:h text:outline-level="1">Wyniki</text:h>',
      ),
    );
    expect(allParagraphs(d).map((p) => (p.text, p.heading)), [
      ('1. Wstęp', 1),
      ('1.1 Cel', 2),
      ('1.2 Zakres', 2),
      ('2. Wyniki', 1),
    ]);
  });

  test('listy zagnieżdżone, kontynuacja, początek, wypunktowanie', () {
    final d = _read(
      odtOf(
        styles: _named,
        '<text:list text:style-name="Numery" xml:id="l1">'
        '<text:list-item><text:p>jeden</text:p></text:list-item>'
        '<text:list-item><text:p>dwa</text:p>'
        '<text:list><text:list-item><text:p>dwa a</text:p>'
        '<text:list><text:list-item><text:p>głęboko</text:p></text:list-item></text:list>'
        '</text:list-item><text:list-item><text:p>dwa b</text:p></text:list-item></text:list>'
        '</text:list-item></text:list>'
        '<text:p>przerwa</text:p>'
        '<text:list text:style-name="Numery" text:continue-numbering="true">'
        '<text:list-item><text:p>trzy</text:p></text:list-item></text:list>'
        '<text:list text:style-name="Numery">'
        '<text:list-item text:start-value="7"><text:p>siedem</text:p></text:list-item>'
        '<text:list-header><text:p>bez numeru</text:p></text:list-header></text:list>'
        '<text:list text:style-name="Kropki"><text:list-item><text:p>kropka</text:p>'
        '<text:list><text:list-item><text:p>kółko</text:p></text:list-item></text:list>'
        '</text:list-item></text:list>',
      ),
    );
    expect(allParagraphs(d).map((p) => (p.text, p.listLabel, p.listLevel)), [
      ('jeden', '1.', 0),
      ('dwa', '2.', 0),
      ('dwa a', 'a)', 1),
      // Poziomy nadrzędne w swoich formatach, jak w LibreOffice.
      ('głęboko', '2.a.1.', 2),
      ('dwa b', 'b)', 1),
      ('przerwa', null, -1),
      ('trzy', '3.', 0),
      ('siedem', '7.', 0),
      ('bez numeru', '', 0),
      ('kropka', '•', 0),
      ('kółko', '◦', 1),
    ]);
  });

  test('tabela: powtórzenia, scalenia, komórki zakryte, nagłówek', () {
    final d = _read(
      odtOf(
        '<table:table table:name="T1"><table:table-column table:number-columns-repeated="3"/>'
        '<table:table-header-rows><table:table-row>'
        '<table:table-cell table:number-columns-spanned="2"><text:p>Nagłówek</text:p></table:table-cell>'
        '<table:covered-table-cell/><table:table-cell><text:p>C</text:p></table:table-cell>'
        '</table:table-row></table:table-header-rows>'
        '<table:table-row table:number-rows-repeated="2">'
        '<table:table-cell table:number-columns-repeated="3"><text:p>x</text:p></table:table-cell>'
        '</table:table-row>'
        '<table:table-row><table:table-cell table:number-rows-spanned="2"><text:p>pion</text:p></table:table-cell>'
        '<table:table-cell table:number-columns-repeated="2"/></table:table-row>'
        '<table:table-row table:number-rows-repeated="100000"><table:table-cell table:number-columns-repeated="3"/></table:table-row>'
        '</table:table><text:p>po</text:p>',
      ),
    );
    final table = d.blocks[0] as DocTable;
    expect(table.columnCount, 3);
    expect(table.rows.first.header, isTrue);
    expect(table.rows.first.cells.map((c) => c.colSpan), [2, 1]);
    // Pusty wiersz powtórzony 100 000 razy jest jeden.
    expect(table.rows.length, 5);
    expect(table.rows[1].cells.length, 3);
    expect(table.rows[2].cells.length, 3);
    expect(table.rows[3].cells.first.rowSpan, 2);
    expect(allParagraphs(d).where((p) => p.text == 'x').length, 6);
    expect((d.blocks[1] as DocParagraph).text, 'po');
  });

  test('ramki z obrazami, pole tekstowe, obraz z sieci', () {
    final png = pngHeader(10, 30);
    final d = _read(
      odtOf(
        media: {'Pictures/a.png': png},
        '<text:p>Przed<draw:frame draw:name="Obraz1"><draw:image xlink:href="Pictures/a.svg"/>'
        '<draw:image xlink:href="Pictures/a.png"/><svg:title>Tytuł</svg:title><svg:desc>Opis obrazu</svg:desc></draw:frame>po</text:p>'
        '<text:p><draw:frame><draw:text-box><text:p>W ramce</text:p></draw:text-box></draw:frame>dalej</text:p>'
        '<text:p><draw:frame><draw:image xlink:href="https://example.com/x.png"/></draw:frame></text:p>',
      ),
    );
    expect(d.blocks.map((b) => b.runtimeType.toString()), [
      'DocParagraph',
      'DocImage',
      'DocParagraph',
      'DocParagraph',
      'DocParagraph',
      'DocImage',
    ]);
    final image = d.blocks[1] as DocImage;
    expect(image.alt, 'TytułOpis obrazu');
    expect((image.width, image.height), (10, 30));
    expect(paragraphTexts(d), ['Przed', 'po', 'W ramce', 'dalej']);
    final net = d.blocks[5] as DocImage;
    expect(net.issue, DocImageIssue.external);
    expect(d.notices, contains(DocNotice.externalImages));
  });

  test('przypis w środku akapitu, zmiany śledzone, odstępy, linki', () {
    final d = _read(
      odtOf(
        '<text:tracked-changes><text:changed-region text:id="c1"><text:deletion>'
        '<office:change-info/><text:p>usunięte</text:p></text:deletion></text:changed-region>'
        '<text:changed-region text:id="c2"><text:insertion><office:change-info/></text:insertion></text:changed-region>'
        '</text:tracked-changes>'
        '<text:p>Tekst<text:note text:id="ftn1" text:note-class="footnote"><text:note-citation>1</text:note-citation>'
        '<text:note-body><text:p>Treść przypisu</text:p></text:note-body></text:note> ciąg dalszy.</text:p>'
        '<text:p>  Dwa   odstępy<text:s text:c="2"/>i<text:tab/>tab<text:line-break/>nowy <text:change text:change-id="c1"/>'
        '<text:change-start text:change-id="c2"/>wstawione<text:change-end text:change-id="c2"/></text:p>'
        '<text:p><text:bookmark text:name="znak"/><text:a xlink:href="https://example.com">www</text:a> '
        '<text:a xlink:href="#Wstęp|outline">do wstępu</text:a> <text:a xlink:href="javascript:alert(1)">skrypt</text:a></text:p>',
      ),
    );
    final note = d.blocks.whereType<DocNote>().single;
    expect(note.label, '1');
    expect(note.blocks.single.text, 'Treść przypisu');
    final first = d.blocks[0] as DocParagraph;
    expect(first.text, 'Tekst1 ciąg dalszy.');
    expect(first.runs[1].link, '#${note.anchor}');
    expect(
      (d.blocks[1] as DocParagraph).text,
      'Dwa odstępy  i\ttab\nnowy wstawione',
    );
    expect(d.notices, contains(DocNotice.trackedDeletions));
    expect(
      allParagraphs(d).map((p) => p.text).join(),
      isNot(contains('usunięte')),
    );
    final links = d.blocks[2] as DocParagraph;
    expect(links.runs.map((r) => (r.text, r.link)), [
      ('www', 'https://example.com'),
      (' ', null),
      ('do wstępu', '#Wstęp'),
      (' skrypt', null),
    ]);
    expect(d.anchors['znak'], 2);
  });

  test('przypis i pole tekstowe w pogrubionym fragmencie i w linku nie '
      'dziedziczą jego wyróżnienia ani linku (jak z LibreOffice)', () {
    final d = _read(
      odtOf(
        styles: _named,
        autoStyles: '<style:style style:name="T9" style:family="text"><style:text-properties fo:font-weight="bold"/></style:style>',
        '<text:p>Zwykłe <text:span text:style-name="T9">mocne'
        '<text:note text:id="ftn1" text:note-class="footnote"><text:note-citation>1</text:note-citation>'
        '<text:note-body><text:p>Przypis zwykły <text:span text:style-name="Wazne">pochyły</text:span></text:p>'
        '</text:note-body></text:note> dalej mocne'
        '<draw:frame draw:name="Pole"><draw:text-box><text:p>W polu</text:p></draw:text-box></draw:frame>'
        '</text:span> i zwykłe.</text:p>'
        '<text:p><text:a xlink:href="https://example.org/">link'
        '<text:note text:id="ftn2" text:note-class="footnote"><text:note-citation>2</text:note-citation>'
        '<text:note-body><text:p>Przypis bez linku</text:p></text:note-body></text:note></text:a> po linku</text:p>',
      ),
    );
    final first = d.blocks[0] as DocParagraph;
    expect(first.runs.map((r) => (r.text, r.style & ~DocStyle.superscript)), [
      ('Zwykłe ', 0),
      ('mocne', DocStyle.bold),
      ('1', DocStyle.noteRef),
      (' dalej mocne', DocStyle.bold),
    ]);
    final box = d.blocks[1] as DocParagraph;
    expect(box.runs.map((r) => (r.text, r.style)), [('W polu', 0)]);
    final after = d.blocks[2] as DocParagraph;
    expect(after.runs.map((r) => (r.text, r.style)), [('i zwykłe.', 0)]);
    final notes = d.blocks.whereType<DocNote>().toList();
    expect(notes[0].blocks.single.runs.map((r) => (r.text, r.style)), [
      ('Przypis zwykły ', 0),
      ('pochyły', DocStyle.italic),
    ]);
    expect(notes[1].blocks.single.runs.map((r) => (r.text, r.link)), [
      ('Przypis bez linku', null),
    ]);
    final link = d.blocks[3] as DocParagraph;
    expect(link.runs.first.link, 'https://example.org/');
    expect(link.runs.last.text, ' po linku');
    expect(link.runs.last.link, isNull);
  });

  test('wcięcie spacjami na początku akapitu (wiersze kodu) zostaje', () {
    final d = _read(
      odtOf(
        '<text:p>def f(x):</text:p><text:p><text:s text:c="4"/>return x</text:p>'
        '<text:p> \n  zwykły</text:p>',
      ),
    );
    expect(paragraphTexts(d), ['def f(x):', '    return x', 'zwykły']);
  });

  test('200 tys. zagnieżdżonych linków: bez zawieszenia', () {
    final open = '<text:a xlink:href="ftp://x">a' * 200000;
    final close = '</text:a>' * 200000;
    final watch = Stopwatch()..start();
    final d = _read(odtOf('<text:p>$open$close</text:p><text:p>po</text:p>'));
    watch.stop();
    final texts = paragraphTexts(d);
    expect(texts.last, 'po');
    expect(texts.take(texts.length - 1).join(), 'a' * 200000);
    // Przed poprawką bieżący link szukany przez wszystkie poziomy przy każdym tekście.
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('plik z hasłem, nie zip, tytuł', () {
    expect(
      _read(odtOf('<text:p>x</text:p>', encrypted: true)).problem,
      DocProblem.encrypted,
    );
    expect(
      _read(Uint8List.fromList('<office:text/>'.codeUnits)).problem,
      DocProblem.corrupted,
    );
    expect(_read(odtOf('<text:p>x</text:p>', title: 'Umowa')).title, 'Umowa');
  });

  test('lista bez stylu: wypunktowanie', () {
    final d = _read(
      odtOf(
        '<text:list><text:list-item><text:p>pierwszy</text:p></text:list-item>'
        '<text:list-item><text:p>drugi</text:p></text:list-item></text:list>',
      ),
    );
    expect(allParagraphs(d).map((p) => p.listLabel), ['•', '•']);
  });

  test('lista na 1000 poziomów bez rekurencji', () {
    final open = StringBuffer();
    final close = StringBuffer();
    for (var i = 0; i < 1000; i++) {
      open.write('<text:list text:style-name="Numery"><text:list-item>');
      close.write('</text:list-item></text:list>');
    }
    final d = _read(
      odtOf(
        styles: _named,
        '$open<text:p>na dnie</text:p>$close<text:p>po liście</text:p>',
      ),
    );
    final bottom = allParagraphs(d).first;
    expect(bottom.text, 'na dnie');
    expect(bottom.listLevel, 16);
    expect(allParagraphs(d).last.text, 'po liście');
  });

  test('duży content.xml: style automatyczne czytane kawałkami', () {
    final body = StringBuffer();
    for (var i = 0; i < 70000; i++) {
      body.write('<text:p text:style-name="P1">Akapit numer $i</text:p>');
    }
    final d = _read(odtOf(body.toString(), styles: _named, autoStyles: _auto));
    expect(d.blocks.length, 70000);
    final last = d.blocks.last as DocParagraph;
    expect(last.align, DocAlign.center);
    expect(last.runs.single.style, DocStyle.bold | DocStyle.italic);
  });

  test(
    'content.xml ponad limit odczytu w całości (4 MB): czytany kawałkami',
    () {
      final body = StringBuffer();
      for (var i = 0; i < 100000; i++) {
        body.write('<text:p text:style-name="P1">Akapit numer $i</text:p>');
      }
      expect(body.length, greaterThan(5 << 20));
      final d = _read(
        odtOf(body.toString(), styles: _named, autoStyles: _auto),
      );
      expect(d.problem, isNull);
      expect(d.blocks.length, 100000);
      final last = d.blocks.last as DocParagraph;
      expect(last.runs.single.text, 'Akapit numer 99999');
      expect(last.runs.single.style, DocStyle.bold | DocStyle.italic);
    },
  );
}
