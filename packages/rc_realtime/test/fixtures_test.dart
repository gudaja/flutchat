import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_realtime/src/event_parser.dart';
import 'package:test/test.dart';

typedef Frame = Map<String, Object?>;

Frame _fixture(String name) =>
    jsonDecode(File('../../test/fixtures/ddp/$name.json').readAsStringSync())
        as Frame;

List<Frame> _frames(Frame fixture, String key) =>
    (fixture[key]! as List<Object?>).cast<Frame>();

RealtimeEvent _event(Frame frame) => switch (parseChanged(frame)) {
  EventItem(:final event) => event,
  final other => throw StateError('Oczekiwano zdarzenia, jest $other'),
};

void main() {
  group('EJSON', () {
    test(r'$date daje DateTime UTC, zagnieżdżone też', () {
      final decoded =
          ejsonDecode({
                'ts': {r'$date': 1797972666947},
                'list': [
                  {r'$date': 0},
                ],
                'query': {
                  r'$gt': {r'$date': 1797972606929},
                },
              })!
              as Frame;
      expect(
        decoded['ts'],
        DateTime.fromMillisecondsSinceEpoch(1797972666947, isUtc: true),
      );
      expect((decoded['list']! as List<Object?>).single, isA<DateTime>());
      expect((decoded['query']! as Frame)[r'$gt'], isA<DateTime>());
    });

    test(r'$binary, $InfNaN i $escape', () {
      expect(ejsonDecode({r'$binary': 'AQID'}), Uint8List.fromList([1, 2, 3]));
      expect(ejsonDecode({r'$InfNaN': 1}), double.infinity);
      expect(ejsonDecode({r'$InfNaN': -1}), double.negativeInfinity);
      expect((ejsonDecode({r'$InfNaN': 0})! as double).isNaN, isTrue);
      expect(
        ejsonDecode({
          r'$escape': {r'$date': 5},
        }),
        {r'$date': 5},
      );
    });

    test('kodowanie jest odwrotnością dekodowania', () {
      final value = {
        'at': DateTime.utc(2026, 12, 22),
        'bytes': Uint8List.fromList([1, 2, 3]),
        'plain': ['a', 1, null],
      };
      final encoded = ejsonEncode(value);
      expect(jsonDecode(jsonEncode(encoded)), {
        'at': {r'$date': DateTime.utc(2026, 12, 22).millisecondsSinceEpoch},
        'bytes': {r'$binary': 'AQID'},
        'plain': ['a', 1, null],
      });
      expect(ejsonDecode(jsonDecode(jsonEncode(encoded))), value);
    });
  });

  group('błędy DDP', () {
    test('limit z details.timeToReset', () {
      final error = DdpError.fromJson(
        _fixture('errors-and-limits')['too_many_requests_method'],
      );
      expect(error.isRateLimited, isTrue);
      expect(error.timeToReset, const Duration(milliseconds: 9887));
      expect(
        error.toException(),
        isA<RcRateLimitedException>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(milliseconds: 9887),
        ),
      );
      final sub =
          _fixture('errors-and-limits')['too_many_requests_subscription']!
              as Frame;
      expect(
        DdpError.fromJson(sub['error']).timeToReset,
        const Duration(milliseconds: 39827),
      );
    });

    test('401 to odrzucony token, not-allowed i 404 nie', () {
      final login = _fixture('login');
      for (final key in ['loginBadResume', 'resumeWithLoggedOutToken']) {
        final error = DdpError.fromJson((login[key]! as Frame)['error']);
        expect(error.isUnauthorized, isTrue, reason: key);
        expect(error.toException(), isA<RcUnauthorizedException>());
      }
      final handshake = _fixture('handshake');
      for (final key in [
        'notify_user_before_login_nosub',
        'unknown_subscription_nosub',
      ]) {
        final error = DdpError.fromJson((handshake[key]! as Frame)['error']);
        expect(error.isUnauthorized, isFalse, reason: key);
        expect(error.isRateLimited, isFalse, reason: key);
      }
    });
  });

  group('stream-room-messages', () {
    final fixture = _fixture('stream-room-messages');

    test('nowa, edytowana, reakcja, wątek i systemowa', () {
      final events = _frames(
        fixture,
        'room_events_in_order',
      ).map(_event).cast<MessageChanged>().toList();
      expect(events, hasLength(8));
      final first = events.first.message;
      expect(first.id, '8dBQSo8kRSLMYm4oz');
      expect(
        first.ts,
        DateTime.fromMillisecondsSinceEpoch(1797972666947, isUtc: true),
      );
      expect(first.author.username, 'r-ddp-u2');
      expect(events.any((e) => e.message.isEdited), isTrue);
      expect(events.any((e) => e.message.reactions.isNotEmpty), isTrue);
      expect(events.any((e) => e.message.threadId != null), isTrue);
      expect(events.any((e) => e.message.threadCount > 0), isTrue);
    });

    test(
      '__my_messages__ tylko z pokoi, w których użytkownik jest członkiem',
      () {
        final frames = [
          ..._frames(fixture, 'my_messages_events'),
          ..._frames(fixture, 'my_messages_non_participant_after_kick'),
        ];
        final participant = frames.where((f) {
          final args = (f['fields']! as Frame)['args']! as List<Object?>;
          return (args[1]! as Frame)['roomParticipant'] == true;
        }).length;
        final parsed = frames.map(parseChanged).whereType<EventItem>().toList();
        expect(parsed, hasLength(participant));
        expect(parsed.length, lessThan(frames.length));
      },
    );

    test('wiadomości systemowe o członkostwie', () {
      final events = _frames(
        fixture,
        'membership_system_messages',
      ).map(_event).cast<MessageChanged>();
      expect(events.map((e) => e.message.systemType), ['au', null, 'ru', null]);
    });
  });

  group('stream-notify-room', () {
    final fixture = _fixture('stream-notify-room');

    test('user-activity: start i stop', () {
      final items = _frames(
        fixture,
        'user_activity',
      ).map(parseChanged).cast<TypingItem>().toList();
      expect(items.map((i) => (i.rid, i.username, i.typing)), [
        ('6b2ae13bdc182f7c26175416', 'r-ddp-u2', true),
        ('6b2ae13bdc182f7c26175416', 'r-ddp-u2', false),
      ]);
    });

    test('deleteMessage i deleteMessageBulk', () {
      final deleted =
          _event(_frames(fixture, 'deleteMessage').single) as MessageDeleted;
      expect(
        (deleted.rid, deleted.id),
        ('6b2ae13bdc182f7c26175416', 'wggLa67d4sLKrp2ut'),
      );
      final bulk = _event(
        _frames(fixture, 'deleteMessageBulk').single,
      ) as MessagesDeleted;
      expect(bulk.rid, '6b2ae13bdc182f7c26175416');
      expect(bulk.ids, hasLength(4));
      expect(bulk.filesOnly, isFalse);
      // `rooms.cleanHistory` bez „włącznie”: `$gt`/`$lt`.
      expect(bulk.inclusive, isFalse);
      expect(
        bulk.after,
        DateTime.fromMillisecondsSinceEpoch(1797972606929, isUtc: true),
      );
      expect(
        bulk.before,
        DateTime.fromMillisecondsSinceEpoch(1797972678259, isUtc: true),
      );
    });

    test('bulk z filesOnly: same pliki i załącznik zastępczy (NAP-36)', () {
      // Kształt z `cleanRoomHistory` serwera 9.1.2 (polityka przechowywania z filesOnly).
      final frame = _frames(fixture, 'deleteMessageBulk').single;
      final fields = frame['fields']! as Frame;
      final query = {
        ...((fields['args']! as List<Object?>).single! as Frame),
        'ts': {
          r'$gte': {r'$date': -62135596800000},
          r'$lte': {r'$date': 1797972678259},
        },
        'filesOnly': true,
        'replaceFileAttachmentsWith': {
          'type': 'removed-file',
          'color': '#fd745e',
          'text': '_Plik usunięty przez politykę przechowywania_',
        },
      };
      final event = _event({
        ...frame,
        'fields': {
          ...fields,
          'args': [query],
        },
      }) as MessagesDeleted;
      expect(event.filesOnly, isTrue);
      expect(event.replaceFilesWith?.type, 'removed-file');
      expect(event.replaceFilesWith?.text, startsWith('_Plik usunięty'));
      expect(event.after?.year, 1);
      expect(event.inclusive, isTrue);
      expect(
        event.before,
        DateTime.fromMillisecondsSinceEpoch(1797972678259, isUtc: true),
      );
    });

    test('bulk bez ids każe pobrać historię od nowa', () {
      final frame = _frames(fixture, 'deleteMessageBulk').single;
      final fields = frame['fields']! as Frame;
      final query = {...((fields['args']! as List<Object?>).single! as Frame)}
        ..remove('ids');
      final event = _event({
        ...frame,
        'fields': {
          ...fields,
          'args': [query],
        },
      }) as MessagesDeleted;
      expect(event.ids, isEmpty);
    });
  });

  group('stream-notify-user', () {
    final fixture = _fixture('stream-notify-user');

    test('subscriptions-changed: updated, inserted i removed', () {
      final events = [
        ..._frames(fixture, 'subscriptions-changed'),
        ..._frames(fixture, 'subscriptions-changed_read_and_unread'),
        ..._frames(fixture, 'subscriptions-changed_inserted_removed'),
      ].map(_event).toList();
      expect(events.whereType<SubscriptionChanged>(), hasLength(6));
      final removed = events.whereType<SubscriptionRemoved>().single;
      expect(
        (removed.id, removed.rid),
        ('6b2ae308dc182f7c26175627', '6b2ae13bdc182f7c2617541d'),
      );
      final changed = events.whereType<SubscriptionChanged>().first;
      expect(changed.subscription.rid, '6b2ae13bdc182f7c26175416');
      expect(changed.subscription.alert, isTrue);
    });

    test('rooms-changed', () {
      final events = [
        ..._frames(fixture, 'rooms-changed'),
        ..._frames(fixture, 'rooms-changed_inserted'),
      ].map(_event).cast<RoomChanged>().toList();
      expect(events, hasLength(4));
      expect(events.first.room.id, '6b2ae13bdc182f7c26175416');
      expect(events.first.room.type, RoomType.channel);
    });

    test('notification', () {
      final events = _frames(
        fixture,
        'notification',
      ).map(_event).cast<NotificationReceived>().toList();
      expect(events, hasLength(3));
      final first = events.first;
      expect(first.rid, '6b2ae13bdc182f7c26175416');
      expect(first.title, '#r-ddp-room');
      expect(first.messageId, '8dBQSo8kRSLMYm4oz');
      expect(first.sender?.username, 'r-ddp-u2');
    });

    test('notification: typ pokoju i treść, bez wątku', () {
      final first = _event(
        _frames(fixture, 'notification').first,
      ) as NotificationReceived;
      expect(first.roomType, RoomType.channel);
      expect(first.threadId, isNull);
      expect(first.messageText, 'hello from u2 1797972666929');
      expect(first.messageType, isNull);
    });

    // Ramki z serwera 9.1.2 (odpowiedź w wątku; z `tshow` serwer wysyła to samo, bez pola
    // `tshow`) i kształt dla wiadomości szyfrowanej oraz omnichannel z pustymi polami.
    Frame notification(Map<String, Object?> payload, {String text = 't'}) => {
      'msg': 'changed',
      'collection': 'stream-notify-user',
      'id': 'id',
      'fields': {
        'eventName': 'u1/notification',
        'args': [
          {'title': '#pokoj', 'text': text, 'payload': payload},
        ],
      },
    };

    test('notification: wątek, szyfrowana wiadomość i dźwięk pokoju', () {
      final thread = _event(
        notification({
          '_id': '8pLHL65CxfeHJe2cd',
          'rid': '6b2b25f4dc182f7c2617afbd',
          'tmid': 'BbA5dEEe2AjwxcD3x',
          'sender': {'_id': 'amL933zBScMBAuH2S', 'username': 'bob'},
          'type': 'p',
          'message': {'msg': 'in thread @alice'},
          'name': 'f5p-probe',
        }, text: 'bob: in thread @alice'),
      ) as NotificationReceived;
      expect(thread.threadId, 'BbA5dEEe2AjwxcD3x');
      expect(thread.roomType, RoomType.privateGroup);
      expect(thread.messageText, 'in thread @alice');

      final e2e = _event(
        notification({
          '_id': 'm2',
          'rid': 'r2',
          'type': 'd',
          'message': {'msg': 'U2FsdGVk', 't': 'e2e'},
          'audioNotificationValue': 'beep',
        }, text: 'Encrypted message'),
      ) as NotificationReceived;
      expect(e2e.roomType, RoomType.direct);
      expect(e2e.messageType, 'e2e');
      expect(e2e.audioNotificationValue, 'beep');
      expect(e2e.text, 'Encrypted message');

      final omni = _event(
        notification({
          '_id': '',
          'rid': 'r3',
          'tmid': '',
          'type': 'l',
          'message': {'msg': ''},
        }),
      ) as NotificationReceived;
      expect(omni.messageId, isNull);
      expect(omni.threadId, isNull);
      expect(omni.roomType, RoomType.omnichannel);
    });

    test('userData: diff z usuniętymi polami jako null', () {
      final events = _frames(
        fixture,
        'userData',
      ).map(_event).cast<OwnUserChanged>().toList();
      expect(events.first.diff, {
        'status': 'away',
        'statusText': null,
        'statusSource': null,
        'statusExpiresAt': null,
      });
      expect(events.last.diff, {
        'status': 'busy',
        'statusText': 'focus',
        'statusSource': 'manual',
        'statusExpiresAt': null,
      });
    });

    test('wiadomość efemeryczna: komunikat tylko dla mnie', () {
      final event = _event(
        _frames(fixture, 'message_ephemeral').single,
      ) as EphemeralMessageReceived;
      final message = event.message;
      expect(message.id, 'f9f08fc8-dec1-405c-862f-0184acf8dbab');
      expect(message.rid, '6b2ae13bdc182f7c26175416');
      expect(message.author.username, 'rocket.cat');
      expect(message.text, 'No user exists by the name of `@nobody-r-ddp-zz`.');
      expect(message.md, isNotEmpty);
      expect(
        message.ts,
        DateTime.fromMillisecondsSinceEpoch(1797972742726, isUtc: true),
      );
    });

    test('wiadomość efemeryczna bez _id, ts i nadawcy', () {
      final event =
          parseChanged({
                'msg': 'changed',
                'collection': 'stream-notify-user',
                'fields': {
                  'eventName': 'u1/message',
                  'args': [
                    {'rid': 'r1', 'msg': 'Nie ma takiej komendy'},
                  ],
                },
              })!
              as EventItem;
      final message = (event.event as EphemeralMessageReceived).message;
      expect(message.rid, 'r1');
      expect(message.text, 'Nie ma takiej komendy');
      expect(message.author.id, 'rocket.cat');
      expect(message.id, startsWith('ephemeral-'));
    });

    test('odpowiedź aplikacji UiKit ze strumienia', () {
      Map<String, Object?> frame(Object? payload) => {
        'msg': 'changed',
        'collection': 'stream-notify-user',
        'fields': {
          'eventName': 'u1/uiInteraction',
          'args': [payload],
        },
      };
      final item =
          parseChanged(
                frame({
                  'type': 'modal.open',
                  'triggerId': 't1',
                  'appId': 'app-1',
                  'view': {
                    'id': 'v1',
                    'appId': 'app-1',
                    'title': {'type': 'plain_text', 'text': 'Ankieta'},
                    'blocks': [
                      {'type': 'divider', 'blockId': 'b1'},
                    ],
                  },
                }),
              )!
              as EventItem;
      final interaction = (item.event as UiKitInteractionReceived).interaction;
      expect(interaction.type, UiKitInteractionType.modalOpen);
      expect(interaction.triggerId, 't1');
      expect(interaction.view!.id, 'v1');
      expect(interaction.view!.blocks, [const UiKitDivider(blockId: 'b1')]);
      expect(parseChanged(frame({'type': 'modal.open'})), isNull);
      expect(parseChanged(frame('tekst')), isNull);
    });
  });

  group('stream-notify-logged', () {
    final fixture = _fixture('stream-notify-logged');

    test('updateAvatar', () {
      final event =
          _event(_frames(fixture, 'updateAvatar').single) as AvatarChanged;
      expect((event.username, event.etag), ('r-ddp-u2', 'Bee22Rs85RujdF3o6'));
    });

    test('updateEmojiCustom: pierwsze bez _id, drugie z emoji', () {
      final events = _frames(
        fixture,
        'updateEmojiCustom',
      ).map(_event).cast<CustomEmojiChanged>().toList();
      expect(events, hasLength(2));
      expect(events.first.emoji, isNull);
      final emoji = events.last.emoji!;
      expect(
        (emoji.id, emoji.name, emoji.extension, emoji.etag),
        ('6b2ae30ddc182f7c2617562f', 'r-ddp-emoji', 'png', 'a149af'),
      );
      expect(emoji.aliases, isEmpty);
    });

    test('deleteEmojiCustom: id i nazwa', () {
      final event = _event(
        _frames(fixture, 'deleteEmojiCustom').single,
      ) as CustomEmojiDeleted;
      expect(
        (event.id, event.name),
        ('6b2ae447dc182f7c26175737', 'r-ddp-emoji2'),
      );
    });

    test('roles-change: rola w pokoju dodana i odebrana', () {
      final events = _frames(
        fixture,
        'roles-change',
      ).map(_event).cast<UserRoleChanged>().toList();
      expect(events.map((e) => (e.userId, e.role, e.added, e.scope)), [
        ('Rvpd7myyTobRNp26D', 'moderator', true, '6b2ae13bdc182f7c26175416'),
        ('Rvpd7myyTobRNp26D', 'moderator', false, '6b2ae13bdc182f7c26175416'),
      ]);
    });

    test('pozostałe zdarzenia nie mają odpowiednika w kontrakcie', () {
      for (final key in [
        'user-status',
        'updateCustomUserStatus',
        'deleteCustomUserStatus',
        'Users:Deleted',
      ]) {
        for (final frame in _frames(fixture, key)) {
          expect(parseChanged(frame), isNull, reason: key);
        }
      }
    });
  });

  group('stream-user-presence', () {
    test('kody 0..3 i tekst statusu', () {
      final events = _frames(
        _fixture('stream-user-presence'),
        'events',
      ).map(_event).cast<PresenceChanged>().toList();
      expect(events.map((e) => (e.userId, e.presence, e.statusText)), [
        ('Rvpd7myyTobRNp26D', UserPresence.away, null),
        ('Rvpd7myyTobRNp26D', UserPresence.online, null),
        ('Rvpd7myyTobRNp26D', UserPresence.busy, 'focus'),
      ]);
    });
  });

  group('stream-notify-all', () {
    test('public-settings-changed', () {
      final event = _event({
        'msg': 'changed',
        'collection': 'stream-notify-all',
        'id': 'id',
        'fields': {
          'eventName': 'public-settings-changed',
          'args': [
            'updated',
            {'_id': 'UI_Use_Real_Name', 'value': true},
          ],
        },
      }) as ServerSettingChanged;
      expect((event.id, event.value), ('UI_Use_Real_Name', true));
    });
  });
}
