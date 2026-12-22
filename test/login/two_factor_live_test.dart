/// Logowanie z kodem TOTP na żywym serwerze: zły kod, potem dobry.
///
/// `RC_URL=… RC_ADMIN_PASSWORD=… flutter test -t live test/login/two_factor_live_test.dart`,
/// opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`). Bez zmiennych test jest pomijany.
/// Administrator zakłada tymczasowego użytkownika, użytkownik sam włącza sobie TOTP, a na
/// końcu (także po błędzie) administrator go usuwa. Ustawień serwera test nie zmienia.
@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/login/login_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import 'totp.dart';

/// Minimalny klient REST na konto (administratora albo użytkownika tymczasowego).
final class _Rest {
  _Rest._(this._base, this._userId, this._token);

  static Future<_Rest> login(String base, String user, String password) async {
    final data = await _call(
      base,
      'POST',
      'login',
      body: {'user': user, 'password': password},
    );
    final auth = data['data']! as Map<String, Object?>;
    return _Rest._(
      base,
      auth['userId']! as String,
      auth['authToken']! as String,
    );
  }

  final String _base;
  final String _userId;
  final String _token;

  Future<Map<String, Object?>> post(String path, Map<String, Object?> body) =>
      _call(
        _base,
        'POST',
        path,
        body: body,
        headers: {'X-User-Id': _userId, 'X-Auth-Token': _token},
      );

  Future<void> logout() async {
    try {
      await post('logout', {});
    } on HttpException {
      // Wylogowanie to tylko porządek: token i tak wygaśnie.
    }
  }

  static Future<Map<String, Object?>> _call(
    String base,
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String> headers = const {},
  }) async {
    final client = HttpClient();
    try {
      final request = await client.openUrl(
        method,
        Uri.parse('$base/api/v1/$path'),
      );
      request.headers.contentType = ContentType.json;
      headers.forEach(request.headers.set);
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        // Bez treści odpowiedzi: mogłaby zawierać dane konta.
        throw HttpException('$path: HTTP ${response.statusCode}');
      }
      return text.isEmpty ? {} : jsonDecode(text) as Map<String, Object?>;
    } finally {
      client.close();
    }
  }
}

String _random(int bytes) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';

  test(
    'TOTP: logowanie prosi o kod, zły kod odrzuca, dobry wpuszcza',
    skip: url == null || adminPassword == null
        ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
        : null,
    () async {
      final serverApi = DioServerApi();
      final base = (await serverApi.discover(url!)).baseUrl;
      final baseText = base.toString();

      final admin = await _Rest.login(baseText, adminUser, adminPassword!);
      addTearDown(admin.logout);

      final username = 'f2-2fa-${_random(4)}';
      final password = _random(16);
      final created = await admin.post('users.create', {
        'username': username,
        'email': '$username@example.com',
        'name': 'Test 2FA',
        'password': password,
        'verified': true,
        'requirePasswordChange': false,
        'sendWelcomeEmail': false,
      });
      final userId =
          (created['user']! as Map<String, Object?>)['_id']! as String;
      // Sprzątanie od razu po utworzeniu, więc działa także po błędzie dalej.
      addTearDown(() async {
        await admin.post('users.delete', {'userId': userId});
      });

      // Świeży użytkownik bez metod 2FA może włączyć TOTP bez kodu (research 01 §3.5).
      final user = await _Rest.login(baseText, username, password);
      final secret =
          (await user.post('users.enableTotp', {}))['secret']! as String;
      await user.post('users.validateTotp', {
        'code': totp(secret, DateTime.now()),
      });

      Session? opened;
      final cubit = LoginCubit(
        serverApi,
        baseUrl: base,
        onSession: (session) async {
          opened = session;
          return true;
        },
      );
      addTearDown(cubit.close);

      await cubit.submit(user: username, password: password);
      expect(cubit.state.step, LoginStep.twoFactor);
      expect(cubit.state.method, TwoFactorMethod.totp);
      expect(cubit.state.failure, isNull);

      // Kod z drugiej połowy zakresu: nie trafi w okno tolerancji serwera.
      final good = int.parse(totp(secret, DateTime.now()));
      final wrong = ((good + 500000) % 1000000).toString().padLeft(6, '0');
      await cubit.submitCode(wrong);
      expect(cubit.state.step, LoginStep.twoFactor);
      expect(cubit.state.failure, const Failure(FailureKind.invalidCode));
      expect(opened, isNull);

      await cubit.submitCode(totp(secret, DateTime.now()));
      expect(cubit.state.step, LoginStep.done);
      expect(opened?.me.username, username);
      expect(opened?.userId, userId);
    },
  );
}
