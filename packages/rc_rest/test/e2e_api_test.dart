import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _me = 'tvz9qvyjeZygcYaNn';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: _me,
  authToken: 'TOKEN-abc123',
  me: const Me(id: _me, username: 'alice'),
);

final _ok = FakeResponse.json({'success': true});

const _content = E2eEncryptedContent(
  algorithm: E2eEncryptedContent.v2,
  kid: 'kid-1',
  iv: 'aXZpdml2aXZpdml2',
  ciphertext: 'c3p5ZnJvZ3JhbQ==',
);

/// Metody E2EE (blok f6-e2ee w [DioRestApi]).
void main() {
  late FakeAdapter adapter;
  late DioRestApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
    );
  }

  RecordedRequest only(String endpoint) =>
      adapter.requests.singleWhere((r) => r.endpoint == endpoint);

  test('fetchMyKeys: napisy JSON; brak kluczy to puste pola', () async {
    serve(
      (_) => FakeResponse.json({
        'public_key': '{"kty":"RSA"}',
        'private_key': '{"iv":"x"}',
        'success': true,
      }),
    );
    final keys = await api.fetchMyKeys();
    expect(keys.publicKey, '{"kty":"RSA"}');
    expect(keys.privateKey, '{"iv":"x"}');
    expect(keys.toString(), isNot(contains('{"iv"')));
    serve((_) => _ok);
    expect((await api.fetchMyKeys()).isEmpty, isTrue);
  });

  test('setRoomKeyId: fałsz przy wyścigu, inne błędy lecą dalej', () async {
    serve(
      (_) => FakeResponse.json({
        'success': false,
        'errorType': 'error-room-e2e-key-already-exists',
      }, status: 400),
    );
    expect(await api.setRoomKeyId('R1', 'k1'), isFalse);
    expect(only('e2e.setRoomKeyID').body, {'rid': 'R1', 'keyID': 'k1'});
    serve(
      (_) => FakeResponse.json({
        'success': false,
        'errorType': 'error-invalid-room',
      }, status: 400),
    );
    await expectLater(
      api.setRoomKeyId('R1', 'k1'),
      throwsA(isA<RcApiException>()),
    );
    serve((_) => _ok);
    expect(await api.setRoomKeyId('R1', 'k1'), isTrue);
  });

  test('sendEncryptedMessage: msg puste, t e2e, content i wzmianki', () async {
    serve(
      (r) => FakeResponse.json({
        'message': {
          ...(r.json['message']! as Json),
          'u': {'_id': _me},
        },
        'success': true,
      }),
    );
    await api.sendEncryptedMessage(
      id: 'M1',
      rid: 'R1',
      content: _content,
      mentions: const E2eMentions(userMentions: ['@bob']),
      threadId: 'T1',
      showInChannel: true,
    );
    expect(only('chat.sendMessage').body, {
      'message': {
        '_id': 'M1',
        'rid': 'R1',
        'msg': '',
        't': 'e2e',
        'e2e': 'pending',
        'content': _content.toJson(),
        'e2eMentions': {
          'e2eUserMentions': ['@bob'],
          'e2eChannelMentions': <String>[],
        },
        'tmid': 'T1',
        'tshow': true,
      },
    });
  });

  test('updateEncryptedMessage i confirmEncryptedMedia', () async {
    serve(
      (r) => FakeResponse.json({
        'message': {'_id': 'M1'},
        'success': true,
      }),
    );
    await api.updateEncryptedMessage(rid: 'R1', id: 'M1', content: _content);
    expect(only('chat.update').body, {
      'roomId': 'R1',
      'msgId': 'M1',
      'content': _content.toJson(),
    });
    await api.confirmEncryptedMedia(
      'R1',
      'F1',
      content: _content,
      fileContent: _content,
    );
    expect(only('rooms.mediaConfirm/R1/F1').body, {
      'msg': '',
      't': 'e2e',
      'content': _content.toJson(),
      'fileContent': _content.toJson(),
    });
  });

  test(
    'uploadEncryptedMedia: plik jako octet-stream i content jako JSON',
    () async {
      serve(
        (_) => FakeResponse.json({
          'file': {'_id': 'F1', 'url': '/file-upload/F1/abc'},
          'success': true,
        }),
      );
      final uploaded = await api.uploadEncryptedMedia(
        'R1',
        fileName: 'abc',
        length: 3,
        read: () => Stream.value([1, 2, 3]),
        content: _content,
      );
      expect(uploaded.id, 'F1');
      final body = latin1.decode(only('rooms.media/R1').bytes);
      expect(body, contains('application/octet-stream'));
      expect(body, contains('name="content"'));
      expect(body, contains(jsonEncode(_content.toJson())));
    },
  );

  test(
    'fetchUsersWaitingForGroupKey: roomIds[] i pomijanie złych wpisów',
    () async {
      serve(
        (_) => FakeResponse.json({
          'usersWaitingForE2EKeys': {
            'R1': [
              {'_id': 'u1', 'public_key': '{"kty":"RSA"}'},
              {'_id': 'u2'},
            ],
          },
          'success': true,
        }),
      );
      final waiting = await api.usersWaitingForGroupKey(['R1', 'R 2']);
      expect(waiting['R1']!.single.userId, 'u1');
      final uri = only('e2e.fetchUsersWaitingForGroupKey').uri;
      expect(uri.queryParametersAll['roomIds[]'], ['R1', 'R 2']);
    },
  );

  test('pola E2EE pokoju i subskrypcji z surowego JSON', () async {
    serve(
      (r) => r.endpoint == 'rooms.info'
          ? FakeResponse.json({
              'room': {
                '_id': 'R1',
                't': 'p',
                'encrypted': true,
                'e2eKeyId': 'k1',
                'usersWaitingForE2EKeys': [
                  {'userId': 'u2', 'ts': '2026-12-22T10:00:00.000Z'},
                ],
              },
              'success': true,
            })
          : FakeResponse.json({
              'subscription': {
                'rid': 'R1',
                'E2EKey': 'k1xyz',
                'oldRoomKeys': [
                  {
                    'e2eKeyId': 'k0',
                    'E2EKey': 'k0abc',
                    'ts': '2026-12-21T10:00:00.000Z',
                  },
                ],
              },
              'success': true,
            }),
    );
    final room = await api.roomInfo('R1');
    expect(room.encrypted, isTrue);
    expect(room.e2eKeyId, 'k1');
    expect(room.usersWaitingForKeys.single.userId, 'u2');
    final sub = (await api.subscriptionKeys('R1'))!;
    expect(sub.e2eKey, 'k1xyz');
    expect(sub.oldRoomKeys.single.e2eKeyId, 'k0');
  });

  test(
    'provideSuggestedGroupKeys i resetOwnKeys z drugim składnikiem',
    () async {
      serve((_) => _ok);
      await api.provideSuggestedGroupKeys({
        'R1': [
          E2eSuggestedGroupKey(
            userId: 'u2',
            key: 'k1abc',
            oldKeys: [
              E2eOldRoomKey(
                e2eKeyId: 'k0',
                e2eKey: 'k0abc',
                ts: DateTime.utc(2026, 12, 21),
              ),
            ],
          ),
        ],
      });
      expect(only('e2e.provideUsersSuggestedGroupKeys').body, {
        'usersSuggestedGroupKeys': {
          'R1': [
            {
              '_id': 'u2',
              'key': 'k1abc',
              'oldKeys': [
                {
                  'e2eKeyId': 'k0',
                  'ts': '2026-12-21T00:00:00.000Z',
                  'E2EKey': 'k0abc',
                },
              ],
            },
          ],
        },
      });
      await api.resetOwnKeys(twoFactor: TwoFactorCode.password('haslo'));
      final reset = only('users.resetE2EKey');
      expect(reset.headers['x-2fa-method'], 'password');
      expect(reset.headers['x-2fa-code'], sha256Hex('haslo'));
    },
  );
}
