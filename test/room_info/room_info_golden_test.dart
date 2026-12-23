@Tags(['golden'])
library;

import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'room_info_harness.dart';

/// Panele pokoju: informacje i członkowie w oknie, karta osoby na telefonie.
const _frames = [
  (size: Size(1000, 600), panel: RoomPanelIds.info, param: null),
  (size: Size(1000, 600), panel: RoomPanelIds.members, param: null),
  (size: Size(390, 600), panel: RoomPanelIds.user, param: 'bob'),
];

const _key = ValueKey('ekrany');

RoomPageDeps _deps() {
  final deps = roomInfoDeps(announcement: 'Spotkanie o 10 w sali B');
  deps.moderation.roles['r1'] = const [
    RoomRoleHolder(user: me, roles: ['owner']),
    RoomRoleHolder(user: bob, roles: ['moderator']),
  ];
  deps.roomOperations.memberLists['r1'] = [
    const RoomMember(user: me, status: UserPresence.online),
    bobMember,
    const RoomMember(user: ewa, status: UserPresence.away),
  ];
  deps.data.messages.hasOlder = false;
  return deps;
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('panele pokoju: $id, ${profile.name}', (tester) async {
        final screens = [for (final _ in _frames) _deps()];
        for (final deps in screens) {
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
                            data: MediaQuery.of(context)
                                .copyWith(size: frame.size),
                            child: Navigator(
                              onGenerateRoute: (_) => PageRouteBuilder<void>(
                                pageBuilder: (_, _, _) => screens[i].page(
                                  panel: frame.panel,
                                  panelParam: frame.param,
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
          matchesGoldenFile('goldens/panele/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
