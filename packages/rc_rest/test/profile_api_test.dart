import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/fake_adapter.dart';
import 'support/fake_clock.dart';

const _me = 'tvz9qvyjeZygcYaNn';

final _session = Session(
  baseUrl: Uri.parse('https://firma.pl/chat'),
  userId: _me,
  authToken: 'TOKEN-abc123',
  me: const Me(id: _me, username: 'alice'),
);

final _ok = FakeResponse.json({'success': true});

final _meJson = {
  '_id': _me,
  'username': 'alice',
  'name': 'Alicja',
  'emails': [
    {'address': 'a@firma.pl', 'verified': true},
  ],
  'services': {
    'password': {'exists': true},
  },
  'success': true,
};

FakeResponse _twoFactorRequired(String method) => FakeResponse.json({
  'success': false,
  'error': 'TOTP Required [totp-required]',
  'errorType': 'totp-required',
  'details': {
    'method': method,
    'codeGenerated': false,
    'availableMethods': method == 'password' ? <String>[] : [method],
  },
}, status: 400);

/// Profil, 2FA, katalog i zaproszenia (blok f5-profil w [DioRestApi] i [DioServerApi]).
void main() {
  late FakeAdapter adapter;
  late DioRestApi api;

  void serve(Handler handler) {
    adapter = FakeAdapter(handler);
    api = DioRestApi(
      _session,
      dio: fakeDio(adapter),
      rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
    );
  }

  RecordedRequest only(String endpoint) =>
      adapter.requests.singleWhere((r) => r.endpoint == endpoint);

  group('profil', () {
    test('profile czyta me', () async {
      serve((_) => FakeResponse.json(_meJson));
      final profile = await api.profile();
      expect(profile.username, 'alice');
      expect(profile.email, 'a@firma.pl');
      expect(profile.hasPassword, isTrue);
      expect(only('me').method, 'GET');
    });

    test('zmiana bez kodu, potem profil z me', () async {
      serve((r) => r.endpoint == 'me' ? FakeResponse.json(_meJson) : _ok);
      final profile = await api.updateProfile(
        const ProfileChange(bio: 'Opis', nickname: ''),
      );
      expect(profile.name, 'Alicja');
      final request = only('users.updateOwnBasicInfo');
      expect(request.json, {
        'data': {'bio': 'Opis', 'nickname': ''},
      });
      expect(request.headers.containsKey('x-2fa-code'), isFalse);
    });

    test('serwer żąda hasła: RcTwoFactorRequiredException z metodą', () async {
      serve((_) => _twoFactorRequired('password'));
      await expectLater(
        api.updateProfile(const ProfileChange(email: 'n@firma.pl')),
        throwsA(
          isA<RcTwoFactorRequiredException>()
              .having((e) => e.method, 'method', TwoFactorMethod.password)
              .having((e) => e.availableMethods, 'available', isEmpty),
        ),
      );
    });

    test('hasło, TOTP i kod e-mail w currentPassword, bez nagłówków', () async {
      serve((r) => r.endpoint == 'me' ? FakeResponse.json(_meJson) : _ok);
      await api.updateProfile(
        const ProfileChange(newPassword: 'Nowe-Haslo-123'),
        twoFactor: TwoFactorCode.password('stare'),
      );
      await api.updateProfile(
        const ProfileChange(email: 'n@firma.pl'),
        twoFactor: const TwoFactorCode.totp('123456'),
      );
      await api.updateProfile(
        const ProfileChange(email: 'm@firma.pl'),
        twoFactor: const TwoFactorCode.email('654321'),
      );
      final updates = adapter.requests
          .where((r) => r.endpoint == 'users.updateOwnBasicInfo')
          .toList();
      expect(updates[0].json['data'], {
        'newPassword': 'Nowe-Haslo-123',
        'currentPassword': sha256Hex('stare'),
      });
      expect(updates[0].headers.containsKey('x-2fa-code'), isFalse);
      expect(updates[1].json['data'], {
        'email': 'n@firma.pl',
        'currentPassword': '123456',
      });
      // Serwer sprawdza currentPassword pierwszą włączoną metodą użytkownika (tą, o którą
      // prosił), więc kod e-mail też działa z ciała, a nagłówków x-2fa-* CORS serwera nie
      // przepuszcza (web z innej domeny).
      expect(updates[2].json['data'], {
        'email': 'm@firma.pl',
        'currentPassword': '654321',
      });
      for (final update in updates) {
        expect(update.headers.containsKey('x-2fa-code'), isFalse);
        expect(update.headers.containsKey('x-2fa-method'), isFalse);
      }
    });

    test('dostępność nazwy i nazwa zablokowana', () async {
      serve((r) {
        if (r.uri.queryParameters['username'] == 'all') {
          return FakeResponse.json({
            'success': false,
            'error':
                "all is blocked and can't be used! [error-blocked-username]",
            'errorType': 'error-blocked-username',
          }, status: 400);
        }
        return FakeResponse.json({'result': false, 'success': true});
      });
      expect(await api.usernameAvailable('zajęta nazwa'), isFalse);
      expect(
        adapter.requests.single.uri.queryParameters['username'],
        'zajęta nazwa',
      );
      await expectLater(
        api.usernameAvailable('all'),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            ProfileErrorCodes.blockedUsername,
          ),
        ),
      );
    });
  });

  group('pola własne', () {
    test('me podaje pola własne jako tekst', () async {
      serve(
        (_) => FakeResponse.json({
          ..._meJson,
          'customFields': {'dzial': 'IT', 'pietro': 2, 'zle': <String>[]},
        }),
      );
      final profile = await api.profile();
      expect(profile.customFields, {'dzial': 'IT', 'pietro': '2'});
    });

    test('zmiana pól własnych idzie poza data, w komplecie', () async {
      serve((r) => r.endpoint == 'me' ? FakeResponse.json(_meJson) : _ok);
      await api.updateProfile(
        const ProfileChange(customFields: {'dzial': 'IT', 'pietro': '2'}),
      );
      expect(only('users.updateOwnBasicInfo').json, {
        'data': <String, Object?>{},
        'customFields': {'dzial': 'IT', 'pietro': '2'},
      });
    });
  });

  group('własne konto', () {
    test('link potwierdzający, wylogowanie innych sesji', () async {
      serve((_) => _ok);
      await api.sendVerificationEmail('a@firma.pl');
      await api.logoutOtherClients();
      expect(only('users.sendConfirmationEmail').json, {'email': 'a@firma.pl'});
      expect(only('users.logoutOtherClients').method, 'POST');
    });

    test('usunięcie konta: SHA-256 hasła, zgoda tylko na żądanie', () async {
      serve((_) => _ok);
      await api.deleteOwnAccount('tajne');
      await api.deleteOwnAccount('tajne', confirmRelinquish: true);
      final [first, second] = adapter.requests;
      expect(first.json, {'password': sha256Hex('tajne')});
      expect(second.json, {
        'password': sha256Hex('tajne'),
        'confirmRelinquish': true,
      });
      expect(utf8.decode(first.bytes), isNot(contains('tajne')));
    });

    test('jedyny właściciel: RcLastOwnerException z nazwami pokoi', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': '[user-last-owner]',
          'errorType': 'user-last-owner',
          'details': {
            'shouldChangeOwner': ['zespol'],
            'shouldBeRemoved': ['pusty', 7],
          },
        }, status: 400),
      );
      await expectLater(
        api.deleteOwnAccount('tajne'),
        throwsA(
          isA<RcLastOwnerException>()
              .having((e) => e.changeOwner, 'changeOwner', ['zespol'])
              .having((e) => e.removed, 'removed', ['pusty']),
        ),
      );
    });

    test('złe hasło: kod serwera', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'Invalid password [error-invalid-password]',
          'errorType': 'error-invalid-password',
        }, status: 400),
      );
      await expectLater(
        api.deleteOwnAccount('zle'),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            'error-invalid-password',
          ),
        ),
      );
    });

    test('propozycje awatara: obraz z data:, bez złych wpisów', () async {
      serve(
        (_) => FakeResponse.json({
          'success': true,
          'suggestions': {
            'google': {
              'service': 'google',
              'url': 'https://lh3.example.com/a.png',
              'blob': 'data:image/png;base64,AQID',
              'contentType': 'image/png',
            },
            'zly': {
              'service': 'zly',
              'url': 'javascript:alert(1)',
              'blob': 'data:image/png;base64,AQID',
            },
            'bez': {'service': 'bez', 'url': 'https://x.pl/a.png', 'blob': ''},
          },
        }),
      );
      final [suggestion] = await api.avatarSuggestions();
      expect(suggestion.service, 'google');
      expect(suggestion.url, Uri.parse('https://lh3.example.com/a.png'));
      expect(suggestion.image, [1, 2, 3]);
    });
  });

  group('awatar', () {
    test('z pliku: multipart z polem image i postępem', () async {
      serve((_) => _ok);
      final progress = <int>[];
      await api.setAvatarFromFile(
        fileName: 'ja.png',
        length: 3,
        read: () => Stream.value([1, 2, 3]),
        onProgress: (sent, _) => progress.add(sent),
      );
      final request = only('users.setAvatar');
      final text = latin1.decode(request.bytes);
      expect(text, contains('name="image"; filename="ja.png"'));
      expect(text, contains('content-type: image/png'));
      expect(request.headers['X-Auth-Token'], 'TOKEN-abc123');
      expect(progress, isNotEmpty);
    });

    test('z adresu i przywrócenie domyślnego', () async {
      serve((_) => _ok);
      await api.setAvatarFromUrl(Uri.parse('https://example.com/a.png'));
      await api.resetAvatar();
      expect(only('users.setAvatar').json, {
        'avatarUrl': 'https://example.com/a.png',
      });
      expect(only('users.resetAvatar').json, {'userId': _me});
    });

    test('zły adres: kod błędu serwera', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'Invalid avatar URL: x [error-avatar-invalid-url]',
          'errorType': 'error-avatar-invalid-url',
        }, status: 400),
      );
      await expectLater(
        api.setAvatarFromUrl(Uri.parse('http://127.0.0.1/x.png')),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            ProfileErrorCodes.invalidAvatarUrl,
          ),
        ),
      );
    });

    test('przerwanie wysyłania', () async {
      serve((_) => _ok);
      final cancel = RcCancelToken()..cancel();
      await expectLater(
        api.setAvatarFromFile(
          fileName: 'ja.png',
          length: 1,
          read: () => Stream.value([1]),
          cancel: cancel,
        ),
        throwsA(isA<RcCancelledException>()),
      );
    });
  });

  group('2FA', () {
    test('włączenie TOTP z kodem w nagłówkach i potwierdzenie', () async {
      serve(
        (r) => switch (r.endpoint) {
          'users.enableTotp' => FakeResponse.json({
            'secret': 'JBSWY3DPEHPK3PXP',
            'url': 'otpauth://totp/Rocket.Chat:alice?secret=JBSWY3DPEHPK3PXP',
            'success': true,
          }),
          _ => FakeResponse.json({
            'codes': ['a1', 'b2'],
            'success': true,
          }),
        },
      );
      final setup = await api.enableTotp(
        twoFactor: TwoFactorCode.password('haslo'),
      );
      expect(setup.secret, 'JBSWY3DPEHPK3PXP');
      expect(setup.url, startsWith('otpauth://'));
      final enable = only('users.enableTotp');
      expect(enable.headers['x-2fa-code'], sha256Hex('haslo'));
      expect(enable.headers['x-2fa-method'], 'password');

      expect(await api.verifyTotp('123456'), ['a1', 'b2']);
      expect(only('users.validateTotp').json, {'code': '123456'});
    });

    test('zły kod: invalid-totp z errorType i z samego pola error', () async {
      serve(
        (r) => r.endpoint == 'users.validateTotp'
            ? FakeResponse.json({
                'success': false,
                'error': '[invalid-totp]',
                'errorType': 'invalid-totp',
              }, status: 400)
            : FakeResponse.json({
                'success': false,
                'error': 'invalid-totp',
              }, status: 400),
      );
      final invalid = throwsA(
        isA<RcApiException>().having(
          (e) => e.code,
          'code',
          ProfileErrorCodes.invalidTotp,
        ),
      );
      await expectLater(api.verifyTotp('000000'), invalid);
      await expectLater(api.regenerateBackupCodes('000000'), invalid);
    });

    test('wyłączenie, kody zapasowe, 2FA e-mail', () async {
      serve(
        (r) => switch (r.endpoint) {
          'users.disableTotp' => FakeResponse.json({
            'disabled': false,
            'success': true,
          }),
          'users.totpCodesRemaining' => FakeResponse.json({
            'remaining': 7,
            'success': true,
          }),
          _ => _ok,
        },
      );
      expect(await api.disableTotp('000000'), isFalse);
      expect(await api.backupCodesRemaining(), 7);
      await api.enableEmailTwoFactor();
      await api.disableEmailTwoFactor(
        twoFactor: const TwoFactorCode.totp('111111'),
      );
      expect(only('users.disableTotp').json, {'code': '000000'});
      expect(only('users.2fa.enableEmail').method, 'POST');
      expect(only('users.2fa.disableEmail').headers['x-2fa-code'], '111111');
    });

    test('wyłączenie e-mail bez kodu: wyzwanie TOTP', () async {
      serve((_) => _twoFactorRequired('totp'));
      await expectLater(
        api.disableEmailTwoFactor(),
        throwsA(
          isA<RcTwoFactorRequiredException>().having(
            (e) => e.method,
            'method',
            TwoFactorMethod.totp,
          ),
        ),
      );
    });
  });

  group('katalog', () {
    test('parametry: rodzaj, tekst, sortowanie, strona przycięta', () async {
      serve(
        (_) => FakeResponse.json({
          'result': [
            {'_id': 'u1', 'username': 'anna', 'name': 'Anna'},
          ],
          'count': 1,
          'offset': 0,
          'total': 41,
          'success': true,
        }),
      );
      final page = await api.directory(
        DirectoryType.users,
        text: '  an ',
        sort: const DirectorySort(
          DirectorySortField.username,
          ascending: false,
        ),
        offset: 25,
        count: 500,
      );
      expect(adapter.requests.single.uri.queryParameters, {
        'type': 'users',
        'text': 'an',
        'sort': '{"username":-1}',
        'count': '100',
        'offset': '25',
      });
      expect(page.total, 41);
      expect(page.entries.single, isA<DirectoryUser>());
    });

    test('kanały i zespoły to pokoje; pusty tekst bez parametru', () async {
      serve(
        (_) => FakeResponse.json({
          'result': [
            {'_id': 'r1', 't': 'c', 'name': 'kanal', 'usersCount': 2},
          ],
          'total': 1,
          'success': true,
        }),
      );
      final page = await api.directory(DirectoryType.teams);
      expect(adapter.requests.single.uri.queryParameters, {
        'type': 'teams',
        'sort': '{"name":1}',
        'count': '25',
        'offset': '0',
      });
      expect((page.entries.single as DirectoryRoom).usersCount, 2);
    });
  });

  group('zaproszenia', () {
    test('utworzenie i użycie', () async {
      serve(
        (r) => switch (r.endpoint) {
          'findOrCreateInvite' => FakeResponse.json({
            '_id': 'deGgFe',
            'rid': 'R1',
            'days': 7,
            'maxUses': 5,
            'uses': 0,
            'url': 'https://go.rocket.chat/invite?host=firma.pl&path=invite%2FdeGgFe',
            'createdAt': '2026-12-23T01:08:59.094Z',
            'success': true,
          }),
          _ => FakeResponse.json({
            'room': {'rid': 'R1', 't': 'c', 'name': 'kanal'},
            'success': true,
          }),
        },
      );
      final invite = await api.createInvite('R1', days: 7, maxUses: 5);
      expect(invite.id, 'deGgFe');
      expect(only('findOrCreateInvite').json, {
        'rid': 'R1',
        'days': 7,
        'maxUses': 5,
      });
      final room = await api.useInvite('deGgFe');
      expect(room.rid, 'R1');
      expect(only('useInviteToken').json, {'token': 'deGgFe'});
    });

    test('bez uprawnienia: RcForbiddenException', () async {
      serve(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'not_authorized',
          'errorType': 'error-not-authorized',
        }, status: 400),
      );
      await expectLater(
        api.createInvite('R1'),
        throwsA(isA<RcForbiddenException>()),
      );
    });
  });

  group('bez logowania (DioServerApi)', () {
    late DioServerApi server;
    final base = Uri.parse('https://firma.pl/chat');

    void serveServer(Handler handler) {
      adapter = FakeAdapter(handler);
      server = DioServerApi(
        dio: fakeDio(adapter),
        rateLimit: RateLimitPolicy(clock: FakeRetryClock()),
      );
    }

    test('zasady haseł', () async {
      serveServer(
        (_) => FakeResponse.json({
          'enabled': true,
          'policy': [
            [
              'get-password-policy-minLength',
              {'minLength': 8},
            ],
            ['get-password-policy-mustContainAtLeastOneNumber'],
          ],
          'success': true,
        }),
      );
      final policy = await server.passwordPolicy(base);
      expect(policy.rules, const [
        PasswordRule(PasswordRuleKind.minLength, 8),
        PasswordRule(PasswordRuleKind.number),
      ]);
      expect(adapter.requests.single.uri.path, '/chat/api/v1/pw.getPolicy');
    });

    test('rejestracja: pole pass, bez nagłówków logowania', () async {
      serveServer(
        (_) => FakeResponse.json({
          'user': {'_id': 'n1', 'username': 'nowy', 'active': true},
          'success': true,
        }),
      );
      final user = await server.register(
        base,
        const RegistrationRequest(
          username: 'nowy',
          name: 'Nowy',
          email: 'n@firma.pl',
          password: 'Haslo-1234567890',
          secret: 'deGgFe',
        ),
      );
      expect(user, const RegisteredUser(id: 'n1', username: 'nowy'));
      final request = adapter.requests.single;
      expect(request.json, {
        'username': 'nowy',
        'name': 'Nowy',
        'email': 'n@firma.pl',
        'pass': 'Haslo-1234567890',
        'secret': 'deGgFe',
      });
      expect(request.headers['X-Auth-Token'], isNull);
    });

    test('rejestracja: zajęta nazwa to tekst serwera w komunikacie', () async {
      serveServer(
        (_) => FakeResponse.json({
          'success': false,
          'error': 'Username is already in use',
        }, status: 400),
      );
      await expectLater(
        server.register(
          base,
          const RegistrationRequest(
            username: 'u',
            name: 'n',
            email: 'e@f.pl',
            password: 'p',
          ),
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.message,
            'message',
            contains(RegistrationMessages.usernameTaken),
          ),
        ),
      );
    });

    test('rejestracja: odmowa pola własnego z tekstem serwera (na żywo 9.1.2)', () async {
      serveServer(
        (_) => FakeResponse.json({
          'isClientSafe': true,
          'errorType': 'Meteor.Error',
          'error': 'error-user-registration-custom-field',
          'reason': 'Field dzial is required',
          'message':
              'Field dzial is required [error-user-registration-custom-field]',
          'details': {'method': 'registerUser'},
          'success': false,
        }, status: 400),
      );
      await expectLater(
        server.register(
          base,
          const RegistrationRequest(
            username: 'u',
            name: 'n',
            email: 'e@f.pl',
            password: 'p',
          ),
        ),
        throwsA(
          isA<RcApiException>()
              .having(
                (e) => e.serverReason,
                'serverReason',
                'Field dzial is required',
              )
              .having((e) => e.code, 'code', 'Meteor.Error')
              .having(
                (e) => e.message,
                'message',
                contains(AccountAccessErrorCodes.customField),
              ),
        ),
      );
    });

    test('reset hasła i token zaproszenia', () async {
      serveServer(
        (r) => r.endpoint == 'validateInviteToken'
            ? FakeResponse.json({
                'valid': r.json['token'] == 'dobry',
                'success': true,
              })
            : _ok,
      );
      await server.forgotPassword(base, ' a@firma.pl ');
      expect(adapter.requests.first.json, {'email': 'a@firma.pl'});
      expect(await server.validateInviteToken(base, 'dobry'), isTrue);
      expect(await server.validateInviteToken(base, 'zly'), isFalse);
    });
  });
}
