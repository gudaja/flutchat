import 'dart:math';

import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter_test/flutter_test.dart';

/// Losowe i złośliwe linki (przegląd f7): parser nigdy nie rzuca, nie uznaje obcego hosta za
/// znany serwer i nie zdradza tokenu w `toString`; kolejka trzyma limit.
void main() {
  final known = [
    KnownServer(
      Uri.parse('https://chat.firma.pl'),
      siteUrl: 'https://chat.firma.pl',
    ),
    KnownServer(
      Uri.parse('http://10.0.0.5:3000'),
      siteUrl: 'https://rc.lan.test/sub',
    ),
    KnownServer(Uri.parse('https://host.example/rc')),
  ];
  final knownKeys = {
    for (final server in known)
      server: {for (final a in server.addresses) serverKey(a)},
  };

  const hosts = [
    'chat.firma.pl',
    'CHAT.FIRMA.PL',
    'https://chat.firma.pl',
    'http://chat.firma.pl',
    'chat.firma.pl:443',
    'chat.firma.pl:8443',
    'chat.firma.pl.',
    'chat.firma.pl.evil.com',
    'evil.com#chat.firma.pl',
    'evil.com?chat.firma.pl',
    'evil.com\\chat.firma.pl',
    'chat.firma.pl@evil.com',
    'user:pass@chat.firma.pl',
    'chat.firma.pl%2eevil.com',
    'chat.firma.pl%00',
    'xn--chat-firma-9db.pl',
    'chat.fırma.pl',
    'chаt.firma.pl',
    '10.0.0.5:3000',
    'http://10.0.0.5:3000',
    '10.0.0.5',
    '[::1]',
    '[::1]:3000',
    'rc.lan.test/sub',
    'rc.lan.test/sub/../x',
    'rc.lan.test/%2e%2e/x',
    'rc.lan.test/sub/',
    'host.example/rc',
    'host.example/RC',
    'host.example',
    'host.example/rc/channel',
    'javascript:alert(1)',
    'file:///etc/passwd',
    'https://',
    '',
    ' ',
    '%',
    '%zz',
    '%ff%fe',
    '2130706433',
    'chat.firma.pl:0',
    'chat.firma.pl:65536',
    'chat.firma.pl:99999999999999999999',
  ];
  const actions = ['auth', 'room', 'invite', 'conference', 'AUTH', 'oauth', ''];
  const pieces = [
    'token=TOKEN12345',
    'token=SEKRET%2Babc%3D%3D',
    'userId=u1',
    'userId=u1&userId=u2',
    'type=saml',
    'type=oauth',
    'credentialToken=CRED123456',
    'secure=no',
    'path=channel/general',
    'path=channel%2Fgeneral',
    'path=channel/a%252Fb',
    'path=direct/u1u2',
    'path=group/zespół',
    'path=channel/ogólny/thread/t1',
    'path=channel/../admin',
    'path=channel/x/thread',
    'path=invite/ABCdef',
    'path=conference/call1',
    'rid=GENERAL',
    'messageId=m1',
    'msg=m1',
    'msg=%ff',
    'path=%ff',
    'host=%ff',
    '%ff=1',
    'a=%',
  ];
  // Sterujące i mylące znaki: NUL, odwrócenie kierunku (U+202E), kropki pełnej
  // szerokości i ideograficzna.
  final tricky =
      r'%:/?#[]@!$&()*+,;=\ ."<>^`{|}~ąęółżźń' +
      String.fromCharCodes(const [0x00, 0x202e, 0xff0e, 0x3002]);

  String randomLink(Random random) {
    String pick(List<String> list) => list[random.nextInt(list.length)];
    switch (random.nextInt(6)) {
      case 0:
        final params = [
          'host=${Uri.encodeQueryComponent(pick(hosts))}',
          for (var i = random.nextInt(4); i > 0; i--) pick(pieces),
        ]..shuffle(random);
        return 'rocketchat://${pick(actions)}?${params.join('&')}';
      case 1:
        final params = [
          'host=${pick(hosts)}',
          for (var i = random.nextInt(4); i > 0; i--) pick(pieces),
        ]..shuffle(random);
        return 'https://go.rocket.chat/${pick(actions)}?${params.join('&')}';
      case 2:
        final base = pick(hosts);
        final scheme = base.contains('://')
            ? ''
            : pick(['https://', 'http://']);
        final path = pick([
          '/channel/general',
          '/channel/general?msg=m1',
          '/group/zespół',
          '/direct/a%2Fb',
          '/invite/ABCdef',
          '/rc/channel/x',
          '/sub/channel/x?msg=m2&msg=m3',
          '/channel/%2e%2e',
          '/live/x',
          '/channel/',
        ]);
        return '$scheme$base$path';
      case 3:
        // Mutacja poprawnego linku: wstawienie, usunięcie albo zamiana znaku.
        final chars = pick([
          'rocketchat://auth?host=https://chat.firma.pl&token=TOKEN12345&userId=u1',
          'rocketchat://room?host=chat.firma.pl&path=channel/general&messageId=m1',
          'https://go.rocket.chat/invite?host=chat.firma.pl&path=invite%2FABCdef',
          'https://chat.firma.pl/channel/general?msg=m1',
          'rocketchat://conference?host=10.0.0.5:3000&secure=no&path=conference/c1',
        ]).split('');
        for (var i = 1 + random.nextInt(4); i > 0; i--) {
          final at = random.nextInt(chars.length);
          switch (random.nextInt(3)) {
            case 0:
              chars.insert(at, tricky[random.nextInt(tricky.length)]);
            case 1:
              if (chars.length > 1) chars.removeAt(at);
            case _:
              chars[at] = tricky[random.nextInt(tricky.length)];
          }
        }
        return chars.join();
      case 4:
        return String.fromCharCodes([
          for (var i = random.nextInt(80); i > 0; i--)
            if (random.nextBool())
              tricky.codeUnitAt(random.nextInt(tricky.length))
            else
              32 + random.nextInt(95),
        ]);
      default:
        // Długie: na granicy limitu i ponad nim.
        final filler = 'a' * (maxDeepLinkLength - 80 + random.nextInt(160));
        return 'rocketchat://room?host=chat.firma.pl&path=channel/$filler';
    }
  }

  test('20 000 losowych linków: bez wyjątku, bez obcego hosta jako znanego', () {
    final random = Random(20261223);
    var recognized = 0;
    for (var i = 0; i < 20000; i++) {
      final raw = randomLink(random);
      final DeepLink? link;
      try {
        link = parseDeepLink(raw, knownServers: known);
      } on Object catch (error) {
        fail('wyjątek dla ${Uri.encodeFull(raw)}: $error');
      }
      if (link == null) continue;
      recognized++;
      expect(raw.length, lessThanOrEqualTo(maxDeepLinkLength), reason: raw);
      final server = link.server;
      expect(['http', 'https'], contains(server.scheme), reason: raw);
      expect(server.userInfo, isEmpty, reason: raw);
      expect(server.hasQuery || server.hasFragment, isFalse, reason: raw);
      expect(normalizeServer(server), server, reason: raw);
      final match = link.knownServer;
      if (match != null) {
        expect(
          knownKeys[match],
          contains(
            serverKey(link is InviteDeepLink ? link.invite.target : server),
          ),
          reason: 'obcy host uznany za znany: $raw',
        );
      }
      if (link is AuthDeepLink) {
        expect(link.toString(), isNot(contains(link.secret)), reason: raw);
      }
    }
    // Generator ma dawać też poprawne linki, inaczej test niczego nie sprawdza.
    expect(recognized, greaterThan(1000));
  });

  test('zalew linków: kolejka nie rośnie ponad limit', () async {
    final queue = LinkQueueCubit(knownServers: () => known);
    addTearDown(queue.close);
    final random = Random(7);
    for (var i = 0; i < 20000; i++) {
      queue
        ..open(randomLink(random))
        ..open('rocketchat://room?host=chat.firma.pl&path=channel/k$i');
    }
    expect(queue.state.requests.length, LinkQueueCubit.maxRequests);
    expect(queue.state.invalid, greaterThan(0));
  });

  test(
    'źródło systemowe: link nie do rozłożenia nie zatrzymuje kolejki',
    () async {
      final source = _ListSource([
        Uri.parse('rocketchat://room?host=%ff&path=channel/x'),
        Uri.parse('rocketchat://room?host=chat.firma.pl&path=channel/general'),
      ]);
      final queue = LinkQueueCubit(knownServers: () => known)..attach(source);
      addTearDown(queue.close);
      await pumpEventQueue();
      expect(queue.state.requests, hasLength(1));
    },
  );
}

class _ListSource implements LinkSource {
  _ListSource(this._links);

  final List<Uri> _links;

  @override
  Stream<Uri> get links => Stream.fromIterable(_links);
}
