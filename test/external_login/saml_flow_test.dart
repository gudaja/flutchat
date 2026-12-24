/// Logowanie SAML na atrapie odpowiedzi Rocket.Chat 9.1.2 (`test/helpers/fake_saml_server.dart`):
/// prawdziwe HTTP, `DioExternalAuthApi`, `DioRestApi`, `ExternalLoginCubit`.
///
/// Serwer testowy 9.1.2 nie ma licencji z modułem `saml-enterprise`, a bez niej SAML w 9.1 nie
/// działa wcale (listener `/_saml`, lista dostawców i handler `login` sprawdzają moduł), więc
/// pełnej drogi z prawdziwym serwerem nie da się przejść; próba na żywo:
/// `saml_cas_live_test.dart`. Tu atrapa odtwarza odpowiedzi serwera z modułem i bez niego.
library;

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/fake_saml_server.dart';

void main() {
  late FakeSamlServers servers;

  tearDown(() => servers.close());

  ExternalLoginCubit cubit(
    FormPostingAuthenticator browser,
    List<Session> opened,
  ) => ExternalLoginCubit(
    api: DioExternalAuthApi(),
    authenticator: browser,
    baseUrl: servers.rcUrl,
    onSession: (session) async {
      opened.add(session);
      return true;
    },
    restFor: DioRestApi.new,
    client: LoginClient.desktop,
  );

  test('SAML z modułem saml-enterprise: authorize → IdP → validate → link auth → login', () async {
    servers = await FakeSamlServers.start();
    final browser = FormPostingAuthenticator();
    final opened = <Session>[];
    final c = cubit(browser, opened);
    addTearDown(c.close);

    await c.loadServices();
    expect(c.state.services, [
      const LoginService(
        kind: LoginServiceKind.saml,
        name: FakeSamlServers.provider,
        label: 'Konto firmowe',
      ),
    ]);
    await c.start(c.state.services.single);

    final rc = servers.rcUrl.port;
    expect(
      browser.visited.map(
        (v) => v
            .replaceAll(servers.rcUrl.toString(), 'rc')
            .replaceAll(servers.idpUrl.toString(), 'idp')
            .split('?')
            .first,
      ),
      [
        'GET rc/_saml/authorize/firma/${servers.authorizeToken}',
        'GET idp/sso',
        'POST rc/_saml/validate/firma',
        'GET rc/saml/${servers.issuedCredential}',
      ],
      reason: 'port serwera $rc',
    );
    // Losowy token aplikacji jest w ścieżce authorize i jest ID żądania SAML (InResponseTo).
    expect(servers.authorizeToken, hasLength(loginStateLength));
    expect(servers.requestId, servers.authorizeToken);
    expect(browser.visited.first, endsWith('?loginClient=desktop'));
    expect(servers.relayState, 'provider=firma&loginClient=desktop');
    // Serwer wraca z NOWYM tokenem, i to on idzie do `login`.
    expect(servers.issuedCredential, isNot(servers.authorizeToken));
    expect(servers.logins, [
      {'saml': true, 'credentialToken': servers.issuedCredential},
    ]);
    expect(c.state.step, ExternalLoginStep.done);
    expect(opened.single.userId, FakeSamlServers.userId);
    expect(opened.single.me.username, 'jan');
    expect(opened.single.baseUrl, servers.rcUrl);
  });

  test('SAML bez modułu (jak serwer testowy 9.1.2): brak przycisku, authorize daje 404', () async {
    servers = await FakeSamlServers.start(licensed: false);
    final browser = FormPostingAuthenticator();
    final opened = <Session>[];
    final c = cubit(browser, opened);
    addTearDown(c.close);

    await c.loadServices();
    expect(c.state.services, isEmpty);

    // Lista sprzed utraty licencji: okno zostaje na stronie 404, użytkownik je zamyka.
    await c.start(
      const LoginService(
        kind: LoginServiceKind.saml,
        name: FakeSamlServers.provider,
      ),
    );
    expect(browser.visited.single, contains('/_saml/authorize/firma/'));
    expect(c.state.step, ExternalLoginStep.choosing);
    expect(c.state.problem, ExternalLoginProblem.cancelled);
    expect(servers.logins, isEmpty);
    expect(opened, isEmpty);
  });

  test(
    'token SAML jednorazowy: drugi login tym samym tokenem odrzucony',
    () async {
      servers = await FakeSamlServers.start();
      final browser = FormPostingAuthenticator();
      final opened = <Session>[];
      final c = cubit(browser, opened);
      addTearDown(c.close);
      await c.loadServices();
      await c.start(c.state.services.single);
      expect(c.state.step, ExternalLoginStep.done);

      final api = DioExternalAuthApi();
      addTearDown(api.close);
      await expectLater(
        api.loginWithCredential(servers.rcUrl, {
          'saml': true,
          'credentialToken': servers.issuedCredential,
        }),
        throwsA(isA<RcUnauthorizedException>()),
      );
    },
  );
}
