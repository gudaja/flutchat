import 'package:flutter/foundation.dart';

/// Link zaproszenia do pokoju (KS-09) rozpoznany przez [parseInviteLink].
@immutable
final class InviteLink {
  const InviteLink({
    required this.server,
    required this.token,
    this.knownServer,
  });

  /// Serwer zapisany w linku (`http`/`https`, bez końcowego `/`, może mieć podścieżkę).
  final Uri server;

  /// Token zaproszenia (`validateInviteToken`, `useInviteToken`).
  final String token;

  /// Pasujący serwer spośród znanych aplikacji (z jego schematem), albo null.
  final Uri? knownServer;

  /// Link prowadzi do serwera, na którym użytkownik już jest. Inaczej to obcy host: ekran
  /// pokazuje jego adres i pyta, czy go dodać, zanim cokolwiek do niego wyśle.
  bool get isKnownServer => knownServer != null;

  /// Adres do użycia: znany serwer wygrywa, więc link z `secure=no` nie obniża https do http.
  Uri get target => knownServer ?? server;

  @override
  bool operator ==(Object other) =>
      other is InviteLink &&
      other.server == server &&
      other.token == token &&
      other.knownServer == knownServer;

  @override
  int get hashCode => Object.hash(server, token, knownServer);

  @override
  String toString() => 'InviteLink($server, known: $isKnownServer)';
}

final _token = RegExp(r'^[A-Za-z0-9_-]+$');

/// Nazwa hosta z samych liter ASCII, cyfr, `-` i `_` (punycode `xn--` też). Bez znaków
/// sterujących, kodowania `%` i Unicode: homograf znanej nazwy byłby nie do odróżnienia
/// w oknie z pytaniem o obcy serwer.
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

/// Rozpoznaje link zaproszenia; null, gdy to nie jest link zaproszenia albo jest podejrzany.
///
/// Rozpoznawane postacie:
/// * `https://go.rocket.chat/invite?host=chat.firma.pl&path=invite%2FTOKEN` (i inny adres
///   z `DeepLink_Url`: dowolna ścieżka kończąca się na `/invite` z parametrami `host` i
///   `path`); `secure=no` oznacza serwer po http;
/// * `rocketchat://invite?host=chat.firma.pl&path=invite/TOKEN`;
/// * `https://chat.firma.pl[/podścieżka]/invite/TOKEN` (adres samego serwera).
///
/// Ochrona przed obcym hostem: wynik mówi, czy serwer jest wśród [knownServers]
/// ([InviteLink.isKnownServer]), a host musi być zwykłą nazwą ASCII (albo adresem IP) bez
/// danych logowania (`user@host`), zapytania, fragmentu i znaków spoza nazwy, z portem
/// 1–65535; parametry `host`, `path` i `secure` nie mogą się powtarzać. Porównanie z [knownServers] pomija schemat,
/// wielkość liter hosta, domyślny port i końcowy `/`.
InviteLink? parseInviteLink(
  String input, {
  Iterable<Uri> knownServers = const [],
}) {
  final Uri uri;
  try {
    uri = Uri.parse(input.trim());
  } on FormatException {
    return null;
  }
  final scheme = uri.scheme.toLowerCase();
  final InviteLink? link;
  if (scheme == 'rocketchat') {
    link = uri.host.toLowerCase() == 'invite' ? _fromQuery(uri) : null;
  } else if (scheme == 'http' || scheme == 'https') {
    link = uri.host.isEmpty || uri.userInfo.isNotEmpty
        ? null
        : _fromDeepLink(uri) ?? _fromServerUrl(uri);
  } else {
    link = null;
  }
  if (link == null) return null;
  final key = _key(link.server);
  for (final known in knownServers) {
    if (_key(known) == key) {
      return InviteLink(
        server: link.server,
        token: link.token,
        knownServer: known,
      );
    }
  }
  return link;
}

/// `…/invite?host=…&path=invite/TOKEN`.
InviteLink? _fromDeepLink(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty || segments.last != 'invite') return null;
  return _fromQuery(uri);
}

InviteLink? _fromQuery(Uri uri) {
  // Zdublowany parametr inny czytnik linku mógłby odczytać inaczej (pierwszy zamiast ostatniego).
  final all = uri.queryParametersAll;
  if (['host', 'path', 'secure'].any((key) => (all[key]?.length ?? 0) > 1)) {
    return null;
  }
  final params = uri.queryParameters;
  final host = params['host'];
  final path = params['path'];
  if (host == null || path == null) return null;
  final pathSegments = path.split('/').where((s) => s.isNotEmpty).toList();
  if (pathSegments.length != 2 || pathSegments.first != 'invite') return null;
  final server = _server(params['secure'] == 'no' ? 'http' : 'https', host);
  return _link(server, pathSegments.last);
}

/// `https://serwer[/podścieżka]/invite/TOKEN`.
InviteLink? _fromServerUrl(Uri uri) {
  if (uri.hasQuery || uri.hasFragment) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length < 2 || segments[segments.length - 2] != 'invite') {
    return null;
  }
  final base = uri.replace(
    pathSegments: segments.sublist(0, segments.length - 2),
  );
  return _link(_normalize(base), segments.last);
}

InviteLink? _link(Uri? server, String token) {
  if (server == null || !_token.hasMatch(token)) return null;
  return InviteLink(server: server, token: token);
}

/// Serwer z parametru `host` (nazwa, port, ewentualnie podścieżka; bez schematu).
Uri? _server(String scheme, String host) {
  if (host.isEmpty ||
      host.contains(RegExp(r'[@?#\\\s]')) ||
      host.contains('://') ||
      // Uri.parse rozwiązałby `..` po cichu.
      host.split('/').any((s) => s == '.' || s == '..')) {
    return null;
  }
  final Uri uri;
  try {
    uri = Uri.parse('$scheme://$host');
  } on FormatException {
    return null;
  }
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return _normalize(uri);
}

Uri? _normalize(Uri uri) {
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

String _key(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final defaultPort =
      (scheme == 'https' && uri.port == 443) ||
      (scheme == 'http' && uri.port == 80);
  final port = uri.hasPort && !defaultPort ? ':${uri.port}' : '';
  final path = uri.pathSegments.where((s) => s.isNotEmpty).join('/');
  return '${uri.host.toLowerCase()}$port/$path';
}
