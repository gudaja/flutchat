@Tags(['golden'])
library;

import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

/// Szerokie okno (panel obok osi) i telefon (panel nad rozmową).
const _frames = [Size(1100, 560), Size(390, 560)];

const _key = ValueKey('ekrany');

final _panels = panelsWithContent(
  roomPanels,
  body: (context, panel, args) => Padding(
    padding: EdgeInsets.all(RcMetrics.of(context).spacing(16)),
    child: Text('Brak wątków', style: RcTypography.of(context).p2),
  ),
);

/// Kanał z tematem, nieprzeczytanym wątkiem ze wzmianką i kilkoma wiadomościami.
RoomPageDeps _channel() {
  final entry = roomEntry();
  return RoomPageDeps(
    rooms: [
      entry.copyWith(
        room: entry.room!.copyWith(topic: 'Planowanie wydania'),
        subscription: entry.subscription.copyWith(
          unreadThreads: const ['t1'],
          unreadThreadMentions: const ['t1'],
        ),
      ),
    ],
    messages: conversation(4),
  )..data.messages.hasOlder = false;
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets(
        'panel boczny pokoju: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          final screens = [for (final _ in _frames) _channel()];
          for (final deps in screens) {
            await deps.start();
          }
          setView(
            tester,
            Size(
              _frames.fold(0, (width, frame) => width + frame.width),
              _frames.first.height,
            ),
          );
          debugDisableShadows = false;
          addTearDown(() => debugDisableShadows = true);
          await tester.pumpWidget(
            testApp(
              theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile)),
              direction: direction,
              RepaintBoundary(
                key: _key,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, frame) in _frames.indexed)
                      SizedBox.fromSize(
                        size: frame,
                        child: ClipRect(
                          child: Builder(
                            builder: (context) => MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(size: frame),
                              child: Navigator(
                                onGenerateRoute: (_) => PageRouteBuilder<void>(
                                  pageBuilder: (_, _, _) => screens[i].page(
                                    panel: RoomPanelIds.threads,
                                    panels: _panels,
                                  ),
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
          await expectLater(
            find.byKey(_key),
            matchesGoldenFile(
              goldenPath('panel', id, profile, direction: direction),
            ),
          );
        },
      );
    }
  }
}
