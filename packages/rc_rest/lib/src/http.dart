import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/rate_limit.dart';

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
/// Pilnuje limitów serwera według [RateLimitPolicy]: po 429 albo po `X-RateLimit-Remaining: 0`
/// trasa jest zablokowana do czasu z odpowiedzi ([RouteLimit]). Żądania z `retry: true`
/// czekają i ponawiają, pozostałe przy zablokowanej trasie od razu dostają
/// [RcRateLimitedException], bez wysyłania. Zamknięcie klienta i anulowanie [CancelToken]
/// przerywają czekanie od razu.
///
/// Komunikaty wyjątków zawierają metodę i ścieżkę endpointu, nigdy nagłówków, ciała żądania ani zapytania.
class RcHttp {
  RcHttp(this.dio, {this.rateLimit = const RateLimitPolicy()});

  final Dio dio;
  final RateLimitPolicy rateLimit;

  final _routes = <String, RouteLimit>{};

  /// Trwające czekania; [close] kończy je wszystkie.
  final _waits = <Completer<bool>>{};
  bool _closed = false;

  RetryClock get _clock => rateLimit.clock;

  /// Wysyła żądanie. [retry] oznacza operację bezpieczną do powtórzenia: po 429 klient czeka
  /// i ponawia, a po wyczerpaniu limitów zwraca ostatnią odpowiedź 429.
  ///
  /// [data] zastępuje ciało JSON [body] innym (np. `FormData`); jest wywoływane przy każdej
  /// próbie, bo strumienia nie da się wysłać drugi raz. [onSendProgress] dostaje postęp wysyłania.
  /// Przerwanie przez [cancelToken] w trakcie wymiany to [RcCancelledException].
  Future<RawResponse> send(
    String method,
    Uri uri, {
    Json? body,
    Object Function()? data,
    Map<String, String>? headers,
    bool retry = false,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final route = _routes.putIfAbsent(
      '$method ${uri.scheme}://${uri.authority}${uri.path}',
      RouteLimit.new,
    );
    var waited = Duration.zero;
    var retries = 0;
    RawResponse? limited;
    while (true) {
      final bool probing;
      switch (await _admit(route, retry, waited, cancelToken)) {
        case _Admitted(:final probe, :final waitedNow):
          probing = probe;
          waited += waitedNow;
        case _Refused(:final remaining, :final waitedNow):
          waited += waitedNow;
          if (limited != null) return limited;
          throw RcRateLimitedException(
            '$method ${_where(uri)}: limit żądań, nie wysłano',
            retryAfter: remaining,
          );
      }
      final RawResponse response;
      try {
        response = _methodResult(
          uri,
          await _exchange(
            method,
            uri,
            body,
            data,
            headers,
            cancelToken,
            onSendProgress,
          ),
        );
        _learn(route, response);
      } finally {
        if (probing) route.endProbe();
      }
      if (response.status != 429) return response;
      limited = response;
      if (!retry || retries >= rateLimit.maxRetries) return response;
      retries++;
    }
  }

  /// Czeka, aż trasa przyjmie żądanie. Odmawia, gdy czekanie przekroczyłoby limit, żądania
  /// nie wolno ponawiać albo czekanie przerwano.
  Future<_Admission> _admit(
    RouteLimit route,
    bool retry,
    Duration alreadyWaited,
    CancelToken? cancelToken,
  ) async {
    var waited = Duration.zero;
    while (true) {
      if (_closed || (cancelToken?.isCancelled ?? false)) {
        return _Refused(_remaining(route), waited);
      }
      final until = route.blockedUntil;
      final now = _clock.now();
      if (until != null && now.isBefore(until)) {
        final remaining = until.difference(now);
        if (!retry || alreadyWaited + waited + remaining > rateLimit.maxWait) {
          return _Refused(remaining, waited);
        }
        if (!await _sleep(remaining, cancelToken)) {
          return _Refused(_remaining(route), waited);
        }
        waited += remaining;
        continue;
      }
      if (route.probe case final probe?) {
        if (!await _interruptible(probe.future, cancelToken)) {
          return _Refused(_remaining(route), waited);
        }
        continue;
      }
      if (until != null) {
        // Blokada minęła: to żądanie sprawdza, czy limit już się odnowił.
        route
          ..blockedUntil = null
          ..probe = Completer<void>();
        return _Admitted(probe: true, waitedNow: waited);
      }
      return _Admitted(probe: false, waitedNow: waited);
    }
  }

  Duration? _remaining(RouteLimit route) {
    final until = route.blockedUntil;
    if (until == null) return null;
    final left = until.difference(_clock.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Blokuje trasę po 429 albo, gdy serwer zgłasza wyczerpany limit, do jego odnowienia.
  void _learn(RouteLimit route, RawResponse response) {
    final now = _clock.now();
    if (response.status == 429) {
      final body = response.body;
      final error = body is Json && body['error'] is String
          ? body['error']! as String
          : null;
      route.block(now, _retryAfter(error, response.headers));
      return;
    }
    if (response.headers.value('x-ratelimit-remaining')?.trim() == '0') {
      final reset = _untilReset(response.headers);
      if (reset != null) route.block(now, reset);
    }
  }

  /// Fałsz, gdy czekanie przerwano.
  Future<bool> _sleep(Duration delay, CancelToken? cancelToken) async {
    final elapsed = Completer<void>();
    final timer = _clock.schedule(delay, elapsed.complete);
    try {
      return await _interruptible(elapsed.future, cancelToken);
    } finally {
      timer.cancel();
    }
  }

  /// Czeka na [future] (nigdy nie kończy się błędem) albo na przerwanie. Fałsz po przerwaniu.
  Future<bool> _interruptible(
    Future<void> future,
    CancelToken? cancelToken,
  ) async {
    if (_closed || (cancelToken?.isCancelled ?? false)) return false;
    final outcome = Completer<bool>();
    void finish(bool value) {
      if (!outcome.isCompleted) outcome.complete(value);
    }

    _waits.add(outcome);
    unawaited(future.then((_) => finish(true)));
    unawaited(cancelToken?.whenCancel.then((_) => finish(false)));
    try {
      return await outcome.future;
    } finally {
      _waits.remove(outcome);
    }
  }

  /// Jedna wymiana. Dart przy przekierowaniu na inny host usuwa tylko standardowe nagłówki
  /// logowania, a `X-Auth-Token` by tam wysłał, więc za przekierowaniem żądania z tokenem
  /// idziemy sami i tylko w obrębie tego samego serwera ([_sameServer]). W przeglądarce
  /// przekierowania obsługuje ona sama, według CORS.
  Future<RawResponse> _exchange(
    String method,
    Uri uri,
    Json? body,
    Object Function()? data,
    Map<String, String>? headers,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  ) async {
    final withToken =
        headers?.keys.any((k) => k.toLowerCase() == 'x-auth-token') ?? false;
    var current = uri;
    for (var hop = 0; ; hop++) {
      final response = await _request(
        method,
        current,
        body,
        data,
        headers,
        cancelToken,
        onSendProgress,
        followRedirects: method == 'GET' && !withToken,
      );
      final location = response.headers.value('location');
      if (method != 'GET' ||
          !withToken ||
          !_redirectStatuses.contains(response.status) ||
          location == null) {
        return response;
      }
      final next = _resolve(current, location);
      if (next == null || !_sameServer(current, next)) {
        throw RcApiException(
          '$method ${_where(uri)}: przekierowanie poza serwer',
          statusCode: response.status,
        );
      }
      if (hop >= _maxRedirects) {
        throw RcApiException(
          '$method ${_where(uri)}: za dużo przekierowań',
          statusCode: response.status,
        );
      }
      current = next;
    }
  }

  Future<RawResponse> _request(
    String method,
    Uri uri,
    Json? body,
    Object Function()? data,
    Map<String, String>? headers,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress, {
    required bool followRedirects,
  }) async {
    final Response<String> response;
    try {
      response = await dio.requestUri<String>(
        uri,
        data: data?.call() ?? (body == null ? null : jsonEncode(body)),
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          headers: {
            'accept': 'application/json',
            if (body != null) 'content-type': 'application/json',
            ...?headers,
          },
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
          followRedirects: followRedirects,
        ),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw RcCancelledException('$method ${_where(uri)}: przerwano');
      }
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
    bool retry = false,
    CancelToken? cancelToken,
  }) async {
    final response = await send(
      method,
      uri,
      body: body,
      headers: headers,
      retry: retry,
      cancelToken: cancelToken,
    );
    return checked(method, uri, response, isLogin: isLogin);
  }

  /// Ciało odpowiedzi [send] jako obiekt JSON; przy statusie spoza 2xx albo `success: false`
  /// rzuca [RcException] (tak jak [call]).
  Json checked(
    String method,
    Uri uri,
    RawResponse response, {
    bool isLogin = false,
  }) {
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

  /// Zamyka klienta. Trwające czekania po 429 kończą się od razu [RcRateLimitedException].
  void close() {
    _closed = true;
    for (final wait in _waits.toList()) {
      if (!wait.isCompleted) wait.complete(false);
    }
    dio.close();
  }
}

sealed class _Admission {
  const _Admission(this.waitedNow);

  final Duration waitedNow;
}

final class _Admitted extends _Admission {
  const _Admitted({required this.probe, required Duration waitedNow})
    : super(waitedNow);

  /// To żądanie sprawdza, czy limit trasy już się odnowił.
  final bool probe;
}

final class _Refused extends _Admission {
  const _Refused(this.remaining, super.waitedNow);

  /// Ile jeszcze trwa blokada trasy; null, gdy jej nie ma.
  final Duration? remaining;
}

/// Odpowiedź `method.call/…` w kształcie zwykłej odpowiedzi REST: serwer pakuje wynik albo
/// błąd metody w napis `message`. Limit metody (`too-many-requests`) staje się statusem 429,
/// a brak metody 404, więc dalej działają te same zasady co dla pozostałych zapytań.
RawResponse _methodResult(Uri uri, RawResponse response) {
  final body = response.body;
  if (!uri.path.contains('/api/v1/method.call/') ||
      body is! Json ||
      body['message'] is! String) {
    return response;
  }
  final message = _decode(body['message']! as String);
  if (message is! Json || message['msg'] != 'result') return response;
  final error = message['error'];
  if (error is! Json) {
    return (
      status: response.status,
      body: {'success': true, 'result': ejsonDecode(message['result'])},
      text: response.text,
      headers: response.headers,
      realUri: response.realUri,
    );
  }
  final code = error['error'];
  final wait = switch (error['details']) {
    {'timeToReset': final num ms} => (ms / 1000).ceil(),
    _ => null,
  };
  final limited = code == 'too-many-requests';
  return (
    status: switch (code) {
      'too-many-requests' => 429,
      404 => 404,
      _ => response.status,
    },
    body: {
      'success': false,
      'error': error['reason'],
      if (code is String) 'errorType': code,
    },
    text: response.text,
    headers: limited && wait != null
        ? Headers.fromMap({
            ...response.headers.map,
            'retry-after': ['$wait'],
          })
        : response.headers,
    realUri: response.realUri,
  );
}

const _maxRedirects = 5;
const _redirectStatuses = {301, 302, 303, 307, 308};

Uri? _resolve(Uri from, String location) {
  try {
    return from.resolve(location);
  } on FormatException {
    return null;
  }
}

/// Ten sam host, port i protokół albo przejście z http na https na domyślnych portach.
bool _sameServer(Uri from, Uri to) =>
    from.host == to.host &&
    (from.scheme == to.scheme && from.port == to.port ||
        from.scheme == 'http' &&
            from.port == 80 &&
            to.scheme == 'https' &&
            to.port == 443);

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
final _bareWord = RegExp(r'^[\w-]+$');

/// Sam kod zamiast komunikatu, np. `{"error":"error-room-already-hidden"}` z `rooms.hide`.
final _bareErrorCode = RegExp(r'^error-[\w-]+$');

/// Kody bez przedrostka `error-`, które serwer podaje samym polem `error`
/// (`users.regenerateTotpCodes`: `{"error":"invalid-totp"}`).
const _bareCodes = {
  'invalid-totp',
  // Zespoły (`server/services/team/service.ts`): `Error(kod)` bez przedrostka `error-`.
  'team-does-not-exist',
  'invalid-room',
  'room-already-on-team',
  'room-not-on-team',
  'room-not-on-that-team',
  'member-does-not-exist',
  'last-owner-can-not-be-removed',
  'could-not-remove-member',
  'user-not-on-private-team',
  'team-name-already-exists',
};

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
/// Kod błędu: najpierw `errorType`, potem `[kod]` na końcu `error`, potem samo `error`, gdy jest
/// kodem: przy logowaniu dowolne słowo (np. `totp-required`), poza nim `error-…`. 401 poza logowaniem oznacza nieważny token.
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
      (error != null &&
              ((isLogin ? _bareWord : _bareErrorCode).hasMatch(error) ||
                  _bareCodes.contains(error))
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
  if (code == 'user-last-owner') {
    final details = json['details'] is Json ? json['details']! as Json : null;
    List<String> names(String key) => [
      for (final name in details?[key] as List<Object?>? ?? const [])
        if (name is String) name,
    ];
    return RcLastOwnerException(
      message,
      changeOwner: names('shouldChangeOwner'),
      removed: names('shouldBeRemoved'),
    );
  }
  if (status == 502 || status == 503 || status == 504) {
    // Brama lub serwer chwilowo niedostępny: nie wiadomo, czy operacja się wykonała.
    return RcNetworkException(message);
  }
  return RcApiException(
    message,
    code: code,
    statusCode: status,
    serverReason: switch (json['reason']) {
      final String reason when reason.trim().isNotEmpty => reason.trim(),
      _ => null,
    },
  );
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
  return _untilReset(headers) ?? const Duration(seconds: 60);
}

/// Czas do odnowienia limitu: `X-RateLimit-Reset` (epoch ms) minus nagłówek `Date`.
/// Null, gdy brak któregoś nagłówka (np. w przeglądarce, gdzie CORS ich nie udostępnia)
/// albo limit już się odnowił.
Duration? _untilReset(Headers headers) {
  final reset = int.tryParse(headers.value('x-ratelimit-reset') ?? '');
  final date = parseHttpDate(headers.value('date'));
  if (reset == null || date == null) return null;
  final ms = reset - date.millisecondsSinceEpoch;
  return ms > 0 ? Duration(milliseconds: ms) : null;
}

/// Data z nagłówka HTTP (RFC 1123, np. `Date`); null, gdy jej brak albo ma inny format.
DateTime? parseHttpDate(String? value) {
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
