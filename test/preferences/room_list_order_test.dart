import 'package:flutchat/src/preferences/room_list_order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

DateTime _at(int minute) => DateTime.utc(2026, 12, 22, 10, minute);

/// Pokoje do tabel: kanał, grupa, rozmowa, dyskusja, zespół, omnichannel; różne czasy i nazwy.
final _general = roomEntry('general', name: 'general', lastMessageAt: _at(5));
final _zeta = roomEntry(
  'zeta',
  type: RoomType.privateGroup,
  name: 'Zeta',
  lastMessageAt: _at(30),
);
final _bob = roomEntry(
  'dm-bob',
  type: RoomType.direct,
  name: 'bob',
  fname: 'Adam Bob',
  lastMessageAt: _at(20),
);
final _discussion = roomEntry(
  'disc',
  type: RoomType.privateGroup,
  name: 'xyz123',
  fname: 'Dyskusja',
  room: Room(
    id: 'disc',
    type: RoomType.privateGroup,
    name: 'xyz123',
    friendlyName: 'Dyskusja',
    parentRoomId: 'general',
    lastMessageAt: _at(10),
  ),
);
final _team = roomEntry(
  'team',
  name: 'Ekipa',
  room: Room(
    id: 'team',
    type: RoomType.channel,
    name: 'Ekipa',
    teamMain: true,
    lastMessageAt: _at(1),
  ),
);
final _unreadFav = roomEntry(
  'alfa',
  name: 'alfa',
  favorite: true,
  unread: 2,
  lastMessageAt: _at(2),
);
final _favorite = roomEntry(
  'beta',
  type: RoomType.direct,
  name: 'beta',
  favorite: true,
  lastMessageAt: _at(3),
);
final _hiddenUnread = roomEntry(
  'cisza',
  name: 'cisza',
  alert: true,
  hideUnreadStatus: true,
  lastMessageAt: _at(4),
);
final _livechat = roomEntry('lc', type: RoomType.omnichannel, name: 'klient');

final _all = [
  _general,
  _zeta,
  _bob,
  _discussion,
  _team,
  _unreadFav,
  _favorite,
  _hiddenUnread,
  _livechat,
];

void main() {
  group('sortRooms', () {
    final cases =
        <
          ({
            String name,
            RoomSortBy sortBy,
            bool realName,
            List<RoomEntry> input,
            List<String> expected,
          })
        >[
          (
            name: 'aktywność: od najnowszej',
            sortBy: RoomSortBy.activity,
            realName: false,
            input: [_general, _zeta, _bob, _discussion],
            expected: ['zeta', 'dm-bob', 'disc', 'general'],
          ),
          (
            name: 'alfabet po loginie, bez wielkości liter',
            sortBy: RoomSortBy.alphabetical,
            realName: false,
            input: [_zeta, _general, _bob, _discussion],
            // Dyskusja zawsze po nazwie przyjaznej; rozmowa po loginie.
            expected: ['dm-bob', 'disc', 'general', 'zeta'],
          ),
          (
            name: 'alfabet po nazwisku przy UI_Use_Real_Name',
            sortBy: RoomSortBy.alphabetical,
            realName: true,
            input: [_zeta, _general, _bob, _discussion],
            expected: ['dm-bob', 'disc', 'general', 'zeta'],
          ),
          (
            name: 'remis czasu: po rid',
            sortBy: RoomSortBy.activity,
            realName: false,
            input: [
              roomEntry('b', lastMessageAt: _at(1)),
              roomEntry('a', lastMessageAt: _at(1)),
            ],
            expected: ['a', 'b'],
          ),
          (
            name: 'remis nazwy: po rid',
            sortBy: RoomSortBy.alphabetical,
            realName: false,
            input: [
              roomEntry('r2', name: 'Ala'),
              roomEntry('r1', name: 'ala'),
            ],
            expected: ['r1', 'r2'],
          ),
          (
            name: 'pusta lista',
            sortBy: RoomSortBy.alphabetical,
            realName: false,
            input: [],
            expected: [],
          ),
        ];
    for (final c in cases) {
      test(c.name, () {
        expect(
          sortRooms(
            c.input,
            sortBy: c.sortBy,
            useRealName: c.realName,
          ).map((e) => e.rid).toList(),
          c.expected,
        );
      });
    }

    test('rozmowa po nazwisku tylko z UI_Use_Real_Name', () {
      final adam = roomEntry(
        'd1',
        type: RoomType.direct,
        name: 'zz',
        fname: 'Adam',
      );
      final bea = roomEntry(
        'd2',
        type: RoomType.direct,
        name: 'aa',
        fname: 'Zofia',
      );
      expect(
        sortRooms([
          adam,
          bea,
        ], sortBy: RoomSortBy.alphabetical).map((e) => e.rid),
        ['d2', 'd1'],
      );
      expect(
        sortRooms(
          [adam, bea],
          sortBy: RoomSortBy.alphabetical,
          useRealName: true,
        ).map((e) => e.rid),
        ['d1', 'd2'],
      );
    });
  });

  group('groupRooms', () {
    final cases =
        <
          ({
            String name,
            RoomListOrder order,
            Map<RoomSectionKind, List<String>> expected,
          })
        >[
          (
            name: 'domyślnie: ulubione, zespoły, dyskusje, kanały, rozmowy',
            order: const RoomListOrder(),
            expected: {
              RoomSectionKind.favorites: ['beta', 'alfa'],
              RoomSectionKind.teams: ['team'],
              RoomSectionKind.discussions: ['disc'],
              RoomSectionKind.channels: ['zeta', 'general', 'cisza'],
              RoomSectionKind.directMessages: ['dm-bob'],
              RoomSectionKind.conversations: ['lc'],
            },
          ),
          (
            name: 'nieprzeczytane na górze, przed ulubionymi; ukryty stan się nie liczy',
            order: const RoomListOrder(showUnread: true),
            expected: {
              RoomSectionKind.unread: ['alfa'],
              RoomSectionKind.favorites: ['beta'],
              RoomSectionKind.teams: ['team'],
              RoomSectionKind.discussions: ['disc'],
              RoomSectionKind.channels: ['zeta', 'general', 'cisza'],
              RoomSectionKind.directMessages: ['dm-bob'],
              RoomSectionKind.conversations: ['lc'],
            },
          ),
          (
            name: 'bez ulubionych: ulubione wracają do typów',
            order: const RoomListOrder(showFavorites: false),
            expected: {
              RoomSectionKind.teams: ['team'],
              RoomSectionKind.discussions: ['disc'],
              RoomSectionKind.channels: ['zeta', 'general', 'cisza', 'alfa'],
              RoomSectionKind.directMessages: ['dm-bob', 'beta'],
              RoomSectionKind.conversations: ['lc'],
            },
          ),
          (
            name: 'bez grupowania: jedna sekcja rozmów',
            order: const RoomListOrder(groupByType: false, showUnread: true),
            expected: {
              RoomSectionKind.unread: ['alfa'],
              RoomSectionKind.favorites: ['beta'],
              RoomSectionKind.conversations: [
                'zeta',
                'dm-bob',
                'disc',
                'general',
                'cisza',
                'team',
                'lc',
              ],
            },
          ),
          (
            name: 'dyskusje wyłączone na serwerze: dyskusja jest kanałem',
            order: const RoomListOrder(
              discussionsEnabled: false,
              showFavorites: false,
            ),
            expected: {
              RoomSectionKind.teams: ['team'],
              RoomSectionKind.channels: [
                'zeta',
                'disc',
                'general',
                'cisza',
                'alfa',
              ],
              RoomSectionKind.directMessages: ['dm-bob', 'beta'],
              RoomSectionKind.conversations: ['lc'],
            },
          ),
          (
            name: 'alfabetycznie w sekcjach',
            order: const RoomListOrder(sortBy: RoomSortBy.alphabetical),
            expected: {
              RoomSectionKind.favorites: ['alfa', 'beta'],
              RoomSectionKind.teams: ['team'],
              RoomSectionKind.discussions: ['disc'],
              RoomSectionKind.channels: ['cisza', 'general', 'zeta'],
              RoomSectionKind.directMessages: ['dm-bob'],
              RoomSectionKind.conversations: ['lc'],
            },
          ),
        ];
    for (final c in cases) {
      test(c.name, () {
        final sections = groupRooms(_all, c.order);
        expect({
          for (final s in sections) s.kind: [for (final e in s.rooms) e.rid],
        }, c.expected);
        expect(
          [for (final s in sections) s.kind],
          c.expected.keys.toList(),
          reason: 'kolejność sekcji',
        );
      });
    }

    test('kolejność sekcji z preferencji, puste pominięte', () {
      final sections = groupRooms(
        [_general, _bob, _favorite],
        const RoomListOrder(
          sectionsOrder: [
            RoomSectionKind.directMessages,
            RoomSectionKind.channels,
            RoomSectionKind.favorites,
            RoomSectionKind.unread,
          ],
        ),
      );
      expect(sections.map((s) => s.kind), [
        RoomSectionKind.directMessages,
        RoomSectionKind.channels,
        RoomSectionKind.favorites,
      ]);
    });

    test(
      'nieprzeczytane wątki: sekcja „Nieprzeczytane” (jak isUnreadRoom web)',
      () {
        final threads = roomEntry('w');
        final entry = RoomEntry(
          subscription: threads.subscription.copyWith(unreadThreads: ['t1']),
          room: threads.room,
        );
        expect(entry.hasUnread, isTrue);
        expect(
          sectionOf(entry, const RoomListOrder(showUnread: true)),
          RoomSectionKind.unread,
        );
        final hidden = RoomEntry(
          subscription: entry.subscription.copyWith(hideUnreadStatus: true),
          room: entry.room,
        );
        expect(
          sectionOf(hidden, const RoomListOrder(showUnread: true)),
          isNot(RoomSectionKind.unread),
        );
      },
    );

    test('zaproszenia (RL-15) zawsze na górze, przed nieprzeczytanymi i '
        'kolejnością z preferencji', () {
      final invite = RoomEntry(
        subscription: _bob.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa'),
          unread: 1,
          userMentions: 1,
        ),
        room: _bob.room,
      );
      final sections = groupRooms(
        [_general, invite, _favorite],
        const RoomListOrder(
          showUnread: true,
          sectionsOrder: [RoomSectionKind.channels, RoomSectionKind.favorites],
        ),
      );
      expect(sections.map((s) => s.kind), [
        RoomSectionKind.invites,
        RoomSectionKind.channels,
        RoomSectionKind.favorites,
      ]);
      expect(sections.first.rooms.single.rid, 'dm-bob');
      // Bez grupowania według typu też osobno.
      expect(
        sectionOf(invite, const RoomListOrder(groupByType: false)),
        RoomSectionKind.invites,
      );
    });

    test('nieznany status subskrypcji: pokój według typu', () {
      final odd = RoomEntry(
        subscription: _general.subscription.copyWith(status: 'COS_NOWEGO'),
        room: _general.room,
      );
      expect(sectionOf(odd, const RoomListOrder()), RoomSectionKind.channels);
    });

    test('zarchiwizowane poza listą (jak getRoomCategory web)', () {
      final archived = RoomEntry(
        subscription: _general.subscription.copyWith(archived: true),
        room: _general.room,
      );
      final sections = groupRooms([archived, _bob], const RoomListOrder());
      expect(sections.expand((s) => s.rooms).map((r) => r.rid), ['dm-bob']);
    });

    test('pokój bez danych pokoju trafia według typu subskrypcji', () {
      final bare = roomEntry('x', type: RoomType.direct, withRoom: false);
      expect(
        sectionOf(bare, const RoomListOrder()),
        RoomSectionKind.directMessages,
      );
    });
  });

  test('RoomListOrder.from: preferencje i ustawienia serwera', () {
    final order = RoomListOrder.from(
      const UserPreferences({
        'sidebarSortby': 'alphabetical',
        'sidebarGroupByType': false,
        'sidebarShowUnread': true,
        'sidebarShowFavorites': true,
        'sidebarSectionsOrder': ['Channels'],
      }),
      const ServerSettings({
        'UI_Use_Real_Name': true,
        'Favorite_Rooms': false,
        'Discussion_enabled': false,
      }),
    );
    expect(order.sortBy, RoomSortBy.alphabetical);
    expect(order.groupByType, isFalse);
    expect(order.showUnread, isTrue);
    expect(order.showFavorites, isFalse, reason: 'Favorite_Rooms wyłączone');
    expect(order.useRealName, isTrue);
    expect(order.discussionsEnabled, isFalse);
    expect(order.sectionsOrder.first, RoomSectionKind.channels);
    expect(
      RoomListOrder.from(UserPreferences.empty, const ServerSettings({})),
      const RoomListOrder(),
    );
  });
}
