import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';

void main() {
  late FakeAdapter adapter;
  late DioServerApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioServerApi(dio: fakeDio(adapter));
  }

  final base = Uri.parse('https://firma.pl/chat');

  group('discover', () {
    test('normalizuje adres, czyta wersję i nazwę serwera', () async {
      serve(
        (r) => switch (r.uri.path) {
          '/chat/api/info' => FakeResponse.fixture('info.json'),
          '/chat/api/v1/settings.public' => FakeResponse.json({
            'settings': [
              {'_id': 'Site_Name', 'value': 'Firma'},
            ],
            'success': true,
          }),
          _ => FakeResponse(404, '404 Not Found', contentType: 'text/plain'),
        },
      );
      final info = await api.discover(' firma.pl/chat/ ');
      expect(info.baseUrl, base);
      expect(info.version, '9.1');
      expect(info.name, 'Firma');
      expect(adapter.requests.first.method, 'GET');
      expect(
        adapter.requests.first.uri.toString(),
        'https://firma.pl/chat/api/info',
      );
      expect(adapter.requests.last.uri.queryParameters, {
        '_id': 'Site_Name,Assets_logo',
      });
      expect(info.logo, isNull);
    });

    group('logo serwera', () {
      Future<ServerInfo> discoverWith(Object? logo) {
        serve(
          (r) => r.uri.path.endsWith('/api/info')
              ? FakeResponse.fixture('info.json')
              : FakeResponse.json({
                  'settings': [
                    {'_id': 'Site_Name', 'value': '  '},
                    {'_id': 'Assets_logo', 'value': logo},
                  ],
                  'success': true,
                }),
        );
        return api.discover('firma.pl/chat');
      }

      test('domyślne logo SVG z pełnym adresem w podkatalogu', () async {
        final info = await discoverWith({'defaultUrl': 'images/logo/logo.svg'});
        expect(
          info.logo,
          ServerLogo(
            url: Uri.parse('https://firma.pl/chat/images/logo/logo.svg'),
            isSvg: true,
            isDefault: true,
          ),
        );
        expect(info.name, isNull, reason: 'pusta nazwa to brak nazwy');
      });

      test('własne logo ma pierwszeństwo przed domyślnym', () async {
        final info = await discoverWith({
          'url': '/assets/logo.PNG',
          'defaultUrl': 'images/logo/logo.svg',
        });
        expect(
          info.logo,
          ServerLogo(
            url: Uri.parse('https://firma.pl/chat/assets/logo.PNG'),
            isSvg: false,
          ),
        );
      });

      test('pełny adres zostaje bez zmian, wielkość liter rozszerzenia bez znaczenia', () async {
        final info = await discoverWith({
          'url': 'https://cdn.firma.pl/logo.SVG?v=2',
        });
        expect(info.logo?.url, Uri.parse('https://cdn.firma.pl/logo.SVG?v=2'));
        expect(info.logo?.isSvg, isTrue);
      });

      test('brak logo albo wartość nie do odczytania to null', () async {
        for (final value in <Object?>[
          null,
          'images/logo/logo.svg',
          <String, Object?>{},
          {'url': ''},
          {'url': 'javascript:alert(1)'},
          {'url': 42},
        ]) {
          final info = await discoverWith(value);
          expect(info.logo, isNull, reason: '$value');
        }
      });
    });

    test('brak nazwy serwera nie przerywa wykrywania', () async {
      serve(
        (r) => r.uri.path.endsWith('/api/info')
            ? FakeResponse.fixture('info.json')
            : FakeResponse.json({'success': false}, status: 500),
      );
      final info = await api.discover('firma.pl');
      expect(info.name, isNull);
      expect(info.baseUrl.toString(), 'https://firma.pl');
    });

    test('po przekierowaniu bierze adres docelowy', () async {
      serve(
        (r) => r.uri.path.endsWith('/api/info')
            ? FakeResponse(
                200,
                readFixture('info.json'),
                redirectedTo: Uri.parse('https://firma.pl/chat/api/info'),
              )
            : FakeResponse.json({'settings': <Object>[], 'success': true}),
      );
      final info = await api.discover('http://firma.pl/chat');
      expect(info.baseUrl, base);
    });

    final notServer = {
      '404 tekstowe': FakeResponse(
        404,
        '404 Not Found',
        contentType: 'text/plain',
      ),
      'strona HTML': FakeResponse(
        200,
        '<html>hello</html>',
        contentType: 'text/html',
      ),
      'JSON bez success': FakeResponse.json({'version': '1.0'}),
      'JSON bez wersji': FakeResponse.json({'success': true}),
    };
    for (final MapEntry(:key, :value) in notServer.entries) {
      test('$key to RcNotAServerException', () async {
        serve((_) => value);
        await expectLater(
          api.discover('firma.pl'),
          throwsA(isA<RcNotAServerException>()),
        );
      });
    }

    test('zły adres to RcNotAServerException bez żądania', () async {
      serve((_) => FakeResponse.json({}));
      await expectLater(
        api.discover('ftp://x.pl'),
        throwsA(isA<RcNotAServerException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('błąd sieci to RcNetworkException', () async {
      serve((r) => throw networkError(r));
      await expectLater(
        api.discover('firma.pl'),
        throwsA(isA<RcNetworkException>()),
      );
    });
  });

  group('publicSettings', () {
    test('pobiera wszystkie strony', () async {
      serve((r) {
        final offset = int.parse(r.uri.queryParameters['offset']!);
        final count = int.parse(r.uri.queryParameters['count']!);
        const total = 250;
        final page = [
          for (var i = offset; i < (offset + count).clamp(0, total); i++)
            {'_id': 'S$i', 'value': i},
        ];
        return FakeResponse.json({
          'settings': [
            ...page,
            if (offset == 0) {'_id': 'UI_Use_Real_Name', 'value': true},
          ],
          'count': page.length,
          'offset': offset,
          'total': total,
          'success': true,
        });
      });
      final settings = await api.publicSettings(base);
      expect(adapter.requests.map((r) => r.uri.queryParameters['offset']), [
        '0',
        '101',
        '201',
      ]);
      expect(adapter.requests.first.uri.path, '/chat/api/v1/settings.public');
      expect(settings.values['S0'], 0);
      expect(settings.values['S249'], 249);
      expect(settings.useRealName, isTrue);
    });

    test('kończy na pustej stronie, gdy brak total', () async {
      serve(
        (r) => FakeResponse.json({
          'settings': r.uri.queryParameters['offset'] == '0'
              ? [
                  for (var i = 0; i < 100; i++) {'_id': 'S$i', 'value': i},
                ]
              : <Object>[],
          'success': true,
        }),
      );
      final settings = await api.publicSettings(base);
      expect(settings.values, hasLength(100));
      expect(adapter.requests, hasLength(2));
    });
  });

  group('login', () {
    test('wysyła user i password, zwraca sesję', () async {
      serve((_) => FakeResponse.fixture('login_success.json'));
      final session = await api.login(
        base,
        user: 'r-rest-u2',
        password: 'tajne',
      );
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.toString(), 'https://firma.pl/chat/api/v1/login');
      expect(request.json, {'user': 'r-rest-u2', 'password': 'tajne'});
      expect(request.headers['X-Auth-Token'], isNull);
      expect(session.baseUrl, base);
      expect(session.userId, 'tvz9qvyjeZygcYaNn');
      expect(session.authToken, '<redacted>');
      expect(session.me.username, 'r-rest-u2');
      expect(session.me.email, 'r-rest-u2@example.com');
      expect(session.me.preferences['useEmojis'], isTrue);
    });

    test('kod 2FA idzie w ciele jako code, nie w nagłówkach', () async {
      serve((_) => FakeResponse.fixture('login_success.json'));
      await api.login(base, user: 'u', password: 'p', twoFactorCode: '123456');
      final request = adapter.requests.single;
      expect(request.json, {'user': 'u', 'password': 'p', 'code': '123456'});
      expect(
        request.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains(startsWith('x-2fa'))),
      );
    });

    test('totp-required', () async {
      serve(
        (_) => FakeResponse.fixture('login_totp_required.json', status: 401),
      );
      final error = await _error(api.login(base, user: 'u', password: 'p'));
      expect(
        error,
        isA<RcTwoFactorRequiredException>()
            .having((e) => e.method, 'method', TwoFactorMethod.totp)
            .having((e) => e.availableMethods, 'available', [
              TwoFactorMethod.totp,
            ])
            .having((e) => e.invalidCode, 'invalidCode', false)
            .having((e) => e.codeSent, 'codeSent', false),
      );
    });

    test('totp-invalid', () async {
      serve(
        (_) => FakeResponse.fixture('login_totp_invalid.json', status: 401),
      );
      final error = await _error(
        api.login(base, user: 'u', password: 'p', twoFactorCode: '000000'),
      );
      expect(
        error,
        isA<RcTwoFactorRequiredException>().having(
          (e) => e.invalidCode,
          'invalidCode',
          true,
        ),
      );
    });

    test('2FA e-mailem z wysłanym kodem', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'totp-required',
          'details': {
            'method': 'email',
            'codeGenerated': true,
            'availableMethods': ['email', 'totp', 'nieznana'],
          },
          'message': 'TOTP Required',
        }, status: 401),
      );
      final error = await _error(api.login(base, user: 'u', password: 'p'));
      expect(
        error,
        isA<RcTwoFactorRequiredException>()
            .having((e) => e.method, 'method', TwoFactorMethod.email)
            .having((e) => e.codeSent, 'codeSent', true)
            .having((e) => e.availableMethods, 'available', [
              TwoFactorMethod.email,
              TwoFactorMethod.totp,
            ]),
      );
    });

    test(
      'złe hasło to RcUnauthorizedException bez hasła w komunikacie',
      () async {
        serve(
          (_) => FakeResponse.fixture('login_unauthorized.json', status: 401),
        );
        final error = await _error(
          api.login(base, user: 'alice', password: 'Sekret-123'),
        );
        expect(error, isA<RcUnauthorizedException>());
        expect(error.toString(), isNot(contains('Sekret-123')));
      },
    );

    test('błąd sieci nie ujawnia hasła', () async {
      serve((r) => throw networkError(r));
      final error = await _error(
        api.login(base, user: 'alice', password: 'Sekret-123'),
      );
      expect(error, isA<RcNetworkException>());
      expect(error.toString(), isNot(contains('Sekret-123')));
    });

    test('odpowiedź bez data to RcApiException', () async {
      serve((_) => FakeResponse.json({'status': 'success'}));
      await expectLater(
        api.login(base, user: 'u', password: 'p'),
        throwsA(isA<RcApiException>()),
      );
    });
  });

  test('sendTwoFactorEmail', () async {
    serve((_) => FakeResponse.json({'success': true}));
    await api.sendTwoFactorEmail(base, user: 'alice');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.endpoint, 'users.2fa.sendEmailCode');
    expect(request.json, {'emailOrUsername': 'alice'});
  });

  test('własny Dio jest używany bez zmian ustawień', () async {
    final dio = Dio(BaseOptions(validateStatus: (s) => s == 200));
    adapter = FakeAdapter(
      (_) => FakeResponse.fixture('login_unauthorized.json', status: 401),
    );
    dio.httpClientAdapter = adapter;
    await expectLater(
      DioServerApi(dio: dio).login(base, user: 'u', password: 'p'),
      throwsA(isA<RcUnauthorizedException>()),
    );
  });
}

Future<Object> _error(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (e) {
    return e;
  }
  fail('Oczekiwano błędu');
}
