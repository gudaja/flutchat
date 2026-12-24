// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutchat/src/preview/document/document_builder.dart';
import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/document/epub_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// Archiwum zip z części [parts] (napisy w UTF-8 albo bajty); `mimetype` bez kompresji.
Uint8List _zip(Map<String, Object> parts) {
  final archive = Archive();
  parts.forEach((name, content) {
    final bytes = content is String
        ? utf8.encode(content)
        : Uint8List.fromList(content as List<int>);
    final file = ArchiveFile.bytes(name, bytes);
    if (name == 'mimetype') file.compression = CompressionType.none;
    archive.add(file);
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _container =
    '<?xml version="1.0"?>'
    '<container version="1.0" '
    'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
    '<rootfiles><rootfile full-path="OEBPS/content.opf" '
    'media-type="application/oebps-package+xml"/></rootfiles></container>';

/// Pozycja manifestu: identyfikator, adres, typ, właściwości.
typedef _M = (String id, String href, String type, String? properties);

/// Książka epub z plikami [files] (ścieżki względem `OEBPS/`).
Uint8List _book({
  required List<_M> manifest,
  required List<String> spine,
  required Map<String, Object> files,
  String title = 'Tytuł książki',
  String meta = '',
  String spineAttributes = '',
  Map<String, Object> extra = const {},
}) {
  final items = manifest
      .map(
        (m) =>
            '<item id="${m.$1}" href="${m.$2}" media-type="${m.$3}"'
            '${m.$4 == null ? '' : ' properties="${m.$4}"'}/>',
      )
      .join();
  final refs = spine.map((id) => '<itemref idref="$id"/>').join();
  final opf =
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
      'unique-identifier="uid">'
      '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
      '<dc:identifier id="uid">x</dc:identifier>'
      '<dc:title>$title</dc:title>$meta</metadata>'
      '<manifest>$items</manifest>'
      '<spine$spineAttributes>$refs</spine></package>';
  return _zip({
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml': _container,
    'OEBPS/content.opf': opf,
    for (final e in files.entries) 'OEBPS/${e.key}': e.value,
    ...extra,
  });
}

String _xhtml(String body, {String html = '', String bodyAttrs = ''}) =>
    '<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html>\n'
    '<html xmlns="http://www.w3.org/1999/xhtml" '
    'xmlns:epub="http://www.idpf.org/2007/ops"$html>\n'
    '<head><title>Nie pokazywać</title>'
    '<style>p { color: red; }</style></head>\n'
    '<body$bodyAttrs>\n$body\n</body></html>';

/// Minimalny PNG [w]×[h] (sam nagłówek wystarcza do rozpoznania).
Uint8List _png(int w, int h, {int padding = 16}) {
  final b = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(const [0, 0, 0, 13])
    ..add('IHDR'.codeUnits);
  void be32(int v) =>
      b.add([v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255]);
  be32(w);
  be32(h);
  b
    ..add(const [8, 6, 0, 0, 0])
    ..add(Uint8List(padding));
  return b.toBytes();
}

/// Odczyt przez kroki: na końcu dokładnie jeden dokument, przed nim same null.
DocDocument _read(Uint8List bytes, {void Function(int nulls)? onNulls}) {
  final steps = epubSteps(bytes).toList();
  expect(steps, isNotEmpty);
  expect(steps.last, isNotNull);
  expect(steps.where((s) => s != null), hasLength(1));
  onNulls?.call(steps.length - 1);
  return steps.last!;
}

List<DocParagraph> _paragraphs(DocDocument doc) =>
    doc.blocks.whereType<DocParagraph>().toList();

DocParagraph _paragraph(DocDocument doc, String text) =>
    _paragraphs(doc).firstWhere((p) => p.text.contains(text));

List<String> _texts(DocDocument doc) =>
    _paragraphs(doc).map((p) => p.text).toList();

const _nav =
    '<nav epub:type="toc" id="toc"><h1>Spis</h1><ol>'
    '<li><a href="ch1.xhtml">Rozdział &#8222;pierwszy&#8221;</a>'
    '<ol><li><a href="ch1.xhtml#s1">Podrozdział 1.1</a></li></ol></li>'
    '<li><span>Część druga</span><ol>'
    '<li><a href="text/ch2.xhtml#sec">Sekcja &amp; reszta</a></li>'
    '<li><a href="missing.xhtml">Brak</a></li>'
    '</ol></li></ol></nav>'
    '<nav epub:type="landmarks" hidden=""><ol>'
    '<li><a epub:type="cover" href="ch1.xhtml">Okładka</a></li></ol></nav>';

Uint8List _epub3({
  bool coverInFirstChapter = false,
  bool navInSpine = false,
}) => _book(
  manifest: [
    ('ch2', 'text/ch2.xhtml', 'application/xhtml+xml', null),
    ('nav', 'nav.xhtml', 'application/xhtml+xml', 'nav'),
    ('ch1', 'ch1.xhtml', 'application/xhtml+xml', null),
    ('cover', 'images/cover.png', 'image/png', 'cover-image'),
    ('pic', 'images/pic.png', 'image/png', null),
  ],
  spine: [if (navInSpine) 'nav', 'ch1', 'ch2'],
  files: {
    'nav.xhtml': _xhtml(_nav),
    'ch1.xhtml': _xhtml(
      '${coverInFirstChapter ? '<div><img src="images/cover.png" alt="Okładka"/></div>' : ''}'
      '<h1>Rozdział pierwszy</h1>\n'
      '<p>Zobacz <a href="text/ch2.xhtml#sec">sekcję</a> dalej.</p>\n'
      '<h2 id="s1">Podrozdział 1.1</h2>\n'
      '<p>Obraz:</p><p><img src="images/pic.png" alt="Rysunek"/></p>',
    ),
    'text/ch2.xhtml': _xhtml(
      '<h1>Rozdział drugi</h1><p>Wstęp.</p>'
      '<h2 id="sec">Sekcja</h2><p>Treść sekcji z <a href="#top">linkiem</a>.</p>'
      '<p id="top">Koniec.</p>',
    ),
    'images/cover.png': _png(600, 800),
    'images/pic.png': _png(40, 30),
  },
);

void main() {
  test('jak z LibreOffice: wyróżnienia z klas CSS, nagłówki z celów spisu treści', () {
    const css =
        '/* arkusz */ .span2 { font-weight: bold; } .span3{font-style:italic}\n'
        'p.ukryty { display: none } .span4 { text-decoration: underline line-through }\n'
        '@media print { .span1 { font-weight: bold } }\n'
        '.span0 { font-size: 18pt; } div .span5 { font-weight: bold }';
    final doc = _read(
      _book(
        manifest: [
          ('nav', 'nav.xhtml', 'application/xhtml+xml', 'nav'),
          ('s1', 'sections/s1.xhtml', 'application/xhtml+xml', null),
          ('css', 'styles/stylesheet.css', 'text/css', null),
        ],
        spine: ['s1'],
        files: {
          'nav.xhtml': _xhtml(
            '<nav epub:type="toc"><ol><li><a href="sections/s1.xhtml">Tytuł rozdziału</a>'
            '<ol><li><a href="sections/s1.xhtml#p2">Podtytuł</a></li></ol></li></ol></nav>',
          ),
          'styles/stylesheet.css': css,
          'sections/s1.xhtml': _xhtml(
            '<p class="para0"><span class="span0">Tytuł rozdziału</span></p>'
            '<p><span class="span1">Zwykły </span><span class="span2 inna">gruby</span>'
            '<span class="span3"> pochyły</span><span class="span4"> oba</span>'
            '<span class="span5"> nie gruby</span>'
            '<span style="font-weight: 700"> gruby2</span></p>'
            '<p class="ukryty">Ukryty akapit.</p>'
            '<p id="p2">Podtytuł</p><p>Treść.</p>',
          ),
        },
      ),
    );
    expect(doc.problem, isNull);
    final paragraphs = doc.blocks.whereType<DocParagraph>().toList();
    expect(paragraphs.first.text, 'Tytuł rozdziału');
    expect(paragraphs.first.heading, 1);
    final runs = {for (final r in paragraphs[1].runs) r.text.trim(): r.style};
    expect(runs['Zwykły'], 0);
    expect(runs['gruby'], DocStyle.bold);
    expect(runs['pochyły'], DocStyle.italic);
    expect(runs['oba'], DocStyle.underline | DocStyle.strike);
    expect(runs['nie gruby'], 0);
    expect(runs['gruby2'], DocStyle.bold);
    expect(_texts(doc).join(), isNot(contains('Ukryty')));
    final sub = paragraphs.firstWhere((p) => p.text == 'Podtytuł');
    expect(sub.heading, 2);
    expect(paragraphs.last.heading, 0);
  });

  group('epub 3', () {
    test('rozdziały, okładka, tytuł, obraz, linki i spis z nav', () {
      final doc = _read(_epub3());
      expect(doc.problem, isNull);
      expect(doc.title, 'Tytuł książki');
      expect(doc.notices, isEmpty);
      final cover = doc.blocks.first as DocImage;
      expect(cover.bytes, isNotNull);
      expect(cover.width, 600);
      expect(doc.blocks[1], isA<DocPageBreak>());
      expect((doc.blocks[2] as DocParagraph).text, 'Rozdział pierwszy');
      expect((doc.blocks[2] as DocParagraph).heading, 1);
      // Tytuł z <head> i styl nie trafiają do treści.
      expect(_texts(doc).join(), isNot(contains('Nie pokazywać')));
      expect(_texts(doc).join(), isNot(contains('color')));

      final link = _paragraph(doc, 'Zobacz');
      expect(link.text, 'Zobacz sekcję dalej.');
      final run = link.runs.firstWhere((r) => r.text == 'sekcję');
      expect(run.link, '#oebps/text/ch2.xhtml#sec');
      final sec = doc.anchors['oebps/text/ch2.xhtml#sec']!;
      expect((doc.blocks[sec] as DocParagraph).text, 'Sekcja');
      expect(doc.blocks[sec + 1], isA<DocParagraph>());
      final inner = _paragraph(
        doc,
        'Treść sekcji',
      ).runs.firstWhere((r) => r.text == 'linkiem');
      expect(inner.link, '#oebps/text/ch2.xhtml#top');
      expect(doc.anchors['oebps/text/ch2.xhtml#top'], isNotNull);

      final pic = doc.blocks.whereType<DocImage>().toList();
      expect(pic, hasLength(2));
      expect(pic[1].alt, 'Rysunek');
      expect(pic[1].width, 40);

      // Podział strony między rozdziałami, początek rozdziału jako kotwica.
      final ch2 = doc.anchors['oebps/text/ch2.xhtml']!;
      expect(doc.blocks[ch2 - 1], isA<DocPageBreak>());
      expect((doc.blocks[ch2] as DocParagraph).text, 'Rozdział drugi');
      final ch1 = doc.anchors['oebps/ch1.xhtml']!;
      expect((doc.blocks[ch1] as DocParagraph).text, 'Rozdział pierwszy');

      final outline = doc.outline;
      expect(outline.map((e) => e.title).toList(), [
        'Rozdział „pierwszy”',
        'Podrozdział 1.1',
        'Część druga',
        'Sekcja & reszta',
      ]);
      expect(outline.map((e) => e.level).toList(), [0, 1, 0, 1]);
      expect(outline[0].block, ch1);
      expect(outline[1].block, doc.anchors['oebps/ch1.xhtml#s1']);
      expect(
        (doc.blocks[outline[1].block] as DocParagraph).text,
        'Podrozdział 1.1',
      );
      // Nagłówek części bez celu prowadzi tam, gdzie następna pozycja.
      expect(outline[2].block, sec);
      expect(outline[3].block, sec);
    });

    test('okładka pokazana w pierwszym rozdziale nie powtarza się', () {
      final doc = _read(_epub3(coverInFirstChapter: true));
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images, hasLength(2));
      expect(images.first.alt, 'Okładka');
      expect(doc.blocks.first, same(images.first));
    });

    test('nav w spine pokazany jak rozdział, ukryte landmarks pominięte', () {
      final doc = _read(_epub3(navInSpine: true));
      final texts = _texts(doc);
      expect(texts, contains('Spis'));
      expect(texts.any((t) => t.contains('Podrozdział 1.1')), isTrue);
      expect(texts, isNot(contains('Okładka')));
      final item = _paragraph(doc, 'Sekcja & reszta');
      expect(item.isListItem, isTrue);
      expect(item.runs.single.link, '#oebps/text/ch2.xhtml#sec');
      // Link do brakującego pliku nie powstaje.
      expect(_paragraph(doc, 'Brak').runs.single.link, isNull);
      // Spis treści dalej wskazuje rozdziały.
      expect(doc.outline.first.block, doc.anchors['oebps/ch1.xhtml']);
    });

    test('kolejność spine, nie manifestu; brakujące pozycje pominięte', () {
      final doc = _read(
        _book(
          manifest: [
            ('a', 'a.xhtml', 'application/xhtml+xml', null),
            ('b', 'b.xhtml', 'application/xhtml+xml', null),
            ('c', 'c.xhtml', 'application/xhtml+xml', null),
            ('gone', 'gone.xhtml', 'application/xhtml+xml', null),
          ],
          spine: ['c', 'nope', 'a', 'gone', 'b', 'a'],
          files: {
            'a.xhtml': _xhtml('<p>A</p>'),
            'b.xhtml': _xhtml('<p>B</p>'),
            'c.xhtml': _xhtml('<p>C</p>'),
          },
        ),
      );
      expect(_texts(doc), ['C', 'A', 'B']);
      expect(doc.blocks.whereType<DocPageBreak>(), hasLength(2));
      // Bez spisu treści: spis z nagłówków (tu pusty).
      expect(doc.outline, isEmpty);
    });

    test('ten sam obraz w kilku rozdziałach (część zip czytana raz)', () {
      final doc = _read(
        _book(
          manifest: [
            ('a', 'a.xhtml', 'application/xhtml+xml', null),
            ('b', 'b.xhtml', 'application/xhtml+xml', null),
            ('o', 'o.png', 'image/png', 'cover-image'),
          ],
          spine: ['a', 'b'],
          files: {
            'a.xhtml': _xhtml('<p><img src="o.png" alt="1"/></p><p>A</p>'),
            'b.xhtml': _xhtml('<p><img src="o.png" alt="2"/></p><p>B</p>'),
            'o.png': _png(7, 7),
          },
        ),
      );
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images.map((i) => (i.alt, i.width)).toList(), [
        ('1', 7),
        ('2', 7),
      ]);
      expect(images.every((i) => i.bytes != null), isTrue);
    });

    test('bez spisu w książce: spis z nagłówków', () {
      final doc = _read(
        _book(
          manifest: [('a', 'a.xhtml', 'application/xhtml+xml', null)],
          spine: ['a'],
          files: {'a.xhtml': _xhtml('<h1>Jeden</h1><p>x</p><h3>Trzy</h3>')},
        ),
      );
      expect(doc.outline.map((e) => (e.title, e.level, e.block)).toList(), [
        ('Jeden', 0, 0),
        ('Trzy', 2, 2),
      ]);
    });
  });

  group('epub 2', () {
    test('spis NCX, okładka z meta, tytuł', () {
      const ncx =
          '<?xml version="1.0"?>'
          '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">'
          '<head><meta name="dtb:uid" content="x"/></head>'
          '<docTitle><text>Tytuł NCX</text></docTitle>'
          '<navMap>'
          '<navPoint id="p1" playOrder="1"><navLabel><text>Pierwszy</text>'
          '</navLabel><content src="Text/one.html"/>'
          '<navPoint id="p2" playOrder="2"><navLabel><text>Pod&#160;punkt</text>'
          '</navLabel><content src="Text/one.html#deep"/></navPoint>'
          '</navPoint>'
          '<navPoint id="p3" playOrder="3"><navLabel><text>Drugi</text>'
          '<text>Second</text></navLabel>'
          '<content src="Text/two%20b.html"/></navPoint>'
          '</navMap>'
          '<pageList><pageTarget><navLabel><text>1</text></navLabel>'
          '<content src="Text/one.html"/></pageTarget></pageList>'
          '</ncx>';
      final doc = _read(
        _book(
          manifest: [
            ('ncx', 'toc.ncx', 'application/x-dtbncx+xml', null),
            ('one', 'Text/one.html', 'application/xhtml+xml', null),
            ('two', 'Text/two%20b.html', 'application/xhtml+xml', null),
            ('img', 'Images/front.jpg', 'image/png', null),
          ],
          spine: ['one', 'two'],
          spineAttributes: ' toc="ncx"',
          meta: '<meta name="cover" content="img"/>',
          files: {
            'toc.ncx': ncx,
            'Text/one.html': _xhtml(
              '<h1>Jeden</h1><p>a</p><p>b</p><a name="deep"/><p>Głęboko</p>',
            ),
            'Text/two b.html': _xhtml('<h1>Dwa</h1>'),
            'Images/front.jpg': _png(10, 10),
          },
        ),
      );
      expect(doc.problem, isNull);
      expect(doc.blocks.first, isA<DocImage>());
      expect(doc.title, 'Tytuł książki');
      final one = doc.anchors['oebps/text/one.html']!;
      final two = doc.anchors['oebps/text/two b.html']!;
      final deep = doc.anchors['oebps/text/one.html#deep']!;
      expect((doc.blocks[deep] as DocParagraph).text, 'Głęboko');
      expect(doc.outline.map((e) => (e.title, e.level, e.block)).toList(), [
        ('Pierwszy', 0, one),
        ('Pod punkt', 1, deep),
        ('Drugi', 0, two),
      ]);
      expect((doc.blocks[two] as DocParagraph).text, 'Dwa');
    });
  });

  group('XHTML', () {
    DocDocument chapter(
      String body, {
      String html = '',
      String bodyAttrs = '',
    }) => _read(
      _book(
        manifest: [
          ('c', 'c.xhtml', 'application/xhtml+xml', null),
          ('p', 'p.png', 'image/png', null),
        ],
        spine: ['c'],
        files: {
          'c.xhtml': _xhtml(body, html: html, bodyAttrs: bodyAttrs),
          'p.png': _png(5, 5),
        },
      ),
    );

    test('nagłówki, style w tekście, odstępy, br, encje', () {
      final doc = chapter(
        '<h2>  Nagłówek\n  drugi </h2>\n'
        '<p>\n  Tekst <b>gruby</b> <i>kursywa</i><em>!</em> '
        '<u>pod</u><s>skreśl</s>'
        'H<sub>2</sub>O x<sup>2</sup> <code>kod()</code>\n  koniec  </p>'
        '<p>Linia 1<br/>  Linia 2<br></br>Linia 3</p>'
        '<p>&nbsp;&mdash;&ndash;&hellip;&laquo;&raquo;&lsquo;&rsquo;&ldquo;'
        '&rdquo;&bdquo;&copy;&reg;&trade;&middot;&bull;&eacute;&Oacute;'
        '&zacute;&unknown;&amp;nbsp;</p>'
        '<div>Tekst w div <span>i span</span>'
        '<p>akapit w środku</p>ogon</div>'
        '<p>Cytat: <q>krótki</q>.</p>',
      );
      final texts = _texts(doc);
      expect(doc.blocks.first, isA<DocParagraph>());
      final h = doc.blocks.first as DocParagraph;
      expect(h.text, 'Nagłówek drugi');
      expect(h.heading, 2);
      final p = _paragraph(doc, 'Tekst gruby');
      expect(p.text, 'Tekst gruby kursywa! podskreślH2O x2 kod() koniec');
      DocRun run(String t) => p.runs.firstWhere((r) => r.text == t);
      expect(run('gruby').style, DocStyle.bold);
      expect(run('kursywa!').style, DocStyle.italic);
      expect(run('pod').style, DocStyle.underline);
      expect(run('skreśl').style, DocStyle.strike);
      expect(run('2').style, DocStyle.subscript);
      expect(p.runs.where((r) => r.has(DocStyle.superscript)), hasLength(1));
      expect(run('kod()').style, DocStyle.code);
      expect(texts, contains('Linia 1\nLinia 2\nLinia 3'));
      expect(texts, contains(' —–…«»‘’“”„©®™·•éÓź&unknown;&nbsp;'));
      expect(
        texts,
        containsAllInOrder(['Tekst w div i span', 'akapit w środku', 'ogon']),
      );
      expect(texts, contains('Cytat: “krótki”.'));
    });

    test('listy zagnieżdżone, start, type, value, reversed', () {
      final doc = chapter(
        '<ul><li>a</li><li>b<ul><li>b1</li><li><p>b2</p><p>b2 dalej</p></li></ul></li></ul>'
        '<ol start="3"><li>trzy</li><li>cztery<ol type="a"><li>a</li>'
        '<li value="5">e</li><li>f</li></ol></li></ol>'
        '<ol type="I"><li>I</li><li>II</li></ol>'
        '<ol type="i" start="4"><li>iv</li></ol>'
        '<ol reversed="reversed" start="3"><li>r3</li><li>r2</li></ol>',
      );
      final items = _paragraphs(doc).where((p) => p.isListItem).toList();
      expect(items.map((p) => (p.text, p.listLevel, p.listLabel)).toList(), [
        ('a', 0, '•'),
        ('b', 0, '•'),
        ('b1', 1, '•'),
        ('b2', 1, '•'),
        ('b2 dalej', 1, ''),
        ('trzy', 0, '3.'),
        ('cztery', 0, '4.'),
        ('a', 1, 'a.'),
        ('e', 1, 'e.'),
        ('f', 1, 'f.'),
        ('I', 0, 'I.'),
        ('II', 0, 'II.'),
        ('iv', 0, 'iv.'),
        ('r3', 0, '3.'),
        ('r2', 0, '2.'),
      ]);
    });

    test('tabele z nagłówkiem i scaleniami, podpis nad tabelą', () {
      final doc = chapter(
        '<table><caption>Podpis</caption>'
        '<thead><tr><th>A</th><th>B</th><th>C</th></tr></thead>'
        '<tbody><tr><td colspan="2">ab</td><td rowspan="2">c</td></tr>'
        '<tr><td>x</td><td><p>y1</p><p>y2</p></td></tr></tbody></table>'
        '<table><tr><th>H1</th><th>H2</th></tr><tr><th>r</th><td>v</td></tr>'
        '</table>',
      );
      expect((doc.blocks[0] as DocParagraph).text, 'Podpis');
      final t = doc.blocks[1] as DocTable;
      expect(t.columnCount, 3);
      expect(t.rows.map((r) => r.header).toList(), [true, false, false]);
      expect(t.rows[1].cells[0].colSpan, 2);
      expect(t.rows[1].cells[1].rowSpan, 2);
      expect(t.rows[2].cells[1].blocks, hasLength(2));
      final t2 = doc.blocks[2] as DocTable;
      expect(t2.rows.map((r) => r.header).toList(), [true, false]);
    });

    test('pre zachowuje odstępy i nowe linie', () {
      final doc = chapter(
        '<pre>\n  def f():\n      return 1\n\n<code>x  =  2</code></pre>'
        '<p>po</p>',
      );
      final pre = _paragraphs(doc).first;
      expect(pre.preformatted, isTrue);
      expect(pre.text, '  def f():\n      return 1\n\nx  =  2');
      expect(_paragraphs(doc).last.preformatted, isFalse);
    });

    test('rtl dziedziczony z html, body i elementu', () {
      final rtl = chapter(
        '<p>שלום</p><p dir="ltr">ltr</p><div><p>znowu</p></div>',
        html: ' dir="rtl"',
      );
      expect(_paragraph(rtl, 'שלום').rtl, isTrue);
      expect(_paragraph(rtl, 'ltr').rtl, isFalse);
      expect(_paragraph(rtl, 'znowu').rtl, isTrue);
      final body = chapter('<p>a</p>', bodyAttrs: ' dir="rtl"');
      expect(_paragraphs(body).single.rtl, isTrue);
      final table = chapter('<table dir="rtl"><tr><td>x</td></tr></table>');
      expect((table.blocks.single as DocTable).rtl, isTrue);
    });

    test('obraz z sieci nie jest pobierany, javascript bez linku', () {
      final doc = chapter(
        '<p><img src="https://example.com/x.png" alt="Zdalny"/></p>'
        '<p><a href="javascript:alert(1)">js</a> <a href="https://example.com">www</a> '
        '<a href="mailto:a@b.c">mail</a> <a href="file:///etc/passwd">plik</a> '
        '<a href="data:text/html,x">dane</a></p>'
        '<script>document.write("zły")</script><noscript>bez skryptu</noscript>',
      );
      final image = doc.blocks.whereType<DocImage>().single;
      expect(image.issue, DocImageIssue.external);
      expect(image.url, 'https://example.com/x.png');
      expect(image.bytes, isNull);
      expect(image.alt, 'Zdalny');
      expect(doc.notices, contains(DocNotice.externalImages));
      final links = _paragraph(doc, 'js').runs;
      String? linkOf(String t) =>
          links.firstWhere((r) => r.text.contains(t)).link;
      expect(linkOf('js'), isNull);
      expect(linkOf('www'), 'https://example.com');
      expect(linkOf('mail'), 'mailto:a@b.c');
      expect(linkOf('plik'), isNull);
      expect(linkOf('dane'), isNull);
      expect(_texts(doc).join(), isNot(contains('zły')));
      expect(_texts(doc), contains('bez skryptu'));
    });

    test('obrazy svg, data: i brakujące; wzory jako tekst', () {
      final png = base64.encode(_png(3, 4));
      final doc = chapter(
        '<div><svg xmlns="http://www.w3.org/2000/svg" '
        'xmlns:xlink="http://www.w3.org/1999/xlink"><text>nie</text>'
        '<image xlink:href="p.png" width="5" height="5"/></svg></div>'
        '<p><img src="data:image/png;base64,$png" alt="d"/></p>'
        '<p><img src="nie-ma.png" alt="brak"/></p>'
        '<p><img src="../../../../p.png" alt="poza korzeniem"/></p>'
        '<p>Wzór: <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi>'
        '<mo>=</mo><mn>1</mn><annotation>x=1 tex</annotation></math>.</p>',
      );
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images[0].width, 5);
      expect(images[1].width, 3);
      expect(images[1].alt, 'd');
      expect(images[2].issue, DocImageIssue.missing);
      // `../` nie wychodzi poza korzeń archiwum: p.png z korzenia nie istnieje.
      expect(images[3].issue, DocImageIssue.missing);
      expect(_texts(doc).join(), isNot(contains('nie')));
      expect(_texts(doc), contains('Wzór: x=1.'));
      expect(doc.notices, contains(DocNotice.equations));
    });

    test('blockquote wcięty, hr jako podział, przypis noteref', () {
      final doc = chapter(
        '<p>przed</p><hr/><blockquote><p>cytat</p><blockquote>głębiej'
        '</blockquote></blockquote>'
        '<p>tekst<a epub:type="noteref" href="#n1">1</a></p>'
        '<aside epub:type="footnote" id="n1"><p>Przypis.</p></aside>',
      );
      expect(doc.blocks[1], isA<DocPageBreak>());
      expect(_paragraph(doc, 'cytat').indent, 1);
      expect(_paragraph(doc, 'głębiej').indent, 2);
      final ref = _paragraph(doc, 'tekst').runs.last;
      expect(ref.has(DocStyle.noteRef), isTrue);
      expect(ref.link, '#oebps/c.xhtml#n1');
      final n1 = doc.anchors['oebps/c.xhtml#n1']!;
      expect((doc.blocks[n1] as DocParagraph).text, 'Przypis.');
    });
  });

  group('DRM i uszkodzone pliki', () {
    Uint8List simple({Map<String, Object> extra = const {}, Object? chapter}) =>
        _book(
          manifest: [('c', 'c.xhtml', 'application/xhtml+xml', null)],
          spine: ['c'],
          files: {'c.xhtml': chapter ?? _xhtml('<p>Treść</p>')},
          extra: extra,
        );

    String encryption(String algorithm) =>
        '<?xml version="1.0"?>'
        '<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container" '
        'xmlns:enc="http://www.w3.org/2001/04/xmlenc#">'
        '<enc:EncryptedData><enc:EncryptionMethod Algorithm="$algorithm"/>'
        '<enc:CipherData><enc:CipherReference URI="OEBPS/c.xhtml"/>'
        '</enc:CipherData></enc:EncryptedData></encryption>';

    test('szyfrowanie treści to DRM', () {
      final doc = _read(
        simple(
          extra: {
            'META-INF/encryption.xml': encryption(
              'http://www.w3.org/2001/04/xmlenc#aes128-cbc',
            ),
          },
        ),
      );
      expect(doc.problem, DocProblem.drm);
    });

    test('same zaciemnione czcionki: czytane normalnie', () {
      for (final algorithm in [
        'http://www.idpf.org/2008/embedding',
        'http://ns.adobe.com/pdf/enc#RC',
      ]) {
        final doc = _read(
          simple(extra: {'META-INF/encryption.xml': encryption(algorithm)}),
        );
        expect(doc.problem, isNull);
        expect(_texts(doc), ['Treść']);
      }
    });

    test('rights.xml z zaszyfrowaną treścią to DRM', () {
      final random = math.Random(7);
      final garbage = List.generate(4000, (_) => random.nextInt(256));
      garbage[0] = 0x13;
      final doc = _read(
        simple(chapter: garbage, extra: {'META-INF/rights.xml': '<rights/>'}),
      );
      expect(doc.problem, DocProblem.drm);
      // Sam rights.xml przy zwykłej treści nie przeszkadza.
      final plain = _read(simple(extra: {'META-INF/rights.xml': '<rights/>'}));
      expect(plain.problem, isNull);
    });

    test('nie zip, bez kontenera, bez OPF, bez rozdziałów: uszkodzony', () {
      final random = math.Random(1);
      final cases = <Uint8List>[
        Uint8List(0),
        Uint8List.fromList(utf8.encode('to nie jest epub')),
        Uint8List.fromList(List.generate(5000, (_) => random.nextInt(256))),
        _zip({'mimetype': 'application/epub+zip'}),
        _zip({'META-INF/container.xml': _container}),
        _zip({
          'META-INF/container.xml': _container,
          'OEBPS/content.opf': '<package><manifest/><spine/></package>',
        }),
        _zip({'META-INF/container.xml': '<<<>>>&&', 'x': 'y'}),
      ];
      for (final bytes in cases) {
        expect(_read(bytes).problem, DocProblem.corrupted);
      }
    });

    test('obcięty zip i losowe bajty: bez wyjątków', () {
      final full = _epub3();
      final random = math.Random(3);
      for (var cut = 0; cut < full.length; cut += 97) {
        _read(Uint8List.sublistView(full, 0, cut));
      }
      for (var i = 0; i < 30; i++) {
        final copy = Uint8List.fromList(full);
        for (var k = 0; k < 20; k++) {
          copy[random.nextInt(copy.length)] = random.nextInt(256);
        }
        _read(copy);
      }
    });

    test('readDocument z document_work', () {
      final doc = readDocument(_epub3(), DocFileKind.epub);
      expect(doc.problem, isNull);
      expect(doc.title, 'Tytuł książki');
      expect(doc.outline, hasLength(4));
      expect(
        readDocument(Uint8List(10), DocFileKind.epub).problem,
        DocProblem.corrupted,
      );
    });
  });

  group('wrogie pliki', () {
    Uint8List single(
      String body, {
      Map<String, Object> files = const {},
      String meta = '',
      List<_M> more = const [],
    }) => _book(
      manifest: [('c', 'c.xhtml', 'application/xhtml+xml', null), ...more],
      spine: ['c'],
      meta: meta,
      files: {'c.xhtml': _xhtml(body), ...files},
    );

    test('1000 poziomów div i list', () {
      final divs = '${'<div>' * 1000}głęboko${'</div>' * 1000}';
      final lists = '${'<ul><li>x' * 1000}${'</li></ul>' * 1000}';
      final doc = _read(single('$divs$lists<p>po</p>'));
      expect(doc.problem, isNull);
      final items = _paragraphs(doc).where((p) => p.isListItem).toList();
      expect(items, hasLength(1000));
      expect(items.map((p) => p.listLevel).reduce(math.max), maxDocListLevel);
      expect(_texts(doc).first, 'głęboko');
      expect(_texts(doc).last, 'po');
    });

    test('niezamknięte i błędnie zamknięte znaczniki', () {
      final doc = _read(
        single(
          '<p>a<b>b<i>c</p><p>d</b></i></p></div></span>'
          '<p>e<br>f<img src="p.png"><hr>g</p>',
          files: {'p.png': _png(2, 2)},
        ),
      );
      expect(doc.problem, isNull);
      expect(_texts(doc).join('|'), contains('a'));
      expect(_texts(doc).join('|'), contains('g'));
    });

    test('100 tys. akapitów: kroki oddają wątek', () {
      final body = StringBuffer();
      for (var i = 0; i < 100000; i++) {
        body.write('<p>Akapit $i</p>\n');
      }
      var nulls = 0;
      final doc = _read(single(body.toString()), onNulls: (n) => nulls = n);
      expect(_paragraphs(doc), hasLength(100000));
      expect(_paragraphs(doc).last.text, 'Akapit 99999');
      expect(nulls, greaterThan(50));
    });

    test('bomba w obrazie okładki: obraz za duży, tekst przeczytany', () {
      final bomb = BytesBuilder()
        ..add(_png(100, 100))
        ..add(Uint8List(maxDocImageFileBytes + 1024));
      final doc = _read(
        single(
          '<p>Tekst książki</p><p><img src="cover.png" alt="bomba"/></p><p>Dalej</p>',
          files: {'cover.png': bomb.toBytes()},
          meta: '<meta name="cover" content="cov"/>',
          more: [('cov', 'cover.png', 'image/png', null)],
        ),
      );
      expect(doc.problem, isNull);
      final images = doc.blocks.whereType<DocImage>().toList();
      expect(images, isNotEmpty);
      expect(images.every((i) => i.issue == DocImageIssue.tooLarge), isTrue);
      expect(_texts(doc), containsAllInOrder(['Tekst książki', 'Dalej']));
    });

    test('arkusz z tysiącami niezamkniętych komentarzy: bez zawieszenia', () {
      final css = '.g { font-weight: bold } /* zamknięty */ ${'/*a' * 200000}';
      final watch = Stopwatch()..start();
      final doc = _read(
        single(
          '<p><span class="g">gruby</span></p>',
          files: {'s.css': css},
          more: [('s', 's.css', 'text/css', null)],
        ),
      );
      watch.stop();
      expect(_paragraphs(doc).single.runs.single.style, DocStyle.bold);
      // Przed poprawką wyrażenie regularne szukało zamknięcia od każdego `/*` aż do
      // końca arkusza (kilkadziesiąt sekund na megabajt).
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('ścieżki poza korzeniem, pętle zamienników, rootfile absolutny', () {
      const opf =
          '<package xmlns="http://www.idpf.org/2007/opf"><metadata/>'
          '<manifest>'
          '<item id="a" href="../../../evil.xhtml" media-type="application/xhtml+xml"/>'
          '<item id="x" href="x.bin" media-type="application/x-foo" fallback="y"/>'
          '<item id="y" href="y.bin" media-type="application/x-foo" fallback="x"/>'
          '<item id="b" href="/OEBPS/b.xhtml" media-type="application/xhtml+xml"/>'
          '</manifest><spine><itemref idref="x"/><itemref idref="a"/>'
          '<itemref idref="b"/></spine></package>';
      final doc = _read(
        _zip({
          'META-INF/container.xml': _container.replaceFirst(
            'OEBPS/content.opf',
            '/OEBPS/content.opf',
          ),
          'OEBPS/content.opf': opf,
          'evil.xhtml': _xhtml('<p>w korzeniu</p>'),
          'OEBPS/b.xhtml': _xhtml('<p>b</p>'),
        }),
      );
      expect(doc.problem, isNull);
      expect(_texts(doc), ['w korzeniu', 'b']);
    });
  });
}
