import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/http.dart';
import 'package:rc_rest/src/rate_limit.dart';
import 'package:rc_rest/src/urls.dart';

/// [RcExternalAuthApi] na dio (zadanie f7-linki-logowanie-nagrania).
///
/// Tokeny idą tylko w ciele i nagłówkach, nigdy w adresie; komunikaty błędów ich nie zawierają.
class DioExternalAuthApi implements RcExternalAuthApi {
  DioExternalAuthApi({
    Dio? dio,
    RateLimitPolicy rateLimit = const RateLimitPolicy(),
  }) : _http = RcHttp(dio ?? createDio(), rateLimit: rateLimit);

  final RcHttp _http;

  @override
  Future<Json> serverInfo(Uri baseUrl) async {
    final uri = serverUri(baseUrl, ['api', 'info']);
    final json = await _http.call('GET', uri, retry: true);
    if (json['version'] is! String) {
      throw RcNotAServerException(
        'GET ${uri.path}: to nie jest serwer Rocket.Chat',
      );
    }
    return json;
  }

  @override
  Future<List<Json>> loginServices(Uri baseUrl) async {
    final uri = apiUri(baseUrl, 'settings.oauth');
    final json = await _http.call('GET', uri, retry: true);
    final services = json['services'];
    if (services is! List<Object?>) {
      throw RcApiException('GET ${uri.path}: brak listy usług');
    }
    return [
      for (final service in services)
        if (service is Json) service,
    ];
  }

  @override
  Future<Session> loginWithCredential(
    Uri baseUrl,
    Json credential, {
    String? twoFactorCode,
  }) async {
    final uri = apiUri(baseUrl, 'login');
    // Kod 2FA w ciele (`code`), jak przy logowaniu hasłem: CORS nie przepuszcza `x-2fa-*`.
    final json = await _http.call(
      'POST',
      uri,
      body: {...credential, 'code': ?twoFactorCode},
      isLogin: true,
    );
    return parseResponse('POST ${uri.path}', () {
      final data = json['data']! as Json;
      final me = data['me']! as Json;
      return Session(
        baseUrl: baseUrl,
        userId: data['userId']! as String,
        authToken: data['authToken']! as String,
        // Konto z OAuth przy pierwszym logowaniu nie ma jeszcze nazwy użytkownika.
        me: Me.fromJson({...me, 'username': me['username'] ?? ''}),
      );
    });
  }

  @override
  Future<String?> usernameSuggestion(Session session) async {
    final uri = apiUri(session.baseUrl, 'users.getUsernameSuggestion');
    try {
      final json = await _http.call(
        'GET',
        uri,
        headers: {
          'X-User-Id': session.userId,
          'X-Auth-Token': session.authToken,
        },
        retry: true,
      );
      return switch (json['result']) {
        final String name when name.trim().isNotEmpty => name.trim(),
        _ => null,
      };
    } on RcApiException catch (error) {
      // „No username suggestion found” to 400 bez kodu: brak propozycji, nie błąd.
      if (error.statusCode == 400) return null;
      rethrow;
    }
  }

  /// Klucze `services`, które nie są usługami logowania zewnętrznego.
  static const _ownServices = {
    'password',
    'email2fa',
    'totp',
    'emailCode',
    'resume',
    'email',
  };

  @override
  Future<AccountExternalServices> accountServices(Session session) async {
    final uri = apiUri(session.baseUrl, 'me');
    final json = await _http.call(
      'GET',
      uri,
      headers: {'X-User-Id': session.userId, 'X-Auth-Token': session.authToken},
      retry: true,
    );
    return (
      external: switch (json['isOAuthUser']) {
        final bool value => value,
        _ => null,
      },
      named: switch (json['services']) {
        final Json services => {
          for (final key in services.keys)
            if (!_ownServices.contains(key)) key,
        },
        _ => null,
      },
    );
  }

  /// Zamyka klienta HTTP.
  void close() => _http.close();
}
