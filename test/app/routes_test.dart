import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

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

  group('dodawanie konta (KS-06)', () {
    String? adding(String location, {bool serverReady = false}) =>
        sessionRedirect(
          status: SessionStatus.loggedIn,
          serverReady: serverReady,
          location: Uri.parse(location),
          adding: true,
        );

    test('ekran serwera i logowania mimo zalogowania', () {
      expect(adding(Routes.server), isNull);
      expect(adding(Routes.login), Routes.server);
      expect(adding(Routes.login, serverReady: true), isNull);
      expect(adding(Routes.server, serverReady: true), Routes.login);
      expect(adding(Routes.register, serverReady: true), isNull);
    });

    test('ekran startowy i ekrany konta bez zmian', () {
      expect(adding(Routes.start), Routes.rooms);
      expect(adding('/pokoj/abc'), isNull);
    });
  });

  group('konto w adresie (KS-06)', () {
    Session session(String userId, String url) => Session(
      baseUrl: Uri.parse(url),
      userId: userId,
      authToken: 't',
      me: Me(id: userId, username: userId),
    );
    final anna = session('u1', 'https://a.pl');
    final bartek = session('u2', 'https://a.pl');
    final celina = session('u3', 'http://127.0.0.1:3100/rc/');

    SessionState state(List<Session> sessions, Session active) => SessionState(
      status: SessionStatus.loggedIn,
      accounts: [
        for (final s in sessions) AccountEntry(s, AccountEntryStatus.open),
      ],
      activeKey: active.accountKey,
    );

    AccountRoute route(
      SessionState state,
      String location, {
      Map<String, String> last = const {},
    }) => accountRoute(
      state: state,
      location: Uri.parse(location),
      lastLocation: (key) => last[key],
    );

    test('identyfikator konta: użytkownik i serwer bez schematu', () {
      expect(accountRouteId(anna), 'u1@a.pl');
      expect(accountRouteId(celina), 'u3@127.0.0.1:3100/rc');
      expect(accountRouteId(anna), isNot(accountRouteId(bartek)));
    });

    test('przy jednym koncie adresy bez zmian', () {
      final one = state([anna], anna);
      expect(route(one, '/pokoj/abc'), (redirect: null, activate: null));
      expect(route(one, '/pokoje?konto=u1%40a.pl').redirect, '/pokoje');
    });

    test('jedno konto i adres wylogowanego: własny ostatni adres', () {
      final one = state([anna], anna);
      expect(
        route(
          one,
          '/pokoj/obcy?konto=u3%40127.0.0.1%3A3100%2Frc',
          last: {anna.accountKey: '/pokoj/moj'},
        ).redirect,
        '/pokoj/moj',
      );
    });

    test('przy kilku kontach adres bez konta dostaje aktywne', () {
      final many = state([anna, bartek], bartek);
      final target = route(many, '/pokoj/abc?msg=m1').redirect!;
      final uri = Uri.parse(target);
      expect(uri.path, '/pokoj/abc');
      expect(uri.queryParameters, {'msg': 'm1', 'konto': 'u2@a.pl'});
      expect(route(many, target), (redirect: null, activate: null));
    });

    test('adres innego konta przełącza na nie bez zmiany adresu', () {
      final many = state([anna, bartek, celina], anna);
      expect(route(many, withAccount('/pokoj/r9', accountRouteId(celina))), (
        redirect: null,
        activate: celina.accountKey,
      ));
    });

    test(
      'adres wylogowanego konta prowadzi do ostatniego adresu aktywnego',
      () {
        final many = state([anna, bartek], anna);
        expect(
          route(
            many,
            '/pokoj/r9?konto=u9%40a.pl',
            last: {anna.accountKey: '/pokoj/moj'},
          ).redirect,
          withAccount('/pokoj/moj', 'u1@a.pl'),
        );
        expect(
          route(many, '/pokoj/r9?konto=u9%40a.pl').redirect,
          withAccount(Routes.rooms, 'u1@a.pl'),
        );
      },
    );

    test('ekrany wejścia i linki web bez parametru', () {
      final many = state([anna, bartek], anna);
      for (final path in [Routes.login, Routes.server, '/channel/ogolny']) {
        expect(route(many, path), (redirect: null, activate: null));
      }
      expect(
        route(many, '/channel/ogolny?konto=u2%40a.pl').activate,
        bartek.accountKey,
      );
    });
  });
}
