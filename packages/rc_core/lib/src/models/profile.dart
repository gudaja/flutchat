import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/server.dart';

/// Adres e-mail konta.
@immutable
final class UserEmail {
  const UserEmail(this.address, {this.verified = false});

  final String address;
  final bool verified;

  @override
  bool operator ==(Object other) =>
      other is UserEmail &&
      other.address == address &&
      other.verified == verified;

  @override
  int get hashCode => Object.hash(address, verified);

  @override
  String toString() => 'UserEmail($address, verified: $verified)';
}

/// Profil zalogowanego użytkownika z `GET me` (PRF-03).
///
/// `me` podaje `email` tylko dla adresu potwierdzonego, więc adres bierzemy z `emails`. Serwer
/// nie zwraca tu `avatarETag`; nowy etag przychodzi zdarzeniem `updateAvatar`.
@immutable
final class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    this.name,
    this.emails = const [],
    this.bio,
    this.nickname,
    this.statusText,
    this.avatarETag,
    this.hasPassword = false,
    this.totpEnabled = false,
    this.emailTwoFactorEnabled = false,
    this.requirePasswordChange = false,
    this.isOAuthUser = false,
    this.roles = const [],
    this.customFields = const {},
  });

  factory UserProfile.fromJson(Json json) {
    final services = json['services'] is Json
        ? json['services']! as Json
        : const <String, Object?>{};
    bool enabled(String key) => switch (services[key]) {
      {'enabled': true} => true,
      _ => false,
    };
    return UserProfile(
      id: json['_id']! as String,
      username: json['username'] as String? ?? '',
      name: json['name'] as String?,
      emails: _emails(json['emails']),
      bio: _text(json['bio']),
      nickname: _text(json['nickname']),
      statusText: _text(json['statusText']),
      avatarETag: _text(json['avatarETag']),
      hasPassword: switch (services['password']) {
        {'exists': true} => true,
        _ => false,
      },
      totpEnabled: enabled('totp'),
      emailTwoFactorEnabled: enabled('email2fa'),
      requirePasswordChange: json['requirePasswordChange'] == true,
      isOAuthUser: json['isOAuthUser'] == true,
      roles: [
        for (final role in json['roles'] as List<Object?>? ?? const [])
          if (role is String) role,
      ],
      customFields: {
        if (json['customFields'] case final Json fields)
          for (final MapEntry(:key, :value) in fields.entries)
            if (value is String || value is num || value is bool)
              key: '$value',
      },
    );
  }

  final String id;
  final String username;
  final String? name;
  final List<UserEmail> emails;

  /// Opis profilu (`bio`, do 260 znaków).
  final String? bio;

  /// Pseudonim (`nickname`, do 120 znaków).
  final String? nickname;
  final String? statusText;
  final String? avatarETag;

  /// Konto ma hasło (`services.password.exists`): potwierdzanie hasłem ma sens.
  final bool hasPassword;
  final bool totpEnabled;
  final bool emailTwoFactorEnabled;

  /// Administrator wymusił zmianę hasła: serwer nie pyta wtedy o drugi składnik przy zmianie hasła.
  final bool requirePasswordChange;
  final bool isOAuthUser;
  final List<String> roles;

  /// Wartości pól własnych (`Accounts_CustomFields`).
  final Map<String, String> customFields;

  /// Pierwszy adres e-mail (także niepotwierdzony); null, gdy konto go nie ma.
  String? get email => emails.isEmpty ? null : emails.first.address;

  bool get emailVerified => emails.isNotEmpty && emails.first.verified;

  /// Użytkownik ma włączoną jakąś metodę 2FA: serwer pyta wtedy o kod, a nie o hasło.
  bool get hasTwoFactor => totpEnabled || emailTwoFactorEnabled;

  /// Czy zmiana danych użytkownika ze zdarzenia `userData` dotyczy profilu (a nie np. preferencji).
  static bool isAffectedBy(Json diff) => diff.keys.any(
    (key) =>
        _profileKeys.contains(key) ||
        key.startsWith('services.totp') ||
        key.startsWith('services.email2fa') ||
        key.startsWith('services.password') ||
        key.startsWith('emails'),
  );

  static const _profileKeys = {
    'name',
    'username',
    'emails',
    'bio',
    'nickname',
    'statusText',
    'avatarETag',
    'services',
    'requirePasswordChange',
  };

  UserProfile copyWith({String? avatarETag, bool clearAvatarETag = false}) =>
      UserProfile(
        id: id,
        username: username,
        name: name,
        emails: emails,
        bio: bio,
        nickname: nickname,
        statusText: statusText,
        avatarETag: clearAvatarETag ? null : avatarETag ?? this.avatarETag,
        hasPassword: hasPassword,
        totpEnabled: totpEnabled,
        emailTwoFactorEnabled: emailTwoFactorEnabled,
        requirePasswordChange: requirePasswordChange,
        isOAuthUser: isOAuthUser,
        roles: roles,
        customFields: customFields,
      );

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.id == id &&
      other.username == username &&
      other.name == name &&
      _listEquals(other.emails, emails) &&
      other.bio == bio &&
      other.nickname == nickname &&
      other.statusText == statusText &&
      other.avatarETag == avatarETag &&
      other.hasPassword == hasPassword &&
      other.totpEnabled == totpEnabled &&
      other.emailTwoFactorEnabled == emailTwoFactorEnabled &&
      other.requirePasswordChange == requirePasswordChange &&
      other.isOAuthUser == isOAuthUser &&
      _listEquals(other.roles, roles) &&
      _mapEquals(other.customFields, customFields);

  @override
  int get hashCode => Object.hash(
    id,
    username,
    name,
    Object.hashAll(emails),
    bio,
    nickname,
    statusText,
    avatarETag,
    hasPassword,
    totpEnabled,
    emailTwoFactorEnabled,
    requirePasswordChange,
    isOAuthUser,
    Object.hashAll(roles),
    Object.hashAllUnordered(customFields.entries.map((e) => (e.key, e.value))),
  );

  @override
  String toString() => 'UserProfile($id, $username)';
}

/// Zmiana profilu (`users.updateOwnBasicInfo`). Null: pole bez zmian.
@immutable
final class ProfileChange {
  const ProfileChange({
    this.name,
    this.username,
    this.email,
    this.bio,
    this.nickname,
    this.newPassword,
    this.customFields,
  });

  /// Imię i nazwisko; pusty napis usuwa je.
  final String? name;

  /// Nazwa użytkownika; serwer pusty napis pomija (nazwy nie da się usunąć).
  final String? username;
  final String? email;

  /// Opis; pusty napis go usuwa.
  final String? bio;

  /// Pseudonim; pusty napis go usuwa.
  final String? nickname;

  /// Nowe hasło (jawne, po TLS); serwer sprawdza je zasadami haseł.
  final String? newPassword;

  /// Wszystkie pola własne (serwer sprawdza komplet, także wymagane bez zmian).
  final Map<String, String>? customFields;

  bool get isEmpty =>
      name == null &&
      username == null &&
      email == null &&
      bio == null &&
      nickname == null &&
      newPassword == null &&
      customFields == null;

  /// Czy serwer zażąda drugiego składnika dla tej zmiany (`executeSaveUserProfile`): zmiana
  /// adresu e-mail konta, które ma już adres, albo zmiana hasła, chyba że administrator ją
  /// wymusił. Serwer nie pamięta wtedy wcześniejszej weryfikacji (`requireSecondFactor`).
  bool needsSecondFactor(UserProfile profile) =>
      (email != null && profile.emails.isNotEmpty) ||
      (newPassword != null && !profile.requirePasswordChange);

  /// Ciało żądania. [currentPassword] to SHA-256 hasła (albo kod TOTP, patrz
  /// `RcRestApi.updateProfile`).
  Json toJson({String? currentPassword}) => {
    'data': {
      'name': ?name,
      'username': ?username,
      'email': ?email,
      'bio': ?bio,
      'nickname': ?nickname,
      'newPassword': ?newPassword,
      'currentPassword': ?currentPassword,
    },
    'customFields': ?customFields,
  };

  @override
  bool operator ==(Object other) =>
      other is ProfileChange &&
      other.name == name &&
      other.username == username &&
      other.email == email &&
      other.bio == bio &&
      other.nickname == nickname &&
      other.newPassword == newPassword &&
      _mapEquals(other.customFields, customFields);

  @override
  int get hashCode => Object.hash(
    name,
    username,
    email,
    bio,
    nickname,
    newPassword,
    customFields == null
        ? null
        : Object.hashAllUnordered(
            customFields!.entries.map((e) => (e.key, e.value)),
          ),
  );

  @override
  String toString() =>
      'ProfileChange(${[if (name != null) 'name', if (username != null) 'username', if (email != null) 'email', if (bio != null) 'bio', if (nickname != null) 'nickname', if (newPassword != null) 'newPassword', if (customFields != null) 'customFields'].join(', ')})';
}

/// Kody błędów serwera przy zmianie profilu i awatara (sprawdzone na serwerze 9.1).
abstract final class ProfileErrorCodes {
  /// Nazwa zajęta albo niezgodna z `UTF8_User_Names_Validation`, a także imię z niedozwolonymi
  /// znakami: serwer nie rozróżnia przyczyny.
  static const identity = 'error-could-not-save-identity';
  static const blockedUsername = 'error-blocked-username';
  static const passwordPolicy = 'error-password-policy-not-met';
  static const samePassword = 'error-password-same-as-current';
  static const passwordInHistory = 'error-password-in-history';
  static const emailUnavailable = 'error-field-unavailable';
  static const invalidEmail = 'error-invalid-email';
  static const bioTooLong = 'error-bio-size-exceeded';
  static const nicknameTooLong = 'error-nickname-size-exceeded';
  static const notAllowed = 'error-not-allowed';
  static const actionNotAllowed = 'error-action-not-allowed';
  static const invalidAvatarUrl = 'error-avatar-invalid-url';

  /// Zły kod przy potwierdzeniu TOTP (`users.validateTotp`, `users.regenerateTotpCodes`).
  static const invalidTotp = 'invalid-totp';

  /// `users.2fa.enableEmail` przy niepotwierdzonym adresie.
  static const invalidUser = 'error-invalid-user';
}

/// Najdłuższy opis i pseudonim, jakie przyjmie serwer.
const maxBioLength = 260;
const maxNicknameLength = 120;

/// Co użytkownik może zmienić w profilu według ustawień serwera.
///
/// Serwer odrzuca każdą zmianę profilu przy `Accounts_AllowUserProfileChange=false`. Awatar
/// i 2FA mają własne zasady. Hasło zmienia się tylko przy `Accounts_AllowPasswordChange`
/// i gdy konto ma hasło albo serwer pozwala ustawić je kontom z OAuth.
@immutable
final class ProfileRules {
  const ProfileRules({
    this.profile = true,
    this.realName = true,
    this.username = true,
    this.email = true,
    this.password = true,
    this.avatar = true,
    this.statusText = true,
    this.usernamePattern = defaultUsernamePattern,
  });

  factory ProfileRules.of(ServerSettings settings, {UserProfile? profile}) {
    final allowed = settings.flag(
      'Accounts_AllowUserProfileChange',
      orElse: true,
    );
    final passwordForAccount =
        (profile?.hasPassword ?? true) ||
        settings.flag('Accounts_AllowPasswordChangeForOAuthUsers');
    final pattern = settings.text('UTF8_User_Names_Validation').trim();
    return ProfileRules(
      profile: allowed,
      realName:
          allowed &&
          settings.flag('Accounts_AllowRealNameChange', orElse: true),
      username:
          allowed &&
          settings.flag('Accounts_AllowUsernameChange', orElse: true),
      email:
          allowed && settings.flag('Accounts_AllowEmailChange', orElse: true),
      password:
          allowed &&
          passwordForAccount &&
          settings.flag('Accounts_AllowPasswordChange', orElse: true),
      avatar: settings.flag('Accounts_AllowUserAvatarChange', orElse: true),
      statusText:
          allowed &&
          settings.flag('Accounts_AllowUserStatusMessageChange', orElse: true),
      usernamePattern: pattern.isEmpty ? defaultUsernamePattern : pattern,
    );
  }

  /// Domyślny wzorzec nazwy użytkownika serwera.
  static const defaultUsernamePattern = '[0-9a-zA-Z-_.]+';

  /// Profil w ogóle (opis i pseudonim nie mają osobnych ustawień).
  final bool profile;
  final bool realName;
  final bool username;
  final bool email;
  final bool password;
  final bool avatar;
  final bool statusText;

  /// `UTF8_User_Names_Validation` bez kotwic.
  final String usernamePattern;

  /// Nazwa zgodna ze wzorcem serwera (jak `validateUsername`: `^wzorzec$`). Zły wzorzec w
  /// ustawieniach daje wzorzec domyślny, tak jak na serwerze.
  bool usernameMatches(String username) {
    RegExp regExp;
    try {
      regExp = RegExp('^$usernamePattern\$');
    } on FormatException {
      regExp = RegExp('^$defaultUsernamePattern\$');
    }
    return regExp.hasMatch(username);
  }

  @override
  bool operator ==(Object other) =>
      other is ProfileRules &&
      other.profile == profile &&
      other.realName == realName &&
      other.username == username &&
      other.email == email &&
      other.password == password &&
      other.avatar == avatar &&
      other.statusText == statusText &&
      other.usernamePattern == usernamePattern;

  @override
  int get hashCode => Object.hash(
    profile,
    realName,
    username,
    email,
    password,
    avatar,
    statusText,
    usernamePattern,
  );

  @override
  String toString() =>
      'ProfileRules(profile: $profile, name: $realName, username: $username, '
      'email: $email, password: $password, avatar: $avatar)';
}

/// Rodzaj zasady hasła serwera.
enum PasswordRuleKind {
  minLength,
  maxLength,

  /// Zakaz więcej niż [PasswordRule.limit] takich samych znaków z rzędu.
  repeatingCharacters,
  lowercase,
  uppercase,
  number,
  specialCharacter,
}

/// Jedna zasada hasła; [limit] dla długości i powtórzeń.
@immutable
final class PasswordRule {
  const PasswordRule(this.kind, [this.limit]);

  final PasswordRuleKind kind;
  final int? limit;

  @override
  bool operator ==(Object other) =>
      other is PasswordRule && other.kind == kind && other.limit == limit;

  @override
  int get hashCode => Object.hash(kind, limit);

  @override
  String toString() =>
      'PasswordRule(${kind.name}${limit == null ? '' : ', $limit'})';
}

/// Zasady haseł serwera (`Accounts_Password_Policy_*` albo `pw.getPolicy`).
///
/// Sprawdzanie jak w `@rocket.chat/password-policies`: długość w jednostkach UTF-16,
/// znak specjalny to cokolwiek poza `A-Za-z0-9` i spacją, powtórzenia to więcej niż
/// `ForbidRepeatingCharactersCount` takich samych znaków z rzędu.
@immutable
final class PasswordPolicy {
  const PasswordPolicy({
    this.enabled = false,
    this.minLength = -1,
    this.maxLength = -1,
    this.forbidRepeatingCharacters = false,
    this.repeatingCharactersCount = 3,
    this.lowercase = false,
    this.uppercase = false,
    this.number = false,
    this.specialCharacter = false,
  });

  factory PasswordPolicy.fromSettings(ServerSettings settings) {
    const prefix = 'Accounts_Password_Policy_';
    bool flag(String key) => settings.flag('$prefix$key');
    return PasswordPolicy(
      enabled: flag('Enabled'),
      minLength: settings.integer('${prefix}MinLength', orElse: -1),
      maxLength: settings.integer('${prefix}MaxLength', orElse: -1),
      forbidRepeatingCharacters: flag('ForbidRepeatingCharacters'),
      repeatingCharactersCount: settings.integer(
        '${prefix}ForbidRepeatingCharactersCount',
        orElse: 3,
      ),
      lowercase: flag('AtLeastOneLowercase'),
      uppercase: flag('AtLeastOneUppercase'),
      number: flag('AtLeastOneNumber'),
      specialCharacter: flag('AtLeastOneSpecialCharacter'),
    );
  }

  /// Odpowiedź `pw.getPolicy`: `{"enabled":…, "policy":[["get-password-policy-minLength",
  /// {"minLength":14}], …]}`.
  factory PasswordPolicy.fromJson(Json json) {
    final entries = <String, Json>{};
    for (final item in json['policy'] as List<Object?>? ?? const []) {
      if (item case [final String name, ...final rest]) {
        entries[name.replaceFirst(
          'get-password-policy-',
          '',
        )] = rest.isNotEmpty && rest.first is Json
            ? rest.first! as Json
            : const {};
      }
    }
    int number(String key, int orElse) =>
        (entries[key]?[key] as num?)?.toInt() ?? orElse;
    return PasswordPolicy(
      enabled: json['enabled'] == true,
      minLength: number('minLength', -1),
      maxLength: number('maxLength', -1),
      forbidRepeatingCharacters:
          entries.containsKey('forbidRepeatingCharacters') ||
          entries.containsKey('forbidRepeatingCharactersCount'),
      repeatingCharactersCount: number('forbidRepeatingCharactersCount', 3),
      lowercase: entries.containsKey('mustContainAtLeastOneLowercase'),
      uppercase: entries.containsKey('mustContainAtLeastOneUppercase'),
      number: entries.containsKey('mustContainAtLeastOneNumber'),
      specialCharacter: entries.containsKey(
        'mustContainAtLeastOneSpecialCharacter',
      ),
    );
  }

  /// Bez zasad: wystarczy niepuste hasło.
  static const none = PasswordPolicy();

  final bool enabled;
  final int minLength;
  final int maxLength;
  final bool forbidRepeatingCharacters;
  final int repeatingCharactersCount;
  final bool lowercase;
  final bool uppercase;
  final bool number;
  final bool specialCharacter;

  /// Zasady do pokazania, w kolejności serwera; pusta, gdy zasady są wyłączone.
  List<PasswordRule> get rules => [
    if (enabled) ...[
      if (minLength >= 1) PasswordRule(PasswordRuleKind.minLength, minLength),
      if (maxLength >= 1) PasswordRule(PasswordRuleKind.maxLength, maxLength),
      if (forbidRepeatingCharacters)
        PasswordRule(
          PasswordRuleKind.repeatingCharacters,
          repeatingCharactersCount,
        ),
      if (lowercase) const PasswordRule(PasswordRuleKind.lowercase),
      if (uppercase) const PasswordRule(PasswordRuleKind.uppercase),
      if (number) const PasswordRule(PasswordRuleKind.number),
      if (specialCharacter)
        const PasswordRule(PasswordRuleKind.specialCharacter),
    ],
  ];

  /// Zasady, których [password] nie spełnia.
  List<PasswordRule> unmet(String password) => [
    for (final rule in rules)
      if (!_meets(rule, password)) rule,
  ];

  /// Serwer przyjmie hasło: niepuste po przycięciu i spełnia wszystkie zasady.
  bool accepts(String password) =>
      password.trim().isNotEmpty && unmet(password).isEmpty;

  bool _meets(PasswordRule rule, String password) => switch (rule.kind) {
    PasswordRuleKind.minLength => password.length >= rule.limit!,
    PasswordRuleKind.maxLength => password.length <= rule.limit!,
    PasswordRuleKind.repeatingCharacters => !RegExp(
      '(.)\\1{${rule.limit},}',
    ).hasMatch(password),
    PasswordRuleKind.lowercase => RegExp('[a-z]').hasMatch(password),
    PasswordRuleKind.uppercase => RegExp('[A-Z]').hasMatch(password),
    PasswordRuleKind.number => RegExp('[0-9]').hasMatch(password),
    PasswordRuleKind.specialCharacter => RegExp(
      '[^A-Za-z0-9 ]',
    ).hasMatch(password),
  };

  @override
  bool operator ==(Object other) =>
      other is PasswordPolicy &&
      other.enabled == enabled &&
      other.minLength == minLength &&
      other.maxLength == maxLength &&
      other.forbidRepeatingCharacters == forbidRepeatingCharacters &&
      other.repeatingCharactersCount == repeatingCharactersCount &&
      other.lowercase == lowercase &&
      other.uppercase == uppercase &&
      other.number == number &&
      other.specialCharacter == specialCharacter;

  @override
  int get hashCode => Object.hash(
    enabled,
    minLength,
    maxLength,
    forbidRepeatingCharacters,
    repeatingCharactersCount,
    lowercase,
    uppercase,
    number,
    specialCharacter,
  );

  @override
  String toString() => 'PasswordPolicy($rules)';
}

/// Ustawienia 2FA serwera.
@immutable
final class TwoFactorSettings {
  const TwoFactorSettings({
    this.enabled = false,
    this.totp = false,
    this.email = false,
  });

  factory TwoFactorSettings.of(ServerSettings settings) {
    const prefix = 'Accounts_TwoFactorAuthentication_';
    final enabled = settings.flag('${prefix}Enabled');
    return TwoFactorSettings(
      enabled: enabled,
      totp: enabled && settings.flag('${prefix}By_TOTP_Enabled'),
      email: enabled && settings.flag('${prefix}By_Email_Enabled'),
    );
  }

  final bool enabled;

  /// Można włączyć TOTP.
  final bool totp;

  /// Można włączyć kody e-mailem.
  final bool email;

  @override
  bool operator ==(Object other) =>
      other is TwoFactorSettings &&
      other.enabled == enabled &&
      other.totp == totp &&
      other.email == email;

  @override
  int get hashCode => Object.hash(enabled, totp, email);

  @override
  String toString() =>
      'TwoFactorSettings($enabled, totp: $totp, email: $email)';
}

/// Dane do włączenia TOTP (`users.enableTotp`): sekret base32 i adres `otpauth://` do kodu QR.
///
/// Sekret jest tajny: [toString] go nie pokazuje, a aplikacja nie zapisuje go nigdzie.
@immutable
final class TotpSetup {
  const TotpSetup({required this.secret, required this.url});

  final String secret;

  /// `otpauth://totp/<wystawca>:<nazwa>?secret=…` do pokazania jako kod QR.
  final String url;

  @override
  bool operator ==(Object other) =>
      other is TotpSetup && other.secret == secret && other.url == url;

  @override
  int get hashCode => Object.hash(secret, url);

  @override
  String toString() => 'TotpSetup(***)';
}

String? _text(Object? value) => switch (value) {
  final String text when text.isNotEmpty => text,
  _ => null,
};

List<UserEmail> _emails(Object? value) => [
  if (value is List<Object?>)
    for (final item in value)
      if (item case {'address': final String address})
        UserEmail(address, verified: item['verified'] == true),
];

bool _mapEquals(Map<String, String>? a, Map<String, String>? b) {
  if (a == null || b == null) return a == b;
  return a.length == b.length &&
      a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
