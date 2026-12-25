@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_preview.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/dwg_writer.dart';
import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';
import '../../login/golden_frames.dart';
import 'samples.dart';

final _server = Uri.parse('https://chat.example.com');

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Podgląd rysunków (MED-19, MED-20, MED-23): DXF na jasnym tle, DXF na ciemnym tle z listą
/// warstw, układ z rzutnią, miniatura DWG w formacie R14 (pełnego odczytu nie ma) z powodem
/// i pełny rysunek DWG (próbka ACadSharp, test/fixtures/dwg/README.md).
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => DrawingWork.runner = _now);
  tearDown(() => DrawingWork.runner = compute);

  final dxf = samplePlate().text();
  final dwg = testDwg(version: 'AC1014', bmp: testDib(180, 120));
  final fullDwg = File('test/fixtures/dwg/BLOCKVISIBILITYPARAMETER.dwg')
      .readAsBytesSync();

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd rysunku: $id, ${profile.name}', (tester) async {
        final client = FakeMediaClient()
          ..serve(_server.resolve('/file-upload/D/plyta.dxf'), FakeMedia(dxf))
          ..serve(_server.resolve('/file-upload/W/plyta.dwg'), FakeMedia(dwg))
          ..serve(
            _server.resolve('/file-upload/P/blok.dwg'),
            FakeMedia(fullDwg),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(
          String link,
          String name,
          PreviewFormat format,
          Uint8List bytes,
        ) => FilePreviewPage(
          file: PreviewFile(
            name: name,
            media: media,
            link: link,
            size: bytes.length,
          ),
          format: format,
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
              '/file-upload/D/plyta.dxf',
              'plyta.dxf',
              const DxfPreviewFormat(),
              dxf,
            ),
            page(
              '/file-upload/D/plyta.dxf',
              'plyta.dxf',
              const DxfPreviewFormat(),
              dxf,
            ),
            page(
              '/file-upload/D/plyta.dxf',
              'plyta.dxf',
              const DxfPreviewFormat(),
              dxf,
            ),
            page(
              '/file-upload/W/plyta.dwg',
              'plyta.dwg',
              const DwgPreviewFormat(),
              dwg,
            ),
            page(
              '/file-upload/P/blok.dwg',
              'blok.dwg',
              const DwgPreviewFormat(),
              fullDwg,
            ),
          ],
          prepare: () async {
            // Miniatura DWG dekoduje się prawdziwym dekoderem obrazów.
            await tester.runAsync(() async {
              for (final element in find.byType(Image).evaluate()) {
                await precacheImage((element.widget as Image).image, element);
              }
            });
            await tester.pumpAndSettle();
            // Drugi ekran: ciemne tło i lista warstw.
            await tester.tap(find.byIcon(RcIcons.moon).at(1));
            await tester.tap(find.byIcon(RcIcons.stack).at(1));
            // Trzeci ekran: układ (arkusz z rzutnią na model).
            await tester.tap(find.text('Arkusz 1').at(2));
            await tester.pumpAndSettle();
            // Po zmianie skali tekstury w dokładnej skali powstają po chwili spokoju.
            await tester.pump(const Duration(milliseconds: 200));
            await tester.pumpAndSettle();
          },
          file: goldenPath('drawing', id, profile),
        );
      });
    }
  }
}
