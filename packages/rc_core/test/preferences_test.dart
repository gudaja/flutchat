import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  test('domyślne bez danych', () {
    const prefs = UserPreferences.empty;
    expect(prefs.sortBy, RoomSortBy.activity);
    expect(prefs.groupByType, isTrue);
    expect(prefs.showUnread, isFalse);
    expect(prefs.showFavorites, isTrue);
    expect(prefs.clockMode, ClockMode.byServer);
    expect(prefs.sendOnEnter, SendOnEnter.normal);
    expect(prefs.desktopNotifications, NotificationLevel.byDefault);
    expect(prefs.notificationsVolume, 100);
    expect(prefs.newMessageSound, isNull);
    expect(prefs.viewMode, SidebarViewMode.medium);
    expect(prefs.themeAppearance, 'auto');
    expect(prefs.idleTimeLimit, const Duration(minutes: 5));
    // Zaproszenia są zawsze na górze, poza kolejnością z preferencji.
    expect(prefs.sectionsOrder, [
      for (final kind in RoomSectionKind.values)
        if (kind != RoomSectionKind.invites) kind,
    ]);
  });

  test('wartości z /me', () {
    const prefs = UserPreferences({
      'sidebarSortby': 'alphabetical',
      'sidebarGroupByType': false,
      'sidebarShowUnread': true,
      'sidebarShowFavorites': false,
      'clockMode': 2,
      'sendOnEnter': 'alternative',
      'desktopNotifications': 'mentions',
      'pushNotifications': 'nothing',
      'emailNotificationMode': 'nothing',
      'newMessageNotification': 'chime',
      'newRoomNotification': 'none',
      'notificationsSoundVolume': 140,
      'masterVolume': 30,
      'sidebarViewMode': 'condensed',
      'alsoSendThreadToChannel': 'always',
      'idleTimeLimit': 60,
    });
    expect(prefs.sortBy, RoomSortBy.alphabetical);
    expect(prefs.groupByType, isFalse);
    expect(prefs.showUnread, isTrue);
    expect(prefs.showFavorites, isFalse);
    expect(prefs.clockMode, ClockMode.h24);
    expect(prefs.sendOnEnter, SendOnEnter.alternative);
    expect(prefs.desktopNotifications, NotificationLevel.mentions);
    expect(prefs.pushNotifications, NotificationLevel.nothing);
    expect(prefs.emailNotifications, NotificationLevel.nothing);
    expect(prefs.newMessageSound, 'chime');
    expect(prefs.newRoomSound, 'none');
    expect(prefs.notificationsVolume, 100, reason: 'przycięte do 0…100');
    expect(prefs.masterVolume, 30);
    expect(prefs.viewMode, SidebarViewMode.condensed);
    expect(prefs.alsoSendThreadToChannel, ThreadToChannel.always);
    expect(prefs.idleTimeLimit, const Duration(minutes: 1));
  });

  test('nieznane wartości (serwer ich nie sprawdza) dają domyślne', () {
    const prefs = UserPreferences({
      'sidebarSortby': 'zzz',
      'sendOnEnter': 'zzz',
      'clockMode': 'x',
      'sidebarGroupByType': 'tak',
    });
    expect(prefs.sortBy, RoomSortBy.activity);
    expect(prefs.sendOnEnter, SendOnEnter.normal);
    expect(prefs.clockMode, ClockMode.byServer);
    expect(prefs.groupByType, isTrue);
  });

  test('kolejność sekcji: z preferencji, brakujące na końcu, bez powtórek', () {
    const prefs = UserPreferences({
      'sidebarSectionsOrder': [
        'Incoming_Calls',
        'Channels',
        'Unread',
        'Channels',
        'Direct_Messages',
      ],
    });
    expect(prefs.sectionsOrder, [
      RoomSectionKind.channels,
      RoomSectionKind.unread,
      RoomSectionKind.directMessages,
      RoomSectionKind.favorites,
      RoomSectionKind.teams,
      RoomSectionKind.discussions,
      RoomSectionKind.conversations,
    ]);
  });

  test('merge: nadpisuje, null usuwa, równość po treści', () {
    const prefs = UserPreferences({
      'sidebarSortby': 'activity',
      'sidebarSectionsOrder': ['Unread'],
    });
    final merged = prefs.merge({
      'sidebarSortby': 'alphabetical',
      'sidebarSectionsOrder': null,
      'clockMode': 1,
    });
    expect(merged.raw, {'sidebarSortby': 'alphabetical', 'clockMode': 1});
    expect(identical(prefs.merge(const {}), prefs), isTrue);
    expect(
      const UserPreferences({
        'a': [1, 2],
        'b': {'c': true},
      }),
      const UserPreferences({
        'b': {'c': true},
        'a': [1, 2],
      }),
    );
    expect(
      const UserPreferences({
        'a': [1, 2],
      }).hashCode,
      const UserPreferences({
        'a': [1, 2],
      }).hashCode,
    );
    expect(
      const UserPreferences({
        'a': [1, 2],
      }),
      isNot(
        const UserPreferences({
          'a': [2, 1],
        }),
      ),
    );
  });

  test('OwnStatus', () {
    const status = OwnStatus(presence: UserPresence.busy, text: 'x');
    expect(
      status.copyWith(text: ''),
      const OwnStatus(presence: UserPresence.busy),
    );
  });
}
