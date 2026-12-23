@Tags(['golden'])
library;

import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import 'team_harness.dart';

/// Kanały zespołu: właściciel w oknie, członek na telefonie.
const _frames = [
  (size: Size(1000, 600), roles: ['owner']),
  (size: Size(390, 600), roles: <String>[]),
];

const _key = ValueKey('ekrany');

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('kanały zespołu: $id, ${profile.name}', (tester) async {
        final screens = [
          for (final frame in _frames) teamDeps(roles: frame.roles),
        ];
        for (final deps in screens) {
          deps.data.messages.hasOlder = false;
          await deps.start();
        }
        setView(
          tester,
          Size(
            _frames.fold(0, (width, frame) => width + frame.size.width),
            _frames.first.size.height,
          ),
        );
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        await tester.pumpWidget(
          testApp(
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile)),
            RepaintBoundary(
              key: _key,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, frame) in _frames.indexed)
                    SizedBox.fromSize(
                      size: frame.size,
                      child: ClipRect(
                        child: Builder(
                          builder: (context) => MediaQuery(
                            data: MediaQuery.of(
                              context,
                            ).copyWith(size: frame.size),
                            child: Navigator(
                              onGenerateRoute: (_) => PageRouteBuilder<void>(
                                pageBuilder: (_, _, _) => screens[i].page(
                                  panel: RoomPanelIds.teamChannels,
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
          matchesGoldenFile('goldens/kanaly/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
