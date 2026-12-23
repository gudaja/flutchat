import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

void main() {
  final server = Uri.parse('http://127.0.0.1:3000');
  final links = MessageLinks(
    siteUrl: 'https://chat.example.com/',
    serverUrl: server,
  );
  final msg = message('m1');

  group('permalink', () {
    test('z Site_Url, ścieżka według typu pokoju', () {
      expect(
        links.permalink(
          const Room(id: 'r1', type: RoomType.channel, name: 'ogolny'),
          msg,
        ),
        'https://chat.example.com/channel/ogolny?msg=m1',
      );
      expect(
        links.permalink(
          const Room(id: 'r2', type: RoomType.privateGroup, name: 'zespol'),
          msg,
        ),
        'https://chat.example.com/group/zespol?msg=m1',
      );
    });

    test('rozmowa bezpośrednia, omnichannel i pokój bez nazwy: rid', () {
      expect(
        links.permalink(
          const Room(id: 'ab', type: RoomType.direct, name: 'bob'),
          msg,
        ),
        'https://chat.example.com/direct/ab?msg=m1',
      );
      // Nazwa pokoju omnichannel to imię gościa; ścieżka `/live/` jest po id.
      expect(
        links.permalink(
          const Room(id: 'lc1', type: RoomType.omnichannel, name: 'Jan Nowak'),
          msg,
        ),
        'https://chat.example.com/live/lc1?msg=m1',
      );
      expect(
        links.permalink(const Room(id: 'r3', type: RoomType.channel), msg),
        'https://chat.example.com/channel/r3?msg=m1',
      );
    });

    test('Site_Url ze ścieżką i bez Site_Url', () {
      final sub = MessageLinks(
        siteUrl: 'https://example.com/chat',
        serverUrl: server,
      );
      const room = Room(id: 'r1', type: RoomType.channel, name: 'a');
      expect(
        sub.permalink(room, msg),
        'https://example.com/chat/channel/a?msg=m1',
      );
      expect(
        sub.parse('https://example.com/chat/channel/a?msg=m1'),
        const MessageLink(roomPath: 'channel', roomName: 'a', messageId: 'm1'),
      );
      final none = MessageLinks(siteUrl: '', serverUrl: server);
      expect(
        none.permalink(room, msg),
        'http://127.0.0.1:3000/channel/a?msg=m1',
      );
    });

    test('z ustawień publicznych', () {
      final fromSettings = MessageLinks.fromSettings(
        const ServerSettings({'Site_Url': 'https://chat.example.com'}),
        server,
      );
      expect(
        fromSettings.permalink(
          const Room(id: 'r1', type: RoomType.channel, name: 'a'),
          msg,
        ),
        'https://chat.example.com/channel/a?msg=m1',
      );
    });
  });

  group('rozpoznawanie', () {
    test('link tego serwera (Site_Url albo adres serwera)', () {
      expect(
        links.parse('https://chat.example.com/group/zespol?msg=abc'),
        const MessageLink(
          roomPath: 'group',
          roomName: 'zespol',
          messageId: 'abc',
        ),
      );
      expect(
        links.parse('http://127.0.0.1:3000/direct/ab?msg=x')?.messageId,
        'x',
      );
    });

    test('obcy serwer, brak msg albo nieznana ścieżka: null', () {
      expect(links.parse('https://inny.example.com/channel/a?msg=1'), isNull);
      expect(links.parse('https://chat.example.com/channel/a'), isNull);
      expect(links.parse('https://chat.example.com/home?msg=1'), isNull);
      expect(links.parse('nie link'), isNull);
    });

    test('nazwa z nawiasami, spacją i polskimi literami wraca z cytatu', () {
      for (final name in ['x(y)', 'a b', 'zażółć', 'a)b']) {
        final link = links.permalink(
          Room(id: 'r1', type: RoomType.channel, name: name),
          msg,
        );
        // Nawias zamykający kończyłby link w `[ ](…)`.
        expect(link, isNot(contains(')')), reason: name);
        expect(links.linksIn(quoteText([link], 'treść')), [
          MessageLink(roomPath: 'channel', roomName: name, messageId: 'm1'),
        ], reason: name);
      }
    });

    test('linki w treści cytatu', () {
      const text =
          '[ ](https://chat.example.com/channel/a?msg=1) '
          '[ ](https://inny.example.com/channel/a?msg=2)\nTreść';
      expect(links.linksIn(text).map((l) => l.messageId), ['1']);
    });
  });

  group('cytat i przekazanie', () {
    test('jak w kliencie webowym: linki oddzielone spacją, potem treść', () {
      expect(
        links.quote([
          'https://a/channel/x?msg=1',
          'https://a/channel/x?msg=2',
        ], 'odpowiedź'),
        '[ ](https://a/channel/x?msg=1) [ ](https://a/channel/x?msg=2)\n'
        'odpowiedź',
      );
      expect(quoteText(const [], 'sama treść'), 'sama treść');
    });

    test('przekazanie: sam link albo link z komentarzem', () {
      expect(
        links.forward('https://a/group/x?msg=1'),
        '[ ](https://a/group/x?msg=1)',
      );
      expect(
        links.forward('https://a/group/x?msg=1', comment: ' zobacz '),
        '[ ](https://a/group/x?msg=1)\nzobacz',
      );
    });
  });
}
