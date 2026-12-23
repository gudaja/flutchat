/// Zmiana hasła i włączenie TOTP a bieżąca sesja, na żywym serwerze (przegląd f5-profil).
///
/// `RC_URL=… RC_ADMIN_PASSWORD=… flutter test -t live test/profile/session_live_test.dart`,
/// opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`). Bez zmiennych test jest pomijany.
///
/// Sprawdza, że po zmianie hasła z [ProfileCubit] i po potwierdzeniu TOTP z [TwoFactorCubit]:
/// * własny token REST nadal działa, a inne sesje tego konta serwer wylogował;
/// * połączenie DDP z tym samym tokenem się nie rozłącza i dalej dostaje zdarzenia;
/// * `UserPresence:away` z [RcRealtime.setActive] nie nadpisuje statusu ustawionego ręcznie.
///
/// Konto tymczasowe zakłada i usuwa administrator (usuwanie także po błędzie). Ustawień
/// serwera test nie zmienia.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/two_factor_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/rc_realtime.dart';
import 'package:rc_rest/rc_rest.dart';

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

/// Proste żądania REST z tokenem, bez treści odpowiedzi w wyjątkach.
final class _Raw {
  _Raw(this.base);

  final Uri base;
  final _client = HttpClient();

  Future<(int, Map<String, Object?>)> call(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String> headers = const {},
  }) async {
    final request = await _client.openUrl(method, base.resolve('api/v1/$path'));
    headers.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final json = text.isEmpty
        ? <String, Object?>{}
        : jsonDecode(text) as Map<String, Object?>;
    return (response.statusCode, json);
  }

  Future<Map<String, String>> login(String user, String password) async {
    final (status, json) = await call(
      'POST',
      'login',
      body: {'user': user, 'password': password},
    );
    if (status != HttpStatus.ok) throw HttpException('login: HTTP $status');
    final data = json['data']! as Map<String, Object?>;
    return {
      'X-User-Id': data['userId']! as String,
      'X-Auth-Token': data['authToken']! as String,
    };
  }

  /// Czy token nadal jest ważny (`me` bez 401).
  Future<bool> valid(Map<String, String> headers) async =>
      (await call('GET', 'me', headers: headers)).$1 == HttpStatus.ok;

  void close() => _client.close(force: true);
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';

  test(
    'zmiana hasła i TOTP zostawiają własną sesję REST i DDP, status ręczny zostaje',
    skip: url == null || adminPassword == null
        ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
        : null,
    () async {
      final serverApi = DioServerApi();
      addTearDown(serverApi.close);
      final base = (await serverApi.discover(url!)).baseUrl;
      final settings = await serverApi.publicSettings(base);
      final raw = _Raw(base);
      addTearDown(raw.close);

      // Konto tymczasowe od administratora; usuwane także po błędzie.
      final admin = await raw.login(adminUser, adminPassword!);
      final username = 'f5pp-${_random(4)}';
      var password = _password();
      addTearDown(() async {
        await raw.call(
          'POST',
          'users.delete',
          body: {'username': username},
          headers: admin,
        );
        await raw.call('POST', 'logout', headers: admin);
      });
      final (created, _) = await raw.call(
        'POST',
        'users.create',
        body: {
          'username': username,
          'name': 'F5 przegląd',
          'email': '$username@example.com',
          'password': password,
          'verified': true,
          'requirePasswordChange': false,
        },
        headers: admin,
      );
      expect(created, HttpStatus.ok);

      final session = await serverApi.login(
        base,
        user: username,
        password: password,
      );
      final rest = DioRestApi(session);
      addTearDown(rest.close);

      // DDP z tym samym tokenem co REST, jak w aplikacji.
      final realtime = DdpRealtime(session);
      final events = <RealtimeEvent>[];
      final statuses = <RealtimeStatus>[];
      final eventsSub = realtime.events.listen(events.add);
      final statusSub = realtime.statusChanges.listen(statuses.add);
      addTearDown(() async {
        await eventsSub.cancel();
        await statusSub.cancel();
        await realtime.stop();
      });
      realtime.start();
      await realtime.statusChanges
          .firstWhere((s) => s == RealtimeStatus.connected)
          .timeout(const Duration(seconds: 20));
      statuses.clear();

      /// DDP żyje: zmiana bio przez REST przychodzi zdarzeniem `userData`.
      Future<void> expectDdpAlive(String bio) async {
        events.clear();
        await rest.updateProfile(ProfileChange(bio: bio));
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while (!events.any(
          (e) => e is OwnUserChanged && e.diff['bio'] == bio,
        )) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Brak zdarzenia userData po zmianie bio ($bio)');
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(realtime.status, RealtimeStatus.connected);
      }

      await expectDdpAlive('przed');

      // 1. Zmiana hasła z ProfileCubit (serwer zawsze żąda potwierdzenia hasłem).
      final other = await raw.login(username, password);
      expect(await raw.valid(other), isTrue);
      final profile = ProfileCubit(
        rest: rest,
        events: realtime.events,
        settings: Stream.value(settings),
      );
      addTearDown(profile.close);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(profile.state.status, ProfileStatus.ready);
      final newPassword = _password();
      profile
        ..setNewPassword(newPassword)
        ..setConfirmPassword(newPassword);
      expect(await profile.save(), ProfileSaveResult.secondFactorRequired);
      expect(profile.state.secondFactor?.method, TwoFactorMethod.password);
      expect(
        await profile.confirmSecondFactor(password),
        ProfileSaveResult.saved,
      );
      password = newPassword;
      expect(await raw.valid(other), isFalse, reason: 'inna sesja wylogowana');
      expect((await rest.profile()).username, username, reason: 'własny REST');
      await expectDdpAlive('po zmianie hasła');
      expect(statuses, isNot(contains(RealtimeStatus.connecting)));

      // Częściowy zapis: serwer zapisuje opis, zanim odrzuci zajęty adres.
      final adminEmail = env['RC_ADMIN_EMAIL'];
      if (adminEmail != null && adminEmail.isNotEmpty) {
        profile
          ..setBio('częściowy')
          ..setEmail(adminEmail);
        expect(await profile.save(), ProfileSaveResult.secondFactorRequired);
        expect(
          await profile.confirmSecondFactor(password),
          ProfileSaveResult.failed,
        );
        expect(profile.state.failure?.code, ProfileErrorCodes.emailUnavailable);
        expect((await rest.profile()).bio, 'częściowy');
        if (profile.state.profile?.bio != 'częściowy') {
          await profile.stream
              .firstWhere((s) => s.profile?.bio == 'częściowy')
              .timeout(const Duration(seconds: 10));
        }
        expect(profile.state.change.bio, isNull);
        profile.discard();
      }

      // 2. Włączenie TOTP z TwoFactorCubit.
      final other2 = await raw.login(username, password);
      final twoFactor = TwoFactorCubit(
        rest: rest,
        events: realtime.events,
        settings: Stream.value(settings),
      );
      addTearDown(twoFactor.close);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (TwoFactorSettings.of(settings).totp) {
        await twoFactor.startTotp();
        if (twoFactor.state.secondFactor != null) {
          await twoFactor.confirmSecondFactor(password);
        }
        final setup = twoFactor.state.setup;
        expect(setup, isNotNull);
        await twoFactor.verifyTotp(totp(setup!.secret, DateTime.now()));
        expect(twoFactor.state.failure, isNull);
        // Odczyt profilu po potwierdzeniu może zastąpić nowszy, wywołany zdarzeniem `userData`.
        if (!twoFactor.state.totpEnabled) {
          await twoFactor.stream
              .firstWhere((s) => s.totpEnabled)
              .timeout(const Duration(seconds: 10));
        }
        expect(twoFactor.state.backupCodes, hasLength(12));
        expect(await raw.valid(other2), isFalse, reason: 'inna sesja');
        expect((await rest.profile()).totpEnabled, isTrue);
        await expectDdpAlive('po TOTP');
        expect(statuses, isNot(contains(RealtimeStatus.connecting)));
      }

      // 3. Status ręczny „zajęty” zostaje mimo `UserPresence:away`; „dostępny” przechodzi
      // w „nieobecny”.
      Future<String?> status() async {
        final (code, json) = await raw.call(
          'GET',
          'users.info?username=$username',
          headers: admin,
        );
        expect(code, HttpStatus.ok);
        return (json['user']! as Map<String, Object?>)['status'] as String?;
      }

      Future<void> waitStatus(String expected) async {
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (await status() != expected) {
          if (DateTime.now().isAfter(deadline)) {
            fail('Status ${await status()}, oczekiwany $expected');
          }
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }

      await rest.setStatus(UserPresence.busy);
      await waitStatus('busy');
      realtime.setActive(active: false);
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(await status(), 'busy');
      realtime.setActive(active: true);
      await rest.setStatus(UserPresence.online);
      await waitStatus('online');
      realtime.setActive(active: false);
      await waitStatus('away');
      realtime.setActive(active: true);
      await waitStatus('online');
    },
  );
}
