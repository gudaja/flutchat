@Tags(['golden'])
library;

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/message_lists/forward_dialog.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

/// Panele jak na telefonie (cały ekran) i oś pokoju po przejściu do wiadomości.
const _panel = Size(390, 600);
const _room = Size(720, 600);
const _key = ValueKey('ekrany');

MessagePage _page(List<Message> messages) =>
    (messages: messages, total: messages.length);

RoomPageDeps _deps({List<Message> messages = const []}) {
  final entry = roomEntry(roles: ['owner']);
  return RoomPageDeps(
      rooms: [
        entry.copyWith(
          subscription: entry.subscription.copyWith(
            unreadThreads: const ['p1'],
            unreadThreadMentions: const ['p1'],
          ),
        ),
      ],
      messages: messages,
    )
    ..data.messages.hasOlder = false
    ..permissions = {
      'pin-message': {'owner'},
      'start-discussion': {'owner'},
    };
}

final _parent = message(
  'p1',
  text: 'Kto przygotuje notatki z wydania?',
).copyWith(threadCount: 2, threadLastReplyAt: t0, threadParticipants: [meId]);

final _second = message(
  'p2',
  author: ewa,
  text: 'Przegląd zgłoszeń z zeszłego tygodnia',
  after: const Duration(minutes: -50),
).copyWith(threadCount: 5, threadLastReplyAt: t0);

/// Ekrany: wątek, lista wątków, przypięte, szukanie, pliki, dyskusje i oś po skoku.
List<(Size, RoomPageDeps, String)> _screens() {
  final thread = _deps(messages: [_parent]);
  thread.threadData.snapshot = ThreadSnapshot(
    parent: _parent,
    replies: [
      message(
        't1',
        threadId: 'p1',
        text: 'Ja, do piątku.',
        after: const Duration(minutes: 1),
      ),
      message(
        't2',
        author: me,
        threadId: 'p1',
        text: 'Dzięki!',
        after: const Duration(minutes: 2),
      ),
    ],
    hasOlder: false,
    loaded: true,
  );

  final threads = _deps();
  when(
    () => threads.api.threads(
      'r1',
      filter: any(named: 'filter'),
      text: any(named: 'text'),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => _page([_parent, _second]));

  final pinned = _deps();
  when(
    () => pinned.api.pinnedMessages(
      'r1',
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer(
    (_) async => _page([
      message('m1', text: 'Wydanie w czwartek o 10:00').copyWith(pinned: true),
      message(
        'm2',
        author: ewa,
        text: 'Lista kontrolna w wiki',
        after: const Duration(days: -1),
      ).copyWith(pinned: true),
    ]),
  );

  final search = _deps();
  when(
    () => search.api.searchMessages(
      'r1',
      any(),
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer(
    (_) async => _page([
      message('s1', text: 'Plan wydania jest w wiki'),
      message(
        's2',
        author: me,
        text: 'Zmieniam plan na czwartek',
        after: const Duration(hours: -3),
      ),
    ]),
  );

  final files = _deps();
  files.roomOperations.fileLists['r1'] = [
    RoomFile(
      id: 'f1',
      name: 'notatki-wydania.pdf',
      size: 48213,
      type: 'application/pdf',
      url: '/file-upload/f1/notatki-wydania.pdf',
      user: bob,
      uploadedAt: t0,
    ),
    RoomFile(
      id: 'f2',
      name: 'harmonogram.xlsx',
      size: 9120,
      type: 'application/vnd.ms-excel',
      url: '/file-upload/f2/harmonogram.xlsx',
      user: ewa,
      uploadedAt: t0.subtract(const Duration(days: 2)),
    ),
  ];

  final discussions = _deps();
  when(
    () => discussions.api.discussions(
      'r1',
      count: any(named: 'count'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer(
    (_) async => (
      discussions: [
        Room(
          id: 'd1',
          type: RoomType.privateGroup,
          name: 'notatki',
          friendlyName: 'Notatki z wydania',
          parentRoomId: 'r1',
          creator: bob,
          lastMessageAt: t0,
        ),
      ],
      total: 1,
    ),
  );

  final entry = roomEntry(rid: 'd1');
  final jump = RoomPageDeps(
    rooms: [
      roomEntry(),
      entry.copyWith(
        room: entry.room!.copyWith(
          friendlyName: 'Notatki z wydania',
          parentRoomId: 'r1',
        ),
      ),
    ],
    messages: [for (final m in conversation(14)) m.copyWith(rid: 'd1')],
  )..data.messages.hasOlder = false;
  jump.operations.found['m4'] = message('m4', rid: 'd1');

  return [
    (_panel, thread, Routes.roomPanel('r1', RoomPanelIds.thread, 'p1')),
    (_panel, threads, Routes.roomPanel('r1', RoomPanelIds.threads)),
    (_panel, pinned, Routes.roomPanel('r1', RoomPanelIds.pinned)),
    (_panel, search, Routes.roomPanel('r1', RoomPanelIds.search)),
    (_panel, files, Routes.roomPanel('r1', RoomPanelIds.files)),
    (_panel, discussions, Routes.roomPanel('r1', RoomPanelIds.discussions)),
    (_room, jump, Routes.withMessage(Routes.room('d1'), 'm4')),
  ];
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('panele list i skok do wiadomości: $id, ${profile.name}', (
        tester,
      ) async {
        final screens = _screens();
        for (final (_, deps, _) in screens) {
          await deps.start();
        }
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(
            screens.fold(0, (width, s) => width + s.$1.width),
            _panel.height,
          );
        addTearDown(tester.view.reset);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        final theme = RcThemes.byId(id, metrics: RcMetrics.forProfile(profile));
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (size, deps, location) in screens)
                    SizedBox.fromSize(
                      size: size,
                      child: ClipRect(
                        child: MediaQuery(
                          data: MediaQueryData(size: size),
                          child: roomApp(
                            deps,
                            location: location,
                            theme: theme,
                            panels: roomPanels,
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
        // Szukanie z trafieniami: tekst w polu panelu szukania.
        await tester.enterText(
          find.descendant(
            of: find.byType(RcSearchField).at(1),
            matching: find.byType(TextField),
          ),
          'plan',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile('goldens/listy/${id}_${profile.name}.png'),
        );
      });
    }
  }

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('okna dyskusji i przekazania: $id, ${profile.name}', (
        tester,
      ) async {
        final deps = _deps();
        await deps.start();
        setView(tester, const Size(1100, 640));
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
                  Expanded(
                    child: CreateDiscussionDialog(
                      account: deps.account,
                      rooms: const [],
                      parentRid: 'r1',
                      parentTitle: 'general',
                      message: message('m1', text: 'Jak dodać zdjęcie?'),
                    ),
                  ),
                  Expanded(
                    child: ForwardForm(
                      account: deps.account,
                      permalink: 'https://chat.example.com/channel/r1?msg=m1',
                      rooms: [roomEntry()],
                      useRealName: false,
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
          matchesGoldenFile('goldens/listy/okna_${id}_${profile.name}.png'),
        );
      });
    }
  }
}
