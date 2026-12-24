// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutter_test/flutter_test.dart';

import 'document_fixtures.dart';

DocDocument _read(Uint8List bytes) => readDocument(bytes, DocFileKind.docx);

const _styles =
    '<w:docDefaults><w:rPrDefault><w:rPr/></w:rPrDefault></w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normalny"><w:name w:val="Normal"/></w:style>'
    // Nagłówek nazwany po polsku: poziom z outlineLvl, nie z nazwy.
    '<w:style w:type="paragraph" w:styleId="Nagwek1"><w:name w:val="Nagłówek 1"/><w:basedOn w:val="Normalny"/>'
    '<w:pPr><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/></w:rPr></w:style>'
    // Styl pochodny dziedziczy poziom ze stylu bazowego.
    '<w:style w:type="paragraph" w:styleId="MojTytul"><w:name w:val="Mój tytuł"/><w:basedOn w:val="Nagwek1"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Nag3"><w:name w:val="Überschrift 3"/><w:pPr><w:outlineLvl w:val="2"/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="H2"><w:name w:val="heading 2"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Cytat"><w:name w:val="Quote"/><w:pPr><w:ind w:left="1440"/></w:pPr><w:rPr><w:i/></w:rPr></w:style>'
    '<w:style w:type="character" w:styleId="Mocny"><w:name w:val="Strong"/><w:rPr><w:b/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Lista"><w:name w:val="List Paragraph"/><w:pPr><w:numPr><w:numId w:val="2"/></w:numPr></w:pPr></w:style>';

void main() {
  tearDown(() {
    DocZip.unzippedLimit = maxDocUnzippedBytes;
    DocZip.tokenLimit = maxDocXmlTokenBytes;
  });

  test('nagłówki z outlineLvl i stylu bazowego, nie z nazwy', () {
    final d = _read(
      docxOf(
        styles: _styles,
        wp('Rozdział', pPr: '<w:pStyle w:val="Nagwek1"/>') +
            wp('Pochodny', pPr: '<w:pStyle w:val="MojTytul"/>') +
            wp('Abschnitt', pPr: '<w:pStyle w:val="Nag3"/>') +
            wp('Zapasowy', pPr: '<w:pStyle w:val="H2"/>') +
            wp('Bezpośredni', pPr: '<w:outlineLvl w:val="4"/>') +
            wp('Zwykły'),
      ),
    );
    final heads = [for (final p in allParagraphs(d)) (p.text, p.heading)];
    expect(heads, [
      ('Rozdział', 1),
      ('Pochodny', 1),
      ('Abschnitt', 3),
      ('Zapasowy', 2),
      ('Bezpośredni', 5),
      ('Zwykły', 0),
    ]);
    expect(d.outline.map((e) => (e.title, e.level)), [
      ('Rozdział', 0),
      ('Pochodny', 0),
      ('Abschnitt', 2),
      ('Zapasowy', 1),
      ('Bezpośredni', 4),
    ]);
  });

  test('wyróżnienie ze stylu akapitu nie przechodzi na następny akapit', () {
    const styles =
        '<w:style w:type="paragraph" w:default="1" w:styleId="N"><w:name w:val="Normal"/></w:style>'
        '<w:style w:type="paragraph" w:styleId="Glowka"><w:name w:val="Table Heading"/><w:basedOn w:val="N"/>'
        '<w:rPr><w:b/><w:i/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Tresc"><w:name w:val="Table Contents"/><w:basedOn w:val="N"/></w:style>';
    final d = _read(
      docxOf(
        styles: styles,
        wp('główka', pPr: '<w:pStyle w:val="Glowka"/>') +
            wp('treść', pPr: '<w:pStyle w:val="Tresc"/>') +
            wp('główka', pPr: '<w:pStyle w:val="Glowka"/>') +
            wp('bez własności'),
      ),
    );
    expect(
      [for (final p in allParagraphs(d)) (p.text, p.runs.single.style)],
      [
        ('główka', DocStyle.bold | DocStyle.italic),
        ('treść', 0),
        ('główka', DocStyle.bold | DocStyle.italic),
        ('bez własności', 0),
      ],
    );
  });

  test('style znaków z dziedziczeniem i bezpośrednie', () {
    final d = _read(
      docxOf(
        styles: _styles,
        '<w:p><w:r><w:rPr><w:rStyle w:val="Mocny"/></w:rPr><w:t>mocny</w:t></w:r>'
        '<w:r><w:rPr><w:rStyle w:val="Mocny"/><w:b w:val="0"/></w:rPr><w:t>zwykły</w:t></w:r>'
        '<w:r><w:rPr><w:i/><w:u w:val="single"/></w:rPr><w:t>kursywa</w:t></w:r>'
        '<w:r><w:rPr><w:strike/></w:rPr><w:t>skreślony</w:t></w:r>'
        '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:t>2</w:t></w:r>'
        '<w:r><w:rPr><w:vertAlign w:val="subscript"/></w:rPr><w:t>x</w:t></w:r>'
        '<w:r><w:rPr><w:rFonts w:ascii="Consolas"/></w:rPr><w:t>kod</w:t></w:r>'
        '<w:r><w:rPr><w:vanish/></w:rPr><w:t>ukryty</w:t></w:r>'
        '</w:p>'
        '${wp('cytat', pPr: '<w:pStyle w:val="Cytat"/>')}',
      ),
    );
    final runs = (d.blocks[0] as DocParagraph).runs;
    expect(runs.map((r) => (r.text, r.style)), [
      ('mocny', DocStyle.bold),
      ('zwykły', 0),
      ('kursywa', DocStyle.italic | DocStyle.underline),
      ('skreślony', DocStyle.strike),
      ('2', DocStyle.superscript),
      ('x', DocStyle.subscript),
      ('kod', DocStyle.code),
    ]);
    final quote = d.blocks[1] as DocParagraph;
    expect(quote.indent, 2);
    expect(quote.runs.single.style, DocStyle.italic);
  });

  test('numeracja: poziomy, formaty, wznowienie, wypunktowanie, numId 0', () {
    const numbering =
        '<w:abstractNum w:abstractNumId="0">'
        '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>'
        '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%1.%2)"/></w:lvl>'
        '<w:lvl w:ilvl="2"><w:start w:val="1"/><w:numFmt w:val="upperRoman"/><w:lvlText w:val="%3"/></w:lvl>'
        '</w:abstractNum>'
        '<w:abstractNum w:abstractNumId="1">'
        '<w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/><w:lvlText w:val=""/></w:lvl>'
        '</w:abstractNum>'
        '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
        '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>'
        '<w:num w:numId="3"><w:abstractNumId w:val="0"/>'
        '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>';
    String item(int num, int level, String text) => wp(
      text,
      pPr: '<w:numPr><w:ilvl w:val="$level"/><w:numId w:val="$num"/></w:numPr>',
    );
    final d = _read(
      docxOf(
        styles: _styles,
        numbering: numbering,
        item(1, 0, 'jeden') +
            item(1, 0, 'dwa') +
            item(1, 1, 'dwa a') +
            item(1, 1, 'dwa b') +
            item(1, 2, 'głęboki') +
            item(1, 0, 'trzy') +
            item(1, 1, 'trzy a') +
            wp('kropka', pPr: '<w:pStyle w:val="Lista"/>') +
            item(3, 0, 'od nowa') +
            item(0, 0, 'bez numeru') +
            item(1, 1000, 'poziom 1000'),
      ),
    );
    final items = [
      for (final p in allParagraphs(d)) (p.text, p.listLabel, p.listLevel),
    ];
    expect(items, [
      ('jeden', '1.', 0),
      ('dwa', '2.', 0),
      ('dwa a', '2.a)', 1),
      ('dwa b', '2.b)', 1),
      ('głęboki', 'I', 2),
      ('trzy', '3.', 0),
      ('trzy a', '3.a)', 1),
      ('kropka', '•', 0),
      ('od nowa', '1.', 0),
      ('bez numeru', null, -1),
      ('poziom 1000', '', 8),
    ]);
  });

  test('lista zaczynająca się od zera: 0, 1, 2', () {
    const numbering =
        '<w:abstractNum w:abstractNumId="0">'
        '<w:lvl w:ilvl="0"><w:start w:val="0"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>'
        '<w:lvl w:ilvl="1"><w:start w:val="0"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1.%2"/></w:lvl>'
        '</w:abstractNum>'
        '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>';
    String item(int level, String text) => wp(
      text,
      pPr: '<w:numPr><w:ilvl w:val="$level"/><w:numId w:val="1"/></w:numPr>',
    );
    final d = _read(
      docxOf(
        numbering: numbering,
        item(0, 'zero') +
            item(0, 'jeden') +
            item(1, 'jeden zero') +
            item(1, 'jeden jeden') +
            item(0, 'dwa'),
      ),
    );
    expect(allParagraphs(d).map((p) => p.listLabel), [
      '0.',
      '1.',
      '1.0',
      '1.1',
      '2.',
    ]);
  });

  test('tabela: scalenie w poziomie i w pionie, nagłówek, gridBefore', () {
    String tc(String text, {String pr = ''}) =>
        '<w:tc>${pr.isEmpty ? '' : '<w:tcPr>$pr</w:tcPr>'}${wp(text)}</w:tc>';
    final d = _read(
      docxOf(
        '<w:tbl><w:tblPr><w:bidiVisual/></w:tblPr><w:tblGrid/>'
        '<w:tr><w:trPr><w:tblHeader/></w:trPr>'
        '${tc('A', pr: '<w:vMerge w:val="restart"/>')}'
        '${tc('B', pr: '<w:gridSpan w:val="2"/>')}</w:tr>'
        '<w:tr><w:tc><w:tcPr><w:vMerge/></w:tcPr><w:p/></w:tc>${tc('C')}${tc('D')}</w:tr>'
        '<w:tr><w:trPr><w:gridBefore w:val="1"/></w:trPr>${tc('E')}${tc('F')}</w:tr>'
        '</w:tbl>${wp('po tabeli')}',
      ),
    );
    final table = d.blocks[0] as DocTable;
    expect(table.rtl, isTrue);
    expect(table.columnCount, 3);
    expect(table.rows[0].header, isTrue);
    expect(table.rows[0].cells.map((c) => (c.colSpan, c.rowSpan)), [
      (1, 2),
      (2, 1),
    ]);
    expect(
      table.rows[1].cells.map((c) => (c.blocks.single as DocParagraph).text),
      ['C', 'D'],
    );
    expect(table.rows[2].cells.length, 3);
    expect(table.rows[2].cells.first.blocks, isEmpty);
    expect((d.blocks[1] as DocParagraph).text, 'po tabeli');
  });

  test('obrazy: drawing z opisem, pict, obraz z sieci nie jest pobierany', () {
    final png = pngHeader(40, 20);
    final d = _read(
      docxOf(
        rels: {'rIdImg': 'media/image1.png', 'rIdOld': 'media/image1.png'},
        externalRels: {'rIdNet': 'https://example.com/a.png'},
        media: {'media/image1.png': png},
        '<w:p><w:r><w:t>przed </w:t></w:r><w:r><w:drawing><wp:inline>'
        '<wp:docPr id="1" name="Obraz 1" descr="Wykres sprzedaży"/>'
        '<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:embed="rIdImg"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r><w:r><w:t> po</w:t></w:r></w:p>'
        '<w:p><w:r><w:pict><v:shape><v:imagedata r:id="rIdOld" o:title="stary"/></v:shape></w:pict></w:r></w:p>'
        '<w:p><w:r><w:drawing><wp:inline><wp:docPr id="2" name="x"/>'
        '<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:link="rIdNet"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r></w:p>',
      ),
    );
    final kinds = d.blocks.map((b) => b.runtimeType.toString()).toList();
    expect(kinds, [
      'DocParagraph',
      'DocImage',
      'DocParagraph',
      'DocImage',
      'DocImage',
    ]);
    final first = d.blocks[1] as DocImage;
    expect(first.alt, 'Wykres sprzedaży');
    expect((first.width, first.height), (40, 20));
    expect(first.bytes, isNotNull);
    // Ten sam obraz drugi raz: archiwum oddaje część raz, kopia z pamięci.
    expect((d.blocks[3] as DocImage).bytes, same(first.bytes));
    final net = d.blocks[4] as DocImage;
    expect(net.issue, DocImageIssue.external);
    expect(net.url, 'https://example.com/a.png');
    expect(net.bytes, isNull);
    expect(d.notices, contains(DocNotice.externalImages));
  });

  test('linki, zakładki, pola HYPERLINK i INCLUDEPICTURE', () {
    final d = _read(
      docxOf(
        externalRels: {'rIdL': 'https://example.com/x?a=1&b=2'},
        '<w:p><w:bookmarkStart w:id="0" w:name="cel"/><w:r><w:t>Cel</w:t></w:r><w:bookmarkEnd w:id="0"/></w:p>'
        '<w:p><w:hyperlink r:id="rIdL"><w:r><w:t>zewnętrzny</w:t></w:r></w:hyperlink>'
        '<w:r><w:t> i </w:t></w:r>'
        '<w:hyperlink w:anchor="cel"><w:r><w:t>wewnętrzny</w:t></w:r></w:hyperlink></w:p>'
        '<w:p><w:fldSimple w:instr=" HYPERLINK &quot;https://a.example/&quot; "><w:r><w:t>proste</w:t></w:r></w:fldSimple></w:p>'
        '<w:p><w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> HYPERLINK \\l "cel" </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>złożone</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>'
        '<w:p><w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText> INCLUDEPICTURE "http://tracker.example/p.gif" \\d </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>wynik</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>',
      ),
    );
    final links = d.blocks[1] as DocParagraph;
    expect(links.runs.map((r) => (r.text, r.link)), [
      ('zewnętrzny', 'https://example.com/x?a=1&b=2'),
      (' i ', null),
      ('wewnętrzny', '#cel'),
    ]);
    expect(d.anchors['cel'], 0);
    expect(
      (d.blocks[2] as DocParagraph).runs.single.link,
      'https://a.example/',
    );
    expect((d.blocks[3] as DocParagraph).runs.single.link, '#cel');
    final picture = d.blocks[4] as DocImage;
    expect(picture.url, 'http://tracker.example/p.gif');
    expect(picture.issue, DocImageIssue.external);
    // Kod pola i wynik obrazu z sieci nie trafiają do tekstu.
    expect(
      allParagraphs(d).map((p) => p.text).join(),
      isNot(contains('wynik')),
    );
    expect(
      allParagraphs(d).map((p) => p.text).join(),
      isNot(contains('HYPERLINK')),
    );
  });

  test('przypisy i przypisy końcowe na końcu z linkami', () {
    final d = _read(
      docxOf(
        footnotes:
            '<w:footnote w:id="1"><w:p><w:r><w:footnoteRef/></w:r><w:r><w:t xml:space="preserve"> Treść przypisu.</w:t></w:r></w:p></w:footnote>'
            '<w:footnote w:id="2"><w:p><w:r><w:t>Drugi.</w:t></w:r></w:p></w:footnote>',
        endnotes: '<w:endnote w:id="5"><w:p><w:r><w:t>Końcowy.</w:t></w:r></w:p></w:endnote>',
        '<w:p><w:r><w:t>Tekst</w:t></w:r><w:r><w:footnoteReference w:id="2"/></w:r>'
        '<w:r><w:t> dalej</w:t></w:r><w:r><w:footnoteReference w:id="1"/></w:r>'
        '<w:r><w:endnoteReference w:id="5"/></w:r></w:p>',
      ),
    );
    final p = d.blocks[0] as DocParagraph;
    expect(p.text, 'Tekst1 dalej2i');
    final ref = p.runs[1];
    expect(ref.has(DocStyle.noteRef), isTrue);
    expect(ref.link, '#docx-footnote-2');
    final notes = d.blocks.whereType<DocNote>().toList();
    expect(notes.map((n) => (n.label, n.blocks.map((b) => b.text).join())), [
      ('1', 'Drugi.'),
      ('2', 'Treść przypisu.'),
      ('i', 'Końcowy.'),
    ]);
    expect(d.anchors['docx-footnote-2'], d.blocks.indexOf(notes.first));
  });

  test('pole tekstowe raz mimo AlternateContent; zmiany śledzone; wzór', () {
    final d = _read(
      docxOf(
        '<w:p><w:r><w:t>Przed polem </w:t></w:r><w:r><mc:AlternateContent>'
        '<mc:Choice Requires="wps"><w:drawing><wp:anchor><wp:docPr id="3" name="Pole"/><a:graphic><a:graphicData><wps:wsp><wps:txbx><w:txbxContent>'
        '${wp('W polu')}</w:txbxContent></wps:txbx></wps:wsp></a:graphicData></a:graphic></wp:anchor></w:drawing></mc:Choice>'
        '<mc:Fallback><w:pict><v:shape><v:textbox><w:txbxContent>${wp('W polu')}</w:txbxContent></v:textbox></v:shape></w:pict></mc:Fallback>'
        '</mc:AlternateContent></w:r><w:r><w:t>po polu</w:t></w:r></w:p>'
        '<w:p><w:r><w:t xml:space="preserve">Było </w:t></w:r>'
        '<w:del w:id="1" w:author="A"><w:r><w:delText>stare</w:delText></w:r></w:del>'
        '<w:ins w:id="2" w:author="A"><w:r><w:t>nowe</w:t></w:r></w:ins></w:p>'
        '<w:p><w:r><w:t xml:space="preserve">Wzór: </w:t></w:r><m:oMath><m:r><m:t>E=m</m:t></m:r><m:sSup><m:e><m:r><m:t>c</m:t></m:r></m:e><m:sup><m:r><m:t>2</m:t></m:r></m:sup></m:sSup></m:oMath></w:p>',
      ),
    );
    final texts = allParagraphs(d).map((p) => p.text).toList();
    expect(texts, [
      'Przed polem',
      'W polu',
      'po polu',
      'Było nowe',
      'Wzór: E=mc2',
    ]);
    expect(
      d.notices,
      containsAll([DocNotice.trackedDeletions, DocNotice.equations]),
    );
  });

  test('spacje na początku akapitu zostają (wcięcie kodu); za polem tekstowym i '
      'w przypisie nie', () {
    final d = _read(
      docxOf(
        footnotes:
            '<w:footnote w:id="1"><w:p><w:r><w:footnoteRef/></w:r>'
            '<w:r><w:t xml:space="preserve"> Treść.</w:t></w:r></w:p></w:footnote>',
        '${wp('def f():')}${wp('    return 0')}'
        '<w:p><w:r><w:t>Przed</w:t></w:r><w:r><w:drawing><wp:anchor><wp:docPr id="3" name="Pole"/>'
        '<a:graphic><a:graphicData><wps:wsp><wps:txbx><w:txbxContent>${wp('W polu')}'
        '</w:txbxContent></wps:txbx></wps:wsp></a:graphicData></a:graphic></wp:anchor></w:drawing></w:r>'
        '<w:r><w:t xml:space="preserve"> po polu</w:t></w:r>'
        '<w:r><w:footnoteReference w:id="1"/></w:r></w:p>',
      ),
    );
    expect(allParagraphs(d).map((p) => p.text), [
      'def f():',
      '    return 0',
      'Przed',
      'W polu',
      'po polu1',
      'Treść.',
    ]);
  });

  test('tabulator, łamanie, podział strony, bidi, tytuł, makra', () {
    final d = _read(
      docxOf(
        macros: true,
        title: 'Raport roczny',
        '<w:p><w:r><w:t>a</w:t><w:tab/><w:t>b</w:t><w:br/><w:t>c</w:t></w:r></w:p>'
        '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'
        '${wp('שלום עולם', pPr: '<w:bidi/><w:jc w:val="center"/>')}',
      ),
    );
    expect((d.blocks[0] as DocParagraph).text, 'a\tb\nc');
    expect(d.blocks[1], isA<DocPageBreak>());
    final rtl = d.blocks[2] as DocParagraph;
    expect(rtl.rtl, isTrue);
    expect(rtl.align, DocAlign.center);
    expect(d.title, 'Raport roczny');
    expect(d.notices, contains(DocNotice.macros));
  });

  group('trudne pliki', () {
    test('OLE z hasłem, stary doc, losowe bajty, obcięty zip, RTF', () {
      final ole = Uint8List(2048)
        ..setAll(0, const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
      expect(_read(ole).problem, DocProblem.legacyFormat);
      final name = <int>[];
      for (final c in 'EncryptedPackage'.codeUnits) {
        name.addAll([c, 0]);
      }
      ole.setAll(1024, name);
      expect(_read(ole).problem, DocProblem.encrypted);
      final random = Uint8List.fromList(
        List.generate(5000, (i) => (i * 7919 + 13) % 256),
      );
      expect(_read(random).problem, DocProblem.corrupted);
      final good = docxOf(wp('Treść dokumentu ' * 200));
      final cut = Uint8List.sublistView(good, 0, good.length ~/ 2);
      expect(() => _read(cut), returnsNormally);
      final rtf = Uint8List.fromList(
        latin1.encode(r'{\rtf1\ansi Zapisany jako RTF\par}'),
      );
      expect(paragraphTexts(_read(rtf)), ['Zapisany jako RTF']);
    });

    test('bomba zip w treści: komunikat, nie wyjątek', () {
      final body = StringBuffer();
      for (var i = 0; i < 60000; i++) {
        body.write(wp('wiersz $i'));
      }
      final bytes = docxOf(body.toString());
      // Limit mniejszy od okna czytnika: nic nie da się przeczytać.
      DocZip.unzippedLimit = 1 << 20;
      expect(_read(bytes).problem, DocProblem.tooLarge);
      // Limit w połowie treści: początek i komunikat.
      DocZip.unzippedLimit = 3 << 20;
      final d = _read(bytes);
      expect(d.problem, isNull);
      expect(d.notices, contains(DocNotice.truncated));
      expect(d.blocks.length, inInclusiveRange(1000, 59999));
    });

    test('bomba zip w obrazie: obraz „za duży”, tekst zostaje', () {
      final zeros = Uint8List(maxDocImageFileBytes + 1024)
        ..setAll(0, pngHeader(100, 100));
      final d = _read(
        docxOf(
          rels: {'rIdB': 'media/bomb.png'},
          media: {'media/bomb.png': zeros},
          '${wp('Przed')}<w:p><w:r><w:drawing><wp:inline><wp:docPr id="1" name="b"/>'
          '<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:embed="rIdB"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>'
          '</wp:inline></w:drawing></w:r></w:p>${wp('Po')}',
        ),
      );
      expect(paragraphTexts(d), ['Przed', 'Po']);
      expect(
        d.blocks.whereType<DocImage>().single.issue,
        DocImageIssue.tooLarge,
      );
    });

    test('tabela z ponad 400 tys. komórek: początek i komunikat', () {
      final cell = '<w:tc>${wp('x')}</w:tc>';
      final row = '<w:tr>${cell * 64}</w:tr>';
      final rows = StringBuffer('<w:tbl>');
      for (var i = 0; i < 6400; i++) {
        rows.write(row);
      }
      rows.write('</w:tbl>');
      final watch = Stopwatch()..start();
      final d = _read(docxOf(rows.toString()));
      watch.stop();
      expect(d.notices, contains(DocNotice.truncated));
      final cells = d.blocks.whereType<DocTable>().fold<int>(
        0,
        (sum, t) => sum + t.rows.fold<int>(0, (s, r) => s + r.cells.length),
      );
      expect(cells, lessThanOrEqualTo(maxDocTableCells));
      expect(cells, greaterThan(maxDocTableCells - 64));
      // ignore: avoid_print
      print('docx 409 600 komórek: ${watch.elapsedMilliseconds} ms');
    });

    test('tysiące odwołań do jednego przypisu: treść czytana raz', () {
      final footnote =
          '<w:footnote w:id="1"><w:p>${'<w:r/>' * 20000}'
          '<w:r><w:t>Przypis</w:t></w:r></w:p></w:footnote>';
      final refs = '<w:r><w:footnoteReference w:id="1"/></w:r>' * 2000;
      final d = _read(
        docxOf(
          footnotes: footnote,
          '<w:p><w:r><w:t>Tekst</w:t></w:r>$refs</w:p>',
        ),
      );
      final notes = d.blocks.whereType<DocNote>().toList();
      expect(notes, hasLength(1));
      expect(notes.single.blocks.single.text, 'Przypis');
      final refRuns = (d.blocks.first as DocParagraph).runs
          .where((r) => r.has(DocStyle.noteRef))
          .toList();
      expect(refRuns.map((r) => r.text).join(), '1' * 2000);
      expect(refRuns.every((r) => r.link == '#docx-footnote-1'), isTrue);
    });

    test('30 tys. definicji numeracji, zagnieżdżone pola i linki: bez '
        'zawieszenia', () {
      final nums = StringBuffer(
        '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0">'
        '<w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum>',
      );
      for (var i = 1; i <= 30000; i++) {
        nums.write('<w:num w:numId="$i"><w:abstractNumId w:val="1"/></w:num>');
      }
      final fields =
          '<w:p>${'<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
                  '<w:r><w:fldChar w:fldCharType="separate"/></w:r>' * 30000}'
          '${'<w:r><w:t>a</w:t></w:r>' * 30000}</w:p>';
      final links =
          '<w:p>${'<w:hyperlink><w:r><w:t>b</w:t></w:r>' * 30000}'
          '${'</w:hyperlink>' * 30000}</w:p>';
      final watch = Stopwatch()..start();
      final d = _read(
        docxOf(
          numbering: nums.toString(),
          wp(
                'lista',
                pPr: '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="7"/></w:numPr>',
              ) +
              links +
              fields,
        ),
      );
      watch.stop();
      expect(d.problem, isNull);
      expect(allParagraphs(d).first.listLabel, '1.');
      // Pola nigdy się nie kończą: ich wynik (i reszta dokumentu) jest ukryty. Długi
      // akapit z linków jest podzielony na bloki.
      final texts = paragraphTexts(d);
      expect(texts.first, 'lista');
      expect(texts.skip(1).join(), 'b' * 30000);
      // Przed poprawką kilkadziesiąt sekund (pętle po wszystkich definicjach,
      // polach i linkach przy każdym elemencie).
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('tekst w przypisie za 200 tys. odcinków samych spacji', () {
      final spaces = StringBuffer();
      for (var i = 0; i < 100000; i++) {
        spaces.write(
          '<w:r><w:rPr><w:b/></w:rPr><w:t xml:space="preserve"> </w:t></w:r>'
          '<w:r><w:t xml:space="preserve"> </w:t></w:r>',
        );
      }
      final watch = Stopwatch()..start();
      final d = _read(
        docxOf(
          footnotes:
              '<w:footnote w:id="1"><w:p>$spaces<w:r><w:t>x</w:t></w:r></w:p></w:footnote>',
          '<w:p><w:r><w:t>Tekst</w:t></w:r><w:r><w:footnoteReference w:id="1"/></w:r></w:p>',
        ),
      );
      watch.stop();
      expect(d.blocks.whereType<DocNote>().single.blocks.single.text, 'x');
      // Przed poprawką spacje usuwane po jednej z początku listy (kwadratowo).
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test(
      'akapit z 20 tys. wierszy (łamanie wiersza): kilka bloków, tekst cały',
      () {
        final lines = [for (var i = 0; i < 20000; i++) 'wiersz $i'];
        final body = lines
            .map((l) => '<w:r><w:rPr><w:b/></w:rPr><w:t>$l</w:t></w:r>')
            .join('<w:r><w:br/></w:r>');
        final d = _read(docxOf('<w:p>$body</w:p>'));
        final paras = d.blocks.cast<DocParagraph>();
        // Widok układa akapit w całości w wątku interfejsu: jeden blok z całym tekstem
        // zamroziłby go na sekundy.
        expect(paras.length, greaterThan(20));
        expect(
          paras.every((p) => p.text.length <= docParagraphHardChars),
          isTrue,
        );
        expect(paras.map((p) => p.text).join('\n'), lines.join('\n'));
        expect(
          paras.expand((p) => p.runs).where((r) => r.text != '\n'),
          everyElement(
            isA<DocRun>().having((r) => r.style, 'style', DocStyle.bold),
          ),
        );
      },
    );

    test(
      'jeden tekst 15 mln znaków (bez łamania wiersza): podział liniowy',
      () {
        final words = List.filled(2500000, 'słowo').join(' ');
        final watch = Stopwatch()..start();
        final d = _read(docxOf('<w:p><w:r><w:t>$words</w:t></w:r></w:p>'));
        watch.stop();
        final paras = d.blocks.cast<DocParagraph>();
        expect(
          paras.every((p) => p.text.length <= docParagraphHardChars),
          isTrue,
        );
        expect(paras.map((p) => p.text).join(' '), words);
        // Przed poprawką każdy kawałek kopiował resztę tekstu (kwadratowo): kilkanaście
        // sekund.
        expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      },
    );

    test(
      'jeden ogromny tekst w treści: komunikat zamiast gigabajta pamięci',
      () {
        DocZip.tokenLimit = 2 << 20;
        final huge = 'a' * (5 << 20);
        expect(
          _read(docxOf('<w:p><w:r><w:t>$huge</w:t></w:r></w:p>')).problem,
          DocProblem.tooLarge,
        );
        final d = _read(
          docxOf('${wp('Początek')}<w:p><w:r><w:t>$huge</w:t></w:r></w:p>'),
        );
        expect(d.problem, isNull);
        expect(paragraphTexts(d), ['Początek']);
        expect(d.notices, contains(DocNotice.truncated));
      },
    );

    test('2000 stron tekstu', () {
      final body = StringBuffer();
      const sentence =
          'Długi akapit dokumentu, który ma kilka zdań i zajmuje parę wierszy na stronie. ';
      for (var i = 0; i < 60000; i++) {
        body.write(wp('$i. ${sentence * 3}'));
      }
      final bytes = docxOf(body.toString());
      final watch = Stopwatch()..start();
      final d = _read(bytes);
      watch.stop();
      expect(d.blocks.length, 60000);
      expect((d.blocks.last as DocParagraph).text, startsWith('59999.'));
      // ignore: avoid_print
      print(
        'docx 60 000 akapitów (${bytes.length >> 10} KB): '
        '${watch.elapsedMilliseconds} ms',
      );
    });
  });

  test('kroki oddają wątek (praca w kawałkach na web)', () {
    final body = StringBuffer();
    for (var i = 0; i < 3000; i++) {
      body.write(wp('akapit $i'));
    }
    final steps = documentSteps(docxOf(body.toString()), DocFileKind.docx);
    var pauses = 0;
    DocDocument? last;
    for (final step in steps) {
      if (step == null) pauses++;
      last = step ?? last;
    }
    expect(pauses, greaterThan(3));
    expect(last!.blocks.length, 3000);
  });
}
