import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/http.dart';
import 'package:rc_rest/src/rate_limit.dart';
import 'package:rc_rest/src/urls.dart';

/// [RcServerApi] na dio: operacje bez logowania.
class DioServerApi implements RcServerApi {
  /// [dio] pozwala podać własnego klienta (np. z atrapą adaptera w testach). Bez niego powstaje nowy.
  ///
  /// Po odpowiedzi 429 odczyty czekają i ponawiają według [rateLimit]. Logowania i kodu 2FA klient
  /// nie ponawia sam: błąd z czasem oczekiwania trafia do użytkownika.
  DioServerApi({Dio? dio, RateLimitPolicy rateLimit = const RateLimitPolicy()})
    : _http = RcHttp(dio ?? createDio(), rateLimit: rateLimit);

  final RcHttp _http;

  /// Liczba ustawień na stronę `settings.public` (górny limit serwera).
  static const _settingsPageSize = 100;

  @override
  Future<ServerInfo> discover(String address) async {
    final Uri baseUrl;
    try {
      baseUrl = normalizeServerAddress(address);
    } on FormatException catch (e) {
      throw RcNotAServerException('Nieprawidłowy adres: ${e.message}');
    }
    final uri = serverUri(baseUrl, ['api', 'info']);
    final response = await _http.send('GET', uri, retry: true);
    final json = response.body;
    if (response.status == 429) {
      throw mapErrorResponse(
        'GET ${uri.path}',
        response.status,
        json,
        response.headers,
      );
    }
    if (response.status != 200 ||
        json is! Json ||
        json['success'] != true ||
        json['version'] is! String) {
      throw RcNotAServerException(
        'GET ${uri.path}: HTTP ${response.status}, to nie jest serwer Rocket.Chat',
      );
    }
    final resolved = _redirectedBase(response.realUri) ?? baseUrl;
    final branding = await _branding(resolved);
    return ServerInfo(
      baseUrl: resolved,
      version: json['version']! as String,
      name: branding.name,
      logo: branding.logo,
    );
  }

  /// Po przekierowaniu (np. z `http` na `https`) bierze adres, pod którym naprawdę odpowiedział serwer.
  Uri? _redirectedBase(Uri realUri) {
    final segments = realUri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2 ||
        segments[segments.length - 2] != 'api' ||
        segments.last != 'info' ||
        (realUri.scheme != 'http' && realUri.scheme != 'https') ||
        realUri.host.isEmpty) {
      return null;
    }
    final base = segments.sublist(0, segments.length - 2);
    return Uri(
      scheme: realUri.scheme,
      host: realUri.host,
      port: realUri.hasPort ? realUri.port : null,
      pathSegments: base.isEmpty ? null : base,
    );
  }

  /// Nazwa i logo serwera do pokazania; ich brak nie przerywa wykrywania.
  Future<({String? name, ServerLogo? logo})> _branding(Uri baseUrl) async {
    try {
      final json = await _http.call(
        'GET',
        apiUri(baseUrl, 'settings.public', {'_id': 'Site_Name,Assets_logo'}),
        retry: true,
      );
      final settings = json['settings'];
      final values = <String, Object?>{
        if (settings is List<Object?>)
          for (final item in settings)
            if (item is Json && item['_id'] is String)
              item['_id']! as String: item['value'],
      };
      return (
        name: switch (values['Site_Name']) {
          final String name when name.trim().isNotEmpty => name.trim(),
          _ => null,
        },
        logo: serverLogo(baseUrl, values['Assets_logo']),
      );
    } on RcException {
      return (name: null, logo: null);
    }
  }

  @override
  Future<ServerSettings> publicSettings(Uri baseUrl) async {
    final values = <String, Object?>{};
    var offset = 0;
    while (true) {
      final uri = apiUri(baseUrl, 'settings.public', {
        'count': '$_settingsPageSize',
        'offset': '$offset',
      });
      final json = await _http.call('GET', uri, retry: true);
      final settings = json['settings'];
      if (settings is! List<Object?>) {
        throw RcApiException('GET ${uri.path}: brak listy ustawień');
      }
      for (final item in settings) {
        if (item is Json && item['_id'] is String) {
          values[item['_id']! as String] = item['value'];
        }
      }
      offset += settings.length;
      final total = json['total'];
      final more = total is num
          ? offset < total
          : settings.length >= _settingsPageSize;
      if (settings.isEmpty || !more) break;
    }
    return ServerSettings(values);
  }

  @override
  Future<Session> login(
    Uri baseUrl, {
    required String user,
    required String password,
    String? twoFactorCode,
  }) async {
    final uri = apiUri(baseUrl, 'login');
    // Kod 2FA w ciele (`code`), bo CORS nie przepuszcza nagłówków `x-2fa-*`.
    final json = await _http.call(
      'POST',
      uri,
      body: {'user': user, 'password': password, 'code': ?twoFactorCode},
      isLogin: true,
    );
    return parseResponse('POST ${uri.path}', () {
      final data = json['data']! as Json;
      return Session(
        baseUrl: baseUrl,
        userId: data['userId']! as String,
        authToken: data['authToken']! as String,
        me: Me.fromJson(data['me']! as Json),
      );
    });
  }

  @override
  Future<void> sendTwoFactorEmail(Uri baseUrl, {required String user}) async {
    await _http.call(
      'POST',
      apiUri(baseUrl, 'users.2fa.sendEmailCode'),
      body: {'emailOrUsername': user},
    );
  }

  // --- Dostęp do konta (zadanie f5-profil) ------------------------------------------------

  @override
  Future<PasswordPolicy> passwordPolicy(Uri baseUrl) async {
    final uri = apiUri(baseUrl, 'pw.getPolicy');
    final json = await _http.call('GET', uri, retry: true);
    return parseResponse(
      'GET ${uri.path}',
      () => PasswordPolicy.fromJson(json),
    );
  }

  /// Bez czekania po 429: limit rejestracji to zwykle jedna na minutę, więc błąd z czasem
  /// oczekiwania trafia do użytkownika.
  @override
  Future<RegisteredUser> register(
    Uri baseUrl,
    RegistrationRequest request,
  ) async {
    final uri = apiUri(baseUrl, 'users.register');
    final json = await _http.call('POST', uri, body: request.toJson());
    return parseResponse(
      'POST ${uri.path}',
      () => RegisteredUser.fromJson(json['user']! as Json),
    );
  }

  /// Serwer sam zamienia adres na małe litery.
  @override
  Future<void> forgotPassword(Uri baseUrl, String email) async {
    await _http.call(
      'POST',
      apiUri(baseUrl, 'users.forgotPassword'),
      body: {'email': email.trim()},
    );
  }

  @override
  Future<bool> validateInviteToken(Uri baseUrl, String token) async {
    final uri = apiUri(baseUrl, 'validateInviteToken');
    final json = await _http.call(
      'POST',
      uri,
      body: {'token': token},
      retry: true,
    );
    return parseResponse('POST ${uri.path}', () => json['valid'] == true);
  }

  /// Zamyka klienta HTTP.
  void close() => _http.close();
}
