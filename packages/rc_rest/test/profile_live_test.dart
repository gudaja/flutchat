@Tags(['live'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:test/test.dart';

import 'support/totp.dart';

/// Profil, 2FA, katalog, zaproszenia i rejestracja na żywym serwerze.
///
/// Zmienne: `RC_URL`, `RC_ADMIN_PASSWORD`, opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`).
/// Bez nich test się pomija. Administrator tylko zakłada i usuwa tymczasowe konta `f5-…`
/// (także po błędzie); ustawień serwera test nie zmienia. Hasła kont są losowe i nie trafiają
/// do logów.
void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';
  final skip = url == null || adminPassword == null
      ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
      : null;

  group('live profil', skip: skip, () {
    final server = DioServerApi();
    late Uri baseUrl;
    late Session admin;
    final userIds = <String>[];
    final roomIds = <String>[];
    final clients = <DioRestApi>[];

    Future<({DioRestApi api, String username, String password})> newUser(
      String tag,
    ) async {
      final username = 'f5-$tag-${_random(3)}';
      final password = _password();
      final created = await _raw(admin, 'users.create', {
        'username': username,
        'email': '$username@example.com',
        'name': 'F5 $tag',
        'password': password,
        'verified': true,
        'requirePasswordChange': false,
        'sendWelcomeEmail': false,
      });
      userIds.add((created['user']! as Json)['_id']! as String);
      final api = DioRestApi(
        await server.login(baseUrl, user: username, password: password),
      );
      clients.add(api);
      return (api: api, username: username, password: password);
    }

    setUpAll(() async {
      baseUrl = (await server.discover(url!)).baseUrl;
      admin = await server.login(
        baseUrl,
        user: adminUser,
        password: adminPassword!,
      );
    });

    tearDownAll(() async {
      for (final rid in roomIds) {
        await _raw(admin, 'rooms.delete', {
          'roomId': rid,
        }).catchError((Object _) => const <String, Object?>{});
      }
      for (final id in userIds) {
        await _raw(admin, 'users.delete', {
          'userId': id,
        }).catchError((Object _) => const <String, Object?>{});
      }
      for (final client in clients) {
        client.close();
      }
      await _raw(
        admin,
        'logout',
        const {},
      ).catchError((Object _) => const <String, Object?>{});
      server.close();
    });

    Future<String?> codeOf(Future<void> Function() action) async {
      try {
        await action();
        return null;
      } on RcApiException catch (e) {
        return e.code;
      } on RcForbiddenException catch (e) {
        return e.code;
      }
    }

    test('profil: opis, pseudonim, imię, nazwa wolna i zajęta', () async {
      final a = await newUser('prof');
      final profile = await a.api.profile();
      expect(profile.username, a.username);
      expect(profile.email, '${a.username}@example.com');
      expect(profile.hasPassword, isTrue);
      expect(profile.totpEnabled, isFalse);

      final updated = await a.api.updateProfile(
        const ProfileChange(name: 'Nowe Imię', bio: 'Opis', nickname: 'Ksywa'),
      );
      expect(updated.name, 'Nowe Imię');
      expect(updated.bio, 'Opis');
      expect(updated.nickname, 'Ksywa');

      expect(await a.api.usernameAvailable(a.username), isTrue);
      expect(await a.api.usernameAvailable(adminUser), isFalse);
      expect(
        await codeOf(() => a.api.usernameAvailable('all')),
        ProfileErrorCodes.blockedUsername,
      );
      // Serwer nie sprawdza tu wzorca nazwy, więc trzeba go sprawdzić lokalnie.
      expect(await a.api.usernameAvailable('zła nazwa ${_random(2)}'), isTrue);
      expect(
        await codeOf(
          () => a.api.updateProfile(const ProfileChange(username: 'zła nazwa')),
        ),
        ProfileErrorCodes.identity,
      );

      final renamed = '${a.username}-n';
      expect(
        (await a.api.updateProfile(ProfileChange(username: renamed))).username,
        renamed,
      );
    });

    test('e-mail i hasło: serwer żąda hasła, potem przyjmuje', () async {
      final a = await newUser('pw');
      final newEmail = 'nowy-${a.username}@example.com';
      await expectLater(
        a.api.updateProfile(ProfileChange(email: newEmail)),
        throwsA(
          isA<RcTwoFactorRequiredException>().having(
            (e) => e.method,
            'method',
            TwoFactorMethod.password,
          ),
        ),
      );
      await expectLater(
        a.api.updateProfile(
          ProfileChange(email: newEmail),
          twoFactor: TwoFactorCode.password('${a.password}x'),
        ),
        throwsA(
          isA<RcTwoFactorRequiredException>().having(
            (e) => e.invalidCode,
            'invalidCode',
            isTrue,
          ),
        ),
      );
      final changed = await a.api.updateProfile(
        ProfileChange(email: newEmail),
        twoFactor: TwoFactorCode.password(a.password),
      );
      expect(changed.email, newEmail);
      expect(changed.emailVerified, isFalse);

      expect(
        await codeOf(
          () => a.api.updateProfile(
            const ProfileChange(newPassword: 'abc'),
            twoFactor: TwoFactorCode.password(a.password),
          ),
        ),
        ProfileErrorCodes.passwordPolicy,
      );
      final next = _password();
      await a.api.updateProfile(
        ProfileChange(newPassword: next),
        twoFactor: TwoFactorCode.password(a.password),
      );
      // Bieżąca sesja zostaje, nowe hasło działa.
      expect((await a.api.profile()).username, a.username);
      final again = await server.login(
        baseUrl,
        user: a.username,
        password: next,
      );
      await DioRestApi(again).logout();
    });

    test('awatar: plik, zły adres, przywrócenie domyślnego', () async {
      final a = await newUser('av');
      await a.api.setAvatarFromFile(
        fileName: 'ja.png',
        length: _png.length,
        read: () => Stream.value(_png),
      );
      expect(
        await codeOf(
          () => a.api.setAvatarFromUrl(Uri.parse('http://127.0.0.1:1/a.png')),
        ),
        ProfileErrorCodes.invalidAvatarUrl,
      );
      await a.api.resetAvatar();
    });

    test('TOTP: włączenie, kody zapasowe, wyzwanie, wyłączenie', () async {
      final a = await newUser('totp');
      // Świeże konto bez 2FA jest zwolnione z drugiego składnika (research/01 §3.6).
      final setup = await a.api.enableTotp();
      expect(setup.url, startsWith('otpauth://totp/'));
      final good = int.parse(totp(setup.secret, DateTime.now()));
      final wrong = ((good + 500000) % 1000000).toString().padLeft(6, '0');
      expect(
        await codeOf(() => a.api.verifyTotp(wrong)),
        ProfileErrorCodes.invalidTotp,
      );
      final codes = await a.api.verifyTotp(totp(setup.secret, DateTime.now()));
      expect(codes, hasLength(12));
      expect((await a.api.profile()).totpEnabled, isTrue);
      expect(await a.api.backupCodesRemaining(), 12);

      // Teraz konto ma 2FA, więc zmiana e-maila i wyłączenie 2FA e-mail chcą kodu TOTP.
      await expectLater(
        a.api.disableEmailTwoFactor(),
        throwsA(
          isA<RcTwoFactorRequiredException>().having(
            (e) => e.method,
            'method',
            TwoFactorMethod.totp,
          ),
        ),
      );
      final email = await a.api.updateProfile(
        ProfileChange(email: 'totp-${a.username}@example.com'),
        twoFactor: TwoFactorCode.totp(totp(setup.secret, DateTime.now())),
      );
      expect(email.email, 'totp-${a.username}@example.com');
      await a.api.disableEmailTwoFactor(
        twoFactor: TwoFactorCode.totp(totp(setup.secret, DateTime.now())),
      );
      expect(
        await codeOf(a.api.enableEmailTwoFactor),
        ProfileErrorCodes.invalidUser,
        reason: 'adres po zmianie jest niepotwierdzony',
      );

      expect(
        await codeOf(() => a.api.regenerateBackupCodes(wrong)),
        ProfileErrorCodes.invalidTotp,
      );
      final fresh = await a.api.regenerateBackupCodes(
        totp(setup.secret, DateTime.now()),
      );
      expect(fresh, hasLength(12));
      expect(await a.api.disableTotp(wrong), isFalse);
      expect(await a.api.disableTotp(fresh.first), isTrue);
      expect((await a.api.profile()).totpEnabled, isFalse);
    });

    test('katalog: kanały, użytkownicy i zespoły ze stronami', () async {
      final a = await newUser('dir');
      final name = '${a.username}-kanal';
      final room = await a.api.createRoom(CreateRoomRequest(name: name));
      roomIds.add(room.id);

      final channels = await a.api.directory(
        DirectoryType.channels,
        text: name,
      );
      expect(channels.total, 1);
      expect((channels.entries.single as DirectoryRoom).name, name);

      final users = await a.api.directory(
        DirectoryType.users,
        text: a.username,
      );
      final me = users.entries.single as DirectoryUser;
      expect(me.username, a.username);
      expect(me.emails, isEmpty, reason: 'bez view-full-other-user-info');

      final asAdmin = DioRestApi(admin);
      clients.add(asAdmin);
      final adminView = await asAdmin.directory(
        DirectoryType.users,
        text: a.username,
      );
      expect((adminView.entries.single as DirectoryUser).emails, [
        '${a.username}@example.com',
      ]);

      final all = await a.api.directory(DirectoryType.users, count: 2);
      expect(all.entries, hasLength(2));
      expect(all.total, greaterThan(2));
      final second = await a.api.directory(
        DirectoryType.users,
        count: 2,
        offset: 2,
      );
      expect(
        second.entries
            .map((e) => e.id)
            .toSet()
            .intersection(all.entries.map((e) => e.id).toSet()),
        isEmpty,
      );
      final desc = await a.api.directory(
        DirectoryType.users,
        sort: const DirectorySort(
          DirectorySortField.username,
          ascending: false,
        ),
        count: 100,
      );
      final names = [
        for (final e in desc.entries) (e as DirectoryUser).username,
      ];
      expect(names, isNotEmpty);
      await a.api.directory(DirectoryType.teams);
    });

    test(
      'zaproszenie: utworzenie, sprawdzenie, użycie przez drugą osobę',
      () async {
        final a = await newUser('inv');
        final b = await newUser('inv');
        final room = await a.api.createRoom(
          CreateRoomRequest(name: '${a.username}-kanal'),
        );
        roomIds.add(room.id);
        final invite = await a.api.createInvite(room.id, days: 7, maxUses: 5);
        expect(invite.rid, room.id);
        expect(invite.url, contains(invite.id));
        expect(
          await codeOf(() => a.api.createInvite(room.id, days: 2)),
          AccountAccessErrorCodes.invalidDays,
        );
        expect(await server.validateInviteToken(baseUrl, invite.id), isTrue);
        expect(await server.validateInviteToken(baseUrl, 'nie-ma'), isFalse);

        final joined = await b.api.useInvite(invite.id);
        expect(joined.rid, room.id);
        expect(joined.type, RoomType.channel);
        expect(await b.api.subscription(room.id), isNotNull);
        expect(
          await codeOf(() => b.api.useInvite('nie-ma')),
          AccountAccessErrorCodes.invalidToken,
        );
      },
    );

    test('bez logowania: zasady haseł, reset, rejestracja', () async {
      final settings = await server.publicSettings(baseUrl);
      final policy = await server.passwordPolicy(baseUrl);
      expect(policy, PasswordPolicy.fromSettings(settings));

      await server.forgotPassword(baseUrl, 'nie-ma-${_random(4)}@example.com');

      final username = 'f5-reg-${_random(3)}';
      final password = _password();
      expect(
        await codeOf(
          () => server.register(
            baseUrl,
            RegistrationRequest(
              username: username,
              name: 'Rejestracja',
              email: '$username@example.com',
              password: 'abc',
            ),
          ),
        ),
        AccountAccessErrorCodes.passwordPolicy,
      );
      final user = await server.register(
        baseUrl,
        RegistrationRequest(
          username: username,
          name: 'Rejestracja',
          email: '$username@example.com',
          password: password,
        ),
      );
      userIds.add(user.id);
      expect(user.username, username);
      expect(user.active, isTrue);
      await expectLater(
        server.register(
          baseUrl,
          RegistrationRequest(
            username: username,
            name: 'Rejestracja',
            email: 'inny-$username@example.com',
            password: password,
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
      final session = await server.login(
        baseUrl,
        user: username,
        password: password,
      );
      await DioRestApi(session).logout();
    });
  });
}

/// Obraz PNG 1×1.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

String _random(int bytes) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Losowe hasło spełniające zasady serwera testowego.
String _password() => 'Aa1!${_random(8)}';

Future<Json> _raw(Session session, String endpoint, Json body) async {
  final response = await Dio().postUri<String>(
    apiUri(session.baseUrl, endpoint),
    data: jsonEncode(body),
    options: Options(
      responseType: ResponseType.plain,
      headers: {
        'content-type': 'application/json',
        'X-User-Id': session.userId,
        'X-Auth-Token': session.authToken,
      },
    ),
  );
  return jsonDecode(response.data!) as Json;
}
