import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

Json _fixture(String path) =>
    jsonDecode(File('../../test/fixtures/$path').readAsStringSync()) as Json;

void main() {
  test('czyta wszystkie formaty dat serwera', () {
    final expected = DateTime.utc(2026, 12, 22, 20, 47, 38, 259);
    final ms = expected.millisecondsSinceEpoch;
    expect(parseRcDate('2026-12-22T20:47:38.259Z'), expected);
    expect(parseRcDate({r'$date': ms}), expected);
    expect(parseRcDate(ms), expected);
    expect(parseRcDate('$ms'), expected);
    expect(parseRcDate(null), isNull);
  });

  test('id wiadomości ma format serwera i się nie powtarza', () {
    final ids = List.generate(1000, (_) => newRcId());
    expect(ids.toSet(), hasLength(1000));
    expect(
      ids,
      everyElement(matches(RegExp(r'^[2-9A-HJ-NP-TW-Za-km-z]{17}$'))),
    );
  });

  test('czyta logowanie, pokoje i subskrypcje', () {
    final login = _fixture('rest/login_success.json')['data']! as Json;
    final me = Me.fromJson(login['me']! as Json);
    expect(me.username, 'r-rest-u2');
    expect(me.preferences['idleTimeLimit'], 300);

    final room = Room.fromJson(
      (_fixture('rest/rooms_get.json')['update']! as List<Object?>).first!
          as Json,
    );
    expect(room.type, RoomType.channel);
    expect(
      room.lastMessage?.attachments.single.imageUrl,
      startsWith('/file-upload/'),
    );

    final sub = Subscription.fromJson(
      (_fixture('rest/subscriptions_get.json')['update']! as List<Object?>)
              .first!
          as Json,
    );
    expect(sub.rid, room.id);
    expect(sub.favorite, isTrue);
  });

  test('czyta wątek, reakcje i edycję', () {
    final message = Message.fromJson(
      _fixture('rest/chat_send_message.json')['message']! as Json,
    );
    expect(message.threadCount, 3);
    expect(message.reactions[':tada:']?.usernames, ['r-rest-u1']);
    expect(message.isEdited, isTrue);
    expect(message.pinned, isTrue);
  });

  test('czyta każdą wiadomość z fixture i nie gubi jej w zapisie do bazy', () {
    final files = Directory('../../test/fixtures/md')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'));
    var count = 0;
    for (final file in files) {
      final json = jsonDecode(file.readAsStringSync()) as Json;
      if (json['message'] case final Json raw when raw.containsKey('_id')) {
        final message = Message.fromJson(raw);
        final stored = jsonDecode(jsonEncode(message)) as Json;
        expect(Message.fromJson(stored), message, reason: file.path);
        count++;
      }
    }
    expect(count, greaterThan(60));
  });

  test('token nie trafia do opisu sesji', () {
    final session = Session(
      baseUrl: Uri.parse('https://chat.example.com'),
      userId: 'u1',
      authToken: 'tajny',
      me: const Me(id: 'u1', username: 'alice'),
    );
    expect('$session', isNot(contains('tajny')));
    expect(Session.fromJson(jsonDecode(jsonEncode(session)) as Json), session);
  });

  test('tytuł i nieprzeczytane na liście pokoi', () {
    const direct = RoomEntry(
      subscription: Subscription(
        id: 's1',
        rid: 'r1',
        type: RoomType.direct,
        name: 'bob',
        friendlyName: 'Bob Testowy',
      ),
    );
    expect(direct.title(useRealName: false), 'bob');
    expect(direct.title(useRealName: true), 'Bob Testowy');
    expect(direct.hasUnread, isFalse);

    final discussion = direct.copyWith(
      subscription: direct.subscription.copyWith(
        type: RoomType.channel,
        name: 'xK29sd',
        friendlyName: 'Plan wydania',
        alert: true,
      ),
    );
    expect(discussion.title(useRealName: false), 'Plan wydania');
    expect(discussion.hasUnread, isTrue);
  });

  group('wersja serwera', () {
    ServerInfo info(String version) =>
        ServerInfo(baseUrl: Uri.parse('https://firma.pl'), version: version);

    test('wspierana od 9.0', () {
      for (final version in ['9.0', '9.1', '9.1.2', '10.0.0-rc.1', ' v12.3']) {
        expect(
          info(version).versionSupport,
          ServerVersionSupport.supported,
          reason: version,
        );
      }
    });

    test('starsza to ostrzeżenie', () {
      for (final version in ['8.9', '8.9.1', '7.10', '6.0.0']) {
        expect(
          info(version).versionSupport,
          ServerVersionSupport.outdated,
          reason: version,
        );
      }
    });

    test('nieczytelna to „nieznana”', () {
      for (final version in ['', 'dev', '9', 'nightly-9.1']) {
        expect(
          info(version).versionSupport,
          ServerVersionSupport.unknown,
          reason: version,
        );
      }
    });

    test('licencja nieznana nie ma modułów', () {
      expect(ServerLicense.unknown.status, LicenseStatus.unknown);
      expect(ServerLicense.unknown.hasModule('auditing'), isFalse);
    });
  });
}
