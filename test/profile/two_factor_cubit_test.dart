import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/profile/two_factor_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/profile_fakes.dart';

void main() {
  late FakeProfileRest rest;
  late StreamController<RealtimeEvent> events;

  setUp(() {
    rest = FakeProfileRest();
    events = StreamController<RealtimeEvent>.broadcast(sync: true);
  });

  Future<TwoFactorCubit> ready() async {
    final cubit = TwoFactorCubit(
      rest: rest,
      events: events.stream,
      settings: Stream.value(testProfileSettings),
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  test('stan początkowy: bez 2FA, metody z ustawień', () async {
    final cubit = await ready();
    expect(cubit.state.status, TwoFactorStatus.ready);
    expect(cubit.state.totpEnabled, isFalse);
    expect(cubit.state.settings.totp, isTrue);
    expect(cubit.state.canEnableTotp, isTrue);
    expect(cubit.state.canEnableEmail, isTrue);
    expect(cubit.state.remainingCodes, isNull);
  });

  test(
    'włączenie TOTP: hasło, sekret, potwierdzenie z tym samym hasłem',
    () async {
      final password = TwoFactorCode.password('haslo');
      rest.twoFactorHandlers['enableTotp'] = (_, code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.password);
        return const TotpSetup(secret: 'SEKRET', url: 'otpauth://totp/x');
      };
      final cubit = await ready();
      await cubit.startTotp();
      expect(cubit.state.secondFactor?.method, TwoFactorMethod.password);
      expect(cubit.state.setup, isNull);

      await cubit.confirmSecondFactor('haslo');
      expect(cubit.state.secondFactor, isNull);
      expect(cubit.state.setup?.url, 'otpauth://totp/x');
      expect(cubit.state.canEnableTotp, isFalse);

      rest.twoFactorHandlers['verifyTotp'] = (code, _) {
        if (code != '123456') {
          throw const RcApiException(
            'bad',
            code: ProfileErrorCodes.invalidTotp,
          );
        }
        rest.current = const UserProfile(
          id: 'u1',
          username: 'anna',
          totpEnabled: true,
        );
        return ['k1', 'k2'];
      };
      await cubit.verifyTotp('000000');
      expect(cubit.state.invalidCode, isTrue);
      expect(cubit.state.setup, isNotNull);

      await cubit.verifyTotp('123 456');
      expect(cubit.state.invalidCode, isFalse);
      expect(cubit.state.setup, isNull);
      expect(cubit.state.backupCodes, ['k1', 'k2']);
      expect(cubit.state.totpEnabled, isTrue);
      expect(cubit.state.remainingCodes, 12);
      final verifies = rest.twoFactorCalls.where(
        (c) => c.value.startsWith('verifyTotp'),
      );
      expect(verifies.map((c) => c.twoFactor), [password, password]);

      expect(cubit.state.toString(), isNot(contains('SEKRET')));
      expect(cubit.state.toString(), isNot(contains('k1')));
      cubit.acknowledgeCodes();
      expect(cubit.state.backupCodes, isNull);
    },
  );

  test('potwierdzenie TOTP samo prosi o drugi składnik', () async {
    var asked = false;
    rest.twoFactorHandlers['verifyTotp'] = (code, twoFactor) {
      if (twoFactor == null) {
        asked = true;
        throw twoFactorRequired(TwoFactorMethod.email);
      }
      return ['k'];
    };
    final cubit = await ready();
    await cubit.startTotp();
    await cubit.verifyTotp('111111');
    expect(asked, isTrue);
    expect(cubit.state.secondFactor?.method, TwoFactorMethod.email);
    await cubit.confirmSecondFactor('424242');
    expect(cubit.state.backupCodes, ['k']);
    expect(
      rest.twoFactorCalls.last.twoFactor,
      const TwoFactorCode.email('424242'),
    );
    expect(rest.twoFactorCalls.last.value, 'verifyTotp:111111');
  });

  test('przerwanie włączania usuwa sekret', () async {
    final cubit = await ready();
    await cubit.startTotp();
    expect(cubit.state.setup, isNotNull);
    cubit.cancelEnrollment();
    expect(cubit.state.setup, isNull);
    expect(cubit.state.canEnableTotp, isTrue);
  });

  test(
    'przerwanie w trakcie startTotp: sekret nie wraca, hasło nie zostaje',
    () async {
      var gate = Completer<void>();
      rest.twoFactorHandlers['enableTotp'] = (_, code) async {
        if (code == null && !gate.isCompleted) {
          throw twoFactorRequired(TwoFactorMethod.password);
        }
        await gate.future;
        return const TotpSetup(secret: 'SEKRET', url: 'otpauth://totp/x');
      };
      final cubit = await ready();
      await cubit.startTotp();
      final confirming = cubit.confirmSecondFactor('haslo');
      await pumpEventQueue();
      expect(cubit.state.busy, TwoFactorAction.enableTotp);
      cubit.cancelEnrollment();
      gate.complete();
      await confirming;
      expect(cubit.state.setup, isNull, reason: 'przerwane: bez sekretu');
      expect(cubit.state.busy, isNull);
      expect(cubit.state.canEnableTotp, isTrue);

      // Następne włączenie nie dostaje hasła z przerwanego.
      await cubit.startTotp();
      expect(cubit.state.setup, isNotNull);
      await cubit.verifyTotp('123456');
      final verify = rest.twoFactorCalls.lastWhere(
        (c) => c.value.startsWith('verifyTotp'),
      );
      expect(verify.value, 'verifyTotp:123456');
      expect(verify.twoFactor, isNull);

      // Odpowiedź po zamknięciu też niczego nie zostawia.
      gate = Completer<void>();
      rest.twoFactorHandlers['enableTotp'] = (_, code) async {
        await gate.future;
        return const TotpSetup(secret: 'S2', url: 'otpauth://totp/y');
      };
      rest.current = testProfile;
      await cubit.refresh();
      final starting = cubit.startTotp();
      await pumpEventQueue();
      await cubit.close();
      gate.complete();
      await starting;
      expect(cubit.state.setup, isNull);
    },
  );

  test(
    'kod e-mail jest jednorazowy: potwierdzenie TOTP nie powtarza zużytego',
    () async {
      // Jak serwer: kod e-mail działa raz, zły kod liczy się do limitu prób.
      final used = <String>{};
      var invalidAttempts = 0;
      void checkEmail(TwoFactorCode? code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.email);
        if (code.method != TwoFactorMethod.email || !used.add(code.code)) {
          invalidAttempts++;
          throw twoFactorRequired(TwoFactorMethod.email, invalid: true);
        }
      }

      rest
        ..current = const UserProfile(
          id: 'u1',
          username: 'anna',
          emails: [UserEmail('a@b.c', verified: true)],
          emailTwoFactorEnabled: true,
        )
        ..twoFactorHandlers['enableTotp'] = (_, code) {
          checkEmail(code);
          return const TotpSetup(secret: 'S', url: 'otpauth://totp/x');
        }
        ..twoFactorHandlers['verifyTotp'] = (_, code) {
          checkEmail(code);
          return ['k'];
        };
      final cubit = await ready();
      await cubit.startTotp();
      await cubit.confirmSecondFactor('111111');
      expect(cubit.state.setup, isNotNull);

      await cubit.verifyTotp('123456');
      expect(cubit.state.secondFactor?.method, TwoFactorMethod.email);
      expect(cubit.state.secondFactor?.invalidCode, isFalse);
      expect(invalidAttempts, 0);
      await cubit.confirmSecondFactor('222222');
      expect(cubit.state.backupCodes, ['k']);
      expect(invalidAttempts, 0);
    },
  );

  test(
    'hasło podane ponownie przy potwierdzeniu TOTP zastępuje stare',
    () async {
      var password = 'stare';
      void checkPassword(TwoFactorCode? code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.password);
        if (code != TwoFactorCode.password(password)) {
          throw twoFactorRequired(TwoFactorMethod.password, invalid: true);
        }
      }

      rest
        ..twoFactorHandlers['enableTotp'] = (_, code) {
          checkPassword(code);
          return const TotpSetup(secret: 'S', url: 'otpauth://totp/x');
        }
        ..twoFactorHandlers['verifyTotp'] = (totpCode, code) {
          checkPassword(code);
          if (totpCode != '123456') {
            throw const RcApiException(
              'bad',
              code: ProfileErrorCodes.invalidTotp,
            );
          }
          return ['k'];
        };
      final cubit = await ready();
      await cubit.startTotp();
      await cubit.confirmSecondFactor('stare');
      // Hasło zmienione na innym urządzeniu w trakcie włączania.
      password = 'nowe';
      await cubit.verifyTotp('000000');
      expect(cubit.state.secondFactor?.method, TwoFactorMethod.password);
      await cubit.confirmSecondFactor('nowe');
      expect(cubit.state.invalidCode, isTrue, reason: 'zły kod z aplikacji');
      await cubit.verifyTotp('123456');
      expect(cubit.state.secondFactor, isNull);
      expect(cubit.state.backupCodes, ['k']);
    },
  );

  test('TOTP włączone na innym urządzeniu kończy włączanie tutaj', () async {
    final cubit = await ready();
    await cubit.startTotp();
    expect(cubit.state.setup, isNotNull);
    rest.current = const UserProfile(
      id: 'u1',
      username: 'anna',
      totpEnabled: true,
    );
    events.add(const OwnUserChanged({'services.totp.enabled': true}));
    await pumpEventQueue();
    expect(cubit.state.totpEnabled, isTrue);
    expect(cubit.state.setup, isNull);
    await cubit.verifyTotp('123456');
    expect(
      rest.twoFactorCalls.where((c) => c.value.startsWith('verify')),
      isEmpty,
    );
  });

  group('z włączonym TOTP', () {
    setUp(() {
      rest.current = const UserProfile(
        id: 'u1',
        username: 'anna',
        emails: [UserEmail('a@b.c', verified: true)],
        totpEnabled: true,
      );
      rest.remainingCodes = 5;
    });

    test('liczba kodów, nowe kody, zły kod', () async {
      rest.twoFactorHandlers['regenerateBackupCodes'] = (code, _) {
        if (code == '000000') {
          throw const RcApiException(
            'invalid-totp',
            code: ProfileErrorCodes.invalidTotp,
          );
        }
        return List.generate(12, (i) => 'n$i');
      };
      final cubit = await ready();
      expect(cubit.state.remainingCodes, 5);
      await cubit.regenerateCodes('000000');
      expect(cubit.state.invalidCode, isTrue);
      await cubit.regenerateCodes('123456');
      expect(cubit.state.backupCodes, hasLength(12));
      expect(cubit.state.remainingCodes, 12);
    });

    test('wyłączenie: zły kod, potem kod zapasowy', () async {
      rest.twoFactorHandlers['disableTotp'] = (code, _) {
        if (code != 'zapas123') return false;
        rest.current = const UserProfile(id: 'u1', username: 'anna');
        return true;
      };
      final cubit = await ready();
      await cubit.disableTotp('000000');
      expect(cubit.state.invalidCode, isTrue);
      expect(cubit.state.totpEnabled, isTrue);
      await cubit.disableTotp('zapas123');
      expect(cubit.state.totpEnabled, isFalse);
      expect(cubit.state.remainingCodes, isNull);
    });

    test('kody e-mail: włączenie i wyłączenie z kodem TOTP', () async {
      rest.twoFactorHandlers['disableEmailTwoFactor'] = (_, code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.totp);
        rest.current = const UserProfile(
          id: 'u1',
          username: 'anna',
          totpEnabled: true,
        );
        return null;
      };
      final cubit = await ready();
      await cubit.enableEmail();
      expect(cubit.state.emailEnabled, isTrue);
      await cubit.disableEmail();
      expect(cubit.state.secondFactor?.method, TwoFactorMethod.totp);
      cubit.cancelSecondFactor();
      expect(cubit.state.secondFactor, isNull);
      await cubit.disableEmail();
      await cubit.confirmSecondFactor('654321');
      expect(cubit.state.emailEnabled, isFalse);
      expect(
        rest.twoFactorCalls
            .lastWhere((c) => c.value.startsWith('disableEmail'))
            .twoFactor,
        const TwoFactorCode.totp('654321'),
      );
    });
  });

  test('kody e-mail tylko z potwierdzonym adresem', () async {
    rest.current = const UserProfile(
      id: 'u1',
      username: 'anna',
      emails: [UserEmail('a@b.c')],
    );
    final cubit = await ready();
    expect(cubit.state.canEnableEmail, isFalse);
    await cubit.enableEmail();
    expect(rest.twoFactorCalls, isEmpty);
  });

  test(
    'błąd operacji w stanie, zmiana usług z innego urządzenia odświeża',
    () async {
      rest.twoFactorHandlers['enableEmailTwoFactor'] = (_, _) =>
          throw const RcApiException(
            'verify',
            code: ProfileErrorCodes.invalidUser,
          );
      final cubit = await ready();
      await cubit.enableEmail();
      expect(
        cubit.state.failure,
        const Failure(FailureKind.server, code: ProfileErrorCodes.invalidUser),
      );
      expect(cubit.state.busy, isNull);

      rest.current = const UserProfile(
        id: 'u1',
        username: 'anna',
        totpEnabled: true,
      );
      events.add(
        const OwnUserChanged({
          'services.totp': {'enabled': true},
        }),
      );
      await pumpEventQueue();
      expect(cubit.state.totpEnabled, isTrue);
    },
  );
}
