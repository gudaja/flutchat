@Tags(['golden'])
library;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

Duration _min(int minutes) => Duration(minutes: minutes);

/// Kanał z tematem: dzień wcześniej, wiadomość systemowa, nieprzeczytane,
/// edytowana z reakcją, przypięta z gwiazdką i własna niewysłana.
RoomPageDeps _channel() {
  final entry = roomEntry(unread: 2, lastSeen: t0.add(_min(30)));
  return RoomPageDeps(
    rooms: [
      entry.copyWith(room: entry.room!.copyWith(topic: 'Planowanie wydania')),
    ],
    messages: [
      message(
        'f',
        author: me,
        after: _min(50),
        text: 'Wysyłam raport.',
      ).copyWith(delivery: DeliveryStatus.failed),
      message(
        'e',
        after: _min(45),
        text: 'Gotowe, poprawki są na gałęzi.',
        reactions: {
          ':thumbsup:': const Reaction(usernames: ['anna', 'ewa']),
        },
      ).copyWith(editedAt: t0.add(_min(46))),
      message('d', after: _min(40), text: 'Zaczynam przegląd.'),
      message(
        'c',
        author: me,
        after: _min(20),
        text: 'Kto bierze przegląd?',
      ).copyWith(pinned: true, starred: [me]),
      message('s', author: ewa, systemType: 'uj', after: _min(10)),
      message(
        'a',
        author: ewa,
        after: const Duration(hours: -20),
        text: 'Plan na jutro w wątku.',
      ),
    ],
  );
}

/// Rozmowa bezpośrednia bez połączenia, rozmówca zaraz wraca; własna wiadomość czeka na sieć.
RoomPageDeps _direct() {
  final entry = roomEntry(
    rid: 'd1',
    type: RoomType.direct,
    uids: [meId, bob.id],
  );
  return RoomPageDeps(
    rooms: [
      entry.copyWith(subscription: entry.subscription.copyWith(name: 'bob')),
    ],
    messages: [
      message(
        'czeka',
        author: me,
        after: _min(5),
        text: 'Wyślę, gdy wróci sieć.',
        delivery: DeliveryStatus.waiting,
      ),
      ...conversation(3),
    ],
  )..presence = {bob.id: UserPresence.away};
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets('ekran pokoju: $id, ${profile.name}${rtlSuffix(direction)}', (
        tester,
      ) async {
        final channel = _channel();
        final direct = _direct();
        await channel.start();
        await direct.start();
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            channel.page(),
            direct.page(rid: 'd1'),
          ],
          file: goldenPath('pokoj', id, profile, direction: direction),
          direction: direction,
          prepare: () async {
            direct.realtime.setStatus(RealtimeStatus.waiting);
            await tester.pumpAndSettle();
          },
        );
      });

      testWidgets(
        'menu wiadomości z szybkimi reakcjami: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          final channel = _channel();
          await channel.start();
          await expectGoldenFrames(
            tester,
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
            screens: [channel.page()],
            file: goldenPath(
              'menu_wiadomosci',
              id,
              profile,
              direction: direction,
            ),
            direction: direction,
            wholeView: true,
            prepare: () async {
              final gesture = await tester.startGesture(
                tester.getCenter(find.text('Zaczynam przegląd.')),
                kind: PointerDeviceKind.mouse,
                buttons: kSecondaryMouseButton,
              );
              await gesture.up();
              await tester.pumpAndSettle();
            },
          );
        },
      );
    }
  }
}
