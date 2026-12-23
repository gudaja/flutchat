import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final firma = KnownServer(
    Uri.parse('https://chat.firma.pl'),
    siteUrl: 'https://chat.firma.pl',
  );
  // Konto dodane po IP, a `Site_Url` to domena.
  final lan = KnownServer(
    Uri.parse('http://10.0.0.5:3000'),
    siteUrl: 'https://rc.lan.test/sub',
  );
  final known = [firma, lan];

  DeepLink? parse(String link) => parseDeepLink(link, knownServers: known);

  group('auth', () {
    test('token i userId ze strony logowania serwera', () {
      final link =
          parse(
                'rocketchat://auth?host=https://chat.firma.pl&token=abcDEF123_-xyz&userId=u1',
              )!
              as AuthDeepLink;
      expect(link.action, DeepLinkAction.auth);
      expect(link.kind, AuthLinkKind.resume);
      expect(link.secret, 'abcDEF123_-xyz');
      expect(link.userId, 'u1');
      expect(link.isKnownServer, isTrue);
      expect(link.target, firma.baseUrl);
    });

    test('toString nie zdradza tokenu', () {
      final link = parse(
        'rocketchat://auth?host=chat.firma.pl&token=SEKRETNYtoken123&userId=u1',
      )!;
      expect(link.toString(), isNot(contains('SEKRETNY')));
    });

    test('SAML z credentialToken przez skracacz go.rocket.chat', () {
      final link =
          parse(
                'https://go.rocket.chat/auth?type=saml&host=obcy.example.com'
                '&credentialToken=Q1w2E3r4T5y6',
              )!
              as AuthDeepLink;
      expect(link.kind, AuthLinkKind.saml);
      expect(link.secret, 'Q1w2E3r4T5y6');
      expect(link.isKnownServer, isFalse);
      expect(link.server, Uri.parse('https://obcy.example.com'));
    });

    // Przegląd f7: `Site_Url` podaje serwer i może podać cudzy adres. Token z linku idzie pod
    // [DeepLink.target], więc dla `auth` liczy się tylko adres konta; inaczej złośliwy serwer z
    // listy z `Site_Url` = adres banku dostałby token banku (strona RC z `loginClient=desktop`
    // sama przekierowuje do `rocketchat://auth` z tokenem zalogowanej przeglądarki).
    test('host = Site_Url znanego serwera: auth traktuje jak obcy serwer', () {
      final link = parse(
        'rocketchat://auth?host=https://rc.lan.test/sub&token=tokentoken&userId=u2',
      )!;
      expect(link.isKnownServer, isFalse);
      expect(link.target, Uri.parse('https://rc.lan.test/sub'));
    });

    test('Site_Url złośliwego serwera nie przejmuje linku auth', () {
      final evil = KnownServer(
        Uri.parse('https://zly.example'),
        siteUrl: 'https://bank.example',
      );
      final link = parseDeepLink(
        'rocketchat://auth?host=https://bank.example&token=tokentoken&userId=u1',
        knownServers: [evil],
      )!;
      expect(link.isKnownServer, isFalse);
      expect(link.target, Uri.parse('https://bank.example'));
    });

    test(
      'adres konta wygrywa z cudzym Site_Url, niezależnie od kolejności',
      () {
        final bank = KnownServer(Uri.parse('https://bank.example'));
        final evil = KnownServer(
          Uri.parse('https://zly.example'),
          siteUrl: 'https://bank.example',
        );
        for (final servers in [
          [evil, bank],
          [bank, evil],
        ]) {
          for (final raw in [
            'rocketchat://auth?host=bank.example&token=tokentoken&userId=u1',
            'rocketchat://room?host=bank.example&path=channel/general',
            'https://bank.example/channel/general',
            'rocketchat://conference?host=bank.example&path=conference/c1',
          ]) {
            expect(
              parseDeepLink(raw, knownServers: servers)!.knownServer,
              bank,
              reason: raw,
            );
          }
        }
      },
    );

    for (final bad in [
      'rocketchat://auth?token=tokentoken&userId=u1',
      'rocketchat://auth?host=chat.firma.pl&userId=u1',
      'rocketchat://auth?host=chat.firma.pl&token=tokentoken',
      'rocketchat://auth?host=chat.firma.pl&token=krótki&userId=u1',
      'rocketchat://auth?host=chat.firma.pl&token=to ken token&userId=u1',
      'rocketchat://auth?host=user@chat.firma.pl&token=tokentoken&userId=u1',
      'rocketchat://auth?host=ftp://chat.firma.pl&token=tokentoken&userId=u1',
      'rocketchat://auth?host=chat.firma.pl&host=zly.pl&token=tokentoken&userId=u1',
      'rocketchat://auth?host=chat.firma.pl&token=tokentoken&userId=u1&userId=u2',
      'rocketchat://auth?type=saml&host=chat.firma.pl',
      'rocketchat://auth?type=cas&host=chat.firma.pl&credentialToken=tokentoken',
      // Homograf: cyrylica w nazwie hosta.
      'rocketchat://auth?host=chat.fіrma.pl&token=tokentoken&userId=u1',
      'https://go.rocket.chat/auth/extra?host=chat.firma.pl&token=tokentoken&userId=u1',
      'http://go.rocket.chat/auth?host=chat.firma.pl&token=tokentoken&userId=u1',
    ]) {
      test('odrzuca: $bad', () => expect(parse(bad), isNull));
    }
  });

  group('room', () {
    test('ścieżka typ/nazwa z wiadomością', () {
      final link =
          parse(
                'rocketchat://room?host=chat.firma.pl&path=channel/ogólny&messageId=m1',
              )!
              as RoomDeepLink;
      expect(link.kind, RoomLinkKind.channel);
      expect(link.name, 'ogólny');
      expect(link.messageId, 'm1');
      expect(link.isKnownServer, isTrue);
    });

    test('wątek: typ/nazwa/thread/tmid', () {
      final link =
          parse(
                'rocketchat://room?host=chat.firma.pl&path=group/zespol/thread/T1',
              )!
              as RoomDeepLink;
      expect(link.kind, RoomLinkKind.group);
      expect(link.threadId, 'T1');
    });

    test('sam rid', () {
      final link =
          parse('rocketchat://room?host=chat.firma.pl&rid=ABC123')!
              as RoomDeepLink;
      expect(link.rid, 'ABC123');
      expect(link.kind, isNull);
    });

    test('secure=no: http dla obcego serwera', () {
      final link = parse(
        'rocketchat://room?host=10.1.1.1:3000&secure=no&path=direct/abc',
      )!;
      expect(link.server, Uri.parse('http://10.1.1.1:3000'));
      expect(link.isKnownServer, isFalse);
    });

    test('link http do znanego serwera https nie obniża schematu', () {
      final link = parse(
        'rocketchat://room?host=chat.firma.pl&secure=no&path=channel/a',
      )!;
      expect(link.target, Uri.parse('https://chat.firma.pl'));
    });

    for (final bad in [
      'rocketchat://room?host=chat.firma.pl',
      'rocketchat://room?host=chat.firma.pl&path=channel',
      'rocketchat://room?host=chat.firma.pl&path=admin/users',
      'rocketchat://room?host=chat.firma.pl&path=channel/a/b',
      'rocketchat://room?host=chat.firma.pl&path=channel/a/thread/b c',
      'rocketchat://room?host=chat.firma.pl&path=channel/..',
      'rocketchat://room?host=chat.firma.pl/../x&path=channel/a',
      'rocketchat://room?host=chat.firma.pl&rid=a/b',
    ]) {
      test('odrzuca: $bad', () => expect(parse(bad), isNull));
    }
  });

  group('adres serwera', () {
    test('link do wiadomości przez MessageLinks znanego serwera', () {
      final link =
          parse('https://chat.firma.pl/channel/general?msg=M123')!
              as RoomDeepLink;
      expect(link.kind, RoomLinkKind.channel);
      expect(link.name, 'general');
      expect(link.messageId, 'M123');
      expect(link.knownServer, firma);
    });

    test('pokój bez wiadomości', () {
      final link = parse('https://chat.firma.pl/group/tajny')! as RoomDeepLink;
      expect(link.kind, RoomLinkKind.group);
      expect(link.messageId, isNull);
    });

    test('Site_Url z podścieżką prowadzi do konta po IP', () {
      final link =
          parse('https://rc.lan.test/sub/direct/RID1?msg=m9')! as RoomDeepLink;
      expect(link.knownServer, lan);
      expect(link.target, lan.baseUrl);
      expect(link.name, 'RID1');
    });

    test('obcy serwer z podścieżką', () {
      final link =
          parse('https://inny.example.org/rc/channel/x?msg=m1')!
              as RoomDeepLink;
      expect(link.isKnownServer, isFalse);
      expect(link.server, Uri.parse('https://inny.example.org/rc'));
    });

    test('nazwa z kodowaniem % jest odkodowana raz', () {
      final link =
          parse('https://chat.firma.pl/channel/a%2525b')! as RoomDeepLink;
      expect(link.name, 'a%25b');
    });

    test('zaproszenie przez parseInviteLink', () {
      final link =
          parse('https://chat.firma.pl/invite/AbC123')! as InviteDeepLink;
      expect(link.invite.token, 'AbC123');
      expect(link.isKnownServer, isTrue);
      expect(link.target, firma.baseUrl);
    });

    for (final bad in [
      'https://chat.firma.pl/',
      'https://chat.firma.pl/home',
      'https://chat.firma.pl/admin/users',
      'https://user:pw@chat.firma.pl/channel/a',
      'https://chat.firma.pl/channel/a?msg=1&msg=2',
      'mailto:someone@chat.firma.pl',
      'javascript:alert(1)',
    ]) {
      test('odrzuca: $bad', () => expect(parse(bad), isNull));
    }
  });

  group('invite i conference', () {
    test('rocketchat://invite', () {
      final link =
          parse('rocketchat://invite?host=obcy.example.com&path=invite/TOK1')!
              as InviteDeepLink;
      expect(link.invite.token, 'TOK1');
      expect(link.isKnownServer, isFalse);
      expect(link.action, DeepLinkAction.invite);
    });

    test('go.rocket.chat/invite do znanego serwera', () {
      final link = parse(
        'https://go.rocket.chat/invite?host=chat.firma.pl&path=invite%2FTOK2',
      )!;
      expect(link.isKnownServer, isTrue);
    });

    test('conference', () {
      final link =
          parse(
                'rocketchat://conference?host=chat.firma.pl&path=conference/CALL1',
              )!
              as ConferenceDeepLink;
      expect(link.callId, 'CALL1');
      expect(link.url, Uri.parse('https://chat.firma.pl/conference/CALL1'));
    });

    test('conference: zła ścieżka', () {
      expect(
        parse('rocketchat://conference?host=chat.firma.pl&path=../x/CALL1'),
        isNull,
      );
    });
  });

  test('nieznane akcje i zbyt długie linki', () {
    expect(parse('rocketchat://shareextension?x=1'), isNull);
    expect(parse('rocketchat://nieznane?host=chat.firma.pl'), isNull);
    expect(
      parse(
        'rocketchat://room?host=chat.firma.pl&path=channel/a&x=${'a' * 5000}',
      ),
      isNull,
    );
    expect(parse(''), isNull);
    expect(parse('%%%'), isNull);
  });

  group('server_address', () {
    test('linkServer: nazwa, port, podścieżka, pełny adres', () {
      expect(linkServer('Chat.Firma.PL'), Uri.parse('https://chat.firma.pl'));
      expect(
        linkServer('chat.firma.pl:8443/rc/'),
        Uri.parse('https://chat.firma.pl:8443/rc'),
      );
      expect(
        linkServer('http://localhost:3000'),
        Uri.parse('http://localhost:3000'),
      );
      expect(linkServer('chat.firma.pl:0'), isNull);
      expect(linkServer('chat.firma.pl/a/./b'), isNull);
      expect(linkServer('https://chat.firma.pl/?x=1'), isNull);
      expect(linkServer('[::1]:3000'), Uri.parse('https://[::1]:3000'));
    });

    test('sameOrigin i serverKey', () {
      expect(
        sameOrigin(Uri.parse('https://A.pl'), Uri.parse('https://a.pl:443/x')),
        isTrue,
      );
      expect(
        sameOrigin(Uri.parse('http://a.pl'), Uri.parse('https://a.pl')),
        isFalse,
      );
      expect(
        serverKey(Uri.parse('http://a.pl:80/x/')),
        serverKey(Uri.parse('https://a.pl/x')),
      );
    });
  });
}
