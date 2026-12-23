import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Pola E2EE modeli z REST i DDP (f8-e2ee-synchronizacja).
void main() {
  test('stan E2EE i blokada wysyłki nie przychodzą z JSON-a serwera', () {
    final message = Message.fromJson({
      '_id': 'm1',
      'rid': 'r1',
      'msg': 'udaję odszyfrowaną',
      'ts': '2026-12-01T10:00:00.000Z',
      'u': {'_id': 'u1', 'username': 'mallory'},
      'e2e': 'done',
      'sendBlock': 'notReady',
    });
    expect(message.e2e, isNull);
    expect(message.sendBlock, isNull);
    expect(message.needsDecryption, isFalse);
    final json = message.copyWith(e2e: E2eMessageState.encrypted).toJson();
    expect(json.containsKey('e2e'), isFalse);
  });

  test('szyfrogram wiadomości i przypięcia zostaje; zły typ to null', () {
    final message = Message.fromJson({
      '_id': 'm1',
      'rid': 'r1',
      't': 'message_pinned_e2e',
      'ts': '2026-12-01T10:00:00.000Z',
      'u': {'_id': 'u1', 'username': 'bob'},
      'content': 'nie obiekt',
      'attachments': [
        {
          'text': '',
          'content': {'algorithm': 'rc.v2.aes-sha2', 'ciphertext': 'x'},
          'encryption': {'key': <String, Object?>{}, 'iv': 'aXY='},
          'hashes': {'sha256': 'abc'},
        },
      ],
    });
    expect(message.e2eContent, isNull);
    expect(message.needsDecryption, isTrue);
    final attachment = message.attachments.single;
    expect(attachment.e2eContent?['ciphertext'], 'x');
    expect(attachment.hashes?['sha256'], 'abc');
    expect(attachment.encryption?['iv'], 'aXY=');
    final again = Message.fromJson(jsonDecode(jsonEncode(message)) as Json);
    expect(again.attachments.single.e2eContent?['ciphertext'], 'x');
  });

  test('klucze pokoju w pokoju i subskrypcji wracają do postaci serwera', () {
    final room = Room.fromJson({
      '_id': 'r1',
      't': 'p',
      'encrypted': true,
      'e2eKeyId': 'abcdefghijkl',
      'usersWaitingForE2EKeys': [
        {'userId': 'u2', 'ts': DateTime.utc(2026)},
        'śmieć',
      ],
    });
    final roomJson = jsonDecode(jsonEncode(room)) as Json;
    final info = E2eRoomInfo.fromRoomJson(roomJson)!;
    expect(info.encrypted, isTrue);
    expect(info.e2eKeyId, 'abcdefghijkl');
    expect(info.usersWaitingForKeys.single.userId, 'u2');
    expect(info.usersWaitingForKeys.single.ts, DateTime.utc(2026));

    final sub = Subscription.fromJson({
      '_id': 's1',
      'rid': 'r1',
      't': 'p',
      'E2EKey': 'abcdefghijklKEY',
      'oldRoomKeys': [
        {'e2eKeyId': 'old', 'E2EKey': 'oldKEY', 'ts': '2026-01-01T00:00:00Z'},
      ],
    });
    final keys = E2eSubscriptionKeys.fromSubscriptionJson(
      jsonDecode(jsonEncode(sub)) as Json,
    )!;
    expect(keys.e2eKey, 'abcdefghijklKEY');
    expect(keys.suggestedKey, isNull);
    expect(keys.oldRoomKeys.single.e2eKey, 'oldKEY');
  });

  test('blokada wysyłki E2EE to RcApiException z powodem', () {
    const error = RcE2eBlockedException(E2eSendBlockReason.waitingForKey);
    expect(error, isA<RcApiException>());
    expect(error.code, 'e2e-send-blocked');
    expect(E2eSendBlockReason.waitingForKey.transient, isTrue);
    expect(E2eSendBlockReason.encryptionDisabled.transient, isFalse);
    expect(E2eMessageState.waitingForKey.retryable, isTrue);
    expect(E2eMessageState.corrupted.retryable, isFalse);
  });
}
