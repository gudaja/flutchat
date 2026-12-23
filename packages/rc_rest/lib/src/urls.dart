import 'package:rc_core/rc_core.dart';

/// Zamienia adres wpisany przez użytkownika na adres bazowy serwera.
///
/// - usuwa białe znaki, zamienia `\` na `/`, odrzuca dane logowania (`user:pass@`), zapytanie i fragment;
/// - bez schematu dodaje `https://`, a dla `localhost` i adresów pętli zwrotnej `http://`;
/// - `http://` zostaje, gdy użytkownik wpisał go sam;
/// - samo słowo bez kropki (co najmniej 3 znaki) to nazwa przestrzeni w chmurze: `https://<słowo>.rocket.chat`;
/// - ścieżka zostaje (serwer w podkatalogu), bez końcowego `/`.
///
/// Rzuca [FormatException], gdy z wpisu nie da się zbudować adresu `http(s)`.
Uri normalizeServerAddress(String address) {
  var text = address.replaceAll(RegExp(r'\s'), '').replaceAll(r'\', '/');
  if (text.isEmpty) {
    throw const FormatException('Pusty adres serwera');
  }
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text);
  if (!hasScheme) {
    if (RegExp(r'^[a-zA-Z0-9-]{3,}$').hasMatch(text) &&
        text.toLowerCase() != 'localhost') {
      text = '$text.rocket.chat';
    }
    text = 'https://$text';
  }
  final Uri parsed;
  try {
    parsed = Uri.parse(text);
  } on FormatException {
    throw FormatException('Nieprawidłowy adres serwera', address);
  }
  final scheme = parsed.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') || parsed.host.isEmpty) {
    throw FormatException('Nieprawidłowy adres serwera', address);
  }
  final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
  return Uri(
    scheme: !hasScheme && _isLoopback(parsed.host) ? 'http' : scheme,
    host: parsed.host,
    port: parsed.hasPort ? parsed.port : null,
    pathSegments: segments.isEmpty ? null : segments,
  );
}

bool _isLoopback(String host) =>
    host == 'localhost' ||
    host == '::1' ||
    host == '[::1]' ||
    RegExp(r'^127\.\d+\.\d+\.\d+$').hasMatch(host);

/// Adres `baseUrl` + ścieżka złożona z [segments]. Nie używa `Uri.resolve`, więc zachowuje podkatalog serwera.
Uri serverUri(
  Uri baseUrl,
  List<String> segments, [
  Map<String, String>? query,
]) => baseUrl.replace(
  pathSegments: [
    ...baseUrl.pathSegments.where((s) => s.isNotEmpty),
    ...segments,
  ],
  queryParameters: query == null || query.isEmpty ? null : query,
);

/// Adres endpointu REST `api/v1/<endpoint>`.
Uri apiUri(Uri baseUrl, String endpoint, [Map<String, String>? query]) =>
    serverUri(baseUrl, ['api', 'v1', endpoint], query);

/// Logo z ustawienia zasobu (`Assets_logo`): `{"url": …}` dla logo wgranego przez
/// administratora albo `{"defaultUrl": …}` dla domyślnego. Ścieżki są względne wobec adresu
/// serwera (np. `assets/logo.png`, `images/logo/logo.svg`). Null, gdy logo nie ma albo wartość
/// nie jest adresem `http(s)`.
ServerLogo? serverLogo(Uri baseUrl, Object? value) {
  if (value is! Json) return null;
  final custom = _assetUrl(baseUrl, value['url']);
  final url = custom ?? _assetUrl(baseUrl, value['defaultUrl']);
  if (url == null) return null;
  return ServerLogo(
    url: url,
    isSvg: url.path.toLowerCase().endsWith('.svg'),
    isDefault: custom == null,
  );
}

Uri? _assetUrl(Uri baseUrl, Object? link) {
  if (link is! String || link.trim().isEmpty) return null;
  final Uri parsed;
  try {
    parsed = Uri.parse(link.trim());
  } on FormatException {
    return null;
  }
  if (parsed.hasScheme) {
    return parsed.scheme == 'http' || parsed.scheme == 'https' ? parsed : null;
  }
  if (parsed.hasAuthority) return parsed.replace(scheme: baseUrl.scheme);
  return serverUri(
    baseUrl,
    parsed.pathSegments.where((s) => s.isNotEmpty).toList(),
    parsed.queryParameters,
  );
}
