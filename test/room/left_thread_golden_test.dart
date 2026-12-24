@Tags(['golden'])
library;

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/local_search_fakes.dart';
import '../login/golden_frames.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

const _key = ValueKey('ekran');

/// Wątek opuszczonego pokoju bez wiadomości początkowej w bazie (ARC-12): odpowiedzi
/// z urządzenia, nad nimi opis braku początku, zamiast pola pasek opuszczonego pokoju.
void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('wątek bez początku w opuszczonym pokoju: $id, '
          '${profile.name}', (tester) async {
        final leftAt = t0.subtract(const Duration(hours: 2));
        final archive = FakeArchive()
          ..enabled = true
          ..left = [
            LeftRoom(
              entry: roomEntry(type: RoomType.privateGroup),
              leftAt: leftAt,
              messages: 40,
            ),
          ];
        final deps = RoomPageDeps(
          rooms: const [],
          messages: [
            message(
              'm1',
              author: ewa,
              text: 'Odpowiedź pokazana też na kanale',
              threadId: 'w9',
            ).copyWith(archivedAt: leftAt, showInChannel: true),
          ],
        )..archive = archive;
        deps.threadData.snapshot = ThreadSnapshot(
          parent: null,
          replies: [
            message(
              'w1',
              author: ewa,
              text: 'Wersja 2.4 idzie w czwartek',
              threadId: 'w9',
              after: const Duration(minutes: -5),
            ).copyWith(archivedAt: leftAt),
            message(
              'w2',
              author: me,
              text: 'Dzięki, sprawdzę listę zmian',
              threadId: 'w9',
              after: const Duration(minutes: -4),
            ).copyWith(archivedAt: leftAt),
          ],
          hasOlder: false,
          loaded: true,
        );
        await deps.start();
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        final frame = goldenFrame(profile);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = frame;
        addTearDown(tester.view.reset);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _key,
            child: roomApp(
              deps,
              theme: theme,
              location: Routes.roomPanel('r1', RoomPanelIds.thread, 'w9'),
              panels: roomPanels,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile(
            'goldens/watek/opuszczony_${id}_${profile.name}.png',
          ),
        );
      });
    }
  }
}
