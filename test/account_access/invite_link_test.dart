import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final local = Uri.parse('http://pc-test.example.net:3000');
  final company = Uri.parse('https://chat.firma.pl');

  test('link go.rocket.chat z secure=no (format serwera)', () {
    final link = parseInviteLink(
      'https://go.rocket.chat/invite?host=pc-test.example.net%3A3000'
      '&path=invite%2FdeGgFe&secure=no',
      knownServers: [company, local],
    );
    expect(link?.server, local);
    expect(link?.token, 'deGgFe');
    expect(link?.isKnownServer, isTrue);
    expect(link?.target, local);
  });

  test('link go.rocket.chat bez secure to https; inny DeepLink_Url też', () {
    final link = parseInviteLink(
      'https://links.firma.pl/rc/invite?host=chat.firma.pl&path=invite/abc_1-2',
    );
    expect(link?.server, company);
    expect(link?.token, 'abc_1-2');
    expect(link?.isKnownServer, isFalse);
  });

  test('rocketchat://', () {
    final link = parseInviteLink(
      'rocketchat://invite?host=chat.firma.pl&path=invite/XyZ123',
      knownServers: [company],
    );
    expect(link?.token, 'XyZ123');
    expect(link?.target, company);
  });

  test('adres serwera, także z podścieżką i końcowym ukośnikiem', () {
    expect(
      parseInviteLink('https://chat.firma.pl/invite/T0k3n'),
      InviteLink(server: company, token: 'T0k3n'),
    );
    final sub = parseInviteLink(
      'https://Firma.pl/chat/invite/T0k3n/',
      knownServers: [Uri.parse('https://firma.pl/chat/')],
    );
    expect(sub?.server, Uri.parse('https://firma.pl/chat'));
    expect(sub?.isKnownServer, isTrue);
  });

  test('znany serwer wygrywa schematem: secure=no nie obniża https', () {
    final link = parseInviteLink(
      'https://go.rocket.chat/invite?host=chat.firma.pl&path=invite%2Fabc&secure=no',
      knownServers: [company],
    );
    expect(link?.server.scheme, 'http');
    expect(link?.target, company);
  });

  test('port: domyślny pomijany, inny odróżnia serwery', () {
    expect(
      parseInviteLink(
        'https://chat.firma.pl:443/invite/abc',
        knownServers: [company],
      )?.isKnownServer,
      isTrue,
    );
    expect(
      parseInviteLink(
        'https://chat.firma.pl:8443/invite/abc',
        knownServers: [company],
      )?.isKnownServer,
      isFalse,
    );
  });

  test('odrzuca obce i podejrzane linki', () {
    const bad = [
      '',
      'nie link',
      'https://chat.firma.pl/home',
      'https://chat.firma.pl/invite/',
      'https://chat.firma.pl/invite/abc?x=1',
      'https://chat.firma.pl/invite/ab%2Fc',
      'https://chat.firma.pl/invite/a.b',
      'https://user@chat.firma.pl/invite/abc',
      'ftp://chat.firma.pl/invite/abc',
      'javascript:alert(1)',
      'rocketchat://room?host=chat.firma.pl&path=invite/abc',
      'rocketchat://invite?host=chat.firma.pl',
      'rocketchat://invite?host=chat.firma.pl&path=direct/abc',
      'https://go.rocket.chat/invite?host=evil.pl%40chat.firma.pl&path=invite/abc',
      'https://go.rocket.chat/invite?host=https://evil.pl&path=invite/abc',
      'https://go.rocket.chat/invite?host=evil.pl%2F..%2Fx&path=invite/abc',
      'https://go.rocket.chat/invite?host=&path=invite/abc',
      'https://go.rocket.chat/invite?host=chat.firma.pl&path=invite/a/b',
    ];
    for (final input in bad) {
      expect(parseInviteLink(input), isNull, reason: input);
    }
  });

  test('toString bez tokenu', () {
    final link = parseInviteLink('https://chat.firma.pl/invite/SEKRET');
    expect(link.toString(), isNot(contains('SEKRET')));
  });
}
