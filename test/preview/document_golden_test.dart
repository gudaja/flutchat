// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
@Tags(['golden'])
library;

import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';
import 'document/document_fixtures.dart';

final _server = Uri.parse('https://chat.example.com');

const _styles =
    '<w:style w:type="paragraph" w:styleId="Tytul"><w:name w:val="Title"/></w:style>'
    '<w:style w:type="paragraph" w:styleId="H1"><w:name w:val="Nagłówek 1"/><w:pPr><w:outlineLvl w:val="0"/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="H2"><w:name w:val="Nagłówek 2"/><w:pPr><w:outlineLvl w:val="1"/></w:pPr></w:style>';

const _numbering =
    '<w:abstractNum w:abstractNumId="0">'
    '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>'
    '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/></w:lvl>'
    '</w:abstractNum>'
    '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>';

String _item(int level, String text) => wp(
  text,
  pPr: '<w:numPr><w:ilvl w:val="$level"/><w:numId w:val="1"/></w:numPr>',
);

String _run(String text, [String rPr = '']) =>
    '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
    '<w:t xml:space="preserve">$text</w:t></w:r>';

String _cell(String text) => '<w:tc>${wp(text)}</w:tc>';

/// Dokument Worda do goldenów: tytuł, nagłówki, wyróżnienia, link, przypis, lista,
/// tabela z nagłówkiem i usunięta zmiana (uwaga nad treścią).
Uint8List goldenDocx() => docxOf(
  styles: _styles,
  numbering: _numbering,
  externalRels: {'rIdL': 'https://example.com/plan'},
  footnotes: '<w:footnote w:id="1"><w:p><w:r><w:t>Dane wstępne, bez korekt.</w:t></w:r></w:p></w:footnote>',
  '${wp('Sprawozdanie kwartalne', pPr: '<w:pStyle w:val="Tytul"/>')}'
  '<w:p>${_run('W pierwszym kwartale ')}${_run('sprzedaż wzrosła', '<w:b/>')}'
  '${_run(' o ')}${_run('12 procent', '<w:i/>')}${_run(', a koszty ')}'
  '${_run('nie zmieniły się', '<w:u w:val="single"/>')}${_run('. Szczegóły w ')}'
  '<w:hyperlink r:id="rIdL">${_run('planie na rok')}</w:hyperlink>'
  '<w:r><w:footnoteReference w:id="1"/></w:r>${_run('.')}'
  '<w:del><w:r><w:delText>Stara wersja.</w:delText></w:r></w:del></w:p>'
  '${wp('Najważniejsze zmiany', pPr: '<w:pStyle w:val="H1"/>')}'
  '${_item(0, 'Nowy oddział w Gdańsku')}'
  '${_item(1, 'otwarty w lutym')}'
  '${_item(1, 'zatrudnia 14 osób')}'
  '${_item(0, 'Krótszy czas dostawy')}'
  '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>'
  '${_run('Wzór H')}${_run('2', '<w:vertAlign w:val="subscript"/>')}${_run('O')}</w:p>'
  '${wp('Wyniki regionów', pPr: '<w:pStyle w:val="H2"/>')}'
  '<w:tbl>'
  '<w:tr><w:trPr><w:tblHeader/></w:trPr>${_cell('Region')}${_cell('Kwota')}${_cell('Zmiana')}</w:tr>'
  '<w:tr>${_cell('Północ')}${_cell('125 400 zł')}${_cell('+8%')}</w:tr>'
  '<w:tr>${_cell('Południe')}${_cell('98 250 zł')}${_cell('−2%')}</w:tr>'
  '</w:tbl>'
  '${wp('Kolejne sprawozdanie ukaże się w lipcu.')}',
);

/// Dokument OpenDocument z obrazem z sieci (adres zamiast obrazu) i spisem treści.
Uint8List goldenOdt() => odtOf(
  autoStyles: '<style:style style:name="P1" style:family="paragraph"><style:text-properties fo:font-weight="bold"/></style:style>',
  '<text:h text:outline-level="1">Instrukcja</text:h>'
  '<text:p>Przed pierwszym użyciem przeczytaj <text:span text:style-name="P1">całą</text:span> instrukcję.</text:p>'
  '<text:h text:outline-level="2">Montaż</text:h>'
  '<text:list><text:list-item><text:p>Wyjmij urządzenie z pudełka.</text:p></text:list-item>'
  '<text:list-item><text:p>Podłącz zasilanie.</text:p></text:list-item></text:list>'
  '<text:p><draw:frame><draw:image xlink:href="https://example.com/schemat.png"/>'
  '<svg:title>Schemat</svg:title></draw:frame></text:p>'
  '<text:h text:outline-level="2">Konserwacja</text:h>'
  '<text:p>Czyść obudowę suchą ściereczką.</text:p>',
);

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Podgląd dokumentów (MED-16): docx z tabelą i listą, odt ze spisem treści.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => DocumentWork.runner = _now);
  tearDown(() => DocumentWork.runner = compute);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd dokumentu: $id, ${profile.name}', (tester) async {
        final docx = goldenDocx();
        final odt = goldenOdt();
        final client = FakeMediaClient()
          ..serve(
            _server.resolve('/file-upload/D/sprawozdanie.docx'),
            FakeMedia(docx),
          )
          ..serve(
            _server.resolve('/file-upload/O/instrukcja.odt'),
            FakeMedia(odt),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const DocumentPreviewFormat(),
          download: FileDownload(media: media, link: link, fileName: name),
        );
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        await expectGoldenFrames(
          tester,
          theme: theme,
          screens: [
            page(
              '/file-upload/D/sprawozdanie.docx',
              'sprawozdanie.docx',
              docx.length,
            ),
            page('/file-upload/O/instrukcja.odt', 'instrukcja.odt', odt.length),
          ],
          // Spis treści otwarty w drugim oknie.
          prepare: () async {
            await tester.tap(find.bySemanticsLabel('Spis treści').last);
            await tester.pumpAndSettle();
          },
          file: goldenPath('document', id, profile),
        );
      });
    }
  }
}
