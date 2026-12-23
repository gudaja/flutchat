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

    test('adresy IP i localhost: cały port, kafel pokazuje go w całości', () {
      // Wcześniej po zdjęciu wspólnego początku kafle pokazywały same „0”, „1” i „2”.
      final marks = serverMarks([
        _account('Rocket.Chat', 'http://127.0.0.1:3000'),
        _account('Rocket.Chat', 'http://localhost:3100'),
        _account('Rocket.Chat', 'http://127.0.0.1:3200'),
      ]);
      expect(marks, ['3000', '3100', '3200']);
      expect(marks.every(isWholeServerMark), isTrue);
      expect(isWholeServerMark('firma'), isFalse);
      expect(isWholeServerMark(null), isFalse);
      expect(
        serverMarks([
          _account('Rocket.Chat', 'http://127.0.0.1:3000'),
          _account('Rocket.Chat', 'http://127.0.0.1:4000'),
        ]),
        ['3000', '4000'],
      );
    });

    test(
      'po zdjęciu wspólnego początku nadal ta sama litera: skraca dalej',
      () {
        final marks = serverMarks([
          _account('Rocket.Chat', 'https://chat.alfa.pl'),
          _account('Rocket.Chat', 'https://chat.alba.pl'),
          _account('Rocket.Chat', 'https://chat.beta.pl'),
        ]);
        // „alfa” i „alba” → „fa” i „ba”, a wtedy „ba” i „beta” → „a” i „eta”.
        expect(marks, ['fa', 'a', 'eta']);
        expect({for (final m in marks) m![0]}.length, 3);
      },
    );

    test('dwa konta na tym samym serwerze: nazwa użytkownika', () {
      expect(
        serverMarks([
          _account('Firma', 'https://chat.firma.pl'),
          _account('Firma', 'https://chat.firma.pl', 'bob'),
        ]),
        ['anna', 'bob'],
      );
    });

    test('nazwy użytkowników o wspólnym początku: kafle z różnych liter', () {
      // Kafel pokazuje pierwszą literę znaku, więc „jan.kowalski” i „jan.nowak” dawały dwa
      // takie same „J”.
      expect(
        serverMarks([
          _account('Firma', 'https://chat.firma.pl', 'jan.kowalski'),
          _account('Firma', 'https://chat.firma.pl', 'jan.nowak'),
          _account('Firma', 'https://chat.firma.pl', 'ewa'),
        ]),
        ['kowalski', 'nowak', 'ewa'],
      );
      expect(
        serverMarks([
          _account('Rocket.Chat', 'http://127.0.0.1:3000', 'f18app1'),
          _account('Rocket.Chat', 'http://127.0.0.1:3000', 'f18app2'),
        ]),
        ['1', '2'],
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

  group('nazwa serwera w powiadomieniu (KS-06)', () {
    ({String key, String name, Uri baseUrl, String username}) entry(
      String key,
      String name,
      String url, [
      String username = 'anna',
    ]) => (key: key, name: name, baseUrl: Uri.parse(url), username: username);

    test('różne nazwy: sama nazwa', () {
      expect(
        notificationServerLabel('a', [
          entry('a', 'Firma', 'https://chat.firma.pl'),
          entry('b', 'Dom', 'https://chat.dom.pl'),
        ]),
        'Firma',
      );
    });

    test(
      'ta sama nazwa: z adresem, a na tym samym serwerze z użytkownikiem',
      () {
        final accounts = [
          entry('a', 'Rocket.Chat', 'http://127.0.0.1:3000'),
          entry('b', 'Rocket.Chat', 'https://chat.dom.pl'),
          entry('c', 'Rocket.Chat', 'https://chat.dom.pl', 'bob'),
        ];
        expect(
          notificationServerLabel('a', accounts),
          'Rocket.Chat (127.0.0.1:3000)',
        );
        expect(
          notificationServerLabel('c', accounts),
          'Rocket.Chat (bob@chat.dom.pl)',
        );
      },
    );
  });
}
