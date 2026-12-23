@Tags(['golden'])
library;

import 'package:flutchat/src/local_search/device_files_section.dart';
import 'package:flutchat/src/local_search/device_history_cubit.dart';
import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/local_search_fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/entry_harness.dart' show testApp;
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _key = ValueKey('ekrany');

const _pdf = Attachment(
  type: 'file',
  title: 'plan-wydania.pdf',
  titleLink: '/file-upload/P/plan-wydania.pdf',
  size: 245000,
  format: 'PDF',
);

KeptFile _copy(String link, {String id = 'p1', int size = 0}) => KeptFile(
  key: ServerMediaUrls.cacheKey(
    ServerMediaUrls(Uri.parse('https://chat.example.com')).file(link)!,
  ),
  messageId: id,
  rid: 'r1',
  ts: DateTime.utc(2026, 3, 12),
  size: size,
);

/// Kopie plików (ARC-03): ustawienia i zajęte miejsce, a obok plik z wiadomości, który
/// serwer usunął po terminie, pokazany z kopii.
void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('kopie plików: $id, ${profile.name}', (tester) async {
        final kept = MemoryKeptFiles()
          ..put(_copy(_pdf.titleLink!), List.filled(245000, 1))
          ..put(
            _copy('/file-upload/A/a.png', id: 'p2'),
            List.filled(1800000, 1),
          );
        final archive = FakeArchive()
          ..enabled = true
          ..files = const KeptFilesSettings(mode: KeptFilesMode.images);
        final room = RoomPageDeps(
          messages: [
            message('m2', author: me, text: 'Mam go jeszcze u siebie'),
            message(
              'p1',
              author: ewa,
              text: 'Plan wydania z marca',
              after: const Duration(minutes: -5),
            ).copyWith(
              attachments: const [
                Attachment(
                  type: 'removed-file',
                  text: 'Plik usunięty przez politykę przechowywania',
                ),
              ],
              prunedAttachments: const [_pdf],
            ),
          ],
        )..mediaCache = KeptMemoryCache(kept);
        await room.start();
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        final frame = goldenFrame(profile);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(frame.width * 2, frame.height);
        addTearDown(tester.view.reset);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        Widget screen(Widget app) => SizedBox.fromSize(
          size: frame,
          child: ClipRect(
            child: MediaQuery(
              data: MediaQueryData(size: frame),
              child: app,
            ),
          ),
        );
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  screen(
                    testApp(
                      theme: theme,
                      Scaffold(
                        body: SingleChildScrollView(
                          padding: EdgeInsets.all(theme.metrics.spacing(24)),
                          child: BlocProvider(
                            create: (_) => DeviceHistoryCubit(
                              archive,
                              kept: kept,
                              activity: ValueNotifier(KeeperActivity.copying),
                            ),
                            child: const DeviceFilesSection(available: true),
                          ),
                        ),
                      ),
                    ),
                  ),
                  screen(roomApp(room, theme: theme)),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile('goldens/device_files_${id}_${profile.name}.png'),
        );
      });
    }
  }
}
