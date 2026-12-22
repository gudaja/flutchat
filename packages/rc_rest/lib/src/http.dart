import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';

/// Domyślne czasy oczekiwania. `sendTimeout` celowo pominięty: na web bez ciała żądania dio go odrzuca.
const defaultConnectTimeout = Duration(seconds: 15);
const defaultReceiveTimeout = Duration(seconds: 30);

/// Nowy klient dio z ustawieniami pakietu.
Dio createDio() => Dio(
  BaseOptions(
    connectTimeout: defaultConnectTimeout,
    receiveTimeout: defaultReceiveTimeout,
  ),
);

/// Odpowiedź HTTP z ciałem już rozłożonym z JSON (null, gdy puste albo nie-JSON).
typedef RawResponse = ({
  int status,
  Object? body,
  String text,
  Headers headers,
  Uri realUri,
});

/// Wspólna warstwa żądań: zawsze przyjmuje każdy status (mapowanie robi [mapErrorResponse]),
/// sama rozkłada JSON (puste ciało `logout`, `text/plain` przy 404) i zamienia błędy dio na [RcException].
///
/// Komunikaty wyjątków zawierają metodę i ścieżkę endpointu, nigdy nagłówków, ciała żądania ani zapytania.
class RcHttp {
  RcHttp(this.dio);

  final Dio dio;

  Future<RawResponse> send(
    String method,
    Uri uri, {
    Json? body,
    Map<String, String>? headers,
  }) async {
    final Response<String> response;
    try {
      response = await dio.requestUri<String>(
        uri,
        data: body == null ? null : jsonEncode(body),
        options: Options(
          method: method,
          headers: {
            'accept': 'application/json',
            if (body != null) 'content-type': 'application/json',
            ...?headers,
          },
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
          followRedirects: method == 'GET',
        ),
      );
    } on DioException catch (e) {
      throw RcNetworkException(
        '$method ${_where(uri)}: ${e.type.name}'
        '${e.error == null ? '' : ' (${_short(e.error.toString())})'}',
      );
    }
    final text = response.data ?? '';
    return (
      status: response.statusCode ?? 0,
      body: _decode(text),
      text: text,
      headers: response.headers,
      realUri: response.realUri,
    );
  }

  /// Żądanie REST: przy statusie spoza 2xx albo `success: false` rzuca [RcException],
  /// w przeciwnym razie zwraca obiekt JSON (pusty, gdy serwer nie zwrócił ciała).
  Future<Json> call(
    String method,
    Uri uri, {
    Json? body,
    Map<String, String>? headers,
    bool isLogin = false,
  }) async {
    final response = await send(method, uri, body: body, headers: headers);
    final json = response.body;
    final ok =
        response.status >= 200 &&
        response.status < 300 &&
        !(json is Json && json['success'] == false);
    if (!ok) {
      throw mapErrorResponse(
        '$method ${_where(uri)}',
        response.status,
        json,
        response.headers,
        isLogin: isLogin,
      );
    }
    if (json is Json) return json;
    if (response.text.trim().isEmpty) return const {};
    throw RcApiException(
      '$method ${_where(uri)}: odpowiedź nie jest obiektem JSON',
      statusCode: response.status,
    );
  }

  void close() => dio.close();
}

/// Ścieżka bez zapytania (w zapytaniu mogą być dane użytkownika).
String _where(Uri uri) => uri.path;

String _short(String text) =>
    text.length > 200 ? '${text.substring(0, 200)}…' : text;

Object? _decode(String text) {
  if (text.trim().isEmpty) return null;
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

final _codeInMessage = RegExp(r'\[([\w.:-]+)\]$');
final _waitSeconds = RegExp(r'wait (\d+) seconds?');

const _forbiddenCodes = {
  'error-forbidden',
  'error-not-allowed',
  'error-not-authorized',
  'error-action-not-allowed',
  'not-authorized',
};

const _twoFactorCodes = {'totp-required', 'totp-invalid'};

/// Zamienia odpowiedź z błędem na [RcException] według §12 badania REST.
///
/// Kod błędu: najpierw `errorType`, potem `[kod]` na końcu `error`, a przy logowaniu samo `error`
/// (np. `totp-required`). 401 poza logowaniem oznacza nieważny token.
RcException mapErrorResponse(
  String where,
  int status,
  Object? body,
  Headers headers, {
  bool isLogin = false,
}) {
  final json = body is Json ? body : const <String, Object?>{};
  final error = json['error'] is String ? json['error']! as String : null;
  final errorType = json['errorType'] is String
      ? json['errorType']! as String
      : null;
  final code =
      errorType ??
      (error == null ? null : _codeInMessage.firstMatch(error)?.group(1)) ??
      (isLogin && error != null && RegExp(r'^[\w-]+$').hasMatch(error)
          ? error
          : null);
  final serverMessage = switch (json['message']) {
    final String m when error == null || isLogin => m,
    _ => error,
  };
  final message =
      '$where: HTTP $status'
      '${code == null ? '' : ' [$code]'}'
      '${serverMessage == null ? '' : ': ${_short(serverMessage)}'}';

  if (status == 429) {
    return RcRateLimitedException(
      message,
      retryAfter: _retryAfter(error, headers),
    );
  }
  if (code != null && _twoFactorCodes.contains(code)) {
    return _twoFactor(message, code, json['details']);
  }
  if (status == 401) {
    if (isLogin && code == 'totp-max-attempts') {
      return RcApiException(message, code: code, statusCode: status);
    }
    return RcUnauthorizedException(message);
  }
  if (status == 403 || (code != null && _forbiddenCodes.contains(code))) {
    return RcForbiddenException(message, code: code);
  }
  if (status == 502 || status == 503 || status == 504) {
    // Brama lub serwer chwilowo niedostępny: nie wiadomo, czy operacja się wykonała.
    return RcNetworkException(message);
  }
  return RcApiException(message, code: code, statusCode: status);
}

RcTwoFactorRequiredException _twoFactor(
  String message,
  String code,
  Object? details,
) {
  final d = details is Json ? details : const <String, Object?>{};
  final available = switch (d['availableMethods']) {
    final List<Object?> list => list.map(_twoFactorMethod).nonNulls.toList(),
    _ => const <TwoFactorMethod>[],
  };
  return RcTwoFactorRequiredException(
    message,
    method: _twoFactorMethod(d['method']) ?? TwoFactorMethod.totp,
    availableMethods: available,
    invalidCode: code == 'totp-invalid',
    codeSent: d['codeGenerated'] == true,
  );
}

TwoFactorMethod? _twoFactorMethod(Object? value) => switch (value) {
  'totp' => TwoFactorMethod.totp,
  'email' => TwoFactorMethod.email,
  'password' => TwoFactorMethod.password,
  _ => null,
};

/// Czas oczekiwania po 429: liczba sekund z komunikatu serwera, potem nagłówek `Retry-After`,
/// potem `X-RateLimit-Reset` (epoch ms) względem nagłówka `Date` (czas serwera, nie urządzenia).
/// Gdy nic z tego nie ma, 60 s.
Duration _retryAfter(String? error, Headers headers) {
  final fromText = error == null
      ? null
      : int.tryParse(_waitSeconds.firstMatch(error)?.group(1) ?? '');
  if (fromText != null) return Duration(seconds: fromText);
  final retryAfter = int.tryParse(headers.value('retry-after') ?? '');
  if (retryAfter != null) return Duration(seconds: retryAfter);
  final reset = int.tryParse(headers.value('x-ratelimit-reset') ?? '');
  final date = _parseHttpDate(headers.value('date'));
  if (reset != null && date != null) {
    final ms = reset - date.millisecondsSinceEpoch;
    if (ms > 0) return Duration(milliseconds: ms);
  }
  return const Duration(seconds: 60);
}

DateTime? _parseHttpDate(String? value) {
  if (value == null) return null;
  // RFC 1123: "Tue, 22 Dec 2026 20:47:38 GMT"
  final m = RegExp(
    r'^\w{3}, (\d{2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(value.trim());
  if (m == null) return null;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months.indexOf(m.group(2)!) + 1;
  if (month == 0) return null;
  return DateTime.utc(
    int.parse(m.group(3)!),
    month,
    int.parse(m.group(1)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    int.parse(m.group(6)!),
  );
}

/// Rozkłada odpowiedź na model; błąd kształtu zamienia na [RcApiException] bez danych z odpowiedzi.
T parseResponse<T>(String where, T Function() parse) {
  try {
    return parse();
  } catch (_) {
    throw RcApiException('$where: nieoczekiwany kształt odpowiedzi');
  }
}
