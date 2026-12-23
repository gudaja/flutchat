import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  group('sha256Hex', () {
    // Wektory z FIPS 180-4 i znane skróty.
    test('wektory wzorcowe', () {
      expect(
        sha256Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('dłuższy tekst przechodzi przez kilka bloków, UTF-8', () {
      expect(
        sha256Hex('a' * 1000),
        '41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3',
      );
      expect(
        sha256Hex('zażółć'),
        '7eefe5e3046c86cec19ce1215e0a04724124d948468005a1ebc4adf2643bea13',
      );
    });
  });

  group('TwoFactorCode', () {
    test('hasło idzie jako SHA-256, kod bez spacji', () {
      final password = TwoFactorCode.forMethod(TwoFactorMethod.password, 'abc');
      expect(password.method, TwoFactorMethod.password);
      expect(password.code, sha256Hex('abc'));
      expect(
        TwoFactorCode.forMethod(TwoFactorMethod.totp, ' 123 456 ').code,
        '123456',
      );
      expect(const TwoFactorCode.email('1').headers, {
        'x-2fa-code': '1',
        'x-2fa-method': 'email',
      });
    });

    test('toString nie zdradza kodu', () {
      expect(
        const TwoFactorCode.totp('654321').toString(),
        isNot(contains('654321')),
      );
      expect(
        TwoFactorCode.password('tajne').toString(),
        allOf(isNot(contains('tajne')), isNot(contains(sha256Hex('tajne')))),
      );
    });
  });

  group('UserProfile', () {
    test('z odpowiedzi me: adres niepotwierdzony, usługi', () {
      final profile = UserProfile.fromJson(const {
        '_id': 'u1',
        'username': 'anna',
        'name': 'Anna',
        'emails': [
          {'address': 'a@example.com', 'verified': false},
        ],
        'bio': 'Opis',
        'nickname': '',
        'services': {
          'password': {'exists': true},
          'totp': {'enabled': true},
        },
        'roles': ['user'],
      });
      expect(profile.email, 'a@example.com');
      expect(profile.emailVerified, isFalse);
      expect(profile.bio, 'Opis');
      expect(profile.nickname, isNull);
      expect(profile.hasPassword, isTrue);
      expect(profile.totpEnabled, isTrue);
      expect(profile.emailTwoFactorEnabled, isFalse);
      expect(profile.hasTwoFactor, isTrue);
      expect(profile.roles, ['user']);
    });

    test('isAffectedBy: profil tak, preferencje nie', () {
      expect(UserProfile.isAffectedBy({'name': 'X'}), isTrue);
      expect(UserProfile.isAffectedBy({'services.email2fa': {}}), isTrue);
      expect(UserProfile.isAffectedBy({'emails.0.verified': true}), isTrue);
      expect(
        UserProfile.isAffectedBy({'settings.preferences.sendOnEnter': 'x'}),
        isFalse,
      );
      expect(UserProfile.isAffectedBy({'status': 'away'}), isFalse);
    });
  });

  group('ProfileChange', () {
    const withEmail = UserProfile(
      id: 'u',
      username: 'u',
      emails: [UserEmail('a@b.c')],
    );
    const withoutEmail = UserProfile(id: 'u', username: 'u');

    test('drugi składnik przy e-mailu i haśle, jak executeSaveUserProfile', () {
      expect(
        const ProfileChange(bio: 'x').needsSecondFactor(withEmail),
        isFalse,
      );
      expect(
        const ProfileChange(email: 'n@b.c').needsSecondFactor(withEmail),
        isTrue,
      );
      expect(
        const ProfileChange(email: 'n@b.c').needsSecondFactor(withoutEmail),
        isFalse,
      );
      expect(
        const ProfileChange(newPassword: 'p').needsSecondFactor(withoutEmail),
        isTrue,
      );
      const forced = UserProfile(
        id: 'u',
        username: 'u',
        requirePasswordChange: true,
      );
      expect(
        const ProfileChange(newPassword: 'p').needsSecondFactor(forced),
        isFalse,
      );
    });

    test('ciało: tylko zmienione pola, pusty napis zostaje', () {
      expect(const ProfileChange().isEmpty, isTrue);
      expect(
        const ProfileChange(
          name: '',
          nickname: 'n',
        ).toJson(currentPassword: 'h'),
        {
          'data': {'name': '', 'nickname': 'n', 'currentPassword': 'h'},
        },
      );
      expect(
        const ProfileChange(newPassword: 'tajne').toString(),
        isNot(contains('tajne')),
      );
    });
  });

  group('ProfileRules', () {
    test('ustawienia serwera', () {
      final rules = ProfileRules.of(
        const ServerSettings({
          'Accounts_AllowUsernameChange': false,
          'Accounts_AllowUserAvatarChange': false,
          'UTF8_User_Names_Validation': '[a-z]+',
        }),
      );
      expect(rules.username, isFalse);
      expect(rules.realName, isTrue);
      expect(rules.avatar, isFalse);
      expect(rules.usernameMatches('abc'), isTrue);
      expect(rules.usernameMatches('abc1'), isFalse);
    });

    test('wyłączona zmiana profilu blokuje wszystkie pola poza awatarem', () {
      final rules = ProfileRules.of(
        const ServerSettings({'Accounts_AllowUserProfileChange': false}),
      );
      expect([
        rules.realName,
        rules.username,
        rules.email,
        rules.password,
      ], everyElement(isFalse));
      expect(rules.avatar, isTrue);
    });

    test('hasło: konto bez hasła tylko z ustawieniem dla OAuth', () {
      const oauth = UserProfile(id: 'u', username: 'u');
      expect(
        ProfileRules.of(const ServerSettings({}), profile: oauth).password,
        isFalse,
      );
      expect(
        ProfileRules.of(
          const ServerSettings({
            'Accounts_AllowPasswordChangeForOAuthUsers': true,
          }),
          profile: oauth,
        ).password,
        isTrue,
      );
    });

    test('zły wzorzec w ustawieniach daje domyślny, jak na serwerze', () {
      final rules = ProfileRules.of(
        const ServerSettings({'UTF8_User_Names_Validation': '[a-'}),
      );
      expect(rules.usernameMatches('a.b-c_1'), isTrue);
      expect(rules.usernameMatches('zła nazwa'), isFalse);
    });
  });

  group('PasswordPolicy', () {
    // Ustawienia jak na serwerze testowym.
    const settings = ServerSettings({
      'Accounts_Password_Policy_Enabled': true,
      'Accounts_Password_Policy_MinLength': 14,
      'Accounts_Password_Policy_MaxLength': -1,
      'Accounts_Password_Policy_ForbidRepeatingCharacters': true,
      'Accounts_Password_Policy_ForbidRepeatingCharactersCount': 3,
      'Accounts_Password_Policy_AtLeastOneLowercase': true,
      'Accounts_Password_Policy_AtLeastOneUppercase': true,
      'Accounts_Password_Policy_AtLeastOneNumber': true,
      'Accounts_Password_Policy_AtLeastOneSpecialCharacter': true,
    });
    const json = {
      'enabled': true,
      'policy': [
        [
          'get-password-policy-minLength',
          {'minLength': 14},
        ],
        ['get-password-policy-forbidRepeatingCharacters'],
        [
          'get-password-policy-forbidRepeatingCharactersCount',
          {'forbidRepeatingCharactersCount': 3},
        ],
        ['get-password-policy-mustContainAtLeastOneLowercase'],
        ['get-password-policy-mustContainAtLeastOneUppercase'],
        ['get-password-policy-mustContainAtLeastOneNumber'],
        ['get-password-policy-mustContainAtLeastOneSpecialCharacter'],
      ],
    };

    test('z ustawień i z pw.getPolicy to te same zasady', () {
      final fromSettings = PasswordPolicy.fromSettings(settings);
      expect(PasswordPolicy.fromJson(json), fromSettings);
      expect(fromSettings.rules, const [
        PasswordRule(PasswordRuleKind.minLength, 14),
        PasswordRule(PasswordRuleKind.repeatingCharacters, 3),
        PasswordRule(PasswordRuleKind.lowercase),
        PasswordRule(PasswordRuleKind.uppercase),
        PasswordRule(PasswordRuleKind.number),
        PasswordRule(PasswordRuleKind.specialCharacter),
      ]);
    });

    test('lista niespełnionych zasad', () {
      final policy = PasswordPolicy.fromSettings(settings);
      expect(policy.unmet('abc'), const [
        PasswordRule(PasswordRuleKind.minLength, 14),
        PasswordRule(PasswordRuleKind.uppercase),
        PasswordRule(PasswordRuleKind.number),
        PasswordRule(PasswordRuleKind.specialCharacter),
      ]);
      expect(policy.accepts('Dobre-haslo-123'), isTrue);
      // Trzy takie same znaki wolno, czwartego już nie (regex `(.)\1{3,}`).
      expect(policy.accepts('Abc-defg-1aaa2'), isTrue);
      expect(policy.unmet('Abc-defg-1aaaa'), const [
        PasswordRule(PasswordRuleKind.repeatingCharacters, 3),
      ]);
      // Spacja nie jest znakiem specjalnym.
      expect(policy.unmet('Abc defgh 12345'), const [
        PasswordRule(PasswordRuleKind.specialCharacter),
      ]);
    });

    test('wyłączone zasady: wystarczy niepuste hasło', () {
      const policy = PasswordPolicy.none;
      expect(policy.rules, isEmpty);
      expect(policy.accepts('a'), isTrue);
      expect(policy.accepts('   '), isFalse);
      expect(
        PasswordPolicy.fromSettings(
          const ServerSettings({'Accounts_Password_Policy_MinLength': 10}),
        ).rules,
        isEmpty,
      );
    });

    test('maksymalna długość', () {
      const policy = PasswordPolicy(enabled: true, maxLength: 3);
      expect(policy.unmet('abcd'), const [
        PasswordRule(PasswordRuleKind.maxLength, 3),
      ]);
    });
  });

  test('TwoFactorSettings: metody tylko przy włączonym 2FA', () {
    expect(
      TwoFactorSettings.of(
        const ServerSettings({
          'Accounts_TwoFactorAuthentication_Enabled': true,
          'Accounts_TwoFactorAuthentication_By_TOTP_Enabled': true,
        }),
      ),
      const TwoFactorSettings(enabled: true, totp: true),
    );
    expect(
      TwoFactorSettings.of(
        const ServerSettings({
          'Accounts_TwoFactorAuthentication_By_TOTP_Enabled': true,
          'Accounts_TwoFactorAuthentication_By_Email_Enabled': true,
        }),
      ),
      const TwoFactorSettings(),
    );
  });

  test('TotpSetup nie zdradza sekretu', () {
    const setup = TotpSetup(secret: 'JBSWY3DPEHPK3PXP', url: 'otpauth://x');
    expect(setup.toString(), isNot(contains('JBSW')));
  });
}
