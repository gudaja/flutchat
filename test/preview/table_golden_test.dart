// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
@Tags(['golden'])
library;

import 'dart:convert';

import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/preview/table/table_grid.dart';
import 'package:flutchat/src/preview/table/table_preview.dart';
import 'package:flutchat/src/preview/table/table_work.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';
import '../room/content/harness.dart' show app;
import 'table_fixtures.dart';

final _server = Uri.parse('https://chat.example.com');

/// Skoroszyt do goldenów: scalony nagłówek, liczby, waluty, daty, procenty, wartości
/// logiczne, błąd, link i ukryty arkusz.
Uint8List goldenWorkbook() => xlsxOf(
  shared: const [
    'Sprzedaż w I kwartale',
    'Region',
    'Kwota',
    'Udział',
    'Data',
    'Zamknięty',
    'Północ',
    'Południe',
    'Zachód',
    'Wschód',
    'https://example.com/raport',
  ],
  styles: xlsxStyles({164: '#,##0.00\\ "zł"', 165: '0.0%'}, [0, 164, 165, 14]),
  sheets: const [
    XSheet(
      'Kwartał',
      '<row r="1"><c r="A1" t="s"><v>0</v></c></row>'
          '<row r="2"><c r="A2" t="s"><v>1</v></c><c r="B2" t="s"><v>2</v></c><c r="C2" t="s"><v>3</v></c><c r="D2" t="s"><v>4</v></c><c r="E2" t="s"><v>5</v></c></row>'
          '<row r="3"><c r="A3" t="s"><v>6</v></c><c r="B3" s="1"><v>125400.5</v></c><c r="C3" s="2"><v>0.412</v></c><c r="D3" s="3"><v>45296</v></c><c r="E3" t="b"><v>1</v></c></row>'
          '<row r="4"><c r="A4" t="s"><v>7</v></c><c r="B4" s="1"><v>98250</v></c><c r="C4" s="2"><v>0.323</v></c><c r="D4" s="3"><v>45303</v></c><c r="E4" t="b"><v>0</v></c></row>'
          '<row r="5"><c r="A5" t="s"><v>8</v></c><c r="B5" s="1"><v>-1520.75</v></c><c r="C5" t="e"><v>#DIV/0!</v></c><c r="D5" s="3"><v>45310</v></c></row>'
          '<row r="6"><c r="A6" t="s"><v>9</v></c><c r="B6" s="1"><v>79000</v></c><c r="C6" s="2"><v>0.265</v></c><c r="E6" t="s"><v>10</v></c></row>',
      tail: '<mergeCells count="1"><mergeCell ref="A1:E1"/></mergeCells>',
    ),
    XSheet(
      'Notatki',
      '<row r="1"><c r="A1" t="inlineStr"><is><t>x</t></is></c></row>',
    ),
    XSheet('Dane', '<row r="1"><c r="A1"><v>1</v></c></row>', state: 'hidden'),
  ],
);

const goldenCsv =
    'miasto;ludność;powierzchnia km²;województwo\n'
    'Warszawa;1 863 056;517,24;mazowieckie\n'
    'Kraków;806 201;326,85;małopolskie\n'
    'Łódź;655 279;293,25;łódzkie\n'
    '"Wrocław; stolica Dolnego Śląska";674 132;292,82;dolnośląskie\n';

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Podgląd tabel (MED-15): skoroszyt z kilkoma arkuszami i plik csv.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => TableWork.runner = _now);
  tearDown(() => TableWork.runner = compute);

  testWidgets('dotyk: pięć cyfr mieści się w kolumnie z marginesami', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final csv = utf8.encode('A;Lp;N\n1;40008;a\n2;40009;b\n');
    final media = testMedia(
      testSession(),
      client: FakeMediaClient()
        ..serve(_server.resolve('/file-upload/L/lp.csv'), FakeMedia(csv)),
    );
    await tester.pumpWidget(
      app(
        FilePreviewPage(
          file: PreviewFile(
            name: 'lp.csv',
            media: media,
            link: '/file-upload/L/lp.csv',
            size: csv.length,
          ),
          format: const TablePreviewFormat(),
        ),
        theme: RcThemes.light(
          metrics: RcMetrics.forProfile(RcInputProfile.touch),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Szerokość kolumny B: od pierwszego do ostatniego punktu, który do niej należy.
    final grid = tester.getRect(find.byType(TableGrid));
    var width = 0;
    for (var x = 30.0; x < 250; x++) {
      await tester.tapAt(Offset(grid.left + x, grid.top + 70));
      await tester.pumpAndSettle();
      if (find.bySemanticsLabel(RegExp('^B2: ')).evaluate().isNotEmpty) width++;
    }
    final text = TextPainter(
      text: TextSpan(
        text: '40008',
        style: RcTypography.of(tester.element(find.byType(TableGrid))).p2,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(text.dispose);
    expect(width, greaterThanOrEqualTo(text.width + 2 * 8));
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd tabeli: $id, ${profile.name}', (tester) async {
        final workbook = goldenWorkbook();
        final csv = utf8.encode(goldenCsv);
        final client = FakeMediaClient()
          ..serve(
            _server.resolve('/file-upload/T/sprzedaz.xlsx'),
            FakeMedia(workbook),
          )
          ..serve(_server.resolve('/file-upload/C/miasta.csv'), FakeMedia(csv));
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const TablePreviewFormat(),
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
              '/file-upload/T/sprzedaz.xlsx',
              'sprzedaz.xlsx',
              workbook.length,
            ),
            page('/file-upload/C/miasta.csv', 'miasta.csv', csv.length),
          ],
          file: goldenPath('table', id, profile),
        );
      });
    }
  }
}
