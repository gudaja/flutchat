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
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'local_search_harness.dart';

const _key = ValueKey('ekrany');

final _archived = message(
  'old',
  text: 'Stary plan wydania, którego serwer już nie ma',
  ts: DateTime.utc(2026, 3, 12, 9, 30),
  reactions: {
    ':+1:': const Reaction(usernames: ['anna']),
  },
).copyWith(archivedAt: DateTime.utc(2026, 9));

final _local = message(
  's1',
  author: ewa,
  text: 'Plan wydania jest w wiki',
  after: const Duration(hours: -1),
);

final _server = message(
  's2',
  author: me,
  text: 'Zmieniam plan na czwartek',
  after: const Duration(days: -200),
);

/// Pokój z szukaniem lokalnym: wyniki z urządzenia (także z archiwum) i z serwera.
RoomPageDeps _roomSearch() {
  final deps = RoomPageDeps(messages: conversation(2))
    ..localSearch = FakeLocalSearch([_local, _archived]);
  when(
    () => deps.api.searchMessages(
      'r1',
      any(),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => (messages: [_local, _server], total: 2));
  return deps;
}

/// Oś pokoju z wiadomością z archiwum (znak „tylko na tym urządzeniu”).
RoomPageDeps _timeline() => RoomPageDeps(
  messages: [
    message('m2', author: me, text: 'Jest w archiwum na moim komputerze'),
    message(
      'm1',
      author: ewa,
      text: 'Ktoś ma jeszcze plan z marca?',
      after: const Duration(minutes: -5),
    ),
    _archived,
  ],
)..data.messages.hasOlder = false;

/// Historia na urządzeniu: termin przechowywania, wstrzymane pobieranie i miejsce.
LocalSearchDeps _history() {
  final deps = LocalSearchDeps(
    settings: const ServerSettings({
      'RetentionPolicy_Enabled': true,
      'RetentionPolicy_AppliesToChannels': true,
      'RetentionPolicy_TTL_Channels': 90 * Duration.millisecondsPerDay,
    }),
  );
  deps.archive
    ..enabled = true
    ..progress = const ArchiveDownloadProgress(
      paused: true,
      rooms: {
        'r1': RoomDownloadProgress(
          rid: 'r1',
          phase: ArchiveDownloadPhase.done,
          messages: 18240,
        ),
        'r2': RoomDownloadProgress(
          rid: 'r2',
          phase: ArchiveDownloadPhase.history,
          messages: 3100,
        ),
      },
    )
    ..usageValue = const LocalStorageUsage(
      messages: 21340,
      archived: 412,
      bytes: 38 * 1024 * 1024,
    );
  return deps;
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('szukanie lokalne i historia: $id, ${profile.name}', (
        tester,
      ) async {
        final search = LocalSearchDeps();
        final history = _history();
        final room = _roomSearch();
        final timeline = _timeline();
        for (final deps in [search, history]) {
          await deps.start();
        }
        for (final deps in [room, timeline]) {
          await deps.start();
        }
        final frame = goldenFrame(profile);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(frame.width * 4, frame.height);
        addTearDown(tester.view.reset);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        final theme = RcThemes.byId(id, metrics: RcMetrics.forProfile(profile));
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
                    search.app(
                      location: Routes.searchMessages('raport'),
                      theme: theme,
                    ),
                  ),
                  screen(
                    history.app(
                      location: Routes.deviceHistory,
                      theme: theme,
                      web: true,
                    ),
                  ),
                  screen(
                    roomApp(
                      room,
                      location: Routes.roomPanel('r1', RoomPanelIds.search),
                      theme: theme,
                      panels: roomPanels,
                    ),
                  ),
                  screen(roomApp(timeline, theme: theme)),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find
              .descendant(
                of: find.byType(RcContextualBar),
                matching: find.byType(TextField),
              )
              .last,
          'plan',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        // Bez migającego kursora i fokusu w polach.
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile('goldens/local_search_${id}_${profile.name}.png'),
        );
      });
    }
  }
}
