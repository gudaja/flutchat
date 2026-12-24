import 'dart:async';

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';

void main() {
  final server = Uri.parse('https://chat.firma.pl');
  const github = LoginService(kind: LoginServiceKind.oauth, name: 'github');
  const tokenCallback =
      'rocketchat://auth?host=https://chat.firma.pl&token=TOKEN12345&userId=u1';

  late FakeExternalAuthApi api;
  late FakeWebAuthenticator browser;
  late MockRestApi rest;
  late List<Session> opened;
  late bool openResult;

  setUpAll(() => registerFallbackValue(const ProfileChange()));

  setUp(() {
    api = FakeExternalAuthApi();
    browser = FakeWebAuthenticator();
    rest = MockRestApi();
    when(() => rest.logout()).thenAnswer((_) async {});
    opened = [];
    openResult = true;
  });

  ExternalLoginCubit cubit({ServerSettings? settings, bool supported = true}) {
    if (!supported) browser = FakeWebAuthenticator(isSupported: false);
    final c = ExternalLoginCubit(
      api: api,
      authenticator: browser,
      baseUrl: server,
      onSession: (session) async {
        opened.add(session);
        return openResult;
      },
      restFor: (_) => rest,
      settings: settings ?? const ServerSettings({}),
      client: LoginClient.mobile,
    );
    addTearDown(c.close);
    return c;
  }

  test('lista usług z serwera', () async {
    api.services = [
      {'name': 'github'},
    ];
    final c = cubit();
    await c.loadServices();
    expect(c.state.step, ExternalLoginStep.choosing);
    expect(c.state.services, [github]);
  });

  test('web: nieobsługiwane, bez zapytań do serwera', () async {
    final c = cubit(supported: false);
    await c.loadServices();
    expect(c.state.problem, ExternalLoginProblem.unsupported);
    await c.start(github);
    expect(browser.opened, isEmpty);
  });

  test('błąd listy usług', () async {
    api.servicesError = const RcNetworkException('brak sieci');
    final c = cubit();
    await c.loadServices();
    expect(c.state.problem, ExternalLoginProblem.servicesUnavailable);
    expect(c.state.step, ExternalLoginStep.choosing);
  });

  test('OAuth: okno, powrót, wymiana tokenu, otwarcie sesji', () async {
    api.responses.add(fakeSession(server));
    final c = cubit();
    final done = c.start(github);
    expect(c.state.step, ExternalLoginStep.browser);
    expect(
      browser.opened.single.toString(),
      'https://chat.firma.pl/oauth/github?loginClient=mobile',
    );
    expect(browser.schemes.single, 'rocketchat');
    browser.returnTo(tokenCallback);
    await done;
    expect(api.logins.single.credential, {'resume': 'TOKEN12345'});
    expect(api.logins.single.baseUrl, server);
    expect(opened.single.me.username, 'jan');
    expect(c.state.step, ExternalLoginStep.done);
    expect(c.state.toString(), isNot(contains('TOKEN12345')));
  });

  // Strona w oknie logowania może przekierować na `rocketchat://auth` z tokenem innego konta
  // (powrót nie niesie `state` próby). `GET me` 9.1.2: `isOAuthUser` dla każdej usługi
  // zewnętrznej, z nazwy tylko `services.github` i `services.gitlab`.
  group('konto z okna logowania a wybrana usługa', () {
    const google = LoginService(kind: LoginServiceKind.oauth, name: 'google');
    const saml = LoginService(kind: LoginServiceKind.saml, name: 'firma');
    const samlCallback =
        'rocketchat://auth?host=https://chat.firma.pl&type=saml&credentialToken=CRED12345';

    Future<ExternalLoginCubit> signIn(
      LoginService service,
      AccountExternalServices account, {
      String callback = tokenCallback,
    }) async {
      api
        ..responses.add(fakeSession(server))
        ..account = account;
      final c = cubit();
      final done = c.start(service);
      browser.returnTo(callback);
      await done;
      await pumpEventQueue();
      return c;
    }

    void expectRefused(ExternalLoginCubit c) {
      expect(opened, isEmpty);
      expect(c.state.step, ExternalLoginStep.choosing);
      expect(c.state.problem, ExternalLoginProblem.otherAccount);
      verify(() => rest.logout()).called(1);
    }

    void expectOpened(ExternalLoginCubit c) {
      expect(opened, hasLength(1));
      expect(c.state.step, ExternalLoginStep.done);
      verifyNever(() => rest.logout());
    }

    test(
      'konto bez żadnej usługi zewnętrznej: wylogowane, komunikat',
      () async {
        expectRefused(
          await signIn(github, (external: false, named: <String>{})),
        );
        expect(
          api.accountChecks.single.authToken,
          fakeSession(server).authToken,
        );
      },
    );

    test('GitHub wybrany, konto ma tylko GitLab: wylogowane', () async {
      expectRefused(await signIn(github, (external: true, named: {'gitlab'})));
    });

    test('GitHub wybrany, konto ma GitHub: zalogowano', () async {
      expectOpened(await signIn(github, (external: true, named: {'github'})));
    });

    test(
      'Google: serwer mówi tylko, że jest jakaś usługa: zalogowano',
      () async {
        expectOpened(await signIn(google, (external: true, named: <String>{})));
      },
    );

    test('SAML, konto bez usług zewnętrznych: wylogowane', () async {
      expectRefused(
        await signIn(saml, (
          external: false,
          named: <String>{},
        ), callback: samlCallback),
      );
    });

    test('serwer nic nie mówi albo błąd sprawdzenia: bez zmian', () async {
      expectOpened(await signIn(github, (external: null, named: null)));
      api.accountError = const RcNetworkException('brak sieci');
      opened.clear();
      final c = await signIn(github, (external: false, named: null));
      expect(opened, hasLength(1));
      expect(c.state.step, ExternalLoginStep.done);
    });

    test('„Inna metoda w przeglądarce”: bez sprawdzania', () async {
      expectOpened(
        await signIn(LoginService.browser, (external: false, named: null)),
      );
      expect(api.accountChecks, isEmpty);
    });

    test('link auth z systemu (po zgodzie): bez sprawdzania', () async {
      api
        ..responses.add(fakeSession(server))
        ..account = (external: false, named: null);
      final c = cubit();
      await c.loginWithLink(parseDeepLink(tokenCallback)! as AuthDeepLink);
      expect(opened, hasLength(1));
      expect(api.accountChecks, isEmpty);
    });

    test('przerwanie w trakcie sprawdzania: sesja wylogowana', () async {
      api
        ..responses.add(fakeSession(server))
        ..account = (external: true, named: {'github'})
        ..accountGate = Completer<void>();
      final c = cubit();
      unawaited(c.start(github));
      browser.returnTo(tokenCallback);
      await pumpEventQueue();
      expect(api.accountChecks, hasLength(1));
      await c.cancel();
      api.accountGate!.complete();
      await pumpEventQueue();
      expect(opened, isEmpty);
      verify(() => rest.logout()).called(1);
    });
  });

  test('zamknięcie okna: powrót do wyboru z informacją', () async {
    final c = cubit();
    final done = c.start(github);
    browser.fail(const WebAuthCancelled());
    await done;
    expect(c.state.step, ExternalLoginStep.choosing);
    expect(c.state.problem, ExternalLoginProblem.cancelled);
    expect(api.logins, isEmpty);
  });

  test('brak WebView', () async {
    final c = cubit();
    final done = c.start(github);
    browser.fail(const WebAuthUnavailable('brak WebView'));
    await done;
    expect(c.state.problem, ExternalLoginProblem.browserUnavailable);
  });

  test(
    'CAS: okno logowania się nie otwiera (token wraca tylko do window.opener)',
    () async {
      api.services = [
        {'service': 'cas'},
      ];
      final c = cubit();
      await c.loadServices();
      final cas = c.state.services.single;
      expect(cas.kind, LoginServiceKind.cas);
      await c.start(cas);
      expect(browser.opened, isEmpty);
      expect(c.state.step, ExternalLoginStep.choosing);
      expect(c.state.problem, isNull);
      expect(api.logins, isEmpty);
    },
  );

  group('przerwanie w trakcie wymiany tokenu', () {
    Future<ExternalLoginCubit> exchanging() async {
      api
        ..responses.add(fakeSession(server))
        ..loginGate = Completer<void>();
      final c = cubit();
      unawaited(c.start(github));
      browser.returnTo(tokenCallback);
      await pumpEventQueue();
      expect(c.state.step, ExternalLoginStep.exchanging);
      return c;
    }

    test('Przerwij: sesja, która przyszła później, jest wylogowana', () async {
      final c = await exchanging();
      await c.cancel();
      api.loginGate!.complete();
      await pumpEventQueue();
      expect(opened, isEmpty);
      expect(c.state.step, ExternalLoginStep.choosing);
      verify(() => rest.logout()).called(1);
    });

    test('zamknięcie ekranu (zmiana serwera): jak wyżej', () async {
      final c = await exchanging();
      await c.close();
      api.loginGate!.complete();
      await pumpEventQueue();
      expect(opened, isEmpty);
      verify(() => rest.logout()).called(1);
    });
  });

  group('okno logowania zamykane razem z próbą', () {
    // Okno zostawione po „Przerwij” dało się dokończyć: serwer wydawał token, którego nikt
    // nie miał (sprawdzone na żywo w WebKitGTK).
    test('Przerwij', () async {
      final c = cubit();
      unawaited(c.start(github));
      expect(browser.isOpen, isTrue);
      await c.cancel();
      expect(browser.cancels, 1);
    });

    test('zamknięcie ekranu (zmiana serwera)', () async {
      final c = cubit();
      unawaited(c.start(github));
      await c.close();
      expect(browser.cancels, 1);
    });

    test('bez otwartego okna nic nie zamyka', () async {
      final c = cubit();
      await c.cancel();
      await c.close();
      expect(browser.cancels, 0);
    });
  });

  test('przerwanie: późny wynik okna jest pomijany', () async {
    final c = cubit();
    final done = c.start(github);
    await c.cancel();
    expect(c.state.step, ExternalLoginStep.choosing);
    browser.returnTo(tokenCallback);
    await done;
    expect(api.logins, isEmpty);
    expect(opened, isEmpty);
    expect(c.state.step, ExternalLoginStep.choosing);
  });

  test('powrót z innego hosta: token nie trafia nigdzie', () async {
    final c = cubit();
    final done = c.start(github);
    browser.returnTo(
      'rocketchat://auth?host=https://evil.example.com&token=TOKEN12345&userId=u1',
    );
    await done;
    expect(c.state.problem, ExternalLoginProblem.hostMismatch);
    expect(api.logins, isEmpty);
  });

  test('powrót nie będący linkiem auth', () async {
    final c = cubit();
    final done = c.start(github);
    browser.returnTo('rocketchat://room?host=chat.firma.pl&path=channel/a');
    await done;
    expect(c.state.problem, ExternalLoginProblem.invalidCallback);
  });

  test('SAML: powrót z credentialToken, 2FA, ponowienie z kodem', () async {
    api.responses.addAll([
      const RcTwoFactorRequiredException('totp', method: TwoFactorMethod.totp),
      const RcTwoFactorRequiredException(
        'zły',
        method: TwoFactorMethod.totp,
        invalidCode: true,
      ),
      fakeSession(server),
    ]);
    final c = cubit();
    final done = c.start(
      const LoginService(kind: LoginServiceKind.saml, name: 'idp'),
    );
    browser.returnTo(
      'rocketchat://auth?type=saml&host=https://chat.firma.pl&credentialToken=CRED12345',
    );
    await done;
    expect(c.state.step, ExternalLoginStep.twoFactor);
    expect(c.state.method, TwoFactorMethod.totp);
    await c.submitCode(' 000000 ');
    expect(c.state.step, ExternalLoginStep.twoFactor);
    expect(c.state.problem, ExternalLoginProblem.rejected);
    await c.submitCode('123456');
    expect(api.logins.map((l) => l.credential), [
      {'saml': true, 'credentialToken': 'CRED12345'},
      {'saml': true, 'credentialToken': 'CRED12345'},
      {'saml': true, 'credentialToken': 'CRED12345'},
    ]);
    expect(api.logins.map((l) => l.code), [null, '000000', '123456']);
    expect(c.state.step, ExternalLoginStep.done);
  });

  test('odrzucony token', () async {
    api.responses.add(const RcUnauthorizedException('401'));
    final c = cubit();
    final done = c.start(github);
    browser.returnTo(tokenCallback);
    await done;
    expect(c.state.problem, ExternalLoginProblem.rejected);
    expect(c.state.step, ExternalLoginStep.choosing);
  });

  test('nieudane otwarcie konta', () async {
    api.responses.add(fakeSession(server));
    openResult = false;
    final c = cubit();
    final done = c.start(github);
    browser.returnTo(tokenCallback);
    await done;
    expect(c.state.problem, ExternalLoginProblem.sessionOpen);
  });

  group('pierwsze logowanie bez nazwy użytkownika', () {
    Future<ExternalLoginCubit> atUsername({ServerSettings? settings}) async {
      api.responses.add(fakeSession(server, username: ''));
      api.suggestion = 'jan.nowak';
      final c = cubit(settings: settings);
      final done = c.start(github);
      browser.returnTo(tokenCallback);
      await done;
      return c;
    }

    test('propozycja, sprawdzenie, zapis, sesja z nazwą', () async {
      when(() => rest.usernameAvailable('jan.nowak'))
          .thenAnswer((_) async => true);
      when(() => rest.updateProfile(any())).thenAnswer(
        (_) async =>
            UserProfile.fromJson(const {'_id': 'u1', 'username': 'jan.nowak'}),
      );
      final c = await atUsername();
      expect(c.state.step, ExternalLoginStep.username);
      expect(c.state.usernameSuggestion, 'jan.nowak');
      expect(opened, isEmpty);
      await c.submitUsername(' jan.nowak ');
      final change =
          verify(() => rest.updateProfile(captureAny())).captured.single
              as ProfileChange;
      expect(change.username, 'jan.nowak');
      expect(opened.single.me.username, 'jan.nowak');
      expect(c.state.step, ExternalLoginStep.done);
    });

    test('zajęta nazwa', () async {
      when(() => rest.usernameAvailable(any())).thenAnswer((_) async => false);
      final c = await atUsername();
      await c.submitUsername('zajety');
      expect(c.state.problem, ExternalLoginProblem.usernameTaken);
      expect(c.state.step, ExternalLoginStep.username);
      verifyNever(() => rest.updateProfile(any()));
    });

    test('pusta i niezgodna ze wzorcem serwera', () async {
      final c = await atUsername(
        settings: const ServerSettings({
          'UTF8_User_Names_Validation': '[a-z]+',
        }),
      );
      await c.submitUsername('  ');
      expect(c.state.problem, ExternalLoginProblem.usernameEmpty);
      await c.submitUsername('Jan.Nowak');
      expect(c.state.problem, ExternalLoginProblem.usernameInvalid);
      verifyNever(() => rest.usernameAvailable(any()));
    });

    // Rocket.Chat 9.1 nie wpuszcza konta bez nazwy do users.checkUsernameAvailability
    // (500 „Users must have a username”, sprawdzone na żywo); users.updateOwnBasicInfo tak.
    group('serwer odrzuca sprawdzenie nazwy kontu bez nazwy', () {
      setUp(() {
        when(() => rest.usernameAvailable(any())).thenThrow(
          const RcApiException(
            'GET /api/v1/users.checkUsernameAvailability: HTTP 500 '
            '[error-unauthorized]: Users must have a username',
            code: 'error-unauthorized',
            statusCode: 500,
          ),
        );
      });

      test('wolna nazwa: zapis i sesja', () async {
        when(() => rest.updateProfile(any())).thenAnswer(
          (_) async => UserProfile.fromJson(const {
            '_id': 'u1',
            'username': 'jan.nowak',
          }),
        );
        final c = await atUsername();
        await c.submitUsername('jan.nowak');
        expect(c.state.step, ExternalLoginStep.done);
        expect(opened.single.me.username, 'jan.nowak');
      });

      test(
        'zajęta albo zła nazwa: zapis odrzucony z kodem tożsamości',
        () async {
          when(() => rest.updateProfile(any())).thenThrow(
            const RcApiException(
              'x',
              code: ProfileErrorCodes.identity,
              statusCode: 400,
            ),
          );
          final c = await atUsername();
          await c.submitUsername('zajety');
          expect(c.state.step, ExternalLoginStep.username);
          expect(c.state.problem, ExternalLoginProblem.usernameRejected);
        },
      );
    });

    test('zablokowana nazwa', () async {
      when(() => rest.usernameAvailable(any())).thenAnswer((_) async => true);
      when(() => rest.updateProfile(any())).thenThrow(
        const RcApiException('x', code: ProfileErrorCodes.blockedUsername),
      );
      final c = await atUsername();
      await c.submitUsername('admin');
      expect(c.state.problem, ExternalLoginProblem.usernameInvalid);
    });

    test('rezygnacja wylogowuje sesję bez nazwy', () async {
      when(() => rest.logout()).thenAnswer((_) async {});
      final c = await atUsername();
      await c.cancel();
      verify(() => rest.logout()).called(1);
      expect(c.state.step, ExternalLoginStep.choosing);
      expect(opened, isEmpty);
    });

    test('zamknięcie ekranu też wylogowuje', () async {
      when(() => rest.logout()).thenAnswer((_) async {});
      final c = await atUsername();
      await c.close();
      await pumpEventQueue();
      verify(() => rest.logout()).called(1);
    });
  });

  group('loginWithLink', () {
    test('link auth do tego serwera', () async {
      api.responses.add(fakeSession(server));
      final c = cubit();
      final link = parseDeepLink(tokenCallback)! as AuthDeepLink;
      await c.loginWithLink(link);
      expect(api.logins.single.credential, {'resume': 'TOKEN12345'});
      expect(c.state.step, ExternalLoginStep.done);
      expect(browser.opened, isEmpty);
    });

    test('link do innego serwera jest odrzucany', () async {
      final c = cubit();
      final link =
          parseDeepLink(
                'rocketchat://auth?host=inny.example.com&token=TOKEN12345&userId=u1',
              )!
              as AuthDeepLink;
      await c.loginWithLink(link);
      expect(c.state.problem, ExternalLoginProblem.hostMismatch);
      expect(api.logins, isEmpty);
    });

    test('link do hosta z Site_Url tego serwera jest odrzucany', () async {
      // Złośliwy serwer może podać jako `Site_Url` adres innego serwera; token z linku do
      // tamtego serwera nie może trafić tutaj.
      final c = cubit(
        settings: const ServerSettings({'Site_Url': 'https://bank.example'}),
      );
      final link =
          parseDeepLink(
                'rocketchat://auth?host=https://bank.example&token=TOKEN12345&userId=u1',
              )!
              as AuthDeepLink;
      await c.loginWithLink(link);
      expect(c.state.problem, ExternalLoginProblem.hostMismatch);
      expect(api.logins, isEmpty);
    });
  });

  group('anulowanie w trakcie (przegląd f7)', () {
    test('rezygnacja w trakcie pobierania propozycji nazwy', () async {
      api
        ..responses.add(fakeSession(server, username: ''))
        ..suggestionGate = Completer<void>();
      final c = cubit();
      final done = c.start(github);
      browser.returnTo(tokenCallback);
      await pumpEventQueue();
      await c.cancel();
      verify(() => rest.logout()).called(1);
      api.suggestionGate!.complete();
      await done;
      // Spóźniona propozycja nie wraca do kroku nazwy po rezygnacji.
      expect(c.state.step, ExternalLoginStep.choosing);
      await c.submitUsername('jan');
      verifyNever(() => rest.usernameAvailable(any()));
    });

    test('rezygnacja w trakcie zapisu nazwy nie otwiera sesji', () async {
      api
        ..responses.add(fakeSession(server, username: ''))
        ..suggestion = 'jan';
      final available = Completer<bool>();
      when(() => rest.usernameAvailable(any()))
          .thenAnswer((_) => available.future);
      when(() => rest.updateProfile(any())).thenAnswer(
        (_) async =>
            UserProfile.fromJson(const {'_id': 'u1', 'username': 'jan'}),
      );
      final c = cubit();
      final done = c.start(github);
      browser.returnTo(tokenCallback);
      await done;
      expect(c.state.step, ExternalLoginStep.username);
      final submit = c.submitUsername('jan');
      await c.cancel();
      verify(() => rest.logout()).called(1);
      available.complete(true);
      await submit;
      // Sesja jest już wylogowana: nie wolno jej otworzyć ani zmieniać nazwy.
      expect(opened, isEmpty);
      verifyNever(() => rest.updateProfile(any()));
      expect(c.state.step, ExternalLoginStep.choosing);
    });
  });

  test('druga próba w trakcie pierwszej jest pomijana', () async {
    final c = cubit();
    final first = c.start(github);
    await c.start(github);
    expect(browser.opened, hasLength(1));
    browser.fail(const WebAuthCancelled());
    await first;
  });
}
