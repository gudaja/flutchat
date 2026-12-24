// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
@Tags(['golden'])
library;

import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/presentation/presentation_preview.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';
import 'presentation/presentation_fixtures.dart';

final _server = Uri.parse('https://chat.example.com');

const _title = 'type="title"';
const _body = 'idx="1"';

String _cell(String text) =>
    '<a:tc><a:txBody><a:bodyPr/><a:p><a:r><a:t>$text</a:t></a:r></a:p></a:txBody><a:tcPr/></a:tc>';

const _table =
    '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="4" name="Tabela"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
    '<p:xfrm><a:off x="0" y="3000000"/><a:ext cx="8000000" cy="2000000"/></p:xfrm>'
    '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table">'
    '<a:tbl><a:tblPr firstRow="1"/><a:tblGrid><a:gridCol w="1"/><a:gridCol w="1"/></a:tblGrid>';

const _media =
    '<p:pic><p:nvPicPr><p:cNvPr id="6" name="Film" descr="Pokaz montażu"/><p:cNvPicPr/>'
    '<p:nvPr><a:videoFile r:link="rIdV"/></p:nvPr></p:nvPicPr>'
    '<p:blipFill><a:blip/></p:blipFill><p:spPr>${'<a:xfrm><a:off x="0" y="6000000"/><a:ext cx="100" cy="100"/></a:xfrm>'}</p:spPr></p:pic>';

/// Prezentacja do goldenów: tytuł z punktami na dwóch poziomach, wyróżnienia
/// i link; ukryty slajd z tabelą i notatkami; slajd bez tytułu z filmem.
Uint8List goldenPptx() => pptxOf([
  TestSlide(
    '${shape(para('Plan wdrożenia'), ph: _title)}'
    '${shape(
      '${para('${run('Etap pierwszy: ')}${run('analiza', rPr: ' b="1"')}')}'
      '${para('wywiady z zespołami', pAttrs: ' lvl="1"')}'
      '${para('${run('przegląd ')}${run('procesów', rPr: ' i="1"')}', pAttrs: ' lvl="1"')}'
      '${para('${run('Szczegóły na ')}${run('stronie projektu', rChildren: '<a:hlinkClick r:id="rIdW"/>')}')}',
      ph: _body,
      id: 3,
    )}',
    rels: {'rIdW': ('hyperlink', 'https://example.com/plan', true)},
    notes: para('Zacznij od celów kwartału.'),
  ),
  TestSlide(
    '${shape(para('Budżet'), ph: _title)}'
    '$_table'
    '<a:tr h="1">${_cell('Pozycja')}${_cell('Kwota')}</a:tr>'
    '<a:tr h="1">${_cell('Licencje')}${_cell('42 000 zł')}</a:tr>'
    '<a:tr h="1">${_cell('Szkolenia')}${_cell('18 500 zł')}</a:tr>'
    '</a:tbl></a:graphicData></a:graphic></p:graphicFrame>',
    hidden: true,
  ),
  TestSlide(
    '${shape(para('Pytania?'), ph: _body, id: 3)}$_media',
    rels: {'rIdV': ('video', 'https://example.com/film.mp4', true)},
  ),
]);

/// Prezentacja OpenDocument: trzy strony z tytułami (spis slajdów otwarty).
Uint8List goldenOdp() {
  final first =
      '${odpFrame('<text:p>Raport roczny</text:p>', cls: 'title', x: 1, y: 1)}'
      '${odpFrame('<text:p>Dział sprzedaży</text:p>', cls: 'subtitle', x: 1, y: 5)}';
  final second =
      '${odpFrame('<text:p>Wyniki</text:p>', cls: 'title', x: 1, y: 1)}'
      '${odpFrame('<text:list><text:list-item><text:p>Przychód wyższy o 9%</text:p></text:list-item>'
      '<text:list-item><text:p>Trzech nowych klientów</text:p></text:list-item></text:list>', cls: 'outline', x: 1, y: 5)}';
  return odpOf([
    first,
    second,
    odpFrame('<text:p>Plany</text:p>', cls: 'title', x: 1, y: 1),
  ]);
}

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Podgląd prezentacji (MED-18): pptx ze slajdami, odp ze spisem slajdów.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => DocumentWork.runner = _now);
  tearDown(() => DocumentWork.runner = compute);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd prezentacji: $id, ${profile.name}', (tester) async {
        final pptx = goldenPptx();
        final odp = goldenOdp();
        final client = FakeMediaClient()
          ..serve(_server.resolve('/file-upload/P/plan.pptx'), FakeMedia(pptx))
          ..serve(_server.resolve('/file-upload/O/raport.odp'), FakeMedia(odp));
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const PresentationPreviewFormat(),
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
            page('/file-upload/P/plan.pptx', 'plan.pptx', pptx.length),
            page('/file-upload/O/raport.odp', 'raport.odp', odp.length),
          ],
          // Spis slajdów otwarty w drugim oknie.
          prepare: () async {
            await tester.tap(find.bySemanticsLabel('Spis slajdów').last);
            await tester.pumpAndSettle();
          },
          file: goldenPath('presentation', id, profile),
        );
      });
    }
  }
}
