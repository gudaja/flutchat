/// Cubity zadania f5-profil na żywym serwerze: rejestracja, profil, TOTP, katalog,
/// reset hasła i zaproszenie.
///
/// `RC_URL=… RC_ADMIN_PASSWORD=… flutter test -t live test/profile/profile_live_test.dart`,
/// opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`). Bez zmiennych test jest pomijany.
/// Konto zakłada sam test przez rejestrację publiczną (ustawienie serwera); jeśli serwer
/// jej nie ma, test kończy się pominięciem. Administrator tylko usuwa tymczasowe konto na
/// końcu (także po błędzie). Ustawień serwera test nie zmienia.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/account_access/password_reset_cubit.dart';
import 'package:flutchat/src/account_access/registration_cubit.dart';
import 'package:flutchat/src/catalog/catalog_cubit.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/two_factor_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/room_admin_fakes.dart' show FakePermissions;
import '../login/totp.dart';

String _random(int bytes) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Hasło spełniające typowe zasady (długość, klasy znaków, bez powtórzeń).
String _password() {
  while (true) {
    final candidate = 'Qx7!${_random(10)}Zk';
    if (!RegExp(r'(.)\1{2,}').hasMatch(candidate)) return candidate;
  }
}

Future<void> _adminDelete(
  Uri base,
  String user,
  String password,
  String username,
) async {
  final client = HttpClient();
  try {
    Future<Map<String, Object?>> post(
      String path,
      Map<String, Object?> body, [
      Map<String, String> headers = const {},
    ]) async {
      final request = await client.postUrl(base.resolve('api/v1/$path'));
      request.headers.contentType = ContentType.json;
      headers.forEach(request.headers.set);
      request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      // Bez treści odpowiedzi w wyjątku: mogłaby zawierać dane konta.
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('$path: HTTP ${response.statusCode}');
      }
      return text.isEmpty ? {} : jsonDecode(text) as Map<String, Object?>;
    }

    final login = await post('login', {'user': user, 'password': password});
    final data = login['data']! as Map<String, Object?>;
    final headers = {
      'X-User-Id': data['userId']! as String,
      'X-Auth-Token': data['authToken']! as String,
    };
    try {
      await post('users.delete', {'username': username}, headers);
    } on HttpException {
      // Konta nie ma (rejestracja się nie udała).
    }
    await post('logout', {}, headers);
  } finally {
    client.close();
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';

  test(
    'rejestracja, profil, TOTP, katalog, reset hasła, zaproszenie',
    skip: url == null || adminPassword == null
        ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
        : null,
    () async {
      final serverApi = DioServerApi();
      addTearDown(serverApi.close);
      final base = (await serverApi.discover(url!)).baseUrl;
      final settings = await serverApi.publicSettings(base);
      if (RegistrationSettings.of(settings).mode != RegistrationMode.public) {
        markTestSkipped('Serwer nie ma rejestracji publicznej');
        return;
      }

      final username = 'f5-live-${_random(4)}';
      final password = _password();
      addTearDown(
        () => _adminDelete(base, adminUser, adminPassword!, username),
      );

      // Rejestracja (KS-07) i logowanie nowym kontem.
      Session? session;
      final registration = RegistrationCubit(
        api: serverApi,
        baseUrl: base,
        settings: settings,
        onSession: (value) async => session = value,
      );
      addTearDown(registration.close);
      registration
        ..setName('F5 Live')
        ..setUsername(username)
        ..setEmail('$username@example.com')
        ..setPassword(password)
        ..setConfirmPassword(password)
        ..setReason('test');
      expect(registration.state.invalidFields, isEmpty);
      await registration.submit();
      expect(registration.state.failure, isNull);
      expect(registration.state.outcome, RegistrationOutcome.signedIn);
      expect(session?.me.username, username);
      final rest = DioRestApi(session!);
      addTearDown(rest.close);

      // Druga próba z tą samą nazwą: odmowa bez kodu rozpoznana.
      final again = RegistrationCubit(
        api: serverApi,
        baseUrl: base,
        settings: settings,
        onSession: (_) async {},
      );
      addTearDown(again.close);
      again
        ..setName('F5 Live')
        ..setUsername(username)
        ..setEmail('inny-$username@example.com')
        ..setPassword(password)
        ..setConfirmPassword(password)
        ..setReason('test');
      await again.submit();
      expect(again.state.error, RegistrationError.usernameTaken);

      // Profil (PRF-03): bio i pseudonim bez drugiego składnika.
      final profile = ProfileCubit(
        rest: rest,
        events: const Stream.empty(),
        settings: Stream.value(settings),
      );
      addTearDown(profile.close);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(profile.state.status, ProfileStatus.ready);
      expect(profile.state.profile?.username, username);
      profile
        ..setBio('Opis z testu')
        ..setNickname('f5');
      expect(await profile.save(), ProfileSaveResult.saved);
      expect(profile.state.profile?.bio, 'Opis z testu');
      expect(profile.state.profile?.nickname, 'f5');

      // TOTP (PRF-07): świeże konto bez 2FA włącza bez drugiego składnika.
      final twoFactor = TwoFactorCubit(
        rest: rest,
        settings: Stream.value(settings),
      );
      addTearDown(twoFactor.close);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (TwoFactorSettings.of(settings).totp) {
        expect(twoFactor.state.canEnableTotp, isTrue);
        await twoFactor.startTotp();
        final setup = twoFactor.state.setup;
        expect(setup?.url, startsWith('otpauth://'));
        await twoFactor.verifyTotp(totp(setup!.secret, DateTime.now()));
        expect(twoFactor.state.failure, isNull);
        expect(twoFactor.state.totpEnabled, isTrue);
        final codes = twoFactor.state.backupCodes!;
        expect(codes, hasLength(12));
        expect(twoFactor.state.remainingCodes, 12);
        twoFactor.acknowledgeCodes();
        await twoFactor.disableTotp('000000');
        expect(twoFactor.state.invalidCode, isTrue);
        await twoFactor.disableTotp(codes.first);
        expect(twoFactor.state.totpEnabled, isFalse);
      }

      // Katalog (SRCH-03): własne konto wśród użytkowników.
      final catalog = CatalogCubit(
        rest: rest,
        permissions: FakePermissions(),
        userRoles: const ['user'],
        type: DirectoryType.users,
      );
      addTearDown(catalog.close);
      catalog.setText(username);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(catalog.state.failure, isNull);
      expect(
        catalog.state.entries.whereType<DirectoryUser>().map((u) => u.username),
        contains(username),
      );

      // Reset hasła (KS-08): nieznany adres też daje „wysłano”.
      final reset = PasswordResetCubit(
        api: serverApi,
        baseUrl: base,
        settings: settings,
        email: 'nikt-${_random(4)}@example.com',
      );
      addTearDown(reset.close);
      if (reset.state.status != PasswordResetStatus.unavailable) {
        await reset.send();
        expect(reset.state.status, PasswordResetStatus.sent);
      }

      // Zaproszenie (KS-09): nieistniejący token na znanym serwerze.
      final invite = InviteAcceptCubit(
        api: serverApi,
        link: parseInviteLink(
          '$base/invite/brak${_random(3)}',
          knownServers: [base],
        )!,
      );
      addTearDown(invite.close);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(invite.state.status, InviteAcceptStatus.invalid);
    },
  );
}
