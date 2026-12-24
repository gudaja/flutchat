// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'package:flutchat/src/preview/document/document_blocks.dart';
import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';
import '../../room/content/harness.dart' show app, solidPng;
import 'document_fixtures.dart';

final _server = Uri.parse('https://chat.example.com');

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

const _headingStyles =
    '<w:style w:type="paragraph" w:styleId="H1"><w:name w:val="Nagłówek 1"/><w:pPr><w:outlineLvl w:val="0"/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="H2"><w:name w:val="Nagłówek 2"/><w:pPr><w:outlineLvl w:val="1"/></w:pPr></w:style>';

String _h(int level, String text) =>
    wp(text, pPr: '<w:pStyle w:val="H$level"/>');

/// Akapit bieżącego trafienia szukania (klucz z etykietą).
Finder get _currentMatch => find.byWidgetPredicate(
  (w) =>
      w is Text &&
      w.key is GlobalKey &&
      w.key.toString().contains('DocumentPreview.match'),
);

void main() {
  final clipboard = <String>[];
  final links = <String>[];

  setUp(() {
    DocumentWork.runner = _now;
    clipboard.clear();
    links.clear();
  });
  tearDown(() {
    DocumentWork.runner = compute;
    DocumentWork.chunked = kIsWeb;
  });

  Future<void> open(
    WidgetTester tester,
    Uint8List bytes, {
    String name = 'dokument.docx',
    Size size = const Size(900, 700),
    double textScale = 1,
    RcThemeBundle? theme,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final link = '/file-upload/D/$name';
    final media = testMedia(
      testSession(),
      client: FakeMediaClient()..serve(_server.resolve(link), FakeMedia(bytes)),
    );
    // Wymiary i klawiatura ekranowa z widoku testu, skala tekstu z parametru.
    await tester.pumpWidget(
      MediaQuery.fromView(
        view: tester.view,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: app(
              Builder(
                builder: (context) => Center(
                  child: RcButton(
                    onPressed: () => showFilePreview(
                      context,
                      file: PreviewFile(
                        name: name,
                        media: media,
                        link: link,
                        size: bytes.length,
                      ),
                      format: previewFormatFor(name, null)!,
                      onLink: (url, label) => links.add(url),
                    ),
                    child: const Text('otwórz'),
                  ),
                ),
              ),
              theme: theme,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('otwórz'));
    await tester.pumpAndSettle();
  }

  Future<void> key(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool control = false,
    bool shift = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  test('rejestr: docx, docm, odt, rtf, epub i typy z serwera', () {
    for (final name in [
      'a.docx',
      'a.DOCM',
      'a.dotx',
      'a.odt',
      'a.ott',
      'a.rtf',
      'a.epub',
    ]) {
      expect(
        previewFormatFor(name, null),
        isA<DocumentPreviewFormat>(),
        reason: name,
      );
    }
    expect(
      previewFormatFor('bez', 'application/epub+zip'),
      isA<DocumentPreviewFormat>(),
    );
    expect(previewFormatFor('bez', 'text/rtf'), isA<DocumentPreviewFormat>());
    expect(previewFormatFor('stary.doc', null), isNull);
  });

  testWidgets('treść, zdanie o uproszczonym układzie, uwagi, Esc zamyka', (
    tester,
  ) async {
    await open(
      tester,
      docxOf(
        styles: _headingStyles,
        '${_h(1, 'Sprawozdanie')}${wp('Pierwszy akapit.')}'
        '<w:p><w:del w:id="1" w:author="a"><w:r><w:delText>stare</w:delText></w:r></w:del></w:p>',
      ),
    );
    expect(find.text('Sprawozdanie'), findsOneWidget);
    expect(find.text('Pierwszy akapit.'), findsOneWidget);
    expect(find.textContaining('bez układu stron'), findsOneWidget);
    expect(find.textContaining('śledzone zmiany'), findsOneWidget);
    // Nagłówek jest nagłówkiem dla czytnika ekranu.
    expect(
      tester.getSemantics(find.text('Sprawozdanie')),
      matchesSemantics(label: 'Sprawozdanie', isHeader: true),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Sprawozdanie'), findsNothing);
  });

  testWidgets('komunikaty: hasło, stary doc, uszkodzony, DRM', (tester) async {
    final ole = Uint8List(1024)
      ..setAll(0, const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
    await open(tester, ole);
    expect(find.textContaining('stary format Worda'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await open(tester, Uint8List.fromList(List.filled(300, 7)));
    expect(find.textContaining('nie da się odczytać'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await open(
      tester,
      zipOf({
        'mimetype': 'application/epub+zip',
        'META-INF/container.xml': '<container><rootfiles><rootfile full-path="a.opf"/></rootfiles></container>',
        'META-INF/encryption.xml':
            '<encryption xmlns:enc="http://www.w3.org/2001/04/xmlenc#"><enc:EncryptedData>'
            '<enc:EncryptionMethod Algorithm="http://www.w3.org/2001/04/xmlenc#aes128-cbc"/>'
            '<enc:CipherData><enc:CipherReference URI="c.xhtml"/></enc:CipherData></enc:EncryptedData></encryption>',
        'a.opf': '<package/>',
      }),
      name: 'ksiazka.epub',
    );
    expect(find.textContaining('DRM'), findsOneWidget);
  });

  testWidgets('spis treści przewija do nagłówka; linki wewnętrzne i zewnętrzne', (
    tester,
  ) async {
    final body = StringBuffer(_h(1, 'Początek'))
      ..write(
        '<w:p><w:hyperlink w:anchor="koniec"><w:r><w:t>idź na koniec</w:t></w:r></w:hyperlink>'
        '<w:r><w:t xml:space="preserve"> albo </w:t></w:r>'
        '<w:hyperlink r:id="rIdX"><w:r><w:t>strona</w:t></w:r></w:hyperlink></w:p>',
      );
    for (var i = 0; i < 300; i++) {
      body.write(wp('Wypełniacz numer $i.'));
    }
    body
      ..write(_h(2, 'Rozdział drugi'))
      ..write(
        '<w:p><w:bookmarkStart w:id="1" w:name="koniec"/><w:r><w:t>Ostatni akapit.</w:t></w:r></w:p>',
      );
    await open(
      tester,
      docxOf(
        body.toString(),
        styles: _headingStyles,
        externalRels: {'rIdX': 'https://example.com/strona'},
      ),
    );
    expect(find.text('Ostatni akapit.'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Spis treści'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rozdział drugi').last);
    await tester.pumpAndSettle();
    expect(find.text('Ostatni akapit.'), findsOneWidget);
    expect(find.text('Wypełniacz numer 0.'), findsNothing);

    // Home (z fokusem w treści) wraca na początek, link wewnętrzny przewija do
    // zakładki.
    await tester.tap(find.text('Ostatni akapit.'));
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.home);
    expect(find.text('Wypełniacz numer 0.'), findsOneWidget);
    await tester.tap(find.text('idź na koniec'));
    await tester.pumpAndSettle();
    expect(find.text('Ostatni akapit.'), findsOneWidget);

    await key(tester, LogicalKeyboardKey.home);
    // Link z klawiatury: Tab do linku, Enter otwiera drogą linków z wiadomości.
    await tester.tap(find.text('strona'));
    await tester.pumpAndSettle();
    expect(links, ['https://example.com/strona']);
    final link = find.ancestor(
      of: find.text('strona'),
      matching: find.byType(DocLink),
    );
    expect(
      tester.getSemantics(link),
      matchesSemantics(label: 'strona', isLink: true, hasTapAction: true),
    );
  });

  testWidgets('link z klawiatury: Tab i Enter', (tester) async {
    await open(
      tester,
      docxOf(
        externalRels: {'rIdX': 'https://example.com/a'},
        '<w:p><w:r><w:t xml:space="preserve">Zobacz </w:t></w:r>'
        '<w:hyperlink r:id="rIdX"><w:r><w:t>raport</w:t></w:r></w:hyperlink></w:p>',
      ),
    );
    var guard = 0;
    while (FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<DocLink>() ==
            null &&
        guard++ < 30) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(guard, lessThan(30));
    await key(tester, LogicalKeyboardKey.enter);
    expect(links, ['https://example.com/a']);
  });

  testWidgets(
    'szukanie: licznik, Enter, F3, przyciski nie zależą od licznika',
    (tester) async {
      final body = StringBuffer();
      for (var i = 0; i < 200; i++) {
        body.write(wp(i % 50 == 7 ? 'Tu jest igła numer $i.' : 'Akapit $i.'));
      }
      await open(tester, docxOf(body.toString()));
      await key(tester, LogicalKeyboardKey.keyF, control: true);
      final next = find.bySemanticsLabel('Następne trafienie');
      final before = tester.getRect(next);
      await tester.enterText(find.byType(EditableText), 'igła');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('1 z 4'), findsOneWidget);
      expect(tester.getRect(next), before);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('2 z 4'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.f3);
      expect(find.text('3 z 4'), findsOneWidget);
      // Trafienie z dalszej części dokumentu jest na ekranie.
      final rect = tester.getRect(_currentMatch);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(700));
      expect(find.textContaining('igła numer 107'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.f3, shift: true);
      expect(find.text('2 z 4'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'brak takiego');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Brak trafień'), findsOneWidget);
      expect(tester.getRect(next), before);
    },
  );

  testWidgets('klawiatura ekranowa: trafienie zostaje widoczne', (
    tester,
  ) async {
    final body = StringBuffer();
    for (var i = 0; i < 40; i++) {
      body.write(wp(i == 17 ? 'Szukany wyraz tutaj.' : 'Zwykły akapit $i.'));
    }
    await open(tester, docxOf(body.toString()), size: const Size(500, 700));
    await key(tester, LogicalKeyboardKey.keyF, control: true);
    await tester.enterText(find.byType(EditableText), 'szukany');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('1 z 1'), findsOneWidget);
    expect(tester.getRect(_currentMatch).bottom, lessThanOrEqualTo(700));
    expect(tester.getRect(_currentMatch).bottom, greaterThan(400));
    // Klawiatura zasłania dół ekranu.
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final visible = tester.getRect(_currentMatch);
    expect(visible.bottom, lessThanOrEqualTo(700 - 320));
    expect(visible.top, greaterThanOrEqualTo(0));
  });

  testWidgets('powiększanie tekstu przyciskiem i skrótem', (tester) async {
    await open(tester, docxOf(wp('Tekst do powiększenia.')));
    final before = tester.getSize(find.text('Tekst do powiększenia.')).height;
    await tester.tap(find.bySemanticsLabel('Powiększ tekst'));
    await tester.pumpAndSettle();
    expect(find.text('110%'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.equal, control: true);
    expect(find.text('125%'), findsOneWidget);
    final after = tester.getSize(find.text('Tekst do powiększenia.')).height;
    expect(after, greaterThan(before * 1.2));
    await key(tester, LogicalKeyboardKey.digit0, control: true);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('kopiowanie: cały tekst i zaznaczenie przez kilka akapitów', (
    tester,
  ) async {
    await open(
      tester,
      docxOf(
        '${wp('Pierwszy akapit.')}${wp('Drugi akapit.')}'
        '<w:tbl><w:tr><w:tc>${wp('A1')}</w:tc><w:tc>${wp('B1')}</w:tc></w:tr></w:tbl>',
      ),
    );
    await tester.tap(find.bySemanticsLabel('Kopiuj cały tekst'));
    await tester.pumpAndSettle();
    expect(clipboard.last, 'Pierwszy akapit.\nDrugi akapit.\nA1\tB1');
    expect(find.text('Skopiowano cały tekst.'), findsOneWidget);

    // Zaznaczenie myszą od pierwszego do drugiego akapitu.
    final first = tester.getRect(find.text('Pierwszy akapit.'));
    final second = tester.getRect(find.text('Drugi akapit.'));
    final gesture = await tester.startGesture(
      first.centerLeft + const Offset(1, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(second.centerRight - const Offset(1, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.keyC, control: true);
    expect(clipboard.last, 'Pierwszy akapit.\nDrugi akapit.');
  });

  testWidgets('szeroka tabela przewija się w poziomie', (tester) async {
    final row = StringBuffer('<w:tr>');
    for (var c = 0; c < 20; c++) {
      row.write('<w:tc>${wp('Kolumna$c-długa-nazwa')}</w:tc>');
    }
    row.write('</w:tr>');
    await open(
      tester,
      docxOf('<w:tbl>$row$row</w:tbl>'),
      size: const Size(600, 700),
    );
    final horizontal = find.descendant(
      of: find.byType(DocTableView),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
      ),
    );
    final state = tester.state<ScrollableState>(horizontal.first);
    expect(state.position.maxScrollExtent, greaterThan(500));
    expect(
      tester.getSemantics(find.byType(DocTableView)),
      matchesSemantics(label: 'Tabela: wiersze 2, kolumny 20'),
    );
  });

  testWidgets('słowa w komórkach nie łamią się w środku', (tester) async {
    const words = ['Sztuk', 'MMMMMM', 'WWWW@', 'Cena', 'Wymagania'];
    final cells = [
      for (final w in words)
        '<w:tc>${wp(w, rPr: '<w:b/>')}${wp('$w $w $w $w $w $w $w $w $w $w')}</w:tc>',
    ].join();
    await open(
      tester,
      docxOf(
        '<w:tbl><w:tr>$cells</w:tr></w:tbl><w:tbl><w:tr>'
        '${[for (final w in words) '<w:tc>${wp(w, rPr: '<w:b/>')}</w:tc>'].join()}'
        '</w:tr></w:tbl>',
      ),
      size: const Size(360, 700),
    );
    for (final w in words) {
      final found = find.descendant(
        of: find.byType(DocTableView),
        matching: find.byWidgetPredicate(
          (x) => x is RichText && x.text.toPlainText() == w,
        ),
      );
      expect(found, findsNWidgets(2), reason: w);
      for (final e in found.evaluate()) {
        final box = e.renderObject! as RenderParagraph;
        final line = box.getFullHeightForCaret(const TextPosition(offset: 0));
        expect(box.size.height, lessThan(line * 1.5), reason: w);
      }
    }
  });

  testWidgets('wąska tabela wypełnia szerokość tekstu, prawa krawędź widoczna', (
    tester,
  ) async {
    await open(
      tester,
      docxOf(
        '<w:tbl><w:tr><w:tc>${wp('A')}</w:tc><w:tc>${wp('B')}</w:tc></w:tr></w:tbl>',
      ),
      size: const Size(600, 700),
    );
    final horizontal = find.descendant(
      of: find.byType(DocTableView),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
      ),
    );
    final state = tester.state<ScrollableState>(horizontal.first);
    expect(state.position.maxScrollExtent, 0);
    expect(tester.getSize(find.byType(DocTableView)).width, 600 - 2 * 16);
  });

  testWidgets('obraz zdekodowany do szerokości widoku, z opisem; po zamknięciu '
      'zwolniony', (tester) async {
    final png = solidPng(3000, 1000, const Color(0xFF3366CC));
    await open(
      tester,
      docxOf(
        rels: {'rIdI': 'media/a.png'},
        media: {'media/a.png': png},
        '<w:p><w:r><w:drawing><wp:inline><wp:docPr id="1" name="o" descr="Wykres słupkowy"/>'
        '<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:embed="rIdI"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r></w:p>',
      ),
      size: const Size(600, 700),
    );
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as ResizeImage;
    expect(provider.width, lessThanOrEqualTo(600));
    expect(find.bySemanticsLabel('Wykres słupkowy'), findsOneWidget);
    await tester.runAsync(() async {
      await precacheImage(
        provider,
        tester.element(find.byType(Image)),
        onError: (_, _) {},
      );
    });
    await tester.pumpAndSettle();
    final cache = PaintingBinding.instance.imageCache;
    expect(cache.currentSize, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(cache.currentSize, 0);
  });

  testWidgets('320 px przy skali tekstu 2: bez przepełnień', (tester) async {
    await open(
      tester,
      docxOf(
        styles: _headingStyles,
        '${_h(1, 'Bardzo długi nagłówek dokumentu z wieloma słowami')}'
        '${wp('Zwykły akapit z dłuższym tekstem, który zawija się na małym ekranie.')}'
        '${wp('Element', pPr: '<w:ind w:left="5760"/>')}'
        '<w:tbl><w:tr><w:tc>${wp('Komórka z tekstem')}</w:tc><w:tc>${wp('Druga')}</w:tc>'
        '<w:tc>${wp('Trzecia komórka')}</w:tc></w:tr></w:tbl>'
        '${wp('Superkalifragilistycznieexpialidocjusznienajdłuższesłowo')}',
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    // Uwaga o układzie zajmuje mały ekran przy dużym tekście: nagłówek jest niżej.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bardzo długi nagłówek'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.keyF, control: true);
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel('Spis treści'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('akapit od prawej do lewej', (tester) async {
    await open(
      tester,
      docxOf(
        '${wp('שלום עולם', pPr: '<w:bidi/>')}${wp('مرحبا بالعالم')}${wp('Left')}',
      ),
    );
    TextDirection direction(String text) =>
        Directionality.of(tester.element(find.text(text)));
    expect(direction('שלום עולם'), TextDirection.rtl);
    // Bez oznaczenia: kierunek z pierwszej litery.
    expect(direction('مرحبا بالعالم'), TextDirection.rtl);
    expect(direction('Left'), TextDirection.ltr);
  });

  testWidgets('2000 stron: rysowane tylko widoczne bloki, End na koniec', (
    tester,
  ) async {
    final body = StringBuffer();
    for (var i = 0; i < 60000; i++) {
      body.write(wp('Akapit numer $i w bardzo długim dokumencie.'));
    }
    await open(tester, docxOf(body.toString()));
    expect(find.byType(DocParagraphView).evaluate().length, lessThan(200));
    await key(tester, LogicalKeyboardKey.end);
    final last = find.text('Akapit numer 59999 w bardzo długim dokumencie.');
    expect(last, findsOneWidget);
    // Koniec dokumentu przy dolnej krawędzi, poprzednie akapity nad nim (nie pusty
    // ekran pod ostatnim akapitem).
    expect(tester.getRect(last).bottom, greaterThan(550));
    expect(
      find.text('Akapit numer 59990 w bardzo długim dokumencie.'),
      findsOneWidget,
    );
    await key(tester, LogicalKeyboardKey.pageUp);
    expect(tester.takeException(), isNull);
  });

  testWidgets('przypisy pod nagłówkiem „Przypisy”, odwołanie przewija', (
    tester,
  ) async {
    final body = StringBuffer(
      '<w:p><w:r><w:t>Zdanie</w:t></w:r><w:r><w:footnoteReference w:id="1"/></w:r></w:p>',
    );
    for (var i = 0; i < 100; i++) {
      body.write(wp('Dalszy tekst $i.'));
    }
    await open(
      tester,
      docxOf(
        body.toString(),
        footnotes: '<w:footnote w:id="1"><w:p><w:r><w:t>Treść przypisu.</w:t></w:r></w:p></w:footnote>',
      ),
    );
    expect(find.text('Treść przypisu.'), findsNothing);
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('Treść przypisu.'), findsOneWidget);
    expect(find.text('Przypisy'), findsOneWidget);
  });

  testWidgets('web: odczyt w kawałkach kończy się dokumentem', (tester) async {
    DocumentWork.chunked = true;
    final body = StringBuffer();
    for (var i = 0; i < 5000; i++) {
      body.write(wp('Akapit $i.'));
    }
    await open(tester, docxOf(body.toString()));
    expect(find.text('Akapit 0.'), findsOneWidget);
  });
}
