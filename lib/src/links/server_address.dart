import 'package:flutter/foundation.dart';

/// Serwer znany aplikacji (dodany wcześniej): adres API i `Site_Url` z ustawień publicznych.
///
/// `Site_Url` bywa innym adresem niż ten, który wpisał użytkownik (np. domena zamiast IP);
/// linki do wiadomości i powroty z logowania przychodzą z adresem `Site_Url`.
@immutable
final class KnownServer {
  const KnownServer(this.baseUrl, {this.siteUrl = ''});

  final Uri baseUrl;

  /// `Site_Url`; pusty, gdy nieznany.
  final String siteUrl;

  /// Adresy, pod którymi serwer występuje w linkach: [baseUrl] i `Site_Url`.
  List<Uri> get addresses => [
    baseUrl,
    if (Uri.tryParse(siteUrl.trim()) case final site?
        when site.hasScheme && site.host.isNotEmpty)
      site,
  ];

  @override
  bool operator ==(Object other) =>
      other is KnownServer &&
      other.baseUrl == baseUrl &&
      other.siteUrl == siteUrl;

  @override
  int get hashCode => Object.hash(baseUrl, siteUrl);

  @override
  String toString() => 'KnownServer($baseUrl)';
}

/// Klucz porównania serwerów: host małymi literami, port (bez domyślnego), podścieżka bez
/// końcowego `/`. Schemat pomijamy, żeby link z `http` trafił w znany serwer `https`
/// (i nie obniżył go do `http`: adresem docelowym zostaje znany serwer).
String serverKey(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final defaultPort =
      (scheme == 'https' && uri.port == 443) ||
      (scheme == 'http' && uri.port == 80);
  final port = uri.hasPort && !defaultPort ? ':${uri.port}' : '';
  final path = uri.pathSegments.where((s) => s.isNotEmpty).join('/');
  return '${uri.host.toLowerCase()}$port/$path';
}

/// Adres serwera do pokazania w oknach zgody: host z portem i podścieżką, bez końcowego `/`.
/// Punycode (`xn--…`) zostaje bez zamiany na Unicode, żeby homograf nie udawał znanej
/// nazwy; `http://` na początku zdradza połączenie bez szyfrowania.
String serverLabel(Uri uri) {
  final key = serverKey(uri);
  final trimmed = key.endsWith('/') ? key.substring(0, key.length - 1) : key;
  final host = uri.host.toLowerCase();
  final label = host.contains(':')
      ? '[$host]${trimmed.substring(host.length)}'
      : trimmed;
  return uri.scheme.toLowerCase() == 'http' ? 'http://$label' : label;
}

/// [serverLabel] do wstawienia w zdanie: bez łamania wiersza po `-` i `/` (łącznik wyrazów
/// U+2060), żeby adres w oknie zgody był w całości w jednym wierszu, a nie np. „xn--” na końcu
/// linii i reszta w następnej.
String serverLabelInline(Uri uri) =>
    serverLabel(uri).replaceAllMapped(RegExp('[-/]'), (m) => '${m[0]}\u2060');

/// [serverLabel] do pokazania w osobnym wierszu (okno zgody linku). Przy wąskim oknie i dużym
/// tekście adres łamie się w czytelnych miejscach: po `.`, `/` i myślniku (ale nie w środku
/// `--`, np. `xn--`) oraz przed `:` portu (znak U+200B). Adres IPv6 w nawiasach i `http://` zostają
/// w całości. Czytnik ekranu powinien dostać [serverLabel] bez tych znaków.
String serverLabelBreakable(Uri uri) {
  const zwsp = '\u200B';
  final label = serverLabel(uri);
  const http = 'http://';
  final prefix = label.startsWith(http) ? http : '';
  final rest = label.substring(prefix.length);
  final out = StringBuffer(prefix);
  var bracket = false;
  for (var i = 0; i < rest.length; i++) {
    final char = rest[i];
    final next = i + 1 < rest.length ? rest[i + 1] : '';
    if (char == '[') bracket = true;
    if (char == ':' && !bracket && i > 0) out.write(zwsp);
    out.write(char);
    if (char == ']') bracket = false;
    if (bracket || next.isEmpty) continue;
    if (char == '.' || char == '/' || (char == '-' && next != '-')) {
      out.write(zwsp);
    }
  }
  return out.toString();
}

/// Ten sam serwer według [serverKey].
bool sameServer(Uri a, Uri b) => serverKey(a) == serverKey(b);

/// Ten sam początek adresu (schemat, host, port) bez podścieżki. Tak porównujemy `host`
/// z powrotu logowania (`window.location.origin` strony serwera).
bool sameOrigin(Uri a, Uri b) =>
    a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
    a.host.toLowerCase() == b.host.toLowerCase() &&
    _port(a) == _port(b);

int _port(Uri uri) => uri.hasPort
    ? uri.port
    : switch (uri.scheme.toLowerCase()) {
        'https' => 443,
        'http' => 80,
        _ => 0,
      };

/// Znany serwer pasujący do [server], albo null. Najpierw adres konta ([KnownServer.baseUrl])
/// wszystkich serwerów, dopiero potem `Site_Url` (gdy [siteUrl]).
///
/// `Site_Url` podaje sam serwer, więc złośliwy serwer może wpisać tam adres cudzego serwera:
/// adres konta zawsze wygrywa z takim podszyciem, a linki z tokenem (`auth`) w ogóle nie
/// korzystają z `Site_Url` ([siteUrl] = false), bo token poszedłby do podszywającego się.
KnownServer? findKnownServer(
  Uri server,
  Iterable<KnownServer> known, {
  bool siteUrl = true,
}) {
  final key = serverKey(server);
  for (final candidate in known) {
    if (serverKey(candidate.baseUrl) == key) return candidate;
  }
  if (!siteUrl) return null;
  for (final candidate in known) {
    if (candidate.addresses.any((a) => serverKey(a) == key)) return candidate;
  }
  return null;
}

/// Nazwa hosta z samych liter ASCII, cyfr, `-` i `_` (punycode `xn--` też). Bez znaków
/// sterujących, kodowania `%` i Unicode: homograf znanej nazwy byłby nie do odróżnienia
/// w oknie z pytaniem o obcy serwer. (Te same zasady co w `parseInviteLink`.)
final _hostName = RegExp(
  r'^[a-z0-9_]([a-z0-9_-]*[a-z0-9_])?(\.[a-z0-9_]([a-z0-9_-]*[a-z0-9_])?)*$',
);

bool _validHost(String host) {
  if (_hostName.hasMatch(host)) return true;
  try {
    Uri.parseIPv6Address(host);
    return true;
  } on FormatException {
    return false;
  }
}

/// Adres serwera z parametru `host` linku: sama nazwa (`chat.firma.pl[:port][/podścieżka]`,
/// wtedy https albo http przy [insecure]) albo pełny początek adresu (`https://chat.firma.pl`,
/// tak podaje go strona logowania serwera). Null, gdy adres jest podejrzany: dane logowania,
/// zapytanie, fragment, znaki spoza nazwy hosta, port spoza 1–65535, `.`/`..` w ścieżce,
/// schemat inny niż http/https.
Uri? linkServer(String host, {bool insecure = false}) {
  final value = host.trim();
  if (value.isEmpty ||
      value.length > 512 ||
      value.contains(RegExp(r'[@?#\\\s]'))) {
    return null;
  }
  final String withScheme;
  if (value.contains('://')) {
    withScheme = value;
  } else {
    withScheme = '${insecure ? 'http' : 'https'}://$value';
  }
  final Uri uri;
  try {
    uri = Uri.parse(withScheme);
  } on FormatException {
    return null;
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  // Uri.parse rozwiązałby `..` po cichu, więc sprawdzamy surowy tekst.
  final rawPath = withScheme.substring(withScheme.indexOf('://') + 3);
  if (rawPath.split('/').skip(1).any((s) => s == '.' || s == '..')) {
    return null;
  }
  return normalizeServer(uri);
}

/// Adres serwera w postaci kanonicznej (schemat i host małymi literami, bez końcowego `/`),
/// albo null, gdy jest podejrzany (patrz [linkServer]).
Uri? normalizeServer(Uri uri) {
  if (uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.any((s) => s == '.' || s == '..')) return null;
  final host = uri.host.toLowerCase();
  if (!_validHost(host) ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
    return null;
  }
  return Uri(
    scheme: uri.scheme.toLowerCase(),
    host: host,
    port: uri.hasPort ? uri.port : null,
    pathSegments: segments.isEmpty ? null : segments,
  );
}
