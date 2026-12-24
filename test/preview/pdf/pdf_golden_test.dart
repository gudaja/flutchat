@Tags(['golden'])
library;

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/pdf/pdf_preview.dart';
import 'package:flutchat/src/preview/pdf/pdf_thumbnail.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';
import '../../login/entry_harness.dart';
import '../../login/golden_frames.dart';
import '../../room/content/harness.dart' show ContentHarness, message;
import 'pdf_helpers.dart';
import 'pdf_samples.dart';

final _server = Uri.parse('https://chat.example.com');
const _framesKey = ValueKey('ekrany');

/// Przycisk z ikoną po etykiecie (drzewo semantyki trzech ekranów naraz bywa niepełne).
Finder _button(String label) => find.byWidgetPredicate(
  (w) => w is RcIconButton && w.semanticLabel == label,
);

/// Podgląd PDF (MED-14): dokument ze spisem treści i trafieniami szukania, pytanie o hasło
/// po złej próbie i karta pliku z pierwszą stroną.
void main() {
  setUpAll(() async {
    await loadGoldenFonts();
    await warmUpPdfEngine();
  });
  setUp(clearPdfThumbnails);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd PDF: $id, ${profile.name}', (tester) async {
        final rich = richSamplePdf();
        final secret = passwordPdf();
        final client = FakeMediaClient()
          ..serve(_server.resolve('/file-upload/P/raport.pdf'), FakeMedia(rich))
          ..serve(
            _server.resolve('/file-upload/S/tajne.pdf'),
            FakeMedia(secret),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const PdfPreviewFormat(),
          download: FileDownload(media: media, link: link, fileName: name),
        );
        final h = ContentHarness();
        addTearDown(h.close);
        await tester.runAsync(
          () => h.account.media.cache.write(
            ServerMediaUrls.cacheKey(
              _server.resolve('/file-upload/F1/raport.pdf'),
            ),
            CachedMedia(rich),
          ),
        );
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        final frame = goldenFrame(profile);
        final screens = <Widget>[
          page('/file-upload/P/raport.pdf', 'raport.pdf', rich.length),
          page('/file-upload/S/tajne.pdf', 'tajne.pdf', secret.length),
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: h.parts(
                message(
                  id: 'f1',
                  attachments: [
                    Attachment(
                      type: 'file',
                      title: 'raport.pdf',
                      titleLink: '/file-upload/F1/raport.pdf',
                      size: rich.length,
                      format: 'PDF',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
        setView(tester, Size(frame.width * screens.length, frame.height));
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        await tester.pumpWidget(
          testApp(
            theme: theme,
            RepaintBoundary(
              key: _framesKey,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final screen in screens)
                    SizedBox.fromSize(
                      size: frame,
                      child: ClipRect(
                        child: Builder(
                          builder: (context) => MediaQuery(
                            data: MediaQuery.of(context).copyWith(size: frame),
                            child: Navigator(
                              onGenerateRoute: (_) => PageRouteBuilder<void>(
                                pageBuilder: (_, _, _) => screen,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        // Dokument: spis treści i szukanie z trafieniami.
        await pumpUntil(tester, _button('Spis treści'));
        await settle(tester);
        // Na telefonie spis zasłoniłby strony: tam same strony z trafieniami.
        if (profile == RcInputProfile.desktop) {
          await tester.tap(_button('Spis treści'));
          await settle(tester);
        }
        await tester.tap(_button('Szukaj w pliku'));
        await tester.pump();
        await tester.enterText(
          find.descendant(
            of: find.byType(RcSearchField),
            matching: find.byType(EditableText),
          ),
          'kiwi',
        );
        await pumpUntil(tester, find.text('1 z 2'));
        // Hasło: zła próba.
        await pumpUntil(tester, find.text('Dokument jest chroniony hasłem.'));
        final password = find.descendant(
          of: find.byType(RcPasswordField),
          matching: find.byType(EditableText),
        );
        await tester.enterText(password, 'zle-haslo');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await pumpUntil(
          tester,
          find.text('Nieprawidłowe hasło. Spróbuj jeszcze raz.'),
        );
        // Karta z pierwszą stroną.
        await pumpUntil(
          tester,
          find.descendant(
            of: find.byType(PdfThumbnail),
            matching: find.byType(RawImage),
          ),
        );
        // Bez migającego kursora; strony zdążą się narysować.
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(tester, rounds: 40);
        await tester.pump(const Duration(seconds: 1));
        await expectLater(
          find.byKey(_framesKey),
          matchesGoldenFile(goldenPath('pdf', id, profile)),
        );
      });
    }
  }
}
