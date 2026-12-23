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

Json _message(String id) => {
  '_id': id,
  'rid': 'R1',
  'msg': '',
  't': 'e2e',
  'content': {
    'algorithm': 'rc.v2.aes-sha2',
    'kid': 'kid-1',
    'iv': 'aXY=',
    'ciphertext': 'Y3Q=',
  },
  'ts': '2026-12-01T10:00:00.000Z',
  '_updatedAt': '2026-12-01T10:00:00.000Z',
  'u': {'_id': 'u2', 'username': 'bob'},
};

/// [DioRestApi.messageTransform]: każda zwracana wiadomość przechodzi przez przetwarzanie
/// (odszyfrowanie E2EE), także na listach, których nie zapisuje synchronizacja.
void main() {
  late DioRestApi api;
  final seen = <String>[];

  setUp(() {
    seen.clear();
    final adapter = FakeAdapter((request) {
      return switch (request.endpoint) {
        'chat.getMessage' => FakeResponse.json({
          'message': _message('m1'),
          'success': true,
        }),
        'rooms.history' => FakeResponse.json({
          'messages': [_message('m1'), _message('m2')],
          'success': true,
        }),
        'chat.syncMessages' => FakeResponse.json({
          'result': {
            'updated': [_message('m3')],
            'deleted': <Object?>[],
          },
          'success': true,
        }),
        'chat.getPinnedMessages' ||
        'chat.getStarredMessages' ||
        'chat.getMentionedMessages' ||
        'chat.getThreadMessages' => FakeResponse.json({
          'messages': [_message('m4')],
          'total': 1,
          'success': true,
        }),
        'chat.search' => FakeResponse.json({
          'messages': [_message('m5')],
          'success': true,
        }),
        'chat.getThreadsList' => FakeResponse.json({
          'threads': [_message('m6')],
          'total': 1,
          'success': true,
        }),
        'chat.syncThreadMessages' => FakeResponse.json({
          'messages': {
            'update': [_message('m7')],
            'remove': <Object?>[],
          },
          'success': true,
        }),
        'groups.files' => FakeResponse.json({
          'files': [
            {
              '_id': 'f1',
              'name': 'a1b2c3',
              'type': 'application/octet-stream',
              'content': {
                'algorithm': 'rc.v2.aes-sha2',
                'kid': 'kid-1',
                'iv': 'aXY=',
                'ciphertext': 'Y3Q=',
              },
            },
            {'_id': 'f2', 'name': 'jawny.txt', 'type': 'text/plain'},
          ],
          'total': 2,
          'success': true,
        }),
        _ => FakeResponse.json({'success': true}),
      };
    });
    api =
        DioRestApi(
            _session,
            dio: fakeDio(adapter),
            rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
          )
          ..messageTransform = (messages) async {
            seen.addAll(messages.map((m) => m.id));
            return [
              for (final m in messages) m.copyWith(text: 'jawne ${m.id}'),
            ];
          };
  });

  test('pojedyncza wiadomość, historia i zmiany', () async {
    expect((await api.message('m1'))!.text, 'jawne m1');
    final history = await api.history('R1');
    expect(history.messages.map((m) => m.text), ['jawne m1', 'jawne m2']);
    final changes = await api.updatedMessages('R1', cursor: '1');
    expect(changes.updated.single.text, 'jawne m3');
    final thread = await api.threadChanges('m1', since: DateTime.utc(2026));
    expect(thread.updated.single.text, 'jawne m7');
  });

  test('listy: przypięte, gwiazdki, wzmianki, wątki, wyszukiwanie', () async {
    for (final page in [
      await api.pinnedMessages('R1'),
      await api.starredMessages('R1'),
      await api.mentionedMessages('R1'),
      await api.threadMessages('m1'),
    ]) {
      expect(page.messages.single.text, 'jawne m4');
    }
    expect((await api.threads('R1')).messages.single.text, 'jawne m6');
    expect(
      (await api.searchMessages('R1', 'x')).messages.single.text,
      'jawne m5',
    );
    expect(seen, containsAll(['m4', 'm5', 'm6']));
  });

  test('bez przetwarzania wiadomość wraca z szyfrogramem', () async {
    api.messageTransform = null;
    final message = (await api.message('m1'))!;
    expect(message.text, '');
    expect(message.e2eContent?['kid'], 'kid-1');
    expect(message.needsDecryption, isTrue);
  });

  test(
    'pliki pokoju z metadanymi E2EE przechodzą przez fileTransform',
    () async {
      final rooms = <String>[];
      api.fileTransform = (rid, files) async {
        rooms.add(rid);
        return [
          for (final f in files)
            f.e2eContent == null
                ? f
                : f.decrypted({
                    'name': 'tajne.pdf',
                    'type': 'application/pdf',
                    'encryption': {'iv': 'aXY='},
                    'hashes': {'sha256': 'ab'},
                  }),
        ];
      };
      final page = await api.roomFiles('R1', RoomType.privateGroup);
      expect(rooms, ['R1']);
      expect(page.files.map((f) => f.name), ['tajne.pdf', 'jawny.txt']);
      expect(page.files.first.type, 'application/pdf');
      expect(page.files.first.isEncrypted, isTrue);
      expect(page.files.first.hashes, {'sha256': 'ab'});
      expect(page.files.last.isEncrypted, isFalse);
      expect(page.total, 2);
    },
  );

  test(
    'bez przetwarzania plik ma skrót nazwy i szyfrogram metadanych',
    () async {
      final page = await api.roomFiles('R1', RoomType.privateGroup);
      expect(page.files.first.name, 'a1b2c3');
      expect(page.files.first.e2eContent?['kid'], 'kid-1');
      expect(page.files.first.encryption, isNull);
    },
  );
}
