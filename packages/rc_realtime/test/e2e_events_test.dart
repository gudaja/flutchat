import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:test/test.dart';

import 'support/fakes.dart';

const _uid = 'HTvrmpuR8zmExoXdm';

Map<String, Object?> _userFrame(String event, List<Object?> args) => {
  'msg': 'changed',
  'collection': 'stream-notify-user',
  'id': 'id',
  'fields': {'eventName': '$_uid/$event', 'args': args},
};

void main() {
  group('E2EE w połączeniu na żywo', () {
    test('prośba o klucz od innego członka to E2eKeyRequested', () async {
      final h = Harness();
      await h.connect();
      h
        ..push(_userFrame('e2ekeyRequest', ['r1', 'abcdefghijkl']))
        // Zły kształt: pomijany bez błędu.
        ..push(_userFrame('e2ekeyRequest', ['r1']))
        ..push(_userFrame('e2ekeyRequest', [1, 2]));
      await h.pump();
      final requests = h.events.whereType<E2eKeyRequested>().toList();
      expect(requests, hasLength(1));
      expect(
        (requests.single.rid, requests.single.keyId),
        ('r1', 'abcdefghijkl'),
      );
    });

    test('requestE2eKey wysyła stream-notify-room-users', () async {
      final h = Harness();
      // Bez połączenia nic nie idzie i nic nie czeka.
      await h.realtime.requestE2eKey('r1', 'k1');
      expect(h.channels, isEmpty);

      await h.connect();
      final sent = h.realtime.requestE2eKey('r1', 'abcdefghijkl');
      await h.pump();
      final call = h.channel.lastMethod('stream-notify-room-users')!;
      expect(call['params'], ['r1/e2ekeyRequest', 'r1', 'abcdefghijkl']);
      h.push({'msg': 'result', 'id': call['id']});
      await h.pump();
      await sent;

      // Odmowa serwera nie jest błędem wywołującego.
      final refused = h.realtime.requestE2eKey('r1', 'abcdefghijkl');
      await h.pump();
      final second = h.channel.lastMethod('stream-notify-room-users')!;
      h.push({
        'msg': 'result',
        'id': second['id'],
        'error': {'error': 'not-allowed'},
      });
      await h.pump();
      await refused;
    });

    test('rooms-changed i subscriptions-changed niosą pola E2EE', () async {
      final h = Harness();
      await h.connect();
      h
        ..push(
          _userFrame('rooms-changed', [
            'updated',
            {
              '_id': 'r1',
              't': 'p',
              'encrypted': true,
              'e2eKeyId': 'abcdefghijkl',
              'usersWaitingForE2EKeys': [
                {
                  'userId': 'u2',
                  'ts': {r'$date': 1766000000000},
                },
              ],
              '_updatedAt': {r'$date': 1766000000000},
            },
          ]),
        )
        ..push(
          _userFrame('subscriptions-changed', [
            'updated',
            {
              '_id': 's1',
              'rid': 'r1',
              't': 'p',
              'E2EKey': 'abcdefghijklKEY',
              'E2ESuggestedKey': 'abcdefghijklSUG',
              'oldRoomKeys': [
                {
                  'e2eKeyId': 'oldoldoldold',
                  'E2EKey': 'oldoldoldoldKEY',
                  'ts': {r'$date': 1765000000000},
                },
              ],
              'suggestedOldRoomKeys': <Object?>[],
              '_updatedAt': {r'$date': 1766000000000},
            },
          ]),
        );
      await h.pump();
      final room = h.events.whereType<RoomChanged>().single.room;
      expect(room.encrypted, isTrue);
      expect(room.e2eKeyId, 'abcdefghijkl');
      final info = E2eRoomInfo.fromRoomJson(room.toJson())!;
      expect(info.usersWaitingForKeys.single.userId, 'u2');
      expect(info.e2eKeyId, 'abcdefghijkl');
      expect(info.type, RoomType.privateGroup);
      // Daty z DDP da się zapisać jako JSON (baza).
      expect(() => jsonEncode(room), returnsNormally);

      final sub = h.events.whereType<SubscriptionChanged>().single.subscription;
      final keys = E2eSubscriptionKeys.fromSubscriptionJson(sub.toJson())!;
      expect(keys.e2eKey, 'abcdefghijklKEY');
      expect(keys.suggestedKey, 'abcdefghijklSUG');
      expect(keys.oldRoomKeys.single.e2eKeyId, 'oldoldoldold');
      expect(keys.oldRoomKeys.single.ts, isNotNull);
      expect(() => jsonEncode(sub), returnsNormally);
    });

    test(
      'wiadomość szyfrowana zachowuje szyfrogram, a stanu nie da się podrobić',
      () async {
        final h = Harness();
        await h.connect();
        h.push({
          'msg': 'changed',
          'collection': 'stream-room-messages',
          'id': 'id',
          'fields': {
            'eventName': 'r1',
            'args': [
              {
                '_id': 'm1',
                'rid': 'r1',
                'msg': '',
                't': 'e2e',
                'e2e': 'done',
                'content': {
                  'algorithm': 'rc.v2.aes-sha2',
                  'kid': 'abcdefghijkl',
                  'iv': 'aXY=',
                  'ciphertext': 'Y3Q=',
                },
                'ts': {r'$date': 1766000000000},
                'u': {'_id': 'u2', 'username': 'bob'},
                '_updatedAt': {r'$date': 1766000000000},
              },
            ],
          },
        });
        await h.pump();
        final message = h.events.whereType<MessageChanged>().single.message;
        expect(message.e2eContent?['kid'], 'abcdefghijkl');
        expect(message.e2e, isNull);
        expect(message.needsDecryption, isTrue);
      },
    );
  });
}
