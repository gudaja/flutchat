import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeRoomRepository rooms;
  late FakeAccountRepository account;
  late MemoryPreferences preferences;

  final general = testRoom('r1', 'general');
  final lodz = testRoom('r2', 'lodz', friendlyName: 'Łódź – Zespół');
  final unread = testRoom('r3', 'nowosci', unread: 3);
  final alert = testRoom('r4', 'alert', alert: true);
  final dm = testRoom(
    'r6',
    'anna',
    friendlyName: 'Anna Żółkiewska',
    type: RoomType.direct,
  );

  setUp(() {
    rooms = FakeRoomRepository()..current = [general, lodz, unread];
    account = FakeAccountRepository(rooms: rooms);
    preferences = MemoryPreferences(
      const Me(id: 'u1', username: 'ja', status: UserPresence.online),
    );
  });

  test('klucz wyszukiwania pomija wielkość liter i polskie znaki', () {
    expect(searchKey('ZAŻÓŁĆ gęślą JAŹŃ'), 'zazolc gesla jazn');
    expect(searchKey('Łódź'), searchKey('LODZ'));
  });

  blocTest<RoomListCubit, RoomListState>(
    'najpierw ładowanie, potem lista z repozytorium',
    build: () => RoomListCubit(account),
    expect: () => [
      RoomListState(
        status: RoomListStatus.ready,
        rooms: [general, lodz, unread],
      ),
    ],
  );

  blocTest<RoomListCubit, RoomListState>(
    'lista nadąża za repozytorium',
    build: () => RoomListCubit(account),
    act: (cubit) async {
      await Future<void>.delayed(Duration.zero);
      rooms.emit([unread]);
    },
    skip: 1,
    expect: () => [
      RoomListState(status: RoomListStatus.ready, rooms: [unread]),
    ],
  );

  group('filtr', () {
    RoomListState state(String query, {bool useRealName = false}) =>
        RoomListState(
          status: RoomListStatus.ready,
          rooms: [general, lodz, unread, dm],
          query: query,
          settings: ServerSettings({'UI_Use_Real_Name': useRealName}),
        );

    test('bez rozróżniania wielkości liter i polskich znaków', () {
      expect(state('łódź').visible, [lodz]);
      expect(state('LODZ').visible, [lodz]);
      expect(state('zespol').visible, [lodz]);
      expect(state('GENERAL').visible, [general]);
    });

    test('pusty filtr pokazuje wszystko', () {
      expect(state('  ').visible, hasLength(4));
    });

    test('szuka w tytule i nazwie pokoju', () {
      expect(state('anna').visible, [dm]);
      expect(state('zolkiewska', useRealName: true).visible, [dm]);
      expect(state('zolkiewska').visible, isEmpty);
    });

    blocTest<RoomListCubit, RoomListState>(
      'wyszukiwanie zmienia stan',
      build: () => RoomListCubit(account),
      act: (cubit) async {
        await Future<void>.delayed(Duration.zero);
        cubit.search('NOWO');
      },
      skip: 1,
      verify: (cubit) => expect(cubit.state.visible, [unread]),
    );
  });

  test('sekcje w kolejności oryginału przy domyślnych preferencjach', () {
    RoomEntry withRoom(RoomEntry entry, Room room) =>
        entry.copyWith(room: room);
    final favorite = testRoom(
      'r7',
      'ulubiony',
    ).copyWith.subscription(favorite: true);
    final team = withRoom(
      testRoom('r8', 'zespol'),
      const Room(id: 'r8', type: RoomType.channel, teamMain: true),
    );
    final discussion = withRoom(
      testRoom('r9', 'dyskusja', type: RoomType.privateGroup),
      const Room(id: 'r9', type: RoomType.privateGroup, parentRoomId: 'r1'),
    );
    final livechat = testRoom('r10', 'gosc', type: RoomType.omnichannel);
    final state = RoomListState(
      status: RoomListStatus.ready,
      rooms: [dm, general, livechat, discussion, team, unread, favorite],
    );

    expect(state.groups.map((section) => section.kind), [
      RoomSectionKind.favorites,
      RoomSectionKind.teams,
      RoomSectionKind.discussions,
      RoomSectionKind.channels,
      RoomSectionKind.directMessages,
      RoomSectionKind.conversations,
    ]);
    expect(state.groups.map((section) => section.rooms.toSet()), [
      {favorite},
      {team},
      {discussion},
      {general, unread},
      {dm},
      {livechat},
    ]);
  });

  test('preferencje: nieprzeczytane osobno, bez typów, alfabetycznie', () {
    final state = RoomListState(
      status: RoomListStatus.ready,
      rooms: [unread, lodz, dm, general],
      preferences: const UserPreferences({
        PreferenceKeys.sidebarShowUnread: true,
        PreferenceKeys.sidebarGroupByType: false,
        PreferenceKeys.sidebarSortby: 'alphabetical',
      }),
    );

    expect(state.groups.map((s) => s.kind), [
      RoomSectionKind.unread,
      RoomSectionKind.conversations,
    ]);
    expect(state.groups.map((s) => s.rooms), [
      [unread],
      [dm, general, lodz],
    ]);
  });

  blocTest<RoomListCubit, RoomListState>(
    'zmiana preferencji konta przestawia listę od razu',
    build: () => RoomListCubit(account, preferences: preferences),
    act: (cubit) async {
      await Future<void>.delayed(Duration.zero);
      await preferences.updatePreferences({
        PreferenceKeys.sidebarSortby: 'alphabetical',
        PreferenceKeys.sidebarGroupByType: false,
      });
    },
    // Jak w kliencie web (`lowerCaseName`): kolejność znaków, „ł” po „n”.
    verify: (cubit) =>
        expect(cubit.state.groups.single.rooms, [general, unread, lodz]),
  );

  test('grupy tylko z pokoi pasujących do filtra', () {
    final state = RoomListState(
      status: RoomListStatus.ready,
      rooms: [general, unread, alert, dm],
      query: 'alert',
    );

    expect(state.groups.single.kind, RoomSectionKind.channels);
    expect(state.groups.single.rooms, [alert]);
  });

  test('pokój po identyfikatorze', () {
    final state = RoomListState(rooms: [general, lodz]);

    expect(state.entry('r2'), lodz);
    expect(state.entry('brak'), isNull);
  });

  test('tytuły rozmów bezpośrednich według ustawienia serwera', () {
    const state = RoomListState();
    expect(state.titleOf(dm), 'anna');
    expect(
      const RoomListState(settings: ServerSettings({'UI_Use_Real_Name': true}))
          .titleOf(dm),
      'Anna Żółkiewska',
    );
  });

  blocTest<RoomListCubit, RoomListState>(
    'ustawienie UI_Use_Real_Name z serwera',
    setUp: () => account = FakeAccountRepository(
      rooms: rooms,
      settings: const ServerSettings({'UI_Use_Real_Name': true}),
    ),
    build: () => RoomListCubit(account),
    verify: (cubit) => expect(cubit.state.useRealName, isTrue),
  );

  blocTest<RoomListCubit, RoomListState>(
    'błąd odczytu i ponowna próba',
    build: () => RoomListCubit(account),
    act: (cubit) async {
      await Future<void>.delayed(Duration.zero);
      rooms.fail(StateError('baza'));
      await Future<void>.delayed(Duration.zero);
      await cubit.retry();
    },
    skip: 1,
    expect: () => [
      isA<RoomListState>().having(
        (s) => s.status,
        'status',
        RoomListStatus.failed,
      ),
      isA<RoomListState>().having(
        (s) => s.status,
        'status',
        RoomListStatus.loading,
      ),
      isA<RoomListState>().having(
        (s) => s.status,
        'status',
        RoomListStatus.ready,
      ),
    ],
  );

  Future<RoomListCubit> failedCubit() async {
    final cubit = RoomListCubit(account);
    await Future<void>.delayed(Duration.zero);
    rooms.fail(StateError('baza'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.status, RoomListStatus.failed);
    return cubit;
  }

  test('podwójna ponowna próba nie zostawia subskrypcji po zamknięciu', () async {
    final cubit = await failedCubit();

    await Future.wait([cubit.retry(), cubit.retry()]);
    await Future<void>.delayed(Duration.zero);
    await cubit.close();
    // Pozostawiona subskrypcja emitowałaby do zamkniętego cubita (StateError).
    rooms.emit([general]);
    await Future<void>.delayed(Duration.zero);
  });

  test('zamknięcie w trakcie ponownej próby nie zakłada subskrypcji', () async {
    final cubit = await failedCubit();

    final retry = cubit.retry();
    await cubit.close();
    await retry;
    rooms.emit([general]);
    await Future<void>.delayed(Duration.zero);
  });
}
