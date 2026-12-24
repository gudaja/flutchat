@Tags(['golden'])
library;

import 'dart:typed_data';

import 'package:flutchat/src/preview/archive/archive_preview.dart';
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
import 'archive/archive_fixtures.dart';

final _server = Uri.parse('https://chat.example.com');

/// Archiwum zip do goldenów: folder projektu z podfolderem, plik zaszyfrowany
/// i nazwa podejrzana. Daty DOS nie zależą od strefy czasowej.
Uint8List goldenZip() => zipListingOf(const [
  TestZipEntry('projekt/', size: 0),
  TestZipEntry('projekt/README.md', size: 1200),
  TestZipEntry('projekt/src/', size: 0),
  TestZipEntry('projekt/src/main.dart', size: 4096),
  TestZipEntry('projekt/src/widgets/', size: 0),
  TestZipEntry('projekt/src/widgets/lista.dart', size: 18400),
  TestZipEntry('projekt/assets/logo.png', size: 254000),
  TestZipEntry('projekt/hasła.txt', size: 120, flags: 0x801),
  TestZipEntry('../poza_folderem.sh', size: 64),
]);

/// tar.gz bez dat (czas zero to brak daty, więc obraz nie zależy od strefy).
Uint8List goldenTarGz() {
  final b = BytesBuilder();
  void file(String name, int size) => b
    ..add(tarHeader(name, size: size, mtime: 0))
    ..add(tarData(List.filled(size, 0x61)));
  b.add(tarHeader('kopia/', type: 0x35, mtime: 0));
  file('kopia/baza.sql', 9000);
  file('kopia/zdjęcia/2024/plaża.jpg', 3000);
  file('kopia/zdjęcia/2024/góry.jpg', 2500);
  b.add(Uint8List(1024));
  return gzipOf(b.toBytes(), name: 'kopia.tar');
}

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

/// Spis archiwum (MED-18): zip z rozwiniętymi folderami, tar.gz.
void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => ArchiveWork.runner = _now);
  tearDown(() => ArchiveWork.runner = compute);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('spis archiwum: $id, ${profile.name}', (tester) async {
        final zip = goldenZip();
        final tgz = goldenTarGz();
        final client = FakeMediaClient()
          ..serve(_server.resolve('/file-upload/Z/projekt.zip'), FakeMedia(zip))
          ..serve(
            _server.resolve('/file-upload/T/kopia.tar.gz'),
            FakeMedia(tgz),
          );
        final media = testMedia(testSession(), client: client);
        Widget page(String link, String name, int size) => FilePreviewPage(
          file: PreviewFile(name: name, media: media, link: link, size: size),
          format: const ArchivePreviewFormat(),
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
            page('/file-upload/Z/projekt.zip', 'projekt.zip', zip.length),
            page('/file-upload/T/kopia.tar.gz', 'kopia.tar.gz', tgz.length),
          ],
          // Wszystkie foldery rozwinięte w obu oknach.
          prepare: () async {
            final expand = find.byIcon(RcIcons.chevronDoubleDown);
            await tester.tap(expand.first);
            await tester.pumpAndSettle();
            await tester.tap(expand.last);
            await tester.pumpAndSettle();
          },
          file: goldenPath('archive', id, profile),
        );
      });
    }
  }
}
