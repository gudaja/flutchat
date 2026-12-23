import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';

void main() {
  late FakeAdapter adapter;
  late DioExternalAuthApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioExternalAuthApi(dio: fakeDio(adapter));
  }

  final base = Uri.parse('https://firma.pl/chat');

  test('serverInfo zwraca całe /api/info z podpisanymi wersjami', () async {
    serve((_) => FakeResponse.fixture('info.json'));
    final info = await api.serverInfo(base);
    expect(
      adapter.requests.single.uri.toString(),
      'https://firma.pl/chat/api/info',
    );
    expect(info['version'], '9.1');
    expect((info['supportedVersions']! as Json)['signed'], isA<String>());
  });

  test('serverInfo: odpowiedź bez wersji to nie serwer', () async {
    serve((_) => FakeResponse.json({'success': true}));
    await expectLater(
      api.serverInfo(base),
      throwsA(isA<RcNotAServerException>()),
    );
  });

  test('loginServices czyta settings.oauth', () async {
    serve(
      (r) => FakeResponse.json({
        'services': [
          {'_id': 'a', 'name': 'github', 'custom': false},
          'śmieć',
          {'_id': 'b', 'service': 'saml'},
        ],
        'success': true,
      }),
    );
    final services = await api.loginServices(base);
    expect(adapter.requests.single.endpoint, 'settings.oauth');
    expect(services.map((s) => s['_id']), ['a', 'b']);
  });

  test('loginServices: pusta lista z serwera testowego', () async {
    serve((_) => FakeResponse.fixture('settings_oauth.json'));
    expect(await api.loginServices(base), isEmpty);
  });

  group('loginWithCredential', () {
    test('wysyła dane usługi i kod 2FA w ciele, zwraca sesję', () async {
      serve((_) => FakeResponse.fixture('login_success.json'));
      final session = await api.loginWithCredential(base, {
        'resume': 'tajny-token',
      }, twoFactorCode: '123456');
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.endpoint, 'login');
      expect(request.json, {'resume': 'tajny-token', 'code': '123456'});
      expect(request.uri.query, isEmpty);
      expect(session.baseUrl, base);
      expect(session.me.username, isNotEmpty);
    });

    test('konto bez nazwy użytkownika daje pusty username', () async {
      serve(
        (_) => FakeResponse.json({
          'status': 'success',
          'data': {
            'userId': 'u1',
            'authToken': 't1',
            'me': {'_id': 'u1', 'name': 'Jan Nowak', 'status': 'online'},
          },
        }),
      );
      final session = await api.loginWithCredential(base, {
        'saml': true,
        'credentialToken': 'c',
      });
      expect(session.me.username, '');
      expect(session.me.name, 'Jan Nowak');
      expect(session.toString(), isNot(contains('t1')));
    });

    test('wymagane 2FA', () async {
      serve(
        (_) => FakeResponse.fixture('login_totp_required.json', status: 401),
      );
      await expectLater(
        api.loginWithCredential(base, {
          'cas': {'credentialToken': 'x'},
        }),
        throwsA(isA<RcTwoFactorRequiredException>()),
      );
    });

    test('odrzucony token', () async {
      serve(
        (_) => FakeResponse.fixture('login_unauthorized.json', status: 401),
      );
      await expectLater(
        api.loginWithCredential(base, {'resume': 'zły'}),
        throwsA(
          isA<RcUnauthorizedException>().having(
            (e) => e.message,
            'message',
            isNot(contains('zły')),
          ),
        ),
      );
    });
  });

  group('usernameSuggestion', () {
    final session = Session(
      baseUrl: base,
      userId: 'u1',
      authToken: 'tok',
      me: const Me(id: 'u1', username: ''),
    );

    test('uwierzytelnia nagłówkami i zwraca propozycję', () async {
      serve((_) => FakeResponse.json({'result': 'jan.nowak', 'success': true}));
      expect(await api.usernameSuggestion(session), 'jan.nowak');
      final request = adapter.requests.single;
      expect(request.endpoint, 'users.getUsernameSuggestion');
      expect(request.headers['X-User-Id'], 'u1');
      expect(request.headers['X-Auth-Token'], 'tok');
      expect(request.uri.query, isEmpty);
    });

    test('brak propozycji to null', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'No username suggestion found',
        }, status: 400),
      );
      expect(await api.usernameSuggestion(session), isNull);
    });
  });

  group('accountServices', () {
    final session = Session(
      baseUrl: base,
      userId: 'u1',
      authToken: 'tok',
      me: const Me(id: 'u1', username: 'jan'),
    );

    // Kształty odpowiedzi `GET me` z serwera 9.1.2 (konto z hasłem, z GitLab i z Google).
    for (final (name, body, external, named) in [
      (
        'samo hasło',
        {
          'isOAuthUser': false,
          'services': {
            'password': {'exists': true},
          },
        },
        false,
        <String>{},
      ),
      (
        'GitLab z 2FA',
        {
          'isOAuthUser': true,
          'services': {
            'gitlab': {'id': 7},
            'totp': {'enabled': true},
            'password': {'exists': false},
          },
        },
        true,
        {'gitlab'},
      ),
      (
        'Google: serwer nie pokazuje nazwy',
        {
          'isOAuthUser': true,
          'services': {
            'password': {'exists': false},
          },
        },
        true,
        <String>{},
      ),
      ('stary serwer bez pól', <String, Object?>{}, null, null),
    ]) {
      test(name, () async {
        serve((_) => FakeResponse.json({...body, 'success': true}));
        final services = await api.accountServices(session);
        expect(services.external, external);
        expect(services.named, named);
        final request = adapter.requests.single;
        expect(request.endpoint, 'me');
        expect(request.headers['X-User-Id'], 'u1');
        expect(request.headers['X-Auth-Token'], 'tok');
      });
    }
  });
}
