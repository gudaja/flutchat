// Małe dokumenty PDF do testów, składane w pamięci (bez plików w repozytorium). Czcionka to
// Helvetica z czternastu podstawowych, którą PDFium ma wbudowaną: tekst da się rysować,
// szukać i zaznaczać bez czcionek systemu.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/preview/pdf/pdf_engine.dart';
import 'package:pdfrx/pdfrx.dart';

/// Strona: wymiary w punktach, wiersze tekstu i linki.
final class SamplePage {
  const SamplePage({
    this.lines = const [],
    this.width = 595,
    this.height = 842,
    this.links = const [],
  });

  final List<String> lines;
  final double width;
  final double height;
  final List<SampleLink> links;
}

/// Link na stronie: do adresu ([uri]) albo do strony ([page], od 0). Prostokąt w punktach
/// od lewego dolnego rogu.
final class SampleLink {
  const SampleLink.uri(this.uri, this.rect) : page = null;
  const SampleLink.page(int this.page, this.rect) : uri = null;

  final String? uri;
  final int? page;
  final List<double> rect;
}

/// Pozycja spisu treści: tytuł, strona (od 0) i dzieci.
final class SampleOutline {
  const SampleOutline(this.title, this.page, [this.children = const []]);

  final String title;
  final int page;
  final List<SampleOutline> children;
}

/// Tekst w nawiasach PDF (tylko ASCII).
String _pdfString(String text) =>
    '(${text.replaceAll(r'\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)')})';

/// Dokument z [pages] i opcjonalnym spisem treści.
Uint8List samplePdf(
  List<SamplePage> pages, {
  List<SampleOutline> outline = const [],
}) {
  final objects = <String>[];
  int add(String body) {
    objects.add(body);
    return objects.length;
  }

  // 1: katalog, 2: drzewo stron, 3: czcionka; uzupełniane na końcu.
  add('');
  add('');
  add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  final pageIds = <int>[];
  final pending = <int, SamplePage>{};
  for (final page in pages) {
    final content = StringBuffer(
      'BT /F1 18 Tf 24 TL 72 ${page.height - 72} Td ',
    );
    for (final line in page.lines) {
      content.write('${_pdfString(line)} Tj T* ');
    }
    content.write('ET');
    final text = content.toString();
    final contentId = add(
      '<< /Length ${text.length} >>\nstream\n$text\nendstream',
    );
    final pageId = add('');
    pageIds.add(pageId);
    pending[pageId] = page;
    objects[pageId - 1] =
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${page.width} ${page.height}] '
        '/Contents $contentId 0 R /Resources << /Font << /F1 3 0 R >> >> ANNOTS >>';
  }
  // Linki: strony docelowe są znane dopiero teraz.
  for (final MapEntry(key: pageId, value: page) in pending.entries) {
    final annots = <int>[];
    for (final link in page.links) {
      final rect = link.rect.join(' ');
      final action = link.uri != null
          ? '/A << /S /URI /URI ${_pdfString(link.uri!)} >>'
          : '/Dest [${pageIds[link.page!]} 0 R /XYZ null null null]';
      annots.add(
        add(
          '<< /Type /Annot /Subtype /Link /Rect [$rect] /Border [0 0 0] $action >>',
        ),
      );
    }
    objects[pageId - 1] = objects[pageId - 1].replaceFirst(
      'ANNOTS',
      annots.isEmpty
          ? ''
          : '/Annots [${annots.map((id) => '$id 0 R').join(' ')}]',
    );
  }
  var outlineRef = '';
  if (outline.isNotEmpty) {
    final root = add('');
    List<int> build(List<SampleOutline> items, int parent) {
      final ids = [for (final _ in items) add('')];
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final children = build(item.children, ids[i]);
        objects[ids[i] - 1] =
            '<< /Title ${_pdfString(item.title)} /Parent $parent 0 R '
            '/Dest [${pageIds[item.page]} 0 R /XYZ null null null]'
            '${i > 0 ? ' /Prev ${ids[i - 1]} 0 R' : ''}'
            '${i < items.length - 1 ? ' /Next ${ids[i + 1]} 0 R' : ''}'
            '${children.isEmpty ? '' : ' /First ${children.first} 0 R /Last ${children.last} 0 R /Count ${children.length}'} >>';
      }
      return ids;
    }

    final top = build(outline, root);
    objects[root - 1] =
        '<< /Type /Outlines /First ${top.first} 0 R /Last ${top.last} 0 R /Count ${top.length} >>';
    outlineRef = ' /Outlines $root 0 R /PageMode /UseOutlines';
  }
  objects[0] = '<< /Type /Catalog /Pages 2 0 R$outlineRef >>';
  objects[1] =
      '<< /Type /Pages /Kids [${pageIds.map((id) => '$id 0 R').join(' ')}] '
      '/Count ${pageIds.length} >>';

  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(latin1.encode(out.toString()));
}

/// Sześć stron ze spisem treści i linkami (do adresu i do strony 5). Rozdziały leżą daleko
/// od końca: przeglądarka przy końcu dokumentu woli numer ostatniej strony.
Uint8List richSamplePdf() => samplePdf(
  [
    const SamplePage(
      lines: ['Raport kwartalny', 'Wstep do dokumentu', 'Zobacz example.org'],
      links: [
        SampleLink.uri('https://example.org/raport', [72, 700, 300, 730]),
        SampleLink.page(4, [72, 650, 300, 680]),
      ],
    ),
    const SamplePage(lines: ['Rozdzial pierwszy', 'Szukane slowo kiwi']),
    const SamplePage(lines: ['Wypelnienie A']),
    const SamplePage(lines: ['Wypelnienie B']),
    const SamplePage(lines: ['Rozdzial drugi', 'Jeszcze raz kiwi']),
    const SamplePage(lines: ['Zakonczenie']),
  ],
  outline: const [
    SampleOutline('Wstep', 0),
    SampleOutline('Rozdzialy', 1, [
      SampleOutline('Rozdzial pierwszy', 1),
      SampleOutline('Rozdzial drugi', 4),
    ]),
  ],
);

/// Dokument z [count] stronami (numer strony w treści).
Uint8List manyPagesPdf(int count) => samplePdf([
  for (var i = 1; i <= count; i++)
    SamplePage(lines: ['Strona $i', 'Tekst strony numer $i']),
]);

/// Spis treści z cyklem: druga pozycja wskazuje pierwszą jako następną (A → B → A). Zamiana
/// `/Prev` na `/Next` ma tę samą długość, więc tablica xref zostaje poprawna.
Uint8List cyclicOutlinePdf() {
  final text = latin1.decode(
    samplePdf(
      const [
        SamplePage(lines: ['Cykl w spisie']),
      ],
      outline: const [SampleOutline('Pierwsza', 0), SampleOutline('Druga', 0)],
    ),
  );
  final prev = RegExp(r'/Prev (\d+) 0 R').firstMatch(text)!;
  final cyclic = text.replaceRange(
    prev.start,
    prev.end,
    '/Next ${prev.group(1)} 0 R',
  );
  return Uint8List.fromList(latin1.encode(cyclic));
}

/// Spis treści zagnieżdżony na [depth] poziomów.
Uint8List deepOutlinePdf(int depth) {
  var node = SampleOutline('Poziom $depth', 0);
  for (var i = depth - 1; i >= 1; i--) {
    node = SampleOutline('Poziom $i', 0, [node]);
  }
  return samplePdf(
    const [
      SamplePage(lines: ['Gleboki spis']),
    ],
    outline: [node],
  );
}

/// Jedna strona A0 (841 × 1189 mm).
Uint8List a0Pdf() => samplePdf(const [
  SamplePage(lines: ['Plakat A0'], width: 2384, height: 3370),
]);

/// Prawidłowy początek i obcięty koniec (bez tablicy xref).
Uint8List truncatedPdf() {
  final full = manyPagesPdf(3);
  return Uint8List.sublistView(full, 0, full.length * 2 ~/ 3);
}

/// Nagłówek `%PDF-1.7`, a po nim losowe bajty.
Uint8List garbagePdf({int length = 64 * 1024, int seed = 47}) {
  final random = Random(seed);
  final header = latin1.encode('%PDF-1.7\n');
  return Uint8List.fromList([
    ...header,
    for (var i = header.length; i < length; i++) random.nextInt(256),
  ]);
}

/// Dokument zaszyfrowany AES-256 z hasłem użytkownika [samplePassword]
/// (`test/fixtures/pdf/README.md`).
Uint8List passwordPdf() =>
    File('test/fixtures/pdf/password-aes256.pdf').readAsBytesSync();

/// Hasło pliku testowego, nie sekret.
const samplePassword = 'kiwi-47';

/// Uruchamia PDFium i jego wątek roboczy w prawdziwym czasie, przed testami widżetów
/// (`setUpAll`). Inaczej wątek powstałby w udawanym czasie pierwszego testu, a odpowiedzi
/// dla następnych testów trafiałyby do jego zatrzymanej kolejki.
Future<void> warmUpPdfEngine() async {
  await ensurePdfEngine();
  final document = await PdfDocument.openData(
    samplePdf(const [
      SamplePage(lines: ['rozgrzewka']),
    ]),
    sourceName: 'rozgrzewka',
  );
  await document.pages.first.loadStructuredText();
  await document.pages.first.loadLinks();
  (await document.pages.first.render(width: 8, height: 8))?.dispose();
  await document.loadOutline();
  await document.dispose();
}
