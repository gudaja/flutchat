@Tags(['golden'])
library;

import 'dart:convert';

import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/preview/text/markdown_preview.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';

final _server = Uri.parse('https://chat.example.com');

const _code = '''
import 'dart:math';

/// Zwraca największy wspólny dzielnik.
int nwd(int a, int b) {
  while (b != 0) {
    final t = b;
    b = a % b;
    a = t;
  }
  return a.abs();
}

void main() {
  final liczby = [12, 18, 24];
  print('NWD: \${liczby.reduce(nwd)}'); // 6
  print(max(3, 7));
}
''';

const _markdown = '''
# Plan wydania

Wersja **2.4** wychodzi w *marcu*. Szczegóły w [zgłoszeniu](https://example.com/2-4).

## Zadania

- [x] Podgląd plików tekstowych
- [ ] Menedżer pobrań
- Testy na żywo

> Zrzuty z obcych serwerów nie ładują się same.

![schemat](https://obrazy.example.org/schemat.png)

| Moduł | Stan |
| --- | --- |
| Podgląd | gotowy |
| Pobrania | w toku |

```dart
void main() => print('cześć');
```
''';

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Podgląd pliku (MED-12, MED-13): kod z podświetleniem i numerami wierszy oraz
/// sformatowany dokument Markdown z obcym obrazem za przyciskiem.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => TextWork.runner = _now);
  tearDown(() => TextWork.runner = compute);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('podgląd pliku: $id, ${profile.name}', (tester) async {
        final client = FakeMediaClient()
          ..serve(
            _server.resolve('/file-upload/C/nwd.dart'),
            FakeMedia(utf8.encode(_code)),
          )
          ..serve(
            _server.resolve('/file-upload/M/plan.md'),
            FakeMedia(utf8.encode(_markdown)),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, PreviewFormat format, int size) =>
            FilePreviewPage(
              file: PreviewFile(
                name: name,
                media: media,
                link: link,
                size: size,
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
              '/file-upload/C/nwd.dart',
              'nwd.dart',
              const TextPreviewFormat(),
              utf8.encode(_code).length,
            ),
            page(
              '/file-upload/M/plan.md',
              'plan.md',
              const MarkdownPreviewFormat(),
              utf8.encode(_markdown).length,
            ),
          ],
          file: goldenPath('preview', id, profile),
        );
      });
    }
  }
}
