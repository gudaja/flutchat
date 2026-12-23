import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';

void main() {
  late MockServerApi api;
  late List<Session> opened;
  late bool openResult;

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    api = MockServerApi();
    opened = [];
    openResult = true;
  });

  LoginCubit build({String user = ''}) => LoginCubit(
    api,
    baseUrl: testServerUrl,
    initialUser: user,
    onSession: (session) async {
      opened.add(session);
      return openResult;
    },
  );

  void stubLogin(Future<Session> Function(String? code) answer) =>
      when(
        () => api.login(
          any(),
          user: any(named: 'user'),
          password: any(named: 'password'),
          twoFactorCode: any(named: 'twoFactorCode'),
        ),
      ).thenAnswer(
        (invocation) =>
            answer(invocation.namedArguments[#twoFactorCode] as String?),
      );

  const totpRequired = RcTwoFactorRequiredException(
    'totp',
    method: TwoFactorMethod.totp,
  );
  const twoFactorState = LoginState(
    step: LoginStep.twoFactor,
    user: 'anna',
    method: TwoFactorMethod.totp,
  );

  test('wypełnia login (np. po wygaśnięciu sesji)', () {
    expect(build(user: 'anna').state.user, 'anna');
  });

  blocTest<LoginCubit, LoginState>(
    'puste pola: błąd bez pytania serwera',
    build: build,
    act: (cubit) => cubit.submit(user: ' ', password: ''),
    expect: () => [
      const LoginState(failure: Failure(FailureKind.emptyCredentials)),
    ],
    verify: (_) => verifyNever(
      () => api.login(
        any(),
        user: any(named: 'user'),
        password: any(named: 'password'),
      ),
    ),
  );

  blocTest<LoginCubit, LoginState>(
    'poprawne hasło: sesja przekazana dalej',
    setUp: () => stubLogin((_) async => testSession()),
    build: build,
    act: (cubit) => cubit.submit(user: ' anna ', password: 'haslo'),
    expect: () => [
      const LoginState(user: 'anna', busy: true),
      const LoginState(user: 'anna', step: LoginStep.done),
    ],
    verify: (_) {
      expect(opened, [testSession()]);
      verify(() => api.login(testServerUrl, user: 'anna', password: 'haslo'))
          .called(1);
    },
  );

  blocTest<LoginCubit, LoginState>(
    'konto nie dało się otworzyć: błąd i powrót do formularza',
    setUp: () {
      stubLogin((_) async => testSession());
      openResult = false;
    },
    build: build,
    act: (cubit) => cubit.submit(user: 'anna', password: 'haslo'),
    skip: 1,
    expect: () => [
      const LoginState(user: 'anna', failure: Failure(FailureKind.sessionOpen)),
    ],
  );

  final errors = <(RcException, Failure)>[
    (const RcNetworkException('x'), const Failure(FailureKind.network)),
    (const RcNotAServerException('x'), const Failure(FailureKind.notAServer)),
    (
      const RcUnauthorizedException('x'),
      const Failure(FailureKind.badCredentials),
    ),
    (
      const RcRateLimitedException('x', retryAfter: Duration(seconds: 30)),
      const Failure(FailureKind.rateLimited, retryAfter: Duration(seconds: 30)),
    ),
    (const RcRateLimitedException('x'), const Failure(FailureKind.rateLimited)),
    (
      const RcForbiddenException('x', code: 'error-not-allowed'),
      const Failure(FailureKind.forbidden, code: 'error-not-allowed'),
    ),
    (
      const RcApiException('x', code: 'error-user-not-found', statusCode: 400),
      const Failure(FailureKind.server, code: 'error-user-not-found'),
    ),
    (const RcApiException('x'), const Failure(FailureKind.server)),
    // Konto czeka na zatwierdzenie albo potwierdzenie e-mail: serwer daje 401 z kodem,
    // a to nie jest złe hasło (odpowiedzi Rocket.Chat 9.1).
    (
      const RcUnauthorizedException(
        'POST /api/v1/login: HTTP 401 [error-user-is-not-activated]: '
        'User is not activated',
      ),
      const Failure(
        FailureKind.badCredentials,
        code: LoginErrorCodes.notActivated,
      ),
    ),
    (
      const RcUnauthorizedException(
        'POST /api/v1/login: HTTP 401 [error-invalid-email]: '
        'error-invalid-email',
      ),
      const Failure(
        FailureKind.badCredentials,
        code: LoginErrorCodes.emailNotVerified,
      ),
    ),
  ];
  for (final (error, failure) in errors) {
    blocTest<LoginCubit, LoginState>(
      '${error.runtimeType} jako ${failure.kind.name}',
      setUp: () => stubLogin((_) => Future.error(error)),
      build: build,
      act: (cubit) => cubit.submit(user: 'anna', password: 'haslo'),
      skip: 1,
      expect: () => [LoginState(user: 'anna', failure: failure)],
      verify: (_) => expect(opened, isEmpty),
    );
  }

  blocTest<LoginCubit, LoginState>(
    '2FA: prośba o kod, potem logowanie z kodem i tym samym hasłem',
    setUp: () => stubLogin(
      (code) async => code == null ? throw totpRequired : testSession(),
    ),
    build: build,
    act: (cubit) async {
      await cubit.submit(user: 'anna', password: 'haslo');
      await cubit.submitCode(' 123456 ');
    },
    expect: () => [
      const LoginState(user: 'anna', busy: true),
      twoFactorState,
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        busy: true,
      ),
      const LoginState(
        step: LoginStep.done,
        user: 'anna',
        method: TwoFactorMethod.totp,
      ),
    ],
    verify: (_) {
      verify(
        () => api.login(
          testServerUrl,
          user: 'anna',
          password: 'haslo',
          twoFactorCode: '123456',
        ),
      ).called(1);
      expect(opened, [testSession()]);
    },
  );

  blocTest<LoginCubit, LoginState>(
    '2FA: błędny kod, potem ponowienie z dobrym',
    setUp: () => stubLogin(
      (code) async => switch (code) {
        null => throw totpRequired,
        '000000' => throw const RcTwoFactorRequiredException(
          'zły kod',
          method: TwoFactorMethod.totp,
          invalidCode: true,
        ),
        _ => testSession(),
      },
    ),
    build: build,
    seed: () => twoFactorState,
    act: (cubit) async {
      await cubit.submit(user: 'anna', password: 'haslo');
      await cubit.submitCode('000000');
      await cubit.submitCode('123456');
    },
    skip: 2,
    expect: () => [
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        busy: true,
      ),
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        failure: Failure(FailureKind.invalidCode),
      ),
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        busy: true,
      ),
      const LoginState(
        step: LoginStep.done,
        user: 'anna',
        method: TwoFactorMethod.totp,
      ),
    ],
    verify: (_) => expect(opened, hasLength(1)),
  );

  blocTest<LoginCubit, LoginState>(
    '2FA: pusty kod nie idzie do serwera',
    build: build,
    seed: () => twoFactorState,
    act: (cubit) => cubit.submitCode('  '),
    expect: () => [
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        failure: Failure(FailureKind.emptyCode),
      ),
    ],
  );

  blocTest<LoginCubit, LoginState>(
    '2FA: brak sieci przy kodzie zostawia ekran kodu',
    setUp: () => stubLogin(
      (code) async => code == null
          ? throw totpRequired
          : throw const RcNetworkException('x'),
    ),
    build: build,
    act: (cubit) async {
      await cubit.submit(user: 'anna', password: 'haslo');
      await cubit.submitCode('123456');
    },
    skip: 3,
    expect: () => [
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.totp,
        failure: Failure(FailureKind.network),
      ),
    ],
  );

  blocTest<LoginCubit, LoginState>(
    '2FA: hasło odrzucone przy kodzie wraca do formularza hasła',
    setUp: () => stubLogin(
      (code) async => code == null
          ? throw totpRequired
          : throw const RcUnauthorizedException('x'),
    ),
    build: build,
    act: (cubit) async {
      await cubit.submit(user: 'anna', password: 'haslo');
      await cubit.submitCode('123456');
    },
    skip: 3,
    expect: () => [
      const LoginState(
        user: 'anna',
        failure: Failure(FailureKind.badCredentials),
      ),
    ],
  );

  blocTest<LoginCubit, LoginState>(
    '2FA e-mailem: kod wysłany, ponowne wysłanie',
    setUp: () {
      stubLogin(
        (_) async => throw const RcTwoFactorRequiredException(
          'email',
          method: TwoFactorMethod.email,
          availableMethods: [TwoFactorMethod.email],
          codeSent: true,
        ),
      );
      when(() => api.sendTwoFactorEmail(any(), user: any(named: 'user')))
          .thenAnswer((_) async {});
    },
    build: build,
    act: (cubit) async {
      await cubit.submit(user: 'anna', password: 'haslo');
      await cubit.resendCode();
    },
    skip: 1,
    expect: () => [
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.email,
        codeSent: true,
      ),
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.email,
        codeSent: true,
        busy: true,
      ),
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.email,
        codeSent: true,
      ),
    ],
    verify: (_) =>
        verify(() => api.sendTwoFactorEmail(testServerUrl, user: 'anna'))
            .called(1),
  );

  blocTest<LoginCubit, LoginState>(
    '2FA e-mailem: limit przy ponownym wysłaniu',
    setUp: () =>
        when(() => api.sendTwoFactorEmail(any(), user: any(named: 'user')))
            .thenThrow(const RcRateLimitedException('x')),
    build: build,
    seed: () => const LoginState(
      step: LoginStep.twoFactor,
      user: 'anna',
      method: TwoFactorMethod.email,
    ),
    act: (cubit) => cubit.resendCode(),
    skip: 1,
    expect: () => [
      const LoginState(
        step: LoginStep.twoFactor,
        user: 'anna',
        method: TwoFactorMethod.email,
        failure: Failure(FailureKind.rateLimited),
      ),
    ],
  );

  blocTest<LoginCubit, LoginState>(
    'kodu TOTP nie da się „wysłać ponownie”',
    build: build,
    seed: () => twoFactorState,
    act: (cubit) => cubit.resendCode(),
    expect: () => <LoginState>[],
  );

  blocTest<LoginCubit, LoginState>(
    'powrót z 2FA do loginu i hasła',
    build: build,
    seed: () => twoFactorState,
    act: (cubit) => cubit.backToCredentials(),
    expect: () => [const LoginState(user: 'anna')],
  );

  test('stan nie zawiera hasła', () async {
    stubLogin((_) => Future.error(totpRequired));
    final cubit = build();
    final states = <LoginState>[];
    final subscription = cubit.stream.listen(states.add);

    await cubit.submit(user: 'anna', password: 'bardzo-tajne-haslo');
    await subscription.cancel();

    expect(states.map((s) => '$s'), everyElement(isNot(contains('tajne'))));
    await cubit.close();
  });
}
