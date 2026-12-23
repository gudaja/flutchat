@Tags(['golden'])
library;

import 'package:flutchat/src/catalog/catalog_page.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import '../room_info/room_info_harness.dart';

/// Katalog w oknie, okno „Utwórz kanał” i podgląd pokoju z hasłem na telefonie.
const _frames = [Size(1000, 640), Size(600, 640), Size(390, 640)];

const _key = ValueKey('ekrany');

RoomPageDeps _deps() {
  final deps = RoomPageDeps(session: roomInfoSession)
    ..permissions = roomInfoPermissions;
  when(
    () => deps.api.directory(
      any(),
      text: any(named: 'text'),
      sort: any(named: 'sort'),
      offset: any(named: 'offset'),
      count: any(named: 'count'),
    ),
  ).thenAnswer(
    (_) async => (
      entries: [
        for (var i = 0; i < 4; i++)
          DirectoryRoom(
            id: 'c$i',
            type: i == 3 ? RoomType.privateGroup : RoomType.channel,
            name: 'kanal$i',
            topic: i == 0 ? 'Ogłoszenia firmy' : null,
            usersCount: 10 + i,
            createdAt: t0,
            lastMessageAt: t0,
            teamMain: i == 2,
            belongsTo: i == 1 ? 'projekt' : null,
          ),
      ],
      total: 4,
    ),
  );
  deps.roomOperations
    ..rooms['pub'] = const Room(
      id: 'pub',
      type: RoomType.channel,
      name: 'ogloszenia',
      topic: 'Wiadomości firmy',
      joinCodeRequired: true,
    )
    ..history['pub'] = [
      Message(
        id: 'p1',
        rid: 'pub',
        text: 'Witajcie w kanale',
        author: bob,
        ts: t0,
      ),
    ];
  return deps;
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    registerFallbackValue(DirectoryType.channels);
    registerFallbackValue(DirectorySort.byName);
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('katalog, tworzenie, podgląd: $id, ${profile.name}', (
        tester,
      ) async {
        final screens = [for (final _ in _frames) _deps()];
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
        Widget screen(BuildContext context, int i) => switch (i) {
          0 => const CatalogPage(toLocal: utc),
          1 => ColoredBox(
            color: RcColors.of(context).surfaceTint,
            child: Center(child: CreateRoomDialog(account: screens[i].account)),
          ),
          _ => screens[i].page(rid: 'pub'),
        };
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
                      size: frame,
                      child: ClipRect(
                        child: Builder(
                          builder: (context) => MediaQuery(
                            data: MediaQuery.of(context).copyWith(size: frame),
                            child: MultiBlocProvider(
                              providers: [
                                BlocProvider.value(value: screens[i].session),
                                BlocProvider.value(value: screens[i].roomList),
                              ],
                              child: Navigator(
                                onGenerateRoute: (_) => PageRouteBuilder<void>(
                                  pageBuilder: (context, _, _) =>
                                      Material(child: screen(context, i)),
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
          matchesGoldenFile('goldens/tworzenie/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
