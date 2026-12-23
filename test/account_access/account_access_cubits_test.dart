import 'dart:async';

import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/account_access/password_reset_cubit.dart';
import 'package:flutchat/src/account_access/registration_cubit.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/profile_fakes.dart';

final _base = Uri.parse('https://chat.firma.pl');

class _ServerApi extends Mock implements RcServerApi {
  ServerSettings settings = const ServerSettings({});
  RcException? settingsError;
  final registrations = <RegistrationRequest>[];
  FutureOr<RegisteredUser> Function(RegistrationRequest request)? onRegister;
  final logins = <String>[];
  RcException? loginError;
  final resets = <String>[];
  RcException? resetError;
  final validations = <String>[];
  FutureOr<bool> Function(String token)? onValidate;

  @override
  Future<ServerSettings> publicSettings(Uri baseUrl) async {
    if (settingsError case final error?) throw error;
    return settings;
  }

  @override
  Future<RegisteredUser> register(
    Uri baseUrl,
    RegistrationRequest request,
  ) async {
    registrations.add(request);
    return onRegister?.call(request) ??
        RegisteredUser(id: 'n1', username: request.username);
  }

  @override
  Future<Session> login(
    Uri baseUrl, {
    required String user,
    required String password,
    String? twoFactorCode,
  }) async {
    logins.add(user);
    if (loginError case final error?) throw error;
    return Session(
      baseUrl: baseUrl,
      userId: 'n1',
      authToken: 'token',
      me: Me(id: 'n1', username: user),
    );
  }

  @override
  Future<void> forgotPassword(Uri baseUrl, String email) async {
    resets.add(email);
    if (resetError case final error?) throw error;
  }

  @override
  Future<bool> validateInviteToken(Uri baseUrl, String token) async {
    validations.add('$baseUrl $token');
    return onValidate?.call(token) ?? true;
  }
}

ServerSettings _settings([Map<String, Object?> extra = const {}]) =>
    ServerSettings({
      'Accounts_RegistrationForm': 'Public',
      'Accounts_RequireNameForSignUp': true,
      'Accounts_RequirePasswordConfirmation': true,
      'Accounts_Password_Policy_Enabled': true,
      'Accounts_Password_Policy_MinLength': 8,
      'Accounts_Password_Policy_MinLength_Enabled': true,
      'Accounts_Password_Policy_AtLeastOneNumber': true,
      ...extra,
    });

void main() {
  late _ServerApi api;
  setUp(() => api = _ServerApi());

  group('RegistrationCubit', () {
    final sessions = <Session>[];
    setUp(sessions.clear);

    RegistrationCubit cubit({ServerSettings? settings, String? secret}) {
      final cubit = RegistrationCubit(
        api: api,
        baseUrl: _base,
        settings: settings,
        secret: secret,
        onSession: (session) async => sessions.add(session),
      );
      addTearDown(cubit.close);
      return cubit;
    }

    void fill(RegistrationCubit cubit) => cubit
      ..setName('Nowa Osoba')
      ..setUsername('nowa.osoba')
      ..setEmail(' nowa@firma.pl ')
      ..setPassword('haslo1234')
      ..setConfirmPassword('haslo1234');

    test('publiczna: walidacja pól, wysłanie, logowanie', () async {
      final c = cubit(settings: _settings());
      expect(c.state.available, isTrue);
      expect(
        c.state.invalidFields,
        containsAll(RegistrationField.values.take(4)),
      );
      c
        ..setUsername('zła nazwa')
        ..setPassword('krotkie')
        ..setConfirmPassword('inne');
      expect(c.state.invalidFields, {
        RegistrationField.name,
        RegistrationField.username,
        RegistrationField.email,
        RegistrationField.password,
        RegistrationField.confirmPassword,
      });
      expect(c.state.unmetPasswordRules, hasLength(2));
      await c.submit();
      expect(api.registrations, isEmpty);

      fill(c);
      expect(c.state.canSubmit, isTrue);
      await c.submit();
      final request = api.registrations.single;
      expect(request.email, 'nowa@firma.pl');
      expect(request.secret, isNull);
      expect(request.reason, isNull);
      expect(api.logins, ['nowa.osoba']);
      expect(sessions.single.userId, 'n1');
      expect(c.state.outcome, RegistrationOutcome.signedIn);
      expect(c.state.password, isEmpty);
      expect(c.state.toString(), isNot(contains('haslo')));
    });

    test('ustawienia z serwera; wyłączona i sekretny adres', () async {
      api.settings = _settings({'Accounts_RegistrationForm': 'Disabled'});
      final disabled = cubit();
      await pumpEventQueue();
      expect(disabled.state.status, RegistrationStatus.ready);
      expect(disabled.state.available, isFalse);

      final secretless = cubit(
        settings: _settings({'Accounts_RegistrationForm': 'Secret URL'}),
      );
      expect(secretless.state.available, isFalse);

      final secret = cubit(
        settings: _settings({'Accounts_RegistrationForm': 'Secret URL'}),
        secret: 'tajne',
      );
      expect(secret.state.available, isTrue);
      fill(secret);
      await secret.submit();
      expect(api.registrations.single.secret, 'tajne');
      expect(secret.state.toString(), isNot(contains('tajne')));
    });

    test('błąd ustawień i ponowienie', () async {
      api.settingsError = const RcNetworkException('x');
      final c = cubit();
      await pumpEventQueue();
      expect(c.state.status, RegistrationStatus.failed);
      expect(c.state.failure, const Failure(FailureKind.network));
      api
        ..settingsError = null
        ..settings = _settings();
      await c.retry();
      expect(c.state.status, RegistrationStatus.ready);
      expect(c.state.failure, isNull);
    });

    test('zatwierdzanie przez administratora: powód, bez logowania', () async {
      api.onRegister = (r) =>
          RegisteredUser(id: 'n1', username: r.username, active: false);
      final c = cubit(
        settings: _settings({'Accounts_ManuallyApproveNewUsers': true}),
      );
      fill(c);
      expect(c.state.invalidFields, {RegistrationField.reason});
      c.setReason('  Nowy pracownik  ');
      await c.submit();
      expect(api.registrations.single.toJson()['reason'], 'Nowy pracownik');
      expect(api.logins, isEmpty);
      expect(c.state.outcome, RegistrationOutcome.awaitingApproval);
    });

    test('potwierdzenie adresu i nieudane logowanie', () async {
      final verify = cubit(
        settings: _settings({'Accounts_EmailVerification': true}),
      );
      fill(verify);
      await verify.submit();
      expect(verify.state.outcome, RegistrationOutcome.verifyEmail);
      expect(api.logins, isEmpty);

      api.loginError = const RcTwoFactorRequiredException(
        'x',
        method: TwoFactorMethod.email,
      );
      final manual = cubit(settings: _settings());
      fill(manual);
      await manual.submit();
      expect(manual.state.outcome, RegistrationOutcome.signInManually);
      expect(sessions, isEmpty);
    });

    test('pola dodatkowe: domyślne, walidacja, wysłane', () async {
      final c = cubit(
        settings: _settings({
          'Accounts_CustomFields':
              '{"dzial":{"type":"select","options":["IT","HR"],"required":true},'
              '"telefon":{"type":"text","minLength":3}}',
        }),
      );
      expect(c.state.customFields, {'dzial': 'IT', 'telefon': ''});
      fill(c);
      c.setCustomField('telefon', '12');
      expect(c.state.customFieldErrors, {'telefon': CustomFieldError.tooShort});
      expect(c.state.canSubmit, isFalse);
      c.setCustomField('telefon', '123');
      await c.submit();
      expect(api.registrations.single.customFields, {
        'dzial': 'IT',
        'telefon': '123',
      });
    });

    test('odmowy serwera bez kodu i z kodem; edycja pola gasi błąd', () async {
      final errors = <RcException>[
        const RcApiException(
          'POST /api/v1/users.register: ${RegistrationMessages.usernameTaken}',
        ),
        const RcApiException(
          'POST /api/v1/users.register: ${RegistrationMessages.emailTaken}',
        ),
        const RcApiException(
          'x',
          code: AccountAccessErrorCodes.registrationSecret,
        ),
        const RcApiException('x', code: 'error-cos-innego'),
      ];
      api.onRegister = (_) => throw errors.removeAt(0);
      final c = cubit(settings: _settings());
      fill(c);
      await c.submit();
      expect(c.state.error, RegistrationError.usernameTaken);
      c.setEmail('inny@firma.pl');
      expect(c.state.error, RegistrationError.usernameTaken);
      c.setUsername('inna.osoba');
      expect(c.state.error, isNull);
      await c.submit();
      expect(c.state.error, RegistrationError.emailTaken);
      await c.submit();
      expect(c.state.error, RegistrationError.secretInvalid);
      await c.submit();
      expect(c.state.error, isNull);
      expect(
        c.state.failure,
        const Failure(FailureKind.server, code: 'error-cos-innego'),
      );
      expect(c.state.submitting, isFalse);
      expect(c.state.outcome, isNull);
    });

    // Odpowiedzi Rocket.Chat 9.1.2 sprawdzone na żywym serwerze (tak je mapuje klient REST).
    for (final (error, expected) in [
      // Pole własne: `API.v1.failure` z `errorType: Meteor.Error`, kod w `error`.
      (
        const RcApiException(
          'POST /api/v1/users.register: HTTP 400 [Meteor.Error]: '
          'error-user-registration-custom-field',
          code: 'Meteor.Error',
          statusCode: 400,
        ),
        RegistrationError.customField,
      ),
      // Domena z listy zablokowanych (także domyślnej listy adresów jednorazowych).
      (
        const RcApiException(
          'POST /api/v1/users.register: HTTP 400 '
          '[error-email-domain-blacklisted]: Email domain is blacklisted',
          code: 'error-email-domain-blacklisted',
          statusCode: 400,
        ),
        RegistrationError.emailDomain,
      ),
    ]) {
      test('odmowa serwera ${error.code} rozpoznana', () async {
        api.onRegister = (_) => throw error;
        final c = cubit(settings: _settings());
        fill(c);
        await c.submit();
        expect(c.state.error, expected);
      });
    }
  });

  group('PasswordResetCubit', () {
    test('zawsze „wysłano”, adres przycięty', () async {
      final c = PasswordResetCubit(api: api, baseUrl: _base);
      addTearDown(c.close);
      c.setEmail('zly');
      expect(c.state.canSend, isFalse);
      await c.send();
      expect(api.resets, isEmpty);
      c.setEmail(' ktos@firma.pl ');
      await c.send();
      expect(api.resets, ['ktos@firma.pl']);
      expect(c.state.status, PasswordResetStatus.sent);
      c.setEmail('x@y.z');
      expect(c.state.email, ' ktos@firma.pl ');
      c.again();
      expect(c.state.status, PasswordResetStatus.editing);
    });

    test('wyłączony w ustawieniach albo przez serwer; błąd sieci', () async {
      final off = PasswordResetCubit(
        api: api,
        baseUrl: _base,
        settings: const ServerSettings({'Accounts_PasswordReset': false}),
      );
      addTearDown(off.close);
      expect(off.state.status, PasswordResetStatus.unavailable);

      api.resetError = const RcApiException(
        'POST /api/v1/users.forgotPassword: ${RegistrationMessages.resetDisabled}',
      );
      final c = PasswordResetCubit(api: api, baseUrl: _base, email: 'a@b.c');
      addTearDown(c.close);
      await c.send();
      expect(c.state.status, PasswordResetStatus.unavailable);

      api.resetError = const RcNetworkException('x');
      final net = PasswordResetCubit(api: api, baseUrl: _base, email: 'a@b.c');
      addTearDown(net.close);
      await net.send();
      expect(net.state.status, PasswordResetStatus.failed);
      expect(net.state.failure, const Failure(FailureKind.network));
      expect(net.state.canSend, isTrue);
    });
  });

  group('zaproszenia', () {
    test('tworzenie: ustawienia, link, zmiana unieważnia', () async {
      final rest = FakeProfileRest()
        ..onCreateInvite = (rid, days, maxUses) => Invite(
          id: 'tok',
          rid: rid,
          url: 'https://chat.firma.pl/invite/tok',
          days: days,
          maxUses: maxUses,
        );
      final c = InviteCreateCubit(rest: rest, rid: 'r1');
      addTearDown(c.close);
      c
        ..setDays(7)
        ..setDays(3)
        ..setMaxUses(10);
      expect((c.state.days, c.state.maxUses), (7, 10));
      await c.create();
      expect(rest.inviteCalls, ['create:r1:7:10']);
      expect(c.state.invite?.url, 'https://chat.firma.pl/invite/tok');
      c.setDays(0);
      expect(c.state.invite, isNull);
    });

    test('obcy serwer czeka na potwierdzenie; zły token', () async {
      api.onValidate = (token) => token == 'dobry';
      final foreign = InviteAcceptCubit(
        api: api,
        link: parseInviteLink('https://obcy.pl/invite/zly')!,
      );
      addTearDown(foreign.close);
      await pumpEventQueue();
      expect(foreign.state.status, InviteAcceptStatus.confirmServer);
      expect(api.validations, isEmpty);
      await foreign.validate();
      expect(api.validations, ['https://obcy.pl zly']);
      expect(foreign.state.status, InviteAcceptStatus.invalid);
    });

    test('znany serwer: sprawdzenie od razu, dołączenie, ban', () async {
      final link = parseInviteLink(
        'https://go.rocket.chat/invite?host=chat.firma.pl&path=invite%2Fdobry&secure=no',
        knownServers: [_base],
      )!;
      final c = InviteAcceptCubit(api: api, link: link);
      addTearDown(c.close);
      await pumpEventQueue();
      expect(api.validations, ['$_base dobry']);
      expect(c.state.status, InviteAcceptStatus.valid);

      final rest = FakeProfileRest()
        ..onUseInvite = (token) =>
            const InviteRoom(rid: 'r1', type: RoomType.channel, name: 'ogolny');
      await c.join(rest);
      expect(c.state.status, InviteAcceptStatus.joined);
      expect(c.state.room?.rid, 'r1');

      final banned = InviteAcceptCubit(api: api, link: link);
      addTearDown(banned.close);
      await pumpEventQueue();
      rest.onUseInvite = (_) => throw const RcApiException(
        'x',
        code: AccountAccessErrorCodes.userBanned,
      );
      await banned.join(rest);
      expect(banned.state.status, InviteAcceptStatus.banned);
    });
  });
}
