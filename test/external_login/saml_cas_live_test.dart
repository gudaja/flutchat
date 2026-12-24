/// SAML i CAS na żywym serwerze Rocket.Chat 9.1 z własnym dostawcą
/// (`test/helpers/fake_saml_cas_idp.py`, uruchamiany przez test).
///
/// ```
/// RC_URL=http://127.0.0.1:3200 RC_ADMIN_PASSWORD=… RC_SSO_SETTINGS=1 \
///   RC_DOCKER_GATEWAY=172.20.0.1 flutter test -t live test/external_login/saml_cas_live_test.dart
/// ```
///
/// Opcjonalnie `RC_ADMIN_USER` (domyślnie `rcadmin`). Test ZMIENIA ustawienia `SAML_Custom_Default*`
/// i `CAS_*` serwera, więc działa tylko z `RC_SSO_SETTINGS=1` (tylko na serwerze jednorazowym);
/// na końcu, także po błędzie, przywraca wartości sprzed testu i usuwa konta, które logowanie
/// mogłoby założyć. `RC_DOCKER_GATEWAY`: adres gospodarza widziany z kontenera serwera (brama sieci
/// dockera); bilet CAS sprawdza sam serwer, więc dostawca nasłuchuje też tam.
///
/// Co sprawdza (Rocket.Chat 9.1.2 bez licencji, jak serwer testowy):
/// * SAML: nawet włączony i ustawiony na działającego dostawcę nie istnieje — moduł licencji
///   `saml-enterprise` wyłącza listener `/_saml` (404), listę dostawców (`settings.oauth` bez
///   `saml`, więc aplikacja nie pokazuje przycisku) i handler `login` (401). Dostawca nie dostaje
///   żadnego żądania.
/// * CAS: serwer przyjmuje bilet na `/_cas/<token>`, ale sprawdza go tylko po https z zaufanym
///   certyfikatem (`@rocket.chat/cas-validate`); z dostawcą testowym (podpis własny) strona kończy
///   się bez tokenu. Token z adresu `/_cas/<token>` nie loguje (`login {cas}` → 401): serwer
///   zapisuje sesję pod nowym losowym tokenem i oddaje go tylko `window.opener`. Aplikacja nie
///   pokazuje więc przycisku CAS, tylko informację, i nie otwiera okna.
@Tags(['live'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:webcrypto/webcrypto.dart';

import '../helpers/external_login_fakes.dart';

/// Minimalny klient REST administratora (ustawienia, licencja, konta).
final class _Admin {
  _Admin._(this._base, this._userId, this._token, this._passwordDigest);

  static Future<_Admin> login(String base, String user, String password) async {
    final data = await _call(
      base,
      'POST',
      'login',
      body: {'user': user, 'password': password},
    );
    final auth = data['data']! as Map<String, Object?>;
    final digest = await Hash.sha256.digestBytes(utf8.encode(password));
    return _Admin._(
      base,
      auth['userId']! as String,
      auth['authToken']! as String,
      [for (final b in digest) b.toRadixString(16).padLeft(2, '0')].join(),
    );
  }

  final String _base;
  final String _userId;
  final String _token;

  /// Zmiana ustawień wymaga potwierdzenia hasłem (2FA `password`: SHA-256 hasła).
  final String _passwordDigest;

  Map<String, String> get _auth => {
    'X-User-Id': _userId,
    'X-Auth-Token': _token,
  };

  Future<Object?> setting(String id) async =>
      (await _call(_base, 'GET', 'settings/$id', headers: _auth))['value'];

  Future<void> setSetting(String id, Object? value) => _call(
    _base,
    'POST',
    'settings/$id',
    body: {'value': value},
    headers: {
      ..._auth,
      'x-2fa-code': _passwordDigest,
      'x-2fa-method': 'password',
    },
  );

  Future<List<Object?>> licenseModules() async {
    final data = await _call(_base, 'GET', 'licenses.info', headers: _auth);
    final license = data['license']! as Map<String, Object?>;
    return license['activeModules']! as List<Object?>;
  }

  /// Usuwa konto [username], jeśli istnieje.
  Future<bool> deleteUser(String username) async {
    final Map<String, Object?> info;
    try {
      info = await _call(
        _base,
        'GET',
        'users.info?username=${Uri.encodeQueryComponent(username)}',
        headers: _auth,
      );
    } on HttpException {
      return false;
    }
    final user = info['user']! as Map<String, Object?>;
    await _call(
      _base,
      'POST',
      'users.delete',
      body: {'userId': user['_id']},
      headers: _auth,
    );
    return true;
  }

  Future<void> logout() async {
    try {
      await _call(_base, 'POST', 'logout', body: {}, headers: _auth);
    } on HttpException {
      // Token i tak wygaśnie.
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

/// Dostawca SAML/CAS z `fake_saml_cas_idp.py` w osobnym procesie.
final class _Idp {
  _Idp._(this._process, this.info);

  static Future<_Idp> start(List<String> args) async {
    final process = await Process.start('python3', [
      '-I',
      'test/helpers/fake_saml_cas_idp.py',
      ...args,
      '--max-seconds',
      '170',
    ]);
    unawaited(process.stderr.drain<void>());
    final line = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 20));
    return _Idp._(process, jsonDecode(line) as Map<String, Object?>);
  }

  final Process _process;
  final Map<String, Object?> info;

  String url(String key) => info[key]! as String;

  Future<List<Map<String, Object?>>> events() async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse('${url('http')}/_events'));
      final response = await request.close();
      final list = jsonDecode(
        await response.transform(utf8.decoder).join(),
      ) as List<Object?>;
      return list.cast<Map<String, Object?>>();
    } finally {
      client.close();
    }
  }

  Future<void> stop() async {
    _process.kill();
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }
}

/// Odpowiedź bez przechodzenia za przekierowaniem.
Future<({int status, String? location, String body})> _fetch(
  Uri url, {
  String? form,
}) async {
  final client = HttpClient();
  try {
    final request = form == null
        ? await client.getUrl(url)
        : await client.postUrl(url);
    request.followRedirects = false;
    if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      final bytes = utf8.encode(form);
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    return (
      status: response.statusCode,
      location: response.headers.value(HttpHeaders.locationHeader),
      body: await response.transform(utf8.decoder).join(),
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final adminPassword = env['RC_ADMIN_PASSWORD'];
  final adminUser = env['RC_ADMIN_USER'] ?? 'rcadmin';
  final gateway = env['RC_DOCKER_GATEWAY'];
  final skip = url == null || adminPassword == null
      ? 'Brak RC_URL albo RC_ADMIN_PASSWORD'
      : env['RC_SSO_SETTINGS'] != '1'
      ? 'Test zmienia ustawienia SAML i CAS serwera: tylko z RC_SSO_SETTINGS=1'
      : null;

  late Uri base;
  late _Admin admin;
  late _Idp idp;
  late DioExternalAuthApi api;
  final saved = <String, Object?>{};

  Future<void> set(String id, Object? value) async {
    if (!saved.containsKey(id)) saved[id] = await admin.setting(id);
    await admin.setSetting(id, value);
  }

  Future<List<String>> oauthServices() async => [
    for (final record in await api.loginServices(base))
      if (record['service'] case final String service) service,
  ];

  setUpAll(() async {
    if (skip != null) return;
    final serverApi = DioServerApi();
    base = (await serverApi.discover(url!)).baseUrl;
    serverApi.close();
    api = DioExternalAuthApi();
    admin = await _Admin.login(
      base.toString().replaceFirst(RegExp(r'/$'), ''),
      adminUser,
      adminPassword!,
    );
    idp = await _Idp.start([
      '--tls',
      if (gateway != null) ...['--also-bind', gateway],
    ]);
  });

  tearDownAll(() async {
    if (skip != null) return;
    final problems = <String>[];
    for (final MapEntry(:key, :value) in saved.entries) {
      try {
        await admin.setSetting(key, value);
        if (await admin.setting(key) != value) problems.add(key);
      } on HttpException {
        problems.add(key);
      }
    }
    for (final username in ['f32samltest', 'f32castest']) {
      await admin.deleteUser(username);
    }
    await admin.logout();
    await idp.stop();
    api.close();
    expect(problems, isEmpty, reason: 'nieprzywrócone ustawienia');
  });

  test(
    'SAML bez modułu saml-enterprise: brak usługi, /_saml 404, login 401',
    skip: skip,
    () async {
      if ((await admin.licenseModules()).contains('saml-enterprise')) {
        markTestSkipped(
          'serwer ma moduł saml-enterprise: test opisuje serwer bez licencji',
        );
        return;
      }
      await set('SAML_Custom_Default_provider', 'f32idp');
      await set('SAML_Custom_Default_entry_point', idp.url('samlEntryPoint'));
      await set(
        'SAML_Custom_Default_issuer',
        base.resolve('_saml/metadata/f32idp').toString(),
      );
      await set('SAML_Custom_Default_cert', idp.url('certPem'));
      await set('SAML_Custom_Default', true);
      // Serwer przeładowuje dostawców z opóźnieniem (debounce 500 ms).
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(await admin.setting('SAML_Custom_Default'), isTrue);

      expect(await oauthServices(), isNot(contains('saml')));
      final c = ExternalLoginCubit(
        api: api,
        authenticator: FakeWebAuthenticator(),
        baseUrl: base,
        onSession: (_) async => true,
        restFor: DioRestApi.new,
      );
      addTearDown(c.close);
      await c.loadServices();
      expect(
        c.state.services.where((s) => s.kind == LoginServiceKind.saml),
        isEmpty,
      );

      final token = randomToken(loginStateLength);
      final authorize = await _fetch(
        base.resolve('_saml/authorize/f32idp/$token?loginClient=desktop'),
      );
      expect(authorize.status, HttpStatus.notFound);
      expect(authorize.location, isNull);
      expect(
        (await idp.events()).where((e) => '${e['event']}'.startsWith('saml')),
        isEmpty,
      );
      await expectLater(
        api.loginWithCredential(base, {'saml': true, 'credentialToken': token}),
        throwsA(isA<RcUnauthorizedException>()),
      );
    },
  );

  test(
    'CAS: przycisku nie ma; bilet przyjęty, ale token tylko dla window.opener',
    skip: skip,
    () async {
      final validation = gateway == null
          ? idp.url('casBaseUrl')
          : '${(idp.info['httpsExtra']! as List<Object?>).first}/cas';
      await set('CAS_enabled', true);
      await set('CAS_login_url', idp.url('casLoginUrl'));
      await set('CAS_base_url', validation);
      await set('CAS_version', '2.0');
      for (var i = 0; i < 40; i++) {
        if ((await oauthServices()).contains('cas')) break;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(await oauthServices(), contains('cas'));

      // Aplikacja: informacja zamiast przycisku, okno się nie otwiera.
      final browser = FakeWebAuthenticator();
      final c = ExternalLoginCubit(
        api: api,
        authenticator: browser,
        baseUrl: base,
        onSession: (_) async => true,
        restFor: DioRestApi.new,
      );
      addTearDown(c.close);
      await c.loadServices();
      final cas = c.state.services.singleWhere(
        (s) => s.kind == LoginServiceKind.cas,
      );
      expect(startsInApp(cas), isFalse);
      await c.start(cas);
      expect(browser.opened, isEmpty);

      // To, co robi okno CAS klienta web (`openCASLoginPopup.ts`): CAS z adresem powrotu
      // `<origin>/_cas/<token>`, logowanie, powrót z biletem na serwer.
      final token = randomToken(17);
      final service = base.resolve('_cas/$token').toString();
      final login = Uri.parse(idp.url('casLoginUrl'));
      final page = await _fetch(
        login.replace(queryParameters: {'service': service}),
      );
      expect(page.status, HttpStatus.ok);
      final ticket = await _fetch(
        login,
        form: Uri(
          queryParameters: {'service': service, 'username': 'f32castest'},
        ).query,
      );
      expect(ticket.status, HttpStatus.found);
      final back = Uri.parse(ticket.location!);
      expect(back.queryParameters['ticket'], startsWith('ST-'));
      final returned = await _fetch(
        base.replace(path: back.path, query: back.query),
      );
      expect(returned.status, HttpStatus.ok);
      // Bez tokenu: serwer sprawdza bilet tylko po https z zaufanym certyfikatem
      // („self-signed certificate” albo „Only https CAS servers are supported” w logu serwera).
      expect(returned.body, isNot(contains('data-rc-cas-token')));
      expect(returned.body, contains('window.close()'));
      if (gateway != null) {
        // Serwer dotarł do dostawcy i przerwał uścisk TLS.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(
          (await idp.events()).map((e) => e['event']),
          contains('tls-handshake-failed'),
        );
      }
      // Token z adresu `/_cas/<token>` nie jest tokenem logowania.
      await expectLater(
        api.loginWithCredential(base, {
          'cas': {'credentialToken': token},
        }),
        throwsA(isA<RcUnauthorizedException>()),
      );
    },
  );
}
