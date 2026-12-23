import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? redirect(
    SessionStatus status,
    String location, {
    bool serverReady = false,
  }) => sessionRedirect(
    status: status,
    serverReady: serverReady,
    location: Uri.parse(location),
  );

  String? next(String? location) =>
      location == null ? null : Uri.parse(location).queryParameters['dalej'];

  test('adres pokoju koduje znaki specjalne', () {
    expect(Routes.room('a/b c'), '/pokoj/a%2Fb%20c');
  });

  test('adres panelu pokoju z parametrem i bez', () {
    expect(Routes.roomPanel('abc', 'watki'), '/pokoj/abc/watki');
    expect(Routes.roomPanel('a b', 'watek', 'm/1'), '/pokoj/a%20b/watek/m%2F1');
  });

  group('odczyt sesji', () {
    test('czeka na ekranie startowym i pamięta cel', () {
      final target = redirect(SessionStatus.restoring, '/pokoj/abc');
      expect(Uri.parse(target!).path, Routes.start);
      expect(next(target), '/pokoj/abc');
      expect(redirect(SessionStatus.restoring, target), isNull);
    });

    test('ze strony głównej bez celu', () {
      expect(redirect(SessionStatus.restoring, '/'), Routes.start);
    });
  });

  group('zalogowany', () {
    test('ekrany wejścia prowadzą do listy pokoi', () {
      for (final path in [Routes.start, Routes.server, Routes.login]) {
        expect(redirect(SessionStatus.loggedIn, path), Routes.rooms);
      }
    });

    test('wraca do zapamiętanego celu', () {
      expect(
        redirect(SessionStatus.loggedIn, '/start?dalej=%2Fpokoj%2Fabc'),
        '/pokoj/abc',
      );
    });

    test('nie wychodzi poza aplikację ani nie zapętla', () {
      for (final bad in [
        '//zly.pl/x',
        'https://zly.pl',
        '/logowanie',
        // Przeglądarka czyta `\` w adresie jak `/`: `/\zly.pl` to `//zly.pl`.
        '/\\zly.pl',
        '/\\/zly.pl',
        // Znaki sterujące i odstępy nie należą do ścieżki aplikacji.
        '/pokoje\n//zly.pl',
        '/\t/zly.pl',
      ]) {
        expect(
          redirect(
            SessionStatus.loggedIn,
            '/start?dalej=${Uri.encodeComponent(bad)}',
          ),
          Routes.rooms,
        );
      }
    });

    test('lista i pokoje zostają', () {
      expect(redirect(SessionStatus.loggedIn, Routes.rooms), isNull);
      expect(redirect(SessionStatus.loggedIn, '/pokoj/abc'), isNull);
    });
  });

  for (final status in [SessionStatus.loggedOut, SessionStatus.tokenRejected]) {
    group(status.name, () {
      test('bez serwera: wybór serwera', () {
        expect(redirect(status, Routes.rooms), contains(Routes.server));
        expect(redirect(status, Routes.login), Routes.server);
        expect(redirect(status, Routes.server), isNull);
      });

      test('z serwerem: logowanie', () {
        expect(
          redirect(status, Routes.server, serverReady: true),
          Routes.login,
        );
        expect(redirect(status, Routes.login, serverReady: true), isNull);
      });

      test('cel przechodzi przez wybór serwera i logowanie', () {
        final atServer = redirect(status, '/start?dalej=%2Fpokoj%2Fabc');
        expect(next(atServer), '/pokoj/abc');
        final atLogin = redirect(status, atServer!, serverReady: true);
        expect(Uri.parse(atLogin!).path, Routes.login);
        expect(next(atLogin), '/pokoj/abc');
        expect(redirect(SessionStatus.loggedIn, atLogin), '/pokoj/abc');
      });
    });
  }

  group('po wylogowaniu', () {
    test('następne konto nie trafia do ostatniego pokoju poprzedniego', () {
      // Wylogowanie na /pokoj/<rid>: pokój należy do poprzedniego konta.
      expect(
        redirect(SessionStatus.loggedOut, '/pokoj/abc', serverReady: true),
        Routes.login,
      );
      expect(redirect(SessionStatus.loggedOut, '/pokoj/abc'), Routes.server);
    });

    test('odrzucony token: po ponownym zalogowaniu z powrotem w pokoju', () {
      final atLogin = redirect(
        SessionStatus.tokenRejected,
        '/pokoj/abc',
        serverReady: true,
      );
      expect(next(atLogin), '/pokoj/abc');
    });
  });

  group('rejestracja, reset hasła i zaproszenie', () {
    for (final status in [
      SessionStatus.loggedOut,
      SessionStatus.tokenRejected,
    ]) {
      test('${status.name}: rejestracja i reset tylko z serwerem', () {
        for (final path in [Routes.register, Routes.passwordReset]) {
          expect(redirect(status, path, serverReady: true), isNull);
          expect(redirect(status, path), Routes.server);
          expect(
            redirect(status, '$path?dalej=/zaproszenie', serverReady: true),
            isNull,
          );
        }
      });

      test('${status.name}: zaproszenie bez konta zostaje', () {
        expect(redirect(status, Routes.invite), isNull);
        expect(redirect(status, Routes.invite, serverReady: true), isNull);
      });

      test(
        '${status.name}: zaproszenie z zimnego startu wraca po odczycie',
        () {
          final start = redirect(SessionStatus.restoring, Routes.invite);
          expect(next(start), Routes.invite);
          expect(redirect(status, start!), Routes.invite);
          // Z logowania (użytkownik wybrał „Zaloguj się i dołącz”) już nie.
          expect(
            redirect(
              status,
              '/logowanie?dalej=/zaproszenie',
              serverReady: true,
            ),
            isNull,
          );
        },
      );
    }

    test('zalogowany: rejestracja i reset prowadzą do celu', () {
      expect(redirect(SessionStatus.loggedIn, Routes.register), Routes.rooms);
      expect(
        redirect(SessionStatus.loggedIn, '/rejestracja?dalej=/zaproszenie'),
        Routes.invite,
      );
      expect(
        redirect(SessionStatus.loggedIn, Routes.passwordReset),
        Routes.rooms,
      );
      expect(redirect(SessionStatus.loggedIn, Routes.invite), isNull);
    });
  });
}
