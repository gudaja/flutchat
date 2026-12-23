@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';

/// Zaproszenie do pokoju (RL-15): okno i telefon.
const _frames = [Size(900, 600), Size(390, 600)];

const _key = ValueKey('ekrany');

RoomPageDeps _deps() {
  final entry = roomEntry(unread: 1, userMentions: 1);
  return RoomPageDeps(
    rooms: [
      entry.copyWith(
        subscription: entry.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa', name: 'Ewa Lis'),
        ),
      ),
    ],
    messages: conversation(1),
  );
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('zaproszenie: $id, ${profile.name}', (tester) async {
        final screens = [for (final _ in _frames) _deps()];
        for (final deps in screens) {
          await deps.start();
        }
        setView(
          tester,
          Size(
            _frames.fold(0, (width, size) => width + size.width),
            _frames.first.height,
          ),
        );
        final theme = RcThemes.byId(id, metrics: RcMetrics.forProfile(profile));
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, size) in _frames.indexed)
                    SizedBox.fromSize(
                      size: size,
                      child: MediaQuery(
                        data: MediaQueryData(size: size),
                        child: roomApp(screens[i], theme: theme),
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
          matchesGoldenFile('goldens/zaproszenie/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
