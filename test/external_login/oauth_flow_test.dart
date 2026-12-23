/// Pełna droga logowania OAuth na lokalnej atrapie dostawcy i strony OAuth serwera
/// (`test/helpers/fake_oauth_server.dart`): prawdziwe HTTP, `DioExternalAuthApi`, `DioRestApi`,
/// `ExternalLoginCubit`. Okno logowania zastępuje „przeglądarka” idąca za przekierowaniami.
library;

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/fake_oauth_server.dart';

void main() {
  late FakeOAuthServers servers;
  late List<Object?> apiCalls;
  late String issued;
  late String username;

  setUp(() async {
    apiCalls = [];
    username = '';
    var counter = 0;
    servers = await FakeOAuthServers.start(
      issueToken: () async {
        issued = 'resume-token-${++counter}-abcdef';
        return (token: issued, userId: 'uOAuth1');
      },
      api: (request, body) {
        final path = request.uri.path;
        apiCalls.add('${request.method} $path');
        final authed =
            request.headers.value('x-user-id') == 'uOAuth1' &&
            request.headers.value('x-auth-token') == issued;
        switch (path) {
          case '/api/v1/login':
            final json = body! as Map<String, Object?>;
            if (json['resume'] != issued) {
              return (
                401,
                {'status': 'error', 'error': 403, 'message': 'Unauthorized'},
              );
            }
            return {
              'status': 'success',
              'data': {
                'userId': 'uOAuth1',
                'authToken': issued,
                'me': {
                  '_id': 'uOAuth1',
                  'name': 'Jan Nowak',
                  'username': ?(username.isEmpty ? null : username),
                },
              },
            };
          case '/api/v1/users.getUsernameSuggestion' when authed:
            return {'result': 'jan.nowak', 'success': true};
          case '/api/v1/users.checkUsernameAvailability' when authed:
            return {
              'result': request.uri.queryParameters['username'] != 'zajety',
              'success': true,
            };
          case '/api/v1/users.updateOwnBasicInfo' when authed:
            final data =
                (body! as Map<String, Object?>)['data']!
                    as Map<String, Object?>;
            username = data['username']! as String;
            return {
              'user': {'_id': 'uOAuth1', 'username': username},
              'success': true,
            };
          case '/api/v1/me' when authed:
            return {'_id': 'uOAuth1', 'username': username, 'success': true};
          case '/api/v1/logout' when authed:
            return {'status': 'success'};
        }
        return (401, {'status': 'error', 'message': 'You must be logged in.'});
      },
    );
  });

  tearDown(() => servers.close());

  ExternalLoginCubit cubit(
    RedirectFollowingAuthenticator browser,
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

  const service = LoginService(
    kind: LoginServiceKind.oauth,
    name: FakeOAuthServers.providerName,
  );

  test('OAuth: dostawca z PKCE, kod logowania, link auth, sesja, nazwa użytkownika', () async {
    final browser = RedirectFollowingAuthenticator();
    final opened = <Session>[];
    final c = cubit(browser, opened);
    addTearDown(c.close);

    await c.start(service);
    expect(
      browser.visited.map(
        (u) => '${u.port == servers.rcUrl.port ? 'rc' : 'idp'}${u.path}',
      ),
      ['rc/oauth/atrapa', 'idp/authorize', 'rc/_oauth/atrapa', 'rc/home'],
    );
    expect(browser.visited.first.queryParameters, {'loginClient': 'desktop'});
    // Token jest tylko w linku powrotu, nigdy w adresach odwiedzanych stron.
    expect(browser.visited.any((u) => u.toString().contains(issued)), isFalse);

    expect(c.state.step, ExternalLoginStep.username);
    expect(c.state.usernameSuggestion, 'jan.nowak');
    expect(opened, isEmpty);

    await c.submitUsername('zajety');
    expect(c.state.problem, ExternalLoginProblem.usernameTaken);

    await c.submitUsername('jan.nowak');
    expect(c.state.step, ExternalLoginStep.done);
    expect(opened.single.me.username, 'jan.nowak');
    expect(opened.single.userId, 'uOAuth1');
    expect(opened.single.baseUrl, servers.rcUrl);
    expect(
      apiCalls,
      containsAllInOrder([
        'POST /api/v1/login',
        'GET /api/v1/users.getUsernameSuggestion',
        'POST /api/v1/users.updateOwnBasicInfo',
      ]),
    );
  });

  test('konto z nazwą: od razu sesja', () async {
    username = 'jan';
    final opened = <Session>[];
    final c = cubit(RedirectFollowingAuthenticator(), opened);
    addTearDown(c.close);
    await c.start(service);
    expect(c.state.step, ExternalLoginStep.done);
    expect(opened.single.me.username, 'jan');
  });

  test(
    'odmowa zgody u dostawcy: strona błędu, użytkownik zamyka okno',
    () async {
      servers.denyConsent = true;
      final opened = <Session>[];
      final c = cubit(RedirectFollowingAuthenticator(), opened);
      addTearDown(c.close);
      await c.start(service);
      expect(c.state.problem, ExternalLoginProblem.cancelled);
      expect(opened, isEmpty);
      expect(servers.rcPaths.where((p) => p.startsWith('/api/')), isEmpty);
    },
  );

  test('rezygnacja z nazwy wylogowuje sesję na serwerze', () async {
    final opened = <Session>[];
    final c = cubit(RedirectFollowingAuthenticator(), opened);
    await c.start(service);
    expect(c.state.step, ExternalLoginStep.username);
    await c.cancel();
    expect(apiCalls.last, 'POST /api/v1/logout');
    await c.close();
  });

  test('strona serwera bez loginClient nie wraca do aplikacji', () async {
    final browser = RedirectFollowingAuthenticator();
    await expectLater(
      browser.authenticate(
        servers.rcUrl.replace(path: '/oauth/${FakeOAuthServers.providerName}'),
        callbackScheme: 'rocketchat',
      ),
      throwsA(isA<WebAuthCancelled>()),
    );
  });
}
