@Tags(['golden'])
library;

import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/model/model_engine.dart';
import 'package:flutchat/src/preview/model/model_preview.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../tool/model_samples.dart';
import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';
import 'model/step/step_samples.dart';

final _server = Uri.parse('https://chat.example.com');

/// Złożenie 3MF: kolorowa podstawa, kula i czworościan obrócony składową, w milimetrach.
List<int> _assembly() => threeMfPackage({
  '3D/3dmodel.model': threeMfModel(
    [
      ThreeMfObject.mesh(1, cube(1)),
      ThreeMfObject.mesh(
        2,
        sphere(9, rings: 16, segments: 32),
        color: '#E8A33D',
      ),
      ThreeMfObject.mesh(3, tetrahedron(16, 16, 20), color: '#3DA35D'),
      ThreeMfObject.components(4, [
        (1, const [40, 0, 0, 0, 30, 0, 0, 0, 6, 0, 0, 0]),
        (2, translation(12, 15, 15)),
        (3, rotationZ(30, 24, 4, 6)),
      ]),
    ],
    [(4, null)],
  ),
});

/// Podgląd modelu (MED-17): złożenie 3MF z kolorami i jednostką oraz STL z długimi,
/// przenikającymi się trójkątami (bez jednostki), z krawędziami. Do tego STEP
/// (MED-21): bryły z płaszczyzn, walca, kuli, torusa i B-spline z krawędziami brył.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(
    () => ModelEngines.debugFactory = () => InlineModelEngine(sliced: false),
  );
  tearDown(() => ModelEngines.debugFactory = null);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd modelu 3D: $id, ${profile.name}', (tester) async {
        final assembly = _assembly();
        final beams = stlBinary(longTriangles());
        final client = FakeMediaClient()
          ..serve(
            _server.resolve('/file-upload/A/zlozenie.3mf'),
            FakeMedia(assembly),
          )
          ..serve(
            _server.resolve('/file-upload/B/belki.stl'),
            FakeMedia(beams),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const ModelPreviewFormat(),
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
              '/file-upload/A/zlozenie.3mf',
              'zlozenie.3mf',
              assembly.length,
            ),
            page('/file-upload/B/belki.stl', 'belki.stl', beams.length),
          ],
          file: goldenPath('preview', id, profile, prefix: 'model_'),
          prepare: () async {
            // Obrazy klatek powstają poza udawanym czasem testu.
            for (var i = 0; i < 12; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 30)),
              );
              await tester.pump(const Duration(milliseconds: 200));
            }
          },
        );
      });
    }
  }

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd modelu STEP: $id, ${profile.name}', (tester) async {
        final step = brepShowcaseFile();
        final client = FakeMediaClient()
          ..serve(
            _server.resolve('/file-upload/C/obudowa.step'),
            FakeMedia(step),
          );
        final media = testMedia(testSession(), client: client);
        const link = '/file-upload/C/obudowa.step';
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        await expectGoldenFrames(
          tester,
          theme: theme,
          screens: [
            FilePreviewPage(
              file: PreviewFile(
                name: 'obudowa.step',
                media: media,
                link: link,
                size: step.length,
              ),
              format: const ModelPreviewFormat(),
              download: FileDownload(
                media: media,
                link: link,
                fileName: 'obudowa.step',
              ),
            ),
          ],
          file: goldenPath('preview', id, profile, prefix: 'step_'),
          prepare: () async {
            for (var i = 0; i < 12; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 30)),
              );
              await tester.pump(const Duration(milliseconds: 200));
            }
          },
        );
      });
    }
  }
}
