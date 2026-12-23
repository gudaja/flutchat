import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

/// Profil startowy atrapy.
const testProfile = UserProfile(
  id: 'u1',
  username: 'anna',
  name: 'Anna Nowak',
  emails: [UserEmail('anna@example.com', verified: true)],
  bio: 'Opis',
  hasPassword: true,
  roles: ['user'],
);

/// Ustawienia jak na serwerze testowym (zasady haseł włączone, 2FA TOTP włączone).
const testProfileSettings = ServerSettings({
  'Accounts_AllowUserProfileChange': true,
  'Accounts_AllowRealNameChange': true,
  'Accounts_AllowUsernameChange': true,
  'Accounts_AllowEmailChange': true,
  'Accounts_AllowPasswordChange': true,
  'Accounts_AllowUserAvatarChange': true,
  'UTF8_User_Names_Validation': '[0-9a-zA-Z-_.]+',
  'Accounts_Password_Policy_Enabled': true,
  'Accounts_Password_Policy_MinLength': 8,
  'Accounts_Password_Policy_AtLeastOneNumber': true,
  'Accounts_TwoFactorAuthentication_Enabled': true,
  'Accounts_TwoFactorAuthentication_By_TOTP_Enabled': true,
  'Accounts_TwoFactorAuthentication_By_Email_Enabled': true,
});

/// Zapisane wywołanie atrapy z drugim składnikiem.
typedef CallWithCode<T> = ({T value, TwoFactorCode? twoFactor});

/// Atrapa REST dla profilu, 2FA, katalogu i zaproszeń. Pozostałe metody to [Mock] (bez
/// zachowania). Każdą odpowiedź można zastąpić funkcją albo przytrzymać bramką.
class FakeProfileRest extends Mock implements RcRestApi {
  FakeProfileRest([this.current = testProfile]);

  UserProfile current;
  int profileCalls = 0;
  Object? profileError;

  /// Przytrzymuje kolejny odczyt profilu do ukończenia.
  Completer<void>? profileGate;

  final updates = <CallWithCode<ProfileChange>>[];

  /// Odpowiedź na zmianę profilu; domyślnie nakłada zmianę na [current].
  FutureOr<UserProfile> Function(ProfileChange change, TwoFactorCode? code)?
  onUpdate;

  final usernameChecks = <String>[];

  /// Wynik sprawdzenia nazwy: `bool` albo wyjątek; brak wpisu: wolna.
  final usernames = <String, Object>{};
  final usernameGates = <String, Completer<void>>{};

  final avatarCalls = <String>[];
  RcException? avatarError;

  @override
  Future<UserProfile> profile() async {
    profileCalls++;
    final gate = profileGate;
    if (gate != null) {
      profileGate = null;
      await gate.future;
    }
    if (profileError case final RcException error) throw error;
    return current;
  }

  @override
  Future<UserProfile> updateProfile(
    ProfileChange change, {
    TwoFactorCode? twoFactor,
  }) async {
    updates.add((value: change, twoFactor: twoFactor));
    final handler = onUpdate;
    if (handler != null) return current = await handler(change, twoFactor);
    return current = applyChange(current, change);
  }

  @override
  Future<bool> usernameAvailable(String username) async {
    usernameChecks.add(username);
    await usernameGates[username]?.future;
    final result = usernames[username] ?? true;
    if (result is RcException) throw result;
    return result as bool;
  }

  @override
  Future<void> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    avatarCalls.add('file:$fileName:$length');
    if (avatarError case final RcException error) throw error;
  }

  @override
  Future<void> setAvatarFromUrl(Uri url) async {
    avatarCalls.add('url:$url');
    if (avatarError case final RcException error) throw error;
  }

  @override
  Future<void> resetAvatar() async {
    avatarCalls.add('reset');
    if (avatarError case final RcException error) throw error;
  }

  // --- 2FA ---

  final twoFactorCalls = <CallWithCode<String>>[];

  /// Odpowiedzi 2FA po nazwie metody (`enableTotp`, `verifyTotp`, …): funkcja z kodem
  /// operacji i drugim składnikiem albo wyjątek.
  final twoFactorHandlers =
      <
        String,
        FutureOr<Object?> Function(String code, TwoFactorCode? twoFactor)
      >{};
  int remainingCodes = 12;

  Future<T> _twoFactor<T>(
    String method,
    String code,
    TwoFactorCode? twoFactor,
    T Function() orElse,
  ) async {
    twoFactorCalls.add((value: '$method:$code', twoFactor: twoFactor));
    final handler = twoFactorHandlers[method];
    if (handler == null) return orElse();
    return await handler(code, twoFactor) as T;
  }

  @override
  Future<TotpSetup> enableTotp({TwoFactorCode? twoFactor}) => _twoFactor(
    'enableTotp',
    '',
    twoFactor,
    () => const TotpSetup(
      secret: 'JBSWY3DPEHPK3PXP',
      url: 'otpauth://totp/Rocket.Chat:anna?secret=JBSWY3DPEHPK3PXP',
    ),
  );

  @override
  Future<List<String>> verifyTotp(String code, {TwoFactorCode? twoFactor}) =>
      _twoFactor('verifyTotp', code, twoFactor, () {
        current = _withServices(current, totp: true);
        return List.generate(12, (i) => 'kod$i');
      });

  @override
  Future<bool> disableTotp(String code) =>
      _twoFactor('disableTotp', code, null, () {
        current = _withServices(current, totp: false);
        return true;
      });

  @override
  Future<List<String>> regenerateBackupCodes(String code) => _twoFactor(
    'regenerateBackupCodes',
    code,
    null,
    () => List.generate(12, (i) => 'nowy$i'),
  );

  @override
  Future<int> backupCodesRemaining() =>
      _twoFactor('backupCodesRemaining', '', null, () => remainingCodes);

  @override
  Future<void> enableEmailTwoFactor() =>
      _twoFactor('enableEmailTwoFactor', '', null, () {
        current = _withServices(current, email: true);
      });

  @override
  Future<void> disableEmailTwoFactor({TwoFactorCode? twoFactor}) =>
      _twoFactor('disableEmailTwoFactor', '', twoFactor, () {
        current = _withServices(current, email: false);
      });

  // --- Katalog i zaproszenia ---

  final directoryCalls =
      <
        ({
          DirectoryType type,
          String text,
          DirectorySort sort,
          int offset,
          int count,
        })
      >[];

  /// Odpowiedź katalogu; domyślnie pusta strona.
  FutureOr<DirectoryPage> Function(
    DirectoryType type,
    String text,
    DirectorySort sort,
    int offset,
    int count,
  )?
  onDirectory;

  @override
  Future<DirectoryPage> directory(
    DirectoryType type, {
    String text = '',
    DirectorySort sort = DirectorySort.byName,
    int offset = 0,
    int count = 25,
  }) async {
    directoryCalls.add((
      type: type,
      text: text,
      sort: sort,
      offset: offset,
      count: count,
    ));
    final handler = onDirectory;
    if (handler == null) return (entries: const <DirectoryEntry>[], total: 0);
    return handler(type, text, sort, offset, count);
  }

  final inviteCalls = <String>[];
  FutureOr<Invite> Function(String rid, int days, int maxUses)? onCreateInvite;
  FutureOr<InviteRoom> Function(String token)? onUseInvite;

  @override
  Future<Invite> createInvite(
    String rid, {
    int days = 1,
    int maxUses = 0,
  }) async {
    inviteCalls.add('create:$rid:$days:$maxUses');
    final handler = onCreateInvite;
    if (handler != null) return handler(rid, days, maxUses);
    return Invite(
      id: 'tok$days$maxUses',
      rid: rid,
      url: 'https://go.rocket.chat/invite?host=chat.example.com&path=invite%2Ftok',
      days: days,
      maxUses: maxUses,
    );
  }

  @override
  Future<InviteRoom> useInvite(String token) async {
    inviteCalls.add('use:$token');
    final handler = onUseInvite;
    if (handler != null) return handler(token);
    return const InviteRoom(rid: 'r1', type: RoomType.channel, name: 'kanal');
  }
}

/// Profil po zmianie, jak zrobiłby to serwer (z przycięciem spacji).
UserProfile applyChange(UserProfile p, ProfileChange change) => UserProfile(
  id: p.id,
  username: change.username?.trim() ?? p.username,
  name: change.name?.trim() ?? p.name,
  emails: change.email == null ? p.emails : [UserEmail(change.email!.trim())],
  bio: change.bio == null ? p.bio : _orNull(change.bio!.trim()),
  nickname: change.nickname == null
      ? p.nickname
      : _orNull(change.nickname!.trim()),
  statusText: p.statusText,
  avatarETag: p.avatarETag,
  hasPassword: p.hasPassword,
  totpEnabled: p.totpEnabled,
  emailTwoFactorEnabled: p.emailTwoFactorEnabled,
  roles: p.roles,
);

UserProfile _withServices(UserProfile p, {bool? totp, bool? email}) =>
    UserProfile(
      id: p.id,
      username: p.username,
      name: p.name,
      emails: p.emails,
      bio: p.bio,
      nickname: p.nickname,
      hasPassword: p.hasPassword,
      totpEnabled: totp ?? p.totpEnabled,
      emailTwoFactorEnabled: email ?? p.emailTwoFactorEnabled,
      roles: p.roles,
    );

String? _orNull(String text) => text.isEmpty ? null : text;

/// Wyzwanie 2FA jak z serwera.
RcTwoFactorRequiredException twoFactorRequired(
  TwoFactorMethod method, {
  bool invalid = false,
}) => RcTwoFactorRequiredException(
  invalid ? 'totp-invalid' : 'totp-required',
  method: method,
  availableMethods: method == TwoFactorMethod.password ? const [] : [method],
  invalidCode: invalid,
);
