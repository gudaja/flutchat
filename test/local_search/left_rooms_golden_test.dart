@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/local_search/left_rooms_section.dart';
import 'package:flutchat/src/rooms/leave_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart' show testRoom;
import '../helpers/local_search_fakes.dart';
import '../login/entry_harness.dart' show testApp;
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _key = ValueKey('ekrany');

/// Opuszczone pokoje (ARC-09): sekcja na stronie historii, rozmowa opuszczonego pokoju
/// tylko do czytania z paskiem zamiast pola i pytanie przy wyjściu z pokoju.
void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('opuszczone pokoje: $id, ${profile.name}', (tester) async {
        final leftAt = t0.subtract(const Duration(hours: 2));
        final left = [
          LeftRoom(
            entry: roomEntry(type: RoomType.privateGroup),
            leftAt: leftAt,
            messages: 1250,
          ),
          LeftRoom(
            entry: testRoom('r2', 'wyjazdy-2025'),
            leftAt: DateTime.utc(2026, 9, 3, 16, 40),
            messages: 87,
          ),
        ];
        final archive = FakeArchive()
          ..enabled = true
          ..left = left;
        final room = RoomPageDeps(
          rooms: const [],
          messages: [
            message(
              'm3',
              author: me,
              text: 'Dzięki, to wszystko z mojej strony',
            ).copyWith(archivedAt: leftAt),
            message(
              'm2',
              author: ewa,
              text: 'Plan wydania jest w wątku',
              after: const Duration(minutes: -3),
            ).copyWith(archivedAt: leftAt, threadCount: 4),
            message(
              'm1',
              text: 'Stara wiadomość po terminie przechowywania',
              after: const Duration(days: -40),
            ).copyWith(archivedAt: t0.subtract(const Duration(days: 9))),
          ],
        )..archive = archive;
        await room.start();
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        final frame = goldenFrame(profile);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(frame.width * 3, frame.height);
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
                          child: MultiBlocProvider(
                            providers: [
                              BlocProvider.value(value: room.roomList),
                              BlocProvider(
                                create: (_) => LeftRoomsCubit(archive),
                              ),
                            ],
                            child: const LeftRoomsSection(toLocal: utc),
                          ),
                        ),
                      ),
                    ),
                  ),
                  screen(roomApp(room, theme: theme)),
                  screen(
                    testApp(
                      theme: theme,
                      Scaffold(
                        body: Builder(
                          builder: (context) => Center(
                            child: RcButton(
                              onPressed: () => unawaited(
                                confirmLeave(
                                  context,
                                  archive: archive,
                                  title: 'Potwierdzenie',
                                  body:
                                      'Czy na pewno chcesz opuścić grupę '
                                      '„r1”?',
                                  confirm: 'Opuść',
                                ),
                              ),
                              child: const Text('Wyjdź z pokoju'),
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
        await tester.pumpAndSettle();
        await tester.tap(find.text('Wyjdź z pokoju'));
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile('goldens/left_rooms_${id}_${profile.name}.png'),
        );
      });
    }
  }
}
