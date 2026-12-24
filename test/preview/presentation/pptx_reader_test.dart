// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_zip.dart';
import 'package:flutchat/src/preview/presentation/pptx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'presentation_fixtures.dart';

const _title = 'type="title"';
const _body = 'idx="1"';

void main() {
  group('pptx: slajdy', () {
    test('kolejność z presentation.xml, nie z nazw plików; ukryty slajd', () {
      final d = readPptx(
        pptxOf(
          [
            TestSlide(shape(para('Pierwszy plik'), ph: _title)),
            TestSlide(shape(para('Drugi plik'), ph: _title), hidden: true),
            TestSlide(shape(para('Trzeci plik'), ph: _title)),
          ],
          order: [3, 1, 2],
        ),
      );
      expect(d.problem, isNull);
      expect(describe(d), [
        '#1',
        'H:Trzeci plik',
        '#2',
        'H:Pierwszy plik',
        '#3 ukryty',
        'H:Drugi plik',
      ]);
      expect(d.outline.map((e) => (e.title, e.block)), [
        ('Trzeci plik', 0),
        ('Pierwszy plik', 2),
        ('Drugi plik', 4),
      ]);
    });

    test('slajd bez tytułu: sam numer; tekst zastępczy z układu pominięty', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            // Pusty symbol tytułu (jak w nowym slajdzie) i treść.
            '${shape('<a:p><a:endParaRPr lang="pl-PL"/></a:p>', ph: _title)}'
            '${shape(para('Treść'), ph: _body, id: 3)}',
          ),
        ]),
      );
      expect(describe(d), ['#1 bez tytułu', '• Treść']);
      expect(d.outline.single.title, '');
      final all = describe(d).join(' ');
      expect(all, isNot(contains('Kliknij')));
    });

    test('data, stopka i numer slajdu nie są treścią', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Tytuł'), ph: _title)}'
            '${shape(para('24.12.2026'), ph: 'type="dt" idx="10"', id: 3)}'
            '${shape(para('Firma'), ph: 'type="ftr" idx="11"', id: 4)}'
            '${shape(para('7'), ph: 'type="sldNum" idx="12"', id: 5)}',
          ),
        ]),
      );
      expect(describe(d), ['#1', 'H:Tytuł']);
    });

    test('notatki prelegenta pod treścią slajdu, bez obrazu i numeru', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Tytuł'), ph: _title)}${shape(para('Punkt'), ph: _body, id: 3)}',
            notes: '${para('Powiedz o budżecie.')}${para('Drugi akapit.')}',
          ),
          TestSlide(shape(para('Bez notatek'), ph: _title)),
        ]),
      );
      expect(describe(d), [
        '#1',
        'H:Tytuł',
        '• Punkt',
        'N:Powiedz o budżecie./Drugi akapit.',
        '#2',
        'H:Bez notatek',
      ]);
    });

    test('pole tekstowe na stronie notatek idzie z notatkami (bez obrazu, stopki, daty, numeru)', () {
      String notes(String shapes) =>
          '<p:notes $pptNs><p:cSld><p:spTree>$shapes</p:spTree></p:cSld></p:notes>';
      const group =
          '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="20" name="G"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>';
      final d = readPptx(
        pptxOf(
          [
            TestSlide(shape(para('Pierwszy'), ph: _title), notes: ''),
            TestSlide(shape(para('Drugi'), ph: _title), notes: ''),
          ],
          extra: {
            'ppt/notesSlides/notesSlide1.xml': notes(
              '${shape(para('Obraz slajdu'), ph: 'type="sldImg"')}'
              '${shape(para('Notatka.'), ph: 'type="body" idx="1"', id: 3)}'
              '${shape(para('Pole w notatkach.'), id: 4)}'
              '$group${shape(para('W grupie.'), id: 5)}</p:grpSp>'
              '${shape(para('Ukryte.'), id: 6, cNvPr: ' hidden="1"')}'
              '${shape(para('Nagłówek'), ph: 'type="hdr" idx="2"', id: 7)}'
              '${shape(para('Stopka'), ph: 'type="ftr" idx="3"', id: 8)}'
              '${shape(para('1.01.2026'), ph: 'type="dt" idx="4"', id: 9)}'
              '${shape(para('1'), ph: 'type="sldNum" idx="5"', id: 10)}',
            ),
            'ppt/notesSlides/notesSlide2.xml': notes(
              '${shape(para('Obraz slajdu'), ph: 'type="sldImg"')}'
              '${shape('', ph: 'type="body" idx="1"', id: 3)}'
              '${shape(para('Tylko pole tekstowe.'), id: 4)}',
            ),
          },
        ),
      );
      expect(describe(d), [
        '#1',
        'H:Pierwszy',
        'N:Notatka./Pole w notatkach./W grupie.',
        '#2',
        'H:Drugi',
        'N:Tylko pole tekstowe.',
      ]);
    });

    test('długie notatki w kilku blokach, tekst cały i po kolei', () {
      final lines = [for (var i = 0; i < 3000; i++) 'Wiersz notatki numer $i.'];
      final d = readPptx(
        pptxOf([
          TestSlide(
            shape(para('Tytuł'), ph: _title),
            notes: lines.map(para).join(),
          ),
          TestSlide(shape(para('Drugi'), ph: _title)),
        ]),
      );
      final notes = d.blocks.whereType<DocSpeakerNotes>().toList();
      expect(notes.length, greaterThan(10));
      expect(notes.expand((n) => n.blocks).map((p) => p.text).toList(), lines);
      expect(describe(d).last, 'H:Drugi');
    });

    test('makra: uwaga, nic nie jest uruchamiane', () {
      final d = readPptx(
        pptxOf([TestSlide(shape(para('A'), ph: _title))], macros: true),
      );
      expect(d.notices, contains(DocNotice.macros));
    });
  });

  group('pptx: kolejność kształtów', () {
    test('z góry na dół, w rzędzie od lewej; położenie z układu', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            // W pliku: stopka, prawa kolumna, treść z układu (y=1800), lewa kolumna.
            '${shape(para('Stopka'), box: xfrm(100, 7000, 8000, 500), id: 3)}'
            '${shape(para('Prawa'), box: xfrm(5000, 3000, 3000, 3000), id: 4)}'
            '${shape(para('Z układu'), ph: _body, id: 5)}'
            '${shape(para('Lewa'), box: xfrm(100, 3100, 3000, 3000), id: 6)}'
            '${shape(para('Tytuł'), ph: _title, id: 7)}',
          ),
        ]),
      );
      expect(describe(d), [
        '#1',
        'H:Tytuł',
        '• Z układu',
        'Lewa',
        'Prawa',
        'Stopka',
      ]);
    });

    test('duży obraz tła nie wciąga tekstu do swojego rzędu', () {
      final png = pngHeader(10, 10);
      final d = readPptx(
        pptxOf(
          [
            TestSlide(
              '<p:pic><p:nvPicPr><p:cNvPr id="9" name="tło" descr="Tło"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
              '<p:blipFill><a:blip r:embed="rIdI"/></p:blipFill><p:spPr>${xfrm(0, 0, 9000, 7000)}</p:spPr></p:pic>'
              '${shape(para('Niżej po prawej'), box: xfrm(5000, 3000, 3000), id: 3)}'
              '${shape(para('Wyżej po lewej'), box: xfrm(100, 1000, 3000), id: 4)}',
              rels: {'rIdI': ('image', '../media/a.png', false)},
            ),
          ],
          extra: {'ppt/media/a.png': png},
        ),
      );
      expect(describe(d), [
        '#1 bez tytułu',
        'IMG:Tło',
        'Wyżej po lewej',
        'Niżej po prawej',
      ]);
    });

    test('grupa ukryta: nic z niej nie jest treścią', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Widoczny'), box: xfrm(0, 0))}'
            '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="9" name="G" hidden="1"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>'
            '${shape(para('W ukrytej grupie'), box: xfrm(0, 10), id: 3)}</p:grpSp>',
          ),
        ]),
      );
      expect(describe(d), ['#1 bez tytułu', 'Widoczny']);
    });

    test('grupy zagnieżdżone: współrzędne przeliczone na slajd', () {
      // Grupa przesunięta w dół o 5000 i pomniejszona o połowę: dziecko z y=2000
      // trafia na 6000, więc pod kształt z y=5500.
      const group =
          '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="10" name="G"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
          '<p:grpSpPr><a:xfrm><a:off x="0" y="5000"/><a:ext cx="4000" cy="4000"/>'
          '<a:chOff x="0" y="0"/><a:chExt cx="8000" cy="8000"/></a:xfrm></p:grpSpPr>'
          '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="11" name="G2"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
          '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="8000" cy="8000"/>'
          '<a:chOff x="0" y="0"/><a:chExt cx="8000" cy="8000"/></a:xfrm></p:grpSpPr>';
      final d = readPptx(
        pptxOf([
          TestSlide(
            '$group${shape(para('W grupie niżej'), box: xfrm(0, 2000), id: 12)}'
            '${shape(para('W grupie wyżej'), box: xfrm(0, 0), id: 13)}'
            '</p:grpSp></p:grpSp>'
            '${shape(para('Środek'), box: xfrm(0, 5500, 1000, 200), id: 3)}',
          ),
        ]),
      );
      expect(describe(d), [
        '#1 bez tytułu',
        'W grupie wyżej',
        'Środek',
        'W grupie niżej',
      ]);
    });

    test('a:xfrm bez położenia (sam obrót): położenie z układu, bez błędu', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Niżej'), box: xfrm(0, 9000), id: 4)}'
            '${shape(para('Treść z układu'), ph: _body, box: '<a:xfrm rot="5400000"/>', id: 3)}'
            '${shape(para('Tytuł'), ph: _title, box: '<a:xfrm><a:ext cx="10" cy="10"/></a:xfrm>')}'
            '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="5" name="W"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
            '<p:xfrm/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
            '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rC"/></a:graphicData></a:graphic></p:graphicFrame>'
            '<p:pic><p:nvPicPr><p:cNvPr id="6" name="O" descr="Obraz"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
            '<p:blipFill><a:blip r:embed="rX"/></p:blipFill><p:spPr><a:xfrm flipH="1"/></p:spPr></p:pic>',
          ),
        ]),
      );
      expect(d.problem, isNull);
      expect(describe(d), [
        '#1',
        'H:Tytuł',
        'Niżej',
        '• Treść z układu',
        'F:chart:',
        'IMG:Obraz (missing)',
      ]);
    });

    test('bez położenia u któregoś kształtu: kolejność z pliku', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Drugi w pliku'), box: xfrm(0, 5000), id: 3)}'
            '${shape(para('Bez położenia'), id: 4)}'
            '${shape(para('Najwyżej'), box: xfrm(0, 0), id: 5)}',
            layout: null,
          ),
        ]),
      );
      expect(describe(d).skip(1), [
        'Drugi w pliku',
        'Bez położenia',
        'Najwyżej',
      ]);
    });

    test('tekst od prawej do lewej: rząd od prawej', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('שמאל'), box: xfrm(100, 1000), id: 3)}'
            '${shape(para('ימין'), box: xfrm(5000, 1000), id: 4)}',
          ),
        ]),
      );
      expect(describe(d).skip(1), ['ימין', 'שמאל']);
      final p = d.blocks[1] as DocParagraph;
      expect(p.rtl, isTrue);
    });
  });

  group('pptx: tekst', () {
    test('wypunktowanie z wzorca, numeracja, poziomy i czcionka symboli', () {
      const numbered = '<a:buAutoNum type="arabicPeriod"/>';
      final d = readPptx(
        pptxOf([
          TestSlide(
            shape(
              '${para('Punkt')}'
              '${para('Podpunkt', pAttrs: ' lvl="1"')}'
              '${para('Jeden', pPr: numbered)}'
              '${para('Dwa', pPr: numbered)}'
              '${para('a', pAttrs: ' lvl="1"', pPr: '<a:buAutoNum type="alphaLcParenR"/>')}'
              '${para('b', pAttrs: ' lvl="1"', pPr: '<a:buAutoNum type="alphaLcParenR"/>')}'
              '${para('Trzy', pPr: numbered)}'
              '${para('Od siedmiu', pPr: '<a:buAutoNum type="romanUcPeriod" startAt="7"/>')}'
              '${para('Bez znacznika', pPr: '<a:buNone/>')}'
              '${para('Cztery?', pPr: numbered)}'
              '${para('Wingdings', pPr: '<a:buFont typeface="Wingdings"/><a:buChar char="§"/>')}'
              // Jak w pliku z LibreOffice: kod znaku w obszarze prywatnym.
              '${para('Koło', pPr: '<a:buFont typeface="Wingdings" charset="2"/><a:buChar char="\u{F06C}"/>')}'
              '${para('Minus', pPr: '<a:buFont typeface="Symbol" charset="2"/><a:buChar char="\u{F02D}"/>')}'
              '${para('Nieznany', pPr: '<a:buFont typeface="Wingdings"/><a:buChar char="z"/>')}'
              // Następny akapit bez czcionki symboli: zwykły znak.
              '${para('Gwiazdka', pPr: '<a:buFontTx/><a:buChar char="*"/>')}',
              ph: _body,
            ),
          ),
        ]),
      );
      expect(describe(d).skip(1), [
        '• Punkt',
        '  – Podpunkt',
        '1. Jeden',
        '2. Dwa',
        '  a) a',
        '  b) b',
        '3. Trzy',
        'VII. Od siedmiu',
        'Bez znacznika',
        '1. Cztery?',
        '▪ Wingdings',
        '● Koło',
        '− Minus',
        '• Nieznany',
        '* Gwiazdka',
      ]);
    });

    test('numeracja i wypunktowanie dziedziczone z układu i z kształtu', () {
      const layout =
          '<p:sldLayout $pptNs><p:cSld><p:spTree>'
          '<p:sp><p:nvSpPr><p:cNvPr id="3" name="B"/><p:cNvSpPr/><p:nvPr><p:ph idx="1"/></p:nvPr></p:nvSpPr>'
          '<p:spPr/><p:txBody><a:bodyPr/><a:lstStyle><a:lvl1pPr><a:buAutoNum type="arabicParenR"/></a:lvl1pPr></a:lstStyle>'
          '<a:p><a:r><a:t>Kliknij</a:t></a:r></a:p></p:txBody></p:sp>'
          '</p:spTree></p:cSld></p:sldLayout>';
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape('${para('A')}${para('B')}', ph: _body)}'
            '${shape(para('Z kształtu'), box: xfrm(0, 9000), lstStyle: '<a:lvl1pPr><a:buChar char="▸"/></a:lvl1pPr>', id: 3)}'
            '${shape(para('Pole tekstowe'), box: xfrm(0, 9500), id: 4)}',
          ),
        ], layout: layout),
      );
      expect(describe(d).skip(1), [
        '1) A',
        '2) B',
        '▸ Z kształtu',
        'Pole tekstowe',
      ]);
    });

    test('własności akapitu i kształtu nie przechodzą na następny (wyróżnienia, znacznik, poziom, kierunek)', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(
              '${para(
                run('Gruby', rPr: ' b="1" i="1"'),
                pAttrs: ' lvl="2" rtl="1"',
                pPr: '<a:buChar char="★"/>',
              )}'
              '${para('Zwykły')}',
              box: xfrm(0, 0),
              lstStyle: '<a:lvl1pPr><a:defRPr u="sng"/></a:lvl1pPr>',
            )}'
            '${shape(para('Następny kształt'), box: xfrm(0, 3000), id: 3)}',
          ),
        ]),
      );
      final paragraphs = d.blocks.whereType<DocParagraph>().toList();
      expect(paragraphs.map((p) => p.text), [
        'Gruby',
        'Zwykły',
        'Następny kształt',
      ]);
      final bold = paragraphs[0];
      expect(bold.runs.single.has(DocStyle.bold), isTrue);
      expect(bold.runs.single.has(DocStyle.italic), isTrue);
      expect(bold.listLabel, '★');
      expect(bold.listLevel, 2);
      expect(bold.rtl, isTrue);
      final plain = paragraphs[1];
      expect(plain.runs.single.has(DocStyle.bold), isFalse);
      expect(plain.runs.single.has(DocStyle.italic), isFalse);
      // Podkreślenie z poziomu kształtu zostaje w nim.
      expect(plain.runs.single.has(DocStyle.underline), isTrue);
      expect(plain.listLabel, isNull);
      expect(plain.indent, 0);
      expect(plain.rtl, isFalse);
      final next = paragraphs[2];
      expect(next.runs.single.style, 0);
      expect(next.listLabel, isNull);
    });

    test('wyróżnienia, indeksy, łamanie wiersza, pole i wzór', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            shape(
              para(
                '${run('H')}${run('2', rPr: ' baseline="-25000"')}${run('O')}'
                '${run(' i x')}${run('2', rPr: ' baseline="30000"')}'
                '${run(' skreślone', rPr: ' strike="sngStrike"')}'
                '${run(' podkreślone', rPr: ' u="sng"')}<a:br/>'
                '<a:fld id="{1}" type="slidenum"><a:rPr lang="pl-PL"/><a:t>4</a:t></a:fld>'
                '<mc:AlternateContent><mc:Choice Requires="a14"><a14:m><m:oMath><m:r><m:t>E=mc²</m:t></m:r></m:oMath></a14:m></mc:Choice>'
                '<mc:Fallback><a:r><a:t>[obraz wzoru]</a:t></a:r></mc:Fallback></mc:AlternateContent>',
              ),
              box: xfrm(0, 0),
            ),
          ),
        ]),
      );
      final p = d.blocks.whereType<DocParagraph>().single;
      expect(p.text, 'H2O i x2 skreślone podkreślone\n4E=mc²');
      final styles = [for (final r in p.runs) (r.text, r.style)];
      expect(styles, contains(('2', DocStyle.subscript)));
      expect(styles, contains(('2', DocStyle.superscript)));
      final named = {for (final r in p.runs) r.text: r.style};
      expect(named[' skreślone'], DocStyle.strike);
      expect(named[' podkreślone'], DocStyle.underline);
      expect(named['E=mc²'], DocStyle.italic);
      expect(d.notices, contains(DocNotice.equations));
    });

    test('linki: adres w sieci, skok do slajdu; program i makro nie są linkami', () {
      final d = readPptx(
        pptxOf([
          TestSlide(
            shape(
              para(
                '${run('strona', rChildren: '<a:hlinkClick r:id="rIdW"/>')}'
                '${run(' slajd', rChildren: '<a:hlinkClick r:id="rIdS" action="ppaction://hlinksldjump"/>')}'
                '${run(' program', rChildren: '<a:hlinkClick r:id="rIdP" action="ppaction://program"/>')}'
                '${run(' plik', rChildren: '<a:hlinkClick r:id="rIdF"/>')}',
              ),
              box: xfrm(0, 0),
            ),
            rels: {
              'rIdW': ('hyperlink', 'https://example.com/a', true),
              'rIdS': ('slide', 'slide2.xml', false),
              'rIdP': ('hyperlink', 'file:///C:/Windows/calc.exe', true),
              'rIdF': ('hyperlink', 'file:///etc/passwd', true),
            },
          ),
          TestSlide(shape(para('Cel'), ph: _title)),
        ]),
      );
      final runs = d.blocks.whereType<DocParagraph>().first.runs;
      expect(runs.map((r) => (r.text, r.link)), [
        ('strona', 'https://example.com/a'),
        (' slajd', '#slide:ppt/slides/slide2.xml'),
        (' program plik', null),
      ]);
      expect(d.anchors['slide:ppt/slides/slide2.xml'], 2);
      expect(d.blocks[2], isA<DocSlide>());
    });
  });

  group('pptx: tabele, obrazy, wykresy, SmartArt', () {
    test('tabela ze scaleniami i wierszem nagłówka', () {
      String cell(String t, [String attrs = '']) =>
          '<a:tc$attrs><a:txBody><a:bodyPr/><a:p><a:r><a:t>$t</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc>';
      final table =
          '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="4" name="Tabela"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
          '<p:xfrm><a:off x="0" y="2000"/><a:ext cx="8000" cy="2000"/></p:xfrm>'
          '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table">'
          '<a:tbl><a:tblPr firstRow="1"/><a:tblGrid><a:gridCol w="1"/><a:gridCol w="1"/><a:gridCol w="1"/></a:tblGrid>'
          '<a:tr h="1">${cell('Scalone', ' gridSpan="2"')}${cell('', ' hMerge="1"')}${cell('C')}</a:tr>'
          '<a:tr h="1">${cell('Pion', ' rowSpan="2"')}${cell('B2')}${cell('C2')}</a:tr>'
          '<a:tr h="1">${cell('', ' vMerge="1"')}${cell('B3')}${cell('C3')}</a:tr>'
          '</a:tbl></a:graphicData></a:graphic></p:graphicFrame>';
      final d = readPptx(
        pptxOf([TestSlide('${shape(para('Tabela'), ph: _title)}$table')]),
      );
      final t = d.blocks.whereType<DocTable>().single;
      expect(t.rows.first.header, isTrue);
      expect(t.rows[1].header, isFalse);
      expect(t.rows[0].cells.first.colSpan, 2);
      expect(t.rows[1].cells.first.rowSpan, 2);
      expect(describe(d).last, 'T:Scalone|C;Pion|B2|C2;B3|C3');
    });

    test('obraz z opisem, obraz z sieci tylko jako adres, film jako ramka', () {
      String pic(String id, String rel, {String nvPr = ''}) =>
          '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="Obraz $id" descr="Opis $id"/><p:cNvPicPr/><p:nvPr>$nvPr</p:nvPr></p:nvPicPr>'
          '<p:blipFill><a:blip $rel/></p:blipFill><p:spPr>${xfrm(0, int.parse(id) * 1000)}</p:spPr></p:pic>';
      final d = readPptx(
        pptxOf(
          [
            TestSlide(
              '${pic('1', 'r:embed="rIdA"')}${pic('2', 'r:link="rIdB"')}'
              '${pic('3', 'r:embed="rIdA"', nvPr: '<a:videoFile r:link="rIdV"/>')}',
              rels: {
                'rIdA': ('image', '../media/a.png', false),
                'rIdB': ('image', 'http://192.0.2.1/x.png', true),
                'rIdV': ('video', 'film.mp4', true),
              },
            ),
          ],
          extra: {'ppt/media/a.png': pngHeader(20, 10)},
        ),
      );
      expect(describe(d).skip(1), [
        'IMG:Opis 1',
        'IMG:Opis 2 (external)',
        'F:media:Opis 3',
      ]);
      final external = d.blocks[2] as DocImage;
      expect(external.url, 'http://192.0.2.1/x.png');
      expect(external.bytes, isNull);
      expect(d.notices, contains(DocNotice.externalImages));
    });

    String chartFrame(String rel) =>
        '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="5" name="Wykres" descr="Opis wykresu"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
        '<p:xfrm><a:off x="0" y="2000"/><a:ext cx="8000" cy="2000"/></p:xfrm>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
        '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="$rel"/>'
        '</a:graphicData></a:graphic></p:graphicFrame>';

    test('wykres: tytuł i dane z pamięci podręcznej jako tabela', () {
      String ser(String name, List<String> values) =>
          '<c:ser><c:idx val="0"/><c:tx><c:strRef><c:f>A</c:f><c:strCache><c:ptCount val="1"/>'
          '<c:pt idx="0"><c:v>$name</c:v></c:pt></c:strCache></c:strRef></c:tx>'
          '<c:cat><c:strRef><c:strCache><c:ptCount val="3"/>'
          '<c:pt idx="0"><c:v>Styczeń</c:v></c:pt><c:pt idx="1"><c:v>Luty</c:v></c:pt><c:pt idx="2"><c:v>Marzec</c:v></c:pt>'
          '</c:strCache></c:strRef></c:cat>'
          '<c:val><c:numRef><c:numCache><c:formatCode>General</c:formatCode><c:ptCount val="3"/>'
          '${[for (var i = 0; i < values.length; i++) '<c:pt idx="$i"><c:v>${values[i]}</c:v></c:pt>'].join()}'
          '</c:numCache></c:numRef></c:val></c:ser>';
      const cNs =
          'xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"';
      final chart =
          '<c:chartSpace $cNs><c:chart><c:title><c:tx><c:rich><a:p><a:r><a:t>Sprzedaż</a:t></a:r></a:p></c:rich></c:tx></c:title>'
          '<c:plotArea><c:barChart>${ser('Północ', ['10', '12.5', '9'])}${ser('Południe', ['7', '8'])}</c:barChart></c:plotArea>'
          '</c:chart></c:chartSpace>';
      final d = readPptx(
        pptxOf(
          [
            TestSlide(
              chartFrame('rIdC'),
              rels: {'rIdC': ('chart', '../charts/chart1.xml', false)},
            ),
            TestSlide(
              chartFrame('rIdC'),
              rels: {'rIdC': ('chart', '../charts/chart2.xml', false)},
            ),
          ],
          extra: {
            'ppt/charts/chart1.xml': chart,
            'ppt/charts/chart2.xml':
                '<c:chartSpace $cNs><c:chart><c:plotArea><c:pieChart/></c:plotArea></c:chart></c:chartSpace>',
          },
        ),
      );
      expect(describe(d), [
        '#1 bez tytułu',
        'F:chart:Sprzedaż +dane',
        'T:|Północ|Południe;Styczeń|10|7;Luty|12.5|8;Marzec|9|',
        '#2 bez tytułu',
        'F:chart:Opis wykresu',
      ]);
      expect((d.blocks[2] as DocTable).rows.first.header, isTrue);
    });

    test('SmartArt: tekst z części danych w hierarchii, pętla w połączeniach', () {
      const dgm =
          'xmlns:dgm="http://schemas.openxmlformats.org/drawingml/2006/diagram" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"';
      String pt(String id, String text, [String type = '']) =>
          '<dgm:pt modelId="$id"${type.isEmpty ? '' : ' type="$type"'}><dgm:prSet/>'
          '<dgm:t><a:bodyPr/><a:p><a:r><a:t>$text</a:t></a:r></a:p></dgm:t></dgm:pt>';
      String cxn(String src, String dest, int ord, [String type = '']) =>
          '<dgm:cxn modelId="c$src$dest"${type.isEmpty ? '' : ' type="$type"'} srcId="$src" destId="$dest" srcOrd="$ord" destOrd="0"/>';
      final data =
          '<dgm:dataModel $dgm><dgm:ptLst>'
          '<dgm:pt modelId="0" type="doc"/>'
          '${pt('2', 'Drugi')}${pt('1', 'Pierwszy')}${pt('11', 'Pod pierwszym')}'
          '${pt('t', 'przejście', 'sibTrans')}'
          '</dgm:ptLst><dgm:cxnLst>'
          '${cxn('0', '2', 1)}${cxn('0', '1', 0)}${cxn('1', '11', 0)}'
          '${cxn('11', '1', 0)}${cxn('1', 't', 0, 'sibTrans')}'
          '</dgm:cxnLst></dgm:dataModel>';
      const frame =
          '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="5" name="Diagram"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
          '<p:xfrm><a:off x="0" y="2000"/><a:ext cx="8000" cy="2000"/></p:xfrm>'
          '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/diagram">'
          '<dgm:relIds xmlns:dgm="http://schemas.openxmlformats.org/drawingml/2006/diagram" r:dm="rIdD" r:lo="rIdL2" r:qs="rIdQ" r:cs="rIdK"/>'
          '</a:graphicData></a:graphic></p:graphicFrame>';
      final d = readPptx(
        pptxOf(
          [
            const TestSlide(
              frame,
              rels: {'rIdD': ('diagramData', '../diagrams/data1.xml', false)},
            ),
          ],
          extra: {'ppt/diagrams/data1.xml': data},
        ),
      );
      expect(describe(d).skip(1), [
        '• Pierwszy',
        '  • Pod pierwszym',
        '• Drugi',
      ]);
    });
  });

  group('pptx: pliki trudne', () {
    test('uszkodzone, losowe, ucięte', () {
      final good = pptxOf([TestSlide(shape(para('A'), ph: _title))]);
      final random = Random(7);
      final noise = Uint8List.fromList([
        for (var i = 0; i < 4096; i++) random.nextInt(256),
      ]);
      expect(readPptx(noise).problem, DocProblem.corrupted);
      expect(
        readPptx(Uint8List.sublistView(good, 0, good.length ~/ 2)).problem,
        DocProblem.corrupted,
      );
      expect(readPptx(zipOf({'a.txt': 'x'})).problem, DocProblem.corrupted);
    });

    test('plik z hasłem (OLE) i stary ppt pod nazwą pptx', () {
      Uint8List ole(String stream) {
        final b = BytesBuilder()
          ..add(const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])
          ..add(Uint8List(504));
        for (final c in stream.codeUnits) {
          b.add([c, 0]);
        }
        b.add(Uint8List(1024));
        return b.toBytes();
      }

      expect(readPptx(ole('EncryptedPackage')).problem, DocProblem.encrypted);
      expect(
        readPptx(ole('PowerPoint Document')).problem,
        DocProblem.legacyFormat,
      );
    });

    test('bomba zip w slajdzie: zatrzymanie na limicie', () {
      final saved = DocZip.unzippedLimit;
      DocZip.unzippedLimit = 4 << 20;
      addTearDown(() => DocZip.unzippedLimit = saved);
      final filler = para('x' * 1000) * 8000;
      final d = readPptx(
        pptxOf([
          TestSlide(shape(para('Pierwszy'), ph: _title)),
          TestSlide(shape(filler, box: xfrm(0, 0))),
        ]),
      );
      expect(d.problem, isNull);
      expect(describe(d).take(2), ['#1', 'H:Pierwszy']);
      expect(d.notices, contains(DocNotice.truncated));
    });

    test('pętla w relacjach i układ wskazujący sam siebie', () {
      final d = readPptx(
        pptxOf(
          [
            TestSlide(
              '${shape(para('Tytuł'), ph: _title)}${shape(para('Treść'), ph: _body, id: 3)}',
            ),
          ],
          layoutRels: {
            'rId1': ('slideMaster', '../slideLayouts/slideLayout1.xml', false),
            'rId2': ('slideLayout', 'slideLayout1.xml', false),
          },
        ),
      );
      expect(describe(d), ['#1', 'H:Tytuł', 'Treść']);
    });

    test('grupa w grupie 10 000 razy: bez przepełnienia stosu', () {
      const open =
          '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="9" name="G"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>';
      final d = readPptx(
        pptxOf([
          TestSlide(
            '${shape(para('Na wierzchu'), box: xfrm(0, 0))}'
            '${open * 10000}${shape(para('Głęboko'), box: xfrm(0, 10))}${'</p:grpSp>' * 10000}'
            '${shape(para('Po grupach'), box: xfrm(0, 20), id: 3)}',
          ),
        ]),
      );
      expect(d.problem, isNull);
      expect(describe(d), contains('Na wierzchu'));
      expect(describe(d), contains('Po grupach'));
    });

    test('5000 slajdów: wszystkie, z krokami oddającymi wątek', () {
      final slides = [
        for (var i = 0; i < 5000; i++)
          TestSlide(
            '${shape(para('Slajd $i'), ph: _title)}${shape(para('Treść $i'), ph: _body, id: 3)}',
          ),
      ];
      final bytes = pptxOf(slides);
      final watch = Stopwatch()..start();
      var steps = 0;
      DocDocument? last;
      for (final step in pptxSteps(bytes)) {
        steps++;
        if (step != null) last = step;
      }
      watch.stop();
      expect(last!.blocks.whereType<DocSlide>(), hasLength(5000));
      expect(last.outline, hasLength(5000));
      expect(steps, greaterThan(5000));
      // Pomiar do raportu.
      // ignore: avoid_print
      print('pptx 5000 slajdów: ${watch.elapsedMilliseconds} ms');
    });

    test(
      'tekst pocięty komentarzami na milion kawałków: cały, w kilka sekund',
      () {
        final watch = Stopwatch()..start();
        final d = readPptx(
          pptxOf([
            TestSlide(
              shape(
                '<a:p><a:r><a:t>${'a<!---->' * 1000000}b</a:t></a:r></a:p>',
              ),
            ),
          ]),
        );
        expect(d.problem, isNull);
        final text = d.blocks
            .whereType<DocParagraph>()
            .map((p) => p.text)
            .join();
        expect(text.length, 1000001);
        expect(text.endsWith('ab'), isTrue);
        // Sklejanie po kawałku trwało minuty.
        expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test(
      'setki atrybutów na elemencie i ogromny tekst: część pominięta z uwagą',
      () {
        final attrs = [for (var k = 0; k < 250; k++) ' a$k=""'].join();
        final d = readPptx(
          pptxOf([
            TestSlide(
              '${shape(para('Pierwszy'), ph: _title)}${'<x$attrs/>' * 20000}',
            ),
            TestSlide(shape(para('Drugi'), ph: _title)),
            TestSlide(
              shape('<a:p><a:r><a:t>${'x' * (17 << 20)}</a:t></a:r></a:p>'),
            ),
            TestSlide(shape(para('Czwarty'), ph: _title)),
          ]),
        );
        expect(d.problem, isNull);
        expect(describe(d), ['#2', 'H:Drugi', '#4', 'H:Czwarty']);
        expect(d.notices, contains(DocNotice.truncated));
      },
    );

    test(
      'ten sam duży slajd tysiące razy: koniec na limicie wszystkich części',
      () {
        final watch = Stopwatch()..start();
        final d = readPptx(
          pptxOf([
            TestSlide('${shape(para('Duży'), ph: _title)}${'<a:x/>' * 390000}'),
          ], order: List.filled(10000, 1)),
        );
        expect(d.problem, isNull);
        expect(d.blocks.first, isA<DocSlide>());
        expect(d.blocks.whereType<DocSlide>().length, lessThan(100));
        expect(d.notices, contains(DocNotice.truncated));
        // Bez limitu wszystkich części: blisko minuty (do końca budżetu rozpakowania).
        expect(watch.elapsed, lessThan(const Duration(seconds: 25)));
        // Pomiar do raportu.
        // ignore: avoid_print
        print(
          'pptx ten sam slajd 10 000 razy: ${watch.elapsedMilliseconds} ms',
        );
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test('ponad limit slajdów: początek z uwagą', () {
      presentationSlideLimit = 50;
      addTearDown(() => presentationSlideLimit = maxPresentationSlides);
      final slides = [
        for (var i = 0; i < 53; i++)
          TestSlide(shape(para('S$i'), ph: _title), layout: null),
      ];
      final d = readPptx(pptxOf(slides));
      expect(d.blocks.whereType<DocSlide>(), hasLength(50));
      expect(d.notices, contains(DocNotice.truncated));
    });
  });
}
