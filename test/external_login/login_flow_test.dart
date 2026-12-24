import 'dart:math';

import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  group('parseLoginServices', () {
    test('wbudowane OAuth, własne, SAML, CAS; bez LDAP i usuniętych', () {
      final services = parseLoginServices([
        {'_id': '1', 'name': 'github', 'buttonLabelText': '', 'custom': false},
        {'_id': '2', 'name': 'google', 'buttonLabelText': 'Google Firma'},
        {'_id': '3', 'name': 'facebook'},
        {
          '_id': '4',
          'service': 'keycloak',
          'custom': true,
          'buttonLabelText': 'Firma SSO',
          'secret': 'nie-powinno-tu-być',
        },
        {
          '_id': '5',
          'service': 'saml',
          'buttonLabelText': 'SAML',
          'clientConfig': {'provider': 'firma-idp'},
        },
        {'_id': '6', 'service': 'ldap'},
        {'_id': '7', 'service': 'cas'},
        {'_id': '8', 'service': 'evil/../x', 'custom': true},
        {'_id': '9', 'name': 'github'},
      ]);
      expect(services, [
        const LoginService(kind: LoginServiceKind.oauth, name: 'github'),
        const LoginService(
          kind: LoginServiceKind.oauth,
          name: 'google',
          label: 'Google Firma',
        ),
        const LoginService(
          kind: LoginServiceKind.oauth,
          name: 'keycloak',
          label: 'Firma SSO',
          custom: true,
        ),
        const LoginService(
          kind: LoginServiceKind.saml,
          name: 'firma-idp',
          label: 'SAML',
        ),
        const LoginService(kind: LoginServiceKind.cas, name: 'cas'),
      ]);
    });

    test('CAS z samego ustawienia CAS_enabled', () {
      expect(
        parseLoginServices(
          const [],
          settings: const ServerSettings({'CAS_enabled': true}),
        ),
        [const LoginService(kind: LoginServiceKind.cas, name: 'cas')],
      );
    });
  });

  group('createLoginAttempt', () {
    final server = Uri.parse('https://chat.firma.pl/rc');

    test('OAuth: /oauth/<nazwa>?loginClient', () {
      final attempt = createLoginAttempt(
        server: server,
        service: const LoginService(
          kind: LoginServiceKind.oauth,
          name: 'gitlab',
        ),
        client: LoginClient.desktop,
      );
      expect(
        attempt.url.toString(),
        'https://chat.firma.pl/rc/oauth/gitlab?loginClient=desktop',
      );
      expect(attempt.state, hasLength(loginStateLength));
    });

    test('SAML: losowy credentialToken w ścieżce authorize', () {
      final a = createLoginAttempt(
        server: server,
        service: const LoginService(kind: LoginServiceKind.saml, name: 'idp'),
        client: LoginClient.mobile,
      );
      final b = createLoginAttempt(
        server: server,
        service: const LoginService(kind: LoginServiceKind.saml, name: 'idp'),
        client: LoginClient.mobile,
      );
      expect(a.url.pathSegments, ['rc', '_saml', 'authorize', 'idp', a.state]);
      expect(a.url.queryParameters, {'loginClient': 'mobile'});
      expect(a.state, isNot(b.state));
      expect(a.state, matches(RegExp(r'^[A-Za-z0-9]+$')));
    });

    test('strona serwera: /home?loginClient', () {
      final attempt = createLoginAttempt(
        server: server,
        service: LoginService.browser,
        client: LoginClient.mobile,
        random: Random(1),
      );
      expect(
        attempt.url.toString(),
        'https://chat.firma.pl/rc/home?loginClient=mobile',
      );
    });

    test('CAS: bez adresu w oknie aplikacji', () {
      const cas = LoginService(kind: LoginServiceKind.cas, name: 'cas');
      expect(startsInApp(cas), isFalse);
      expect(startsInApp(LoginService.browser), isTrue);
      expect(
        startsInApp(const LoginService(kind: LoginServiceKind.saml, name: 'p')),
        isTrue,
      );
      expect(
        () => createLoginAttempt(
          server: server,
          service: cas,
          client: LoginClient.desktop,
        ),
        throwsArgumentError,
      );
    });

    test('klient według platformy', () {
      expect(loginClientFor(TargetPlatform.android), LoginClient.mobile);
      expect(loginClientFor(TargetPlatform.iOS), LoginClient.mobile);
      expect(loginClientFor(TargetPlatform.linux), LoginClient.desktop);
      expect(loginClientFor(TargetPlatform.windows), LoginClient.desktop);
      expect(loginClientFor(TargetPlatform.macOS), LoginClient.desktop);
    });
  });

  group('parseLoginCallback', () {
    final server = Uri.parse('https://chat.firma.pl/rc');

    test('token ze strony serwera (host = origin)', () {
      final link = parseLoginCallback(
        Uri.parse(
          'rocketchat://auth?host=https://chat.firma.pl&token=TOKEN1234&userId=u1',
        ),
        server: server,
      );
      expect(link.kind, AuthLinkKind.resume);
      expect(credentialFor(link), {'resume': 'TOKEN1234'});
    });

    test('SAML z Site_Url innym niż adres konta', () {
      final link = parseLoginCallback(
        Uri.parse(
          'rocketchat://auth?type=saml&host=https%3A%2F%2Fsso.firma.pl'
          '&credentialToken=CRED12345',
        ),
        server: Uri.parse('http://10.0.0.5:3000'),
        siteUrl: 'https://sso.firma.pl/',
      );
      expect(credentialFor(link), {
        'saml': true,
        'credentialToken': 'CRED12345',
      });
    });

    test('schemat http za pośrednikiem https jest tym samym hostem', () {
      expect(
        matchesServer(
          Uri.parse('http://chat.firma.pl'),
          server: Uri.parse('https://chat.firma.pl'),
        ),
        isTrue,
      );
      expect(
        matchesServer(
          Uri.parse('http://chat.firma.pl:8080'),
          server: Uri.parse('https://chat.firma.pl'),
        ),
        isFalse,
      );
    });

    test('inny host: odrzucony', () {
      expect(
        () => parseLoginCallback(
          Uri.parse(
            'rocketchat://auth?host=https://evil.example.com&token=TOKEN1234&userId=u1',
          ),
          server: server,
        ),
        throwsA(
          isA<LoginCallbackException>().having(
            (e) => e.error,
            'error',
            LoginCallbackError.hostMismatch,
          ),
        ),
      );
    });

    test('nie link auth: odrzucony', () {
      for (final bad in [
        'rocketchat://room?host=chat.firma.pl&path=channel/a',
        'https://chat.firma.pl/home?oauthError=error-oauth-login-failed',
        'rocketchat://auth?host=chat.firma.pl&token=TOKEN1234',
      ]) {
        expect(
          () => parseLoginCallback(Uri.parse(bad), server: server),
          throwsA(
            isA<LoginCallbackException>().having(
              (e) => e.error,
              'error',
              LoginCallbackError.invalid,
            ),
          ),
        );
      }
    });

    test('wyjątek nie zawiera tokenu', () {
      try {
        parseLoginCallback(
          Uri.parse(
            'rocketchat://auth?host=https://evil.example.com&token=SEKRET1234&userId=u1',
          ),
          server: server,
        );
        fail('powinno rzucić');
      } on LoginCallbackException catch (e) {
        expect(e.toString(), isNot(contains('SEKRET')));
      }
    });
  });

  test('randomToken: alfabet i długość', () {
    final token = randomToken(64);
    expect(token, hasLength(64));
    expect(token, matches(RegExp(r'^[A-Za-z0-9]{64}$')));
    expect(
      randomToken(8, random: Random(5)),
      randomToken(8, random: Random(5)),
    );
  });

  test('schemat powrotu to rocketchat (zaszyty w serwerze)', () {
    expect(deepLinkScheme, 'rocketchat');
  });
}
