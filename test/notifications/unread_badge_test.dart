import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

RoomEntry _room(
  String rid, {
  RoomType type = RoomType.channel,
  bool alert = false,
  int unread = 0,
  bool open = true,
  bool hideUnread = false,
  bool archived = false,
}) => RoomEntry(
  subscription: Subscription(
    id: 's-$rid',
    rid: rid,
    type: type,
    alert: alert,
    unread: unread,
    open: open,
    hideUnreadStatus: hideUnread,
    archived: archived,
  ),
);

void main() {
  group('UnreadSummary.of', () {
    final rows = <(String, List<RoomEntry>, UserPreferences, String)>[
      ('nic nieprzeczytanego', [_room('a')], UserPreferences.empty, ''),
      (
        'sam alert: kropka',
        [_room('a', alert: true)],
        UserPreferences.empty,
        '•',
      ),
      (
        'alert bez unreadAlert: nic',
        [_room('a', alert: true)],
        const UserPreferences({'unreadAlert': false}),
        '',
      ),
      (
        'wzmianki i rozmowy bezpośrednie liczbą',
        [
          _room('a', alert: true, unread: 2),
          _room('d', type: RoomType.direct, alert: true, unread: 3),
          _room('c', alert: true),
        ],
        UserPreferences.empty,
        '5',
      ),
      (
        'unread bez alertu też się liczy',
        [_room('a', unread: 1)],
        UserPreferences.empty,
        '1',
      ),
      (
        'pokoje ukryte z listy, z hideUnreadStatus i archiwalne pomijane',
        [
          _room('a', alert: true, unread: 4, open: false),
          _room('b', alert: true, unread: 4, hideUnread: true),
          _room('c', alert: true, unread: 4, archived: true),
        ],
        UserPreferences.empty,
        '',
      ),
      (
        'ponad 999',
        [_room('a', unread: 600), _room('b', unread: 600)],
        UserPreferences.empty,
        '999+',
      ),
    ];
    for (final (name, rooms, prefs, label) in rows) {
      test(name, () {
        expect(UnreadSummary.of(rooms, preferences: prefs).label, label);
      });
    }
  });

  test('tytuł karty jak w kliencie web', () {
    expect(unreadTitle('flutchat', UnreadSummary.none), 'flutchat');
    expect(
      unreadTitle('flutchat', const UnreadSummary(count: 3)),
      '(3) flutchat',
    );
    expect(
      unreadTitle('flutchat', const UnreadSummary(alert: true)),
      '(•) flutchat',
    );
  });

  test('suma kont', () {
    final badges = UnreadBadges();
    var changes = 0;
    badges.addListener(() => changes++);
    badges.set('a', const UnreadSummary(count: 2));
    badges.set('b', const UnreadSummary(alert: true));
    expect(badges.value, const UnreadSummary(count: 2, alert: true));
    badges.set('b', const UnreadSummary(alert: true));
    expect(changes, 2);
    badges.remove('a');
    expect(badges.value.label, '•');
  });

  group('NotificationPayload', () {
    test('w obie strony', () {
      const target = NotificationTarget(
        accountKey: 'u@https://chat.example',
        rid: 'r',
        threadId: 't',
        messageId: 'm',
      );
      expect(
        NotificationPayload.decode(NotificationPayload.encode(target)),
        target,
      );
    });

    test('obce i uszkodzone dane', () {
      for (final payload in [
        null,
        '',
        'x',
        '[]',
        '{"a":1,"r":"x"}',
        '{"a":"","r":"x"}',
      ]) {
        expect(NotificationPayload.decode(payload), isNull, reason: payload);
      }
    });

    test('id powiadomienia stałe i różne dla pokoi i kont', () {
      expect(notificationIdFor('a', 'r'), notificationIdFor('a', 'r'));
      expect(notificationIdFor('a', 'r'), isNot(notificationIdFor('a', 's')));
      expect(notificationIdFor('a', 'r'), isNot(notificationIdFor('b', 'r')));
      expect(notificationIdFor('a', 'r'), inInclusiveRange(0, 0x7fffffff));
    });
  });
}
