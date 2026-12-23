@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutchat/src/rooms/keyboard_shortcuts.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_search_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/golden_frames.dart';
import '../room/fakes.dart' show FakeClock;

const _me = Me(id: 'uMe', username: 'anna');

/// Lista w trakcie szukania „e”: pokoje z listy, potem wyniki serwera i stan szukania.
class _SearchScreen extends StatefulWidget {
  const _SearchScreen({required this.failed});

  final bool failed;

  @override
  State<_SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<_SearchScreen> {
  final rooms = FakeRoomRepository()
    ..current = [
      testRoom('r1', 'general'),
      testRoom('r2', 'ewa', type: RoomType.direct),
    ];
  final clock = FakeClock();
  final rest = MockRestApi();
  final realtime = MockRealtime();
  late final account = FakeAccountRepository(rooms: rooms);
  late final list = RoomListCubit(account, preferences: MemoryPreferences(_me));
  late final search = RoomSearchCubit(
    account: account,
    rest: rest,
    me: _me,
    clock: clock,
  );
  late final peers = RoomListPeersCubit(
    realtime: realtime,
    registry: PresenceRegistry(realtime, rest: rest),
    myId: _me.id,
  );

  @override
  void initState() {
    super.initState();
    when(() => realtime.statusChanges)
        .thenAnswer((_) => Stream.value(RealtimeStatus.connected));
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    final spotlight = when(
      () => rest.spotlight(any(), cancel: any(named: 'cancel')),
    );
    if (widget.failed) {
      spotlight.thenThrow(const RcNetworkException('offline'));
    } else {
      spotlight.thenAnswer(
        (_) async => (
          users: const [UserRef(id: 'uOla', username: 'ola-e', name: 'Ola')],
          rooms: const [
            Room(id: 'r9', type: RoomType.privateGroup, name: 'ekipa'),
          ],
        ),
      );
    }
    list.search('e');
    search.search('e');
    clock.advance(const Duration(milliseconds: 500));
  }

  @override
  void dispose() {
    unawaited(list.close());
    unawaited(search.close());
    unawaited(peers.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: list),
      BlocProvider.value(value: search),
      BlocProvider.value(value: peers),
    ],
    child: Material(
      type: MaterialType.transparency,
      child: RcNavScope(
        child: Builder(
          builder: (context) => ColoredBox(
            color: RcNavTheme.of(context).surfaceDefault,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: 280,
                child: RoomListPane(
                  selectedRid: null,
                  me: _me,
                  media: testMedia(testSession()),
                  onOpen: (_) {},
                  onOpenFound: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Okno skrótów otwarte we własnym nawigatorze ekranu.
class _ShortcutsScreen extends StatefulWidget {
  const _ShortcutsScreen();

  @override
  State<_ShortcutsScreen> createState() => _ShortcutsScreenState();
}

class _ShortcutsScreenState extends State<_ShortcutsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => showRcModal<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => const KeyboardShortcutsDialog(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: RcColors.of(context).surfaceRoom);
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets(
        'szukanie na serwerze i skróty: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          await expectGoldenFrames(
            tester,
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
            screens: const [
              _SearchScreen(failed: false),
              _SearchScreen(failed: true),
              _ShortcutsScreen(),
            ],
            file: goldenPath(
              'szukanie_skroty',
              id,
              profile,
              direction: direction,
            ),
            direction: direction,
          );
        },
      );
    }
  }
}
