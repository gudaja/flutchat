// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/presentation/odp_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'presentation_fixtures.dart';

const _lists =
    '<text:list-style style:name="L1">'
    '<text:list-level-style-bullet text:level="1" text:bullet-char="●"/>'
    '<text:list-level-style-bullet text:level="2" text:bullet-char="–"/>'
    '</text:list-style>'
    '<text:list-style style:name="L2">'
    '<text:list-level-style-number text:level="1" style:num-format="1" style:num-suffix="."/>'
    '<text:list-level-style-number text:level="2" style:num-format="a" style:num-suffix=")"/>'
    '</text:list-style>';

String _p(String text, [String style = '']) =>
    '<text:p${style.isEmpty ? '' : ' text:style-name="$style"'}>$text</text:p>';

String _item(String content) => '<text:list-item>$content</text:list-item>';

void main() {
  group('odp', () {
    test('slajdy po kolei, tytuł, ukryty slajd, symbole zastępcze pominięte', () {
      final d = readOdp(
        odpOf(
          [
            '${odpFrame(_p('Wstęp'), cls: 'title', x: 2, y: 1)}${odpFrame('', cls: 'subtitle', x: 2, y: 5, extra: ' presentation:placeholder="true"')}',
            '${odpFrame(_p('Ukryty'), cls: 'title', x: 2, y: 1)}${odpFrame(_p('Treść'), cls: 'outline', x: 2, y: 5)}',
            odpFrame(_p('Bez tytułu'), x: 2, y: 3),
          ],
          pageAttrs: ['', ' draw:style-name="dp2"'],
          autoStyles:
              '<style:style style:name="dp2" style:family="drawing-page">'
              '<style:drawing-page-properties presentation:visibility="hidden"/></style:style>',
        ),
      );
      expect(d.problem, isNull);
      expect(describe(d), [
        '#1',
        'H:Wstęp',
        '#2 ukryty',
        'H:Ukryty',
        'Treść',
        '#3 bez tytułu',
        'Bez tytułu',
      ]);
      expect(d.outline.map((e) => e.title), ['Wstęp', 'Ukryty', '']);
    });

    test('kolejność ramek z położenia, grupy, data i numer strony pominięte', () {
      final d = readOdp(
        odpOf([
          '${odpFrame(_p('Stopka'), x: 2, y: 15)}${odpFrame(_p('Prawa'), x: 14, y: 5)}${odpFrame(_p('Lewa'), x: 2, y: 5.2)}<draw:g><draw:custom-shape svg:x="9cm" svg:y="12cm" svg:width="4cm" svg:height="1cm">${_p('Grupa B')}</draw:custom-shape><draw:custom-shape svg:x="2cm" svg:y="12cm" svg:width="4cm" svg:height="1cm">${_p('Grupa A')}</draw:custom-shape></draw:g>${odpFrame(_p('7'), cls: 'page-number', x: 20, y: 18)}${odpFrame(_p('Tytuł'), cls: 'title', x: 2, y: 1)}',
        ]),
      );
      expect(describe(d), [
        '#1',
        'H:Tytuł',
        'Lewa',
        'Prawa',
        'Grupa A',
        'Grupa B',
        'Stopka',
      ]);
    });

    test('listy: wypunktowanie i numeracja z poziomami, style tekstu', () {
      final d = readOdp(
        odpOf(
          [
            odpFrame(
              '<text:list text:style-name="L1">'
              '${_item('${_p('Punkt z <text:span text:style-name="T1">pogrubieniem</text:span>')}'
              '<text:list>${_item(_p('Podpunkt'))}</text:list>')}'
              '${_item(_p('Drugi punkt'))}</text:list>'
              '<text:list text:style-name="L2">${_item(_p('Jeden'))}${_item('${_p('Dwa')}<text:list>${_item(_p('A'))}${_item(_p('B'))}</text:list>')}'
              '${_item(_p('Trzy'))}</text:list>'
              '<text:list>${_item(_p('Bez stylu'))}</text:list>',
              cls: 'outline',
              x: 1,
              y: 1,
            ),
          ],
          autoStyles:
              '<style:style style:name="T1" style:family="text"><style:text-properties fo:font-weight="bold"/></style:style>'
              '$_lists',
        ),
      );
      expect(describe(d).skip(1), [
        '● Punkt z pogrubieniem',
        '  – Podpunkt',
        '● Drugi punkt',
        '1. Jeden',
        '2. Dwa',
        '  a) A',
        '  b) B',
        '3. Trzy',
        '• Bez stylu',
      ]);
      final first = d.blocks[1] as DocParagraph;
      expect(first.runs.map((r) => (r.text, r.has(DocStyle.bold))), [
        ('Punkt z ', false),
        ('pogrubieniem', true),
      ]);
    });

    test('lista z wzorca ramki zarysu (styl prezentacji z rodzicem)', () {
      final d = readOdp(
        odpOf(
          [
            odpFrame(
              '<text:list>${_item(_p('Z wzorca'))}</text:list>',
              cls: 'outline',
              x: 1,
              y: 1,
              extra: ' presentation:style-name="pr1"',
            ),
          ],
          autoStyles: '<style:style style:name="pr1" style:family="presentation" style:parent-style-name="Default-outline1"/>',
          styles:
              '<style:style style:name="Default-outline1" style:family="presentation"><style:graphic-properties>'
              '<text:list-style style:name="Default-outline1"><text:list-level-style-bullet text:level="1" text:bullet-char="■"/></text:list-style>'
              '</style:graphic-properties></style:style>',
        ),
      );
      expect(describe(d).skip(1), ['■ Z wzorca']);
    });

    test('własności akapitu nie przechodzą na następny', () {
      final d = readOdp(
        odpOf(
          [
            odpFrame(
              '${_p('<text:span text:style-name="T1">Gruby</text:span>', 'P1')}${_p('Zwykły')}',
              x: 1,
              y: 1,
            ),
            odpFrame(_p('Następna ramka'), x: 1, y: 5),
          ],
          autoStyles:
              '<style:style style:name="T1" style:family="text"><style:text-properties fo:font-weight="bold"/></style:style>'
              '<style:style style:name="P1" style:family="paragraph"><style:paragraph-properties style:writing-mode="rl-tb"/>'
              '<style:text-properties fo:font-style="italic"/></style:style>',
        ),
      );
      final ps = d.blocks.whereType<DocParagraph>().toList();
      expect(ps.map((p) => p.text), ['Gruby', 'Zwykły', 'Następna ramka']);
      expect(ps[0].runs.single.style, DocStyle.bold | DocStyle.italic);
      expect(ps[0].rtl, isTrue);
      expect(ps[1].runs.single.style, 0);
      expect(ps[1].rtl, isFalse);
      expect(ps[2].runs.single.style, 0);
    });

    test('tabela ze scaleniem, obraz z pliku i z sieci, link do slajdu', () {
      final png = pngHeader(8, 8);
      final d = readOdp(
        odpOf(
          [
            '${odpFrame('<table:table><table:table-column table:number-columns-repeated="3"/><table:table-row><table:table-cell table:number-columns-spanned="2">${_p('Scalone')}</table:table-cell><table:covered-table-cell/><table:table-cell>${_p('C')}</table:table-cell></table:table-row><table:table-row><table:table-cell>${_p('A2')}</table:table-cell><table:table-cell>${_p('B2')}</table:table-cell><table:table-cell>${_p('C2')}</table:table-cell></table:table-row></table:table>', x: 1, y: 2, textBox: false)}${odpFrame('<draw:image xlink:href="Pictures/a.png"/><svg:title>Tytuł obrazu</svg:title><svg:desc>Opis obrazu</svg:desc>', x: 1, y: 8, textBox: false)}${odpFrame('<draw:image xlink:href="https://192.0.2.1/x.png"/>', x: 1, y: 12, textBox: false)}${odpFrame(_p('Idź do <text:a xlink:href="#page2">drugiego</text:a> i <text:a xlink:href="https://example.com">strony</text:a>'), x: 1, y: 16)}',
            odpFrame(_p('Cel'), cls: 'title', x: 1, y: 1),
          ],
          extra: {'Pictures/a.png': png},
        ),
      );
      expect(describe(d), [
        '#1 bez tytułu',
        'T:Scalone|C;A2|B2|C2',
        'IMG:Opis obrazu',
        'IMG: (external)',
        'Idź do drugiego i strony',
        '#2',
        'H:Cel',
      ]);
      final runs = (d.blocks[4] as DocParagraph).runs;
      expect(runs.map((r) => r.link), [
        null,
        '#page:page2',
        null,
        'https://example.com',
      ]);
      expect(d.anchors['page:page2'], 5);
    });

    test('obraz zapisany w treści (binary-data)', () {
      final png = base64.encode(pngHeader(4, 4));
      final d = readOdp(
        odpOf([
          odpFrame(
            '<draw:image><office:binary-data>$png</office:binary-data></draw:image><svg:desc>W treści</svg:desc>',
            x: 1,
            y: 1,
            textBox: false,
          ),
        ]),
      );
      final image = d.blocks.whereType<DocImage>().single;
      expect(image.issue, isNull);
      expect(image.alt, 'W treści');
    });

    test('wykres z tabelą danych i bez niej, notatki prelegenta', () {
      const chart =
          '<office:document-content $odpNs><office:body><office:chart><chart:chart>'
          '<chart:title><text:p>Sprzedaż</text:p></chart:title><chart:plot-area/>'
          '<table:table table:name="local-table"><table:table-header-rows><table:table-row>'
          '<table:table-cell><text:p/></table:table-cell><table:table-cell><text:p>Północ</text:p></table:table-cell></table:table-row></table:table-header-rows>'
          '<table:table-rows><table:table-row><table:table-cell><text:p>Styczeń</text:p></table:table-cell>'
          '<table:table-cell office:value-type="float" office:value="10"><text:p>10</text:p></table:table-cell></table:table-row></table:table-rows>'
          '</table:table></chart:chart></office:chart></office:body></office:document-content>';
      const empty =
          '<office:document-content $odpNs><office:body><office:chart><chart:chart>'
          '<chart:plot-area/></chart:chart></office:chart></office:body></office:document-content>';
      final d = readOdp(
        odpOf(
          [
            '${odpFrame('<draw:object xlink:href="./Object 1"/>', x: 1, y: 1, textBox: false)}${odpFrame('<draw:object xlink:href="./Object 2"/><svg:title>Pusty</svg:title>', x: 1, y: 9, textBox: false)}<presentation:notes>${odpFrame('', cls: 'page', textBox: false)}${odpFrame(_p('Notatka.'), cls: 'notes', x: 1, y: 1)}</presentation:notes>',
          ],
          extra: {'Object 1/content.xml': chart, 'Object 2/content.xml': empty},
        ),
      );
      expect(describe(d), [
        '#1 bez tytułu',
        'F:chart:Sprzedaż +dane',
        'T:|Północ;Styczeń|10',
        'F:chart:Pusty',
        'N:Notatka.',
      ]);
    });

    test(
      'pole tekstowe, kształt i grupa na stronie notatek idą z notatkami',
      () {
        final d = readOdp(
          odpOf([
            [
              odpFrame(_p('Tytuł'), cls: 'title', x: 1, y: 1),
              '<presentation:notes>',
              '<draw:page-thumbnail presentation:class="page"/>',
              odpFrame(_p('Notatka.'), cls: 'notes', x: 1, y: 10),
              odpFrame(_p('Pole w notatkach.'), x: 1, y: 20),
              '<draw:custom-shape>${_p('Kształt.')}</draw:custom-shape>',
              '<draw:g>${odpFrame(_p('W grupie.'), x: 1, y: 22)}</draw:g>',
              odpFrame(_p('Nagłówek'), cls: 'header', x: 1, y: 0),
              odpFrame(_p('Stopka'), cls: 'footer', x: 1, y: 27),
              odpFrame(_p('1.01.2026'), cls: 'date-time', x: 1, y: 27),
              odpFrame(
                _p('<text:page-number>1</text:page-number>'),
                cls: 'page-number',
                x: 1,
                y: 27,
              ),
              '</presentation:notes>',
            ].join(),
            [
              odpFrame(_p('Drugi'), cls: 'title', x: 1, y: 1),
              '<presentation:notes>',
              odpFrame(
                _p('Kliknij, aby dodać notatki'),
                cls: 'notes',
                x: 1,
                y: 10,
                extra: ' presentation:placeholder="true"',
              ),
              odpFrame(_p('Tylko pole tekstowe.'), x: 1, y: 20),
              '</presentation:notes>',
            ].join(),
          ]),
        );
        expect(describe(d), [
          '#1',
          'H:Tytuł',
          'N:Notatka./Pole w notatkach./Kształt./W grupie.',
          '#2',
          'H:Drugi',
          'N:Tylko pole tekstowe.',
        ]);
      },
    );

    test('plik z hasłem, uszkodzony, zip bez prezentacji', () {
      final encrypted = odpOf(
        [odpFrame(_p('X'), x: 1, y: 1)],
        manifest:
            '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">'
            '<manifest:file-entry manifest:full-path="content.xml"><manifest:encryption-data/></manifest:file-entry>'
            '</manifest:manifest>',
      );
      expect(readOdp(encrypted).problem, DocProblem.encrypted);
      final good = odpOf([odpFrame(_p('X'), x: 1, y: 1)]);
      expect(
        readOdp(Uint8List.sublistView(good, 0, good.length ~/ 2)).problem,
        DocProblem.corrupted,
      );
      expect(
        readOdp(zipOf({'content.xml': '<a/>'})).problem,
        DocProblem.corrupted,
      );
    });

    test(
      'tekst pocięty komentarzami na milion kawałków: cały, w kilka sekund',
      () {
        final watch = Stopwatch()..start();
        final d = readOdp(
          odpOf([odpFrame(_p('${'a<!---->' * 1000000}b'), x: 1, y: 1)]),
        );
        expect(d.problem, isNull);
        final text = d.blocks
            .whereType<DocParagraph>()
            .map((p) => p.text)
            .join();
        expect(text.length, 1000001);
        // Sklejanie po kawałku trwało minuty.
        expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test('ten sam wykres w tysiącach ramek: koniec na limicie wszystkich części', () {
      const chart =
          '<office:document-content $odpNs><office:body><office:chart><chart:chart>';
      final frame = odpFrame(
        '<draw:object xlink:href="./Object 1"/>',
        x: 1,
        y: 1,
        textBox: false,
      );
      final watch = Stopwatch()..start();
      final d = readOdp(
        odpOf(
          [frame * 100000],
          extra: {
            'Object 1/content.xml':
                '$chart${'<x/>' * 390000}</chart:chart></office:chart></office:body></office:document-content>',
          },
        ),
      );
      expect(d.problem, isNull);
      expect(d.notices, contains(DocNotice.truncated));
      // Bez limitu wszystkich części: blisko minuty (do końca budżetu rozpakowania).
      expect(watch.elapsed, lessThan(const Duration(seconds: 25)));
      // Pomiar do raportu.
      // ignore: avoid_print
      print('odp ten sam wykres 100 000 razy: ${watch.elapsedMilliseconds} ms');
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('lista w liście 10 000 razy i 5000 slajdów', () {
      final deep =
          '${'<text:list><text:list-item>' * 10000}${_p('Na dnie')}${'</text:list-item></text:list>' * 10000}';
      final d = readOdp(odpOf([odpFrame(deep, x: 1, y: 1)]));
      expect(d.problem, isNull);
      final pages = [
        for (var i = 0; i < 5000; i++)
          '${odpFrame(_p('Slajd $i'), cls: 'title', x: 1, y: 1)}${odpFrame(_p('Treść $i'), x: 1, y: 5)}',
      ];
      final watch = Stopwatch()..start();
      var steps = 0;
      DocDocument? last;
      for (final step in odpSteps(odpOf(pages))) {
        steps++;
        if (step != null) last = step;
      }
      expect(last!.blocks.whereType<DocSlide>(), hasLength(5000));
      expect(steps, greaterThan(5000));
      // Pomiar do raportu.
      // ignore: avoid_print
      print('odp 5000 slajdów: ${watch.elapsedMilliseconds} ms');
    });
  });
}
