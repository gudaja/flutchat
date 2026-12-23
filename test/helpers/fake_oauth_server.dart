import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:rc_core/rc_core.dart';

/// Atrapa logowania OAuth na lokalnych portach, tylko do testów:
///
/// * „serwer Rocket.Chat” odtwarza przepływ Passport z 9.1.2 (`configureOAuthServices.ts`,
///   `passportOAuthCallback.ts`, `useOAuthLogin.ts`): `/oauth/<dostawca>?loginClient=…` →
///   dostawca (z `state` i PKCE S256) → `/_oauth/<dostawca>` (sprawdza `state`, wymienia kod
///   z `code_verifier`) → `/home?loginCode=…&loginClient=…` → `rocketchat://auth?host&token&userId`.
///   Ostatni krok w prawdziwym serwerze robi JavaScript strony `/home` (`loginCode.redeem`
///   i `window.location`); atrapa odpowiada od razu przekierowaniem 302.
/// * dostawca OAuth: `/authorize` (zgoda bez pytania), `/token` (kod jednorazowy, PKCE),
///   `/user`.
///
/// `/api/…` „serwera” odpowiada [api] albo, gdy podano [proxyApiTo], idzie do prawdziwego
/// serwera (wtedy wymiana tokenu działa na żywym Rocket.Chat).
class FakeOAuthServers {
  FakeOAuthServers._(
    this._rc,
    this._provider,
    this.issueToken,
    this.api,
    this.proxyApiTo,
  );

  /// [issueToken] daje token sesji i id użytkownika, które „serwer” poda w linku powrotu.
  static Future<FakeOAuthServers> start({
    required Future<({String token, String userId})> Function() issueToken,
    FutureOr<Object?> Function(HttpRequest request, Object? body)? api,
    Uri? proxyApiTo,
  }) async {
    final rc = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final provider = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final servers = FakeOAuthServers._(
      rc,
      provider,
      issueToken,
      api,
      proxyApiTo,
    );
    rc.listen(servers._handleRc);
    provider.listen(servers._handleProvider);
    return servers;
  }

  final HttpServer _rc;
  final HttpServer _provider;
  final Future<({String token, String userId})> Function() issueToken;
  final FutureOr<Object?> Function(HttpRequest request, Object? body)? api;
  final Uri? proxyApiTo;

  static const providerName = 'atrapa';
  static const _clientId = 'flutchat-test';
  static const _clientSecret = 'sekret-klienta';

  final _random = Random.secure();
  final _sessions = <String, _OAuthSession>{};
  final _codes = <String, String>{};
  final _loginCodes = <String, ({String token, String userId})>{};

  /// Ścieżki „serwera” w kolejności żądań (do sprawdzenia drogi w teście).
  final rcPaths = <String>[];

  /// Gdy ustawione, dostawca zwraca błąd zamiast kodu (odmowa zgody).
  bool denyConsent = false;

  Uri get rcUrl => Uri.parse('http://127.0.0.1:${_rc.port}');
  Uri get providerUrl => Uri.parse('http://127.0.0.1:${_provider.port}');

  Future<void> close() async {
    await _rc.close(force: true);
    await _provider.close(force: true);
  }

  String _token(int bytes) => base64Url
      .encode(List.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  Future<void> _handleRc(HttpRequest request) async {
    final path = request.uri.path;
    rcPaths.add(path);
    try {
      if (path.startsWith('/api/')) {
        await _api(request);
      } else if (path == '/oauth/$providerName') {
        _startOAuth(request);
      } else if (path == '/_oauth/$providerName') {
        await _oauthCallback(request);
      } else if (path == '/home') {
        _home(request);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
    } on Object catch (error) {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.write('$error');
    }
    await request.response.close();
  }

  void _startOAuth(HttpRequest request) {
    final loginClient = request.uri.queryParameters['loginClient'];
    final sid = _token(16);
    final verifier = _token(32);
    final state = _token(16);
    _sessions[sid] = _OAuthSession(
      state: state,
      verifier: verifier,
      loginClient: loginClient == 'mobile' || loginClient == 'desktop'
          ? loginClient
          : null,
    );
    final challenge = _s256(verifier);
    request.response.cookies.add(Cookie('oauth', sid)..httpOnly = true);
    _redirect(
      request,
      providerUrl.replace(
        path: '/authorize',
        queryParameters: {
          'client_id': _clientId,
          'redirect_uri': '$rcUrl/_oauth/$providerName',
          'response_type': 'code',
          'state': state,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
        },
      ),
    );
  }

  Future<void> _oauthCallback(HttpRequest request) async {
    final sid = request.cookies
        .where((c) => c.name == 'oauth')
        .map((c) => c.value)
        .firstOrNull;
    final session = sid == null ? null : _sessions.remove(sid);
    final params = request.uri.queryParameters;
    if (session == null ||
        params['state'] != session.state ||
        params['code'] == null) {
      _redirect(
        request,
        rcUrl.replace(
          path: '/home',
          queryParameters: {'oauthError': 'error-oauth-login-failed'},
        ),
      );
      return;
    }
    // Wymiana kodu u dostawcy z weryfikatorem PKCE.
    final client = HttpClient();
    try {
      final tokenRequest = await client.postUrl(
        providerUrl.replace(path: '/token'),
      );
      tokenRequest.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      tokenRequest.write(
        Uri(
          queryParameters: {
            'grant_type': 'authorization_code',
            'code': params['code'],
            'code_verifier': session.verifier,
            'client_id': _clientId,
            'client_secret': _clientSecret,
            'redirect_uri': '$rcUrl/_oauth/$providerName',
          },
        ).query,
      );
      final tokenResponse = await tokenRequest.close();
      final body = await tokenResponse.transform(utf8.decoder).join();
      if (tokenResponse.statusCode != 200) {
        _redirect(
          request,
          rcUrl.replace(
            path: '/home',
            queryParameters: {'oauthError': 'error-oauth-login-failed'},
          ),
        );
        return;
      }
      final accessToken =
          (jsonDecode(body) as Map<String, Object?>)['access_token']!;
      final userRequest = await client.getUrl(
        providerUrl.replace(path: '/user'),
      );
      userRequest.headers.set('authorization', 'Bearer $accessToken');
      final userResponse = await userRequest.close();
      await userResponse.drain<void>();
      if (userResponse.statusCode != 200) {
        throw StateError('dostawca nie zwrócił użytkownika');
      }
    } finally {
      client.close(force: true);
    }
    final loginCode = _token(48);
    _loginCodes[loginCode] = await issueToken();
    _redirect(
      request,
      rcUrl.replace(
        path: '/home',
        queryParameters: {
          'loginCode': loginCode,
          'loginClient': ?session.loginClient,
        },
      ),
    );
  }

  void _home(HttpRequest request) {
    final params = request.uri.queryParameters;
    final issued = _loginCodes.remove(params['loginCode']);
    final client = params['loginClient'];
    if (issued == null || (client != 'mobile' && client != 'desktop')) {
      // Strona logowania serwera z komunikatem błędu: użytkownik musi zamknąć okno.
      request.response.headers.contentType = ContentType.html;
      request.response.write('<html><body>Login</body></html>');
      return;
    }
    // buildAuthDeeplinkURL: rocketchat://auth?host=${origin}&token=…&userId=…
    request.response.statusCode = HttpStatus.found;
    request.response.headers.set(
      'location',
      'rocketchat://auth?host=$rcUrl&token=${issued.token}&userId=${issued.userId}',
    );
  }

  Future<void> _api(HttpRequest request) async {
    final bytes = await request.fold<List<int>>([], (a, b) => a..addAll(b));
    final proxy = proxyApiTo;
    if (proxy != null) {
      final client = HttpClient();
      try {
        final upstream = await client.openUrl(
          request.method,
          proxy.replace(path: request.uri.path, query: request.uri.query),
        );
        for (final name in ['content-type', 'x-user-id', 'x-auth-token']) {
          final value = request.headers.value(name);
          if (value != null) upstream.headers.set(name, value);
        }
        upstream.add(bytes);
        final response = await upstream.close();
        request.response.statusCode = response.statusCode;
        request.response.headers.contentType = response.headers.contentType;
        await response.pipe(request.response);
      } finally {
        client.close();
      }
      return;
    }
    final text = utf8.decode(bytes);
    final body = text.isEmpty ? null : jsonDecode(text);
    final result = await api?.call(request, body);
    final (status, json) = switch (result) {
      (final int s, final Object? j) => (s, j),
      null => (404, {'success': false, 'error': 'Not found'}),
      final Object? j => (200, j),
    };
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(json));
  }

  Future<void> _handleProvider(HttpRequest request) async {
    final params = request.uri.queryParameters;
    switch (request.uri.path) {
      case '/authorize':
        final redirect = Uri.parse(params['redirect_uri'] ?? '');
        if (params['client_id'] != _clientId ||
            redirect.toString() != '$rcUrl/_oauth/$providerName' ||
            params['code_challenge_method'] != 'S256' ||
            params['state'] == null) {
          request.response.statusCode = HttpStatus.badRequest;
          break;
        }
        if (denyConsent) {
          _redirect(
            request,
            redirect.replace(
              queryParameters: {
                'error': 'access_denied',
                'state': params['state'],
              },
            ),
          );
          break;
        }
        final code = _token(16);
        _codes[code] = params['code_challenge']!;
        _redirect(
          request,
          redirect.replace(
            queryParameters: {'code': code, 'state': params['state']},
          ),
        );
      case '/token':
        final form = Uri.splitQueryString(
          await utf8.decoder.bind(request).join(),
        );
        final challenge = _codes.remove(form['code']);
        final expected = challenge == null
            ? null
            : _s256(form['code_verifier'] ?? '');
        if (challenge == null ||
            expected != challenge ||
            form['client_secret'] != _clientSecret) {
          request.response.statusCode = HttpStatus.badRequest;
          request.response.write('{"error":"invalid_grant"}');
          break;
        }
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'access_token': _token(16)}));
      case '/user':
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({'id': '42', 'email': 'jan@example.test'}),
        );
      default:
        request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  }

  void _redirect(HttpRequest request, Uri location) {
    request.response.statusCode = HttpStatus.found;
    request.response.headers.set('location', location.toString());
  }
}

/// PKCE S256: base64url(SHA-256(weryfikator)) bez `=`.
String _s256(String verifier) {
  final hex = sha256Hex(verifier);
  final bytes = [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  return base64Url.encode(bytes).replaceAll('=', '');
}

class _OAuthSession {
  _OAuthSession({
    required this.state,
    required this.verifier,
    this.loginClient,
  });

  final String state;
  final String verifier;
  final String? loginClient;
}

/// „Przeglądarka” dla [WebAuthenticator]: idzie za przekierowaniami HTTP z ciasteczkami
/// i kończy na adresie ze schematem powrotu. Strona bez przekierowania to okno, w którym
/// użytkownik utknął i które zamyka: [WebAuthCancelled].
class RedirectFollowingAuthenticator implements WebAuthenticator {
  final visited = <Uri>[];

  @override
  bool get isSupported => true;

  @override
  Future<void> cancel() async {}

  @override
  Future<Uri> authenticate(Uri url, {required String callbackScheme}) async {
    final client = HttpClient();
    final cookies = <String, Map<String, String>>{};
    var current = url;
    try {
      for (var hop = 0; hop < 20; hop++) {
        visited.add(current);
        final request = await client.getUrl(current);
        request.followRedirects = false;
        final jar = cookies[current.authority] ?? {};
        if (jar.isNotEmpty) {
          request.headers.set(
            'cookie',
            jar.entries.map((e) => '${e.key}=${e.value}').join('; '),
          );
        }
        final response = await request.close();
        for (final cookie in response.cookies) {
          (cookies[current.authority] ??= {})[cookie.name] = cookie.value;
        }
        await response.drain<void>();
        final location = response.headers.value('location');
        if (!response.isRedirect || location == null) {
          throw const WebAuthCancelled();
        }
        final next = current.resolve(location);
        if (next.scheme == callbackScheme) return next;
        current = next;
      }
      throw const WebAuthUnavailable('za dużo przekierowań');
    } finally {
      client.close(force: true);
    }
  }
}
