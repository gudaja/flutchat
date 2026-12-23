import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/src/http.dart';
import 'package:rc_rest/src/urls.dart';

/// Kod działa w przeglądarce (tam nagłówka `Cookie` ustawić się nie da).
const _isWeb = bool.fromEnvironment('dart.library.js_interop');

/// Adresy plików, awatarów i obrazków emoji jednego serwera, zawsze **bez tokenu**: nadają się
/// na klucz pamięci podręcznej i do logów. Dane logowania dokłada dopiero [DioMediaClient]
/// (albo [withCredentials] dla adresu oddawanego przeglądarce).
///
/// Ścieżki z wiadomości (`/file-upload/…`) serwer zapisuje bez podkatalogu, w którym działa,
/// więc są łączone z adresem serwera razem z podkatalogiem. Gdy ustawiono `CDN_PREFIX`, pliki
/// idą przez CDN (jak w kliencie web: CDN + podkatalog + ścieżka); host CDN jest zaufany jak serwer.
/// CDN po `http` przy serwerze po `https` jest pomijany: dane logowania szłyby otwartym tekstem.
final class ServerMediaUrls {
  ServerMediaUrls(this.baseUrl, {String? cdnPrefix})
    : cdn = _cdn(cdnPrefix, baseUrl.scheme);

  /// Z ustawień publicznych serwera (`CDN_PREFIX`).
  factory ServerMediaUrls.fromSettings(Uri baseUrl, ServerSettings settings) =>
      ServerMediaUrls(baseUrl, cdnPrefix: settings.text('CDN_PREFIX'));

  /// Adres serwera, może zawierać podkatalog.
  final Uri baseUrl;

  /// Adres CDN plików (bez końcowego `/`); null, gdy serwer go nie ma.
  final Uri? cdn;

  static Uri? _cdn(String? prefix, String scheme) {
    final text = prefix?.trim() ?? '';
    if (text.isEmpty) return null;
    final Uri parsed;
    try {
      parsed = Uri.parse(text.startsWith('//') ? '$scheme:$text' : text);
    } on FormatException {
      return null;
    }
    if ((parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty) {
      return null;
    }
    // Bez obniżenia z https do http: CDN dostaje te same dane logowania co serwer.
    if (scheme == 'https' && parsed.scheme != 'https') return null;
    return Uri(
      scheme: parsed.scheme,
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
      pathSegments: parsed.pathSegments.where((s) => s.isNotEmpty).toList(),
    );
  }

  /// Rozmiary awatara, o które prosimy serwer: zaokrąglenie w górę ogranicza liczbę wersji
  /// w pamięci podręcznej (serwer i tak skaluje tylko obraz zastępczy).
  static const avatarSizes = [32, 48, 64, 96, 128, 192, 256, 384, 512];

  /// Rozmiar zapytania dla boku w pikselach urządzenia.
  static int avatarSizeFor(double devicePixels) {
    for (final size in avatarSizes) {
      if (size >= devicePixels) return size;
    }
    return avatarSizes.last;
  }

  /// Awatar użytkownika. [devicePixels] to bok w pikselach fizycznych, [etag] z `avatarETag`
  /// (zmiana unieważnia pamięć podręczną).
  ///
  /// Bez `format=png`: wtedy brak zdjęcia przychodzi jako SVG z inicjałem i da się go rozpoznać
  /// (z `format=png` serwer zamienia inicjał na PNG nie do odróżnienia od zdjęcia).
  Uri userAvatar(String username, {double? devicePixels, String? etag}) =>
      _avatar([username], devicePixels, etag);

  /// Awatar pokoju, także rozmowy bezpośredniej, po jego id. Zasady jak w [userAvatar].
  Uri roomAvatar(String rid, {double? devicePixels, String? etag}) =>
      _avatar(['room', rid], devicePixels, etag);

  Uri _avatar(List<String> segments, double? devicePixels, String? etag) =>
      serverUri(
        baseUrl,
        ['avatar', ...segments],
        {
          'size': ?devicePixels == null
              ? null
              : '${avatarSizeFor(devicePixels)}',
          'etag': ?etag,
        },
      );

  /// Obrazek własnego emoji: `/emoji-custom/<nazwa>.<rozszerzenie>?etag=…` (alias używa nazwy
  /// emoji, na które wskazuje).
  Uri customEmoji(CustomEmoji emoji) => serverUri(
    baseUrl,
    ['emoji-custom', '${emoji.name}.${emoji.extension}'],
    {'etag': ?emoji.etag},
  );

  /// Adres pliku z wiadomości (`title_link`, `image_url`, `audio_url`…) albo pełny adres.
  ///
  /// Null, gdy [link] nie jest adresem `http(s)` ani ścieżką (np. `javascript:`, `//obcy.host`).
  /// Pełny adres zostaje bez zmian (obcy host nie dostanie tokenu, patrz [isTrusted]).
  Uri? file(String link) {
    final Uri parsed;
    try {
      parsed = Uri.parse(link.trim());
    } on FormatException {
      return null;
    }
    if (parsed.hasScheme) {
      return parsed.scheme == 'http' || parsed.scheme == 'https'
          ? parsed.removeFragment()
          : null;
    }
    if (parsed.hasAuthority || parsed.path.isEmpty) return null;
    var segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
    final prefix = baseUrl.pathSegments.where((s) => s.isNotEmpty).toList();
    // Starsze zapisy mogą już mieć podkatalog: nie dublujemy go.
    if (prefix.isNotEmpty &&
        segments.length > prefix.length &&
        _startsWith(segments, prefix)) {
      segments = segments.sublist(prefix.length);
    }
    final query = parsed.hasQuery ? parsed.query : null;
    final target = cdn;
    if (target == null) {
      return serverUri(baseUrl, segments).replace(query: query);
    }
    return target
        .replace(
          pathSegments: [
            ...target.pathSegments.where((s) => s.isNotEmpty),
            ...prefix,
            ...segments,
          ],
        )
        .replace(query: query);
  }

  static bool _startsWith(List<String> list, List<String> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (list[i] != prefix[i]) return false;
    }
    return true;
  }

  /// Czy pod ten adres wolno wysłać dane logowania: ten sam schemat, host i port co serwer
  /// albo jego CDN. Podkatalog nie ma znaczenia (ciasteczka i tak obejmują cały host).
  bool isTrusted(Uri url) =>
      _sameOrigin(url, baseUrl) || (cdn != null && _sameOrigin(url, cdn!));

  static bool _sameOrigin(Uri a, Uri b) =>
      a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
      a.host.toLowerCase() == b.host.toLowerCase() &&
      a.port == b.port;

  /// Adres z tokenem w zapytaniu (`rc_uid`, `rc_token`) dla przeglądarki (np. link do
  /// pobrania na web). Obcy adres wraca bez zmian. **Nie zapisuj wyniku w logach ani w pamięci.**
  Uri withCredentials(Uri url, Session session) => isTrusted(url)
      ? url.replace(
          queryParameters: {
            ...url.queryParametersAll,
            'rc_uid': session.userId,
            'rc_token': session.authToken,
          },
        )
      : url;

  /// Klucz pamięci podręcznej: adres bez danych logowania (gdyby ktoś je dołączył) i fragmentu.
  static String cacheKey(Uri url) {
    final query = {
      for (final MapEntry(:key, :value) in url.queryParametersAll.entries)
        if (key != 'rc_uid' && key != 'rc_token') key: value,
    };
    // `replace(queryParameters: null)` zostawiłoby stare zapytanie, stąd pusty napis.
    final clean = query.isEmpty
        ? url.replace(query: '')
        : url.replace(queryParameters: query);
    return clean.removeFragment().toString().replaceAll(RegExp(r'\?$'), '');
  }
}

/// [RcMediaClient] na dio dla jednej sesji.
///
/// Dane logowania idą tylko do hosta serwera i jego CDN ([ServerMediaUrls.isTrusted]): poza
/// przeglądarką w nagłówku `Cookie` (`rc_uid`, `rc_token`; działa dla plików i awatarów, także
/// przy `Accounts_AvatarBlockUnauthenticatedAccess`, przy którym serwer ignoruje nagłówki
/// `X-Auth-Token`), w przeglądarce w zapytaniu (nagłówki wymusiłyby preflight, który serwer
/// odrzuca 403). Przekierowania (do 5) obsługuje sam i dla każdego celu od nowa decyduje o danych
/// logowania, więc obcy host ich nie dostanie. W przeglądarce przekierowania wykonuje sama
/// przeglądarka; adres celu (`Location`) nie zawiera tokenu z zapytania.
final class DioMediaClient implements RcMediaClient {
  DioMediaClient(this.session, this.urls, {Dio? dio, bool? credentialsInQuery})
    : _dio = dio ?? createDio(),
      _inQuery = credentialsInQuery ?? _isWeb;

  final Session session;
  final ServerMediaUrls urls;
  final Dio _dio;
  final bool _inQuery;

  static const maxRedirects = 5;

  @override
  bool isTrusted(Uri url) => urls.isTrusted(url);

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) async {
    final token = dioCancelToken(cancel);
    var current = url;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      if (current.scheme != 'http' && current.scheme != 'https') {
        throw RcApiException('GET ${current.path}: nieobsługiwany adres');
      }
      final trusted = urls.isTrusted(current);
      final request = trusted && _inQuery
          ? urls.withCredentials(current, session)
          : current;
      final Response<ResponseBody> response;
      try {
        response = await _dio.requestUri<ResponseBody>(
          request,
          cancelToken: token,
          options: Options(
            method: 'GET',
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (_) => true,
            receiveTimeout: const Duration(minutes: 2),
            headers: {
              if (trusted && !_inQuery)
                'cookie':
                    'rc_uid=${session.userId}; rc_token=${session.authToken}',
            },
          ),
        );
      } on DioException catch (e) {
        throw _networkError(current, e);
      }
      final status = response.statusCode ?? 0;
      final body = response.data;
      final location = response.headers.value('location');
      if (_isRedirect(status) && location != null) {
        await _discard(body);
        final Uri next;
        try {
          next = current.resolve(location);
        } on FormatException {
          throw RcApiException('GET ${current.path}: złe przekierowanie');
        }
        current = next;
        continue;
      }
      if (status < 200 || status >= 300) {
        await _discard(body);
        throw _statusError(current, status);
      }
      final length = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      return MediaResponse(
        body: _guarded(
          current,
          body?.stream ?? const Stream<Uint8List>.empty(),
        ),
        contentType: _mime(response.headers.value(Headers.contentTypeHeader)),
        length: length != null && length >= 0 ? length : null,
        fileName: contentDispositionFileName(
          response.headers.value('content-disposition'),
        ),
        url: current,
      );
    }
    throw RcApiException('GET ${url.path}: za dużo przekierowań');
  }

  static bool _isRedirect(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  static Future<void> _discard(ResponseBody? body) async {
    if (body == null) return;
    try {
      await body.stream.drain<void>();
    } on Object {
      // Treść odrzucanej odpowiedzi nie ma znaczenia.
    }
  }

  static RcException _statusError(Uri url, int status) {
    final where = 'GET ${url.path}: HTTP $status';
    return switch (status) {
      401 => RcUnauthorizedException(where),
      403 => RcForbiddenException(where),
      502 || 503 || 504 => RcNetworkException(where),
      _ => RcApiException(where, statusCode: status),
    };
  }

  static RcException _networkError(Uri url, DioException e) =>
      e.type == DioExceptionType.cancel
      ? RcCancelledException('GET ${url.path}: przerwano')
      : RcNetworkException('GET ${url.path}: ${e.type.name}');

  /// Błędy w trakcie czytania treści jako [RcException], bez adresu z zapytaniem.
  static Stream<List<int>> _guarded(Uri url, Stream<Uint8List> stream) =>
      stream.handleError(
        (Object error, StackTrace stackTrace) => Error.throwWithStackTrace(
          error is DioException
              ? _networkError(url, error)
              : RcNetworkException('GET ${url.path}: przerwany odczyt'),
          stackTrace,
        ),
      );

  static String? _mime(String? header) {
    final value = header?.split(';').first.trim().toLowerCase();
    return value == null || value.isEmpty ? null : value;
  }

  /// Zamyka klienta HTTP; [force] przerywa też trwające pobrania.
  void close({bool force = false}) => _dio.close(force: force);
}

/// Nazwa pliku z nagłówka `Content-Disposition` (`filename*=<kodowanie>''…` ma pierwszeństwo przed
/// `filename="…"`). Null, gdy jej nie ma albo nic z niej nie zostaje. Nigdy nie rzuca.
///
/// Wynik nadaje się na nazwę pliku na każdym systemie: bez ścieżki, bez znaków sterujących
/// i znaków kierunku tekstu, bez znaków zabronionych w Windows (`<>:"/\|?*`, zamienione na `_`),
/// bez końcowych kropek i spacji i bez nazw zarezerwowanych Windows (`CON`, `NUL.txt`…).
String? contentDispositionFileName(String? header) {
  if (header == null) return null;
  String? name;
  final extended = RegExp(
    r"filename\*\s*=\s*([\w-]+)'[^']*'([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (extended != null) {
    name = _decodeExtended(extended.group(1)!, extended.group(2)!.trim());
  }
  name ??= RegExp(
    r'filename\s*=\s*"([^"]*)"|filename\s*=\s*([^;]+)',
    caseSensitive: false,
  ).firstMatch(header)?.let((m) => (m.group(1) ?? m.group(2))?.trim());
  if (name == null) return null;
  return safeFileName(name.split(RegExp(r'[/\\]')).last);
}

/// Wartość `filename*` (RFC 5987) w kodowaniu [charset] (`UTF-8` albo `ISO-8859-1`); null przy
/// innym kodowaniu albo złej wartości.
String? _decodeExtended(String charset, String encoded) {
  final Encoding encoding;
  switch (charset.toLowerCase()) {
    case 'utf-8':
      encoding = utf8;
    case 'iso-8859-1':
      encoding = latin1;
    default:
      return null;
  }
  try {
    return _percentDecode(encoded, encoding);
  } on FormatException {
    return null;
  }
}

final _hexByte = RegExp(r'^[0-9A-Fa-f]{2}$');

String _percentDecode(String text, Encoding encoding) {
  final bytes = <int>[];
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x25) {
      final hex = i + 2 < text.length ? text.substring(i + 1, i + 3) : '';
      if (!_hexByte.hasMatch(hex)) throw const FormatException('zły zapis %');
      bytes.add(int.parse(hex, radix: 16));
      i += 2;
    } else if (c < 0x80) {
      bytes.add(c);
    } else {
      throw const FormatException('znak spoza ASCII');
    }
  }
  return encoding.decode(bytes);
}

const _windowsReserved = {
  'con', 'prn', 'aux', 'nul', //
  'com1', 'com2', 'com3', 'com4', 'com5', 'com6', 'com7', 'com8', 'com9',
  'lpt1', 'lpt2', 'lpt3', 'lpt4', 'lpt5', 'lpt6', 'lpt7', 'lpt8', 'lpt9',
};

/// [name] jako bezpieczna nazwa pliku (bez katalogu); null, gdy nic z niej nie zostaje.
///
/// Znaki sterujące i znaki kierunku tekstu (np. U+202E, przez które `txt.exe` wygląda jak
/// `exe.txt`) są usuwane, znaki zabronione w Windows zamieniane na `_`, końcowe kropki i spacje
/// obcinane, a nazwa zarezerwowana w Windows dostaje `_` na początku.
String? safeFileName(String name) {
  var clean = name
      .replaceAll(
        RegExp(
          '[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f'
          '\u202a-\u202e\u2066-\u2069]',
        ),
        '',
      )
      .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  if (clean.isEmpty) return null;
  if (_windowsReserved.contains(clean.split('.').first.trim().toLowerCase())) {
    clean = '_$clean';
  }
  return clean;
}

extension<T extends Object> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Token dio przerywany razem z [cancel]; null bez [cancel].
CancelToken? dioCancelToken(RcCancelToken? cancel) {
  if (cancel == null) return null;
  final token = CancelToken();
  if (cancel.isCancelled) {
    token.cancel();
  } else {
    unawaited(cancel.whenCancelled.then((_) => token.cancel()));
  }
  return token;
}
