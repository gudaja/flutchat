import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/server_switcher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

({String name, Uri baseUrl, String username}) _account(
  String name,
  String url, [
  String username = 'anna',
]) => (name: name, baseUrl: Uri.parse(url), username: username);

void main() {
  group('znak kafla konta (KS-06)', () {
    test('różne nazwy: wystarczy nazwa', () {
      expect(
        serverMarks([
          _account('Firma', 'https://chat.firma.pl'),
          _account('Dom', 'https://chat.dom.pl'),
        ]),
        [null, null],
      );
    });

    test('ta sama nazwa: część adresu bez ogólnych słów i domeny', () {
      expect(
        serverMarks([
          _account('Rocket.Chat', 'https://chat.firma.pl'),
          _account('Rocket.Chat', 'https://rocket.dom.example.com'),
          _account('Open', 'https://open.org'),
        ]),
        ['firma', 'dom', null],
      );
    });

    test('adresy IP i localhost: port bez wspólnego początku', () {
      expect(
        serverMarks([
          _account('Rocket.Chat', 'http://127.0.0.1:3000'),
          _account('Rocket.Chat', 'http://localhost:3100'),
          _account('Rocket.Chat', 'http://127.0.0.1:3200'),
        ]),
        ['000', '100', '200'],
      );
      expect(
        serverMarks([
          _account('Rocket.Chat', 'http://127.0.0.1:3000'),
          _account('Rocket.Chat', 'http://127.0.0.1:4000'),
        ]),
        ['3000', '4000'],
      );
    });

    test('dwa konta na tym samym serwerze: nazwa użytkownika', () {
      expect(
        serverMarks([
          _account('Firma', 'https://chat.firma.pl', 'anna'),
          _account('Firma', 'https://chat.firma.pl', 'bob'),
        ]),
        ['anna', 'bob'],
      );
    });
  });

  group('logo serwera', () {
    test('tylko własne logo; domyślne Rocket.Chat jest na każdym serwerze', () {
      expect(
        serverLogoPath(
          const ServerSettings({
            'Assets_favicon_192': {
              'url': 'assets/favicon_192.png',
              'defaultUrl': 'images/logo/android-chrome-192x192.png',
            },
          }),
        ),
        'assets/favicon_192.png',
      );
      expect(
        serverLogoPath(
          const ServerSettings({
            'Assets_favicon_192': {
              'defaultUrl': 'images/logo/android-chrome-192x192.png',
            },
          }),
        ),
        isNull,
      );
    });
  });
}
