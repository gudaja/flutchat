import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutter/foundation.dart';

/// Rodzaj akcji linku systemowego (SYS-04).
enum DeepLinkAction {
  /// Logowanie tokenem z linku (`rocketchat://auth`).
  auth,

  /// Otwarcie pokoju, wiadomości albo wątku.
  room,

  /// Zaproszenie do pokoju.
  invite,

  /// Wideokonferencja (`rocketchat://conference`, oryginał na desktopie).
  conference,
}

/// Rozpoznany link systemowy. Wynik [parseDeepLink].
@immutable
sealed class DeepLink {
  const DeepLink({required this.server, this.knownServer});

  /// Serwer z linku w postaci kanonicznej.
  final Uri server;

  /// Pasujący serwer spośród znanych aplikacji, albo null (obcy host: przed czymkolwiek
  /// trzeba zapytać użytkownika, czy go dodać).
  final KnownServer? knownServer;

  DeepLinkAction get action;

  bool get isKnownServer => knownServer != null;

  /// Adres do użycia: znany serwer wygrywa, więc link z `http` nie obniża `https`.
  Uri get target => knownServer?.baseUrl ?? server;
}

/// Sposób logowania z linku `auth`.
enum AuthLinkKind {
  /// `token` i `userId`: token sesji (`login {resume}`), tak wraca logowanie OAuth i strona
  /// serwera z `loginClient=mobile|desktop`.
  resume,

  /// `type=saml` i `credentialToken`: jednorazowy token SAML (`login {saml, credentialToken}`).
  saml,
}

/// `rocketchat://auth?host=…&token=…&userId=…` albo `…&type=saml&credentialToken=…`.
///
/// Token jest tylko w [secret]; [toString] go nie pokazuje. Logowanie z takiego linku zawsze
/// wymaga potwierdzenia użytkownika (cudza strona mogłaby podsunąć token swojego konta).
/// Znany serwer to tylko serwer o tym samym adresie konta; `Site_Url` się tu nie liczy.
final class AuthDeepLink extends DeepLink {
  const AuthDeepLink({
    required super.server,
    required this.kind,
    required this._secret,
    this.userId,
    super.knownServer,
  });

  final AuthLinkKind kind;

  /// Id użytkownika ([AuthLinkKind.resume]).
  final String? userId;
  final String _secret;

  /// Token sesji albo token SAML. Nie logować.
  String get secret => _secret;

  @override
  DeepLinkAction get action => DeepLinkAction.auth;

  @override
  bool operator ==(Object other) =>
      other is AuthDeepLink &&
      other.server == server &&
      other.kind == kind &&
      other.userId == userId &&
      other._secret == _secret &&
      other.knownServer == knownServer;

  @override
  int get hashCode => Object.hash(server, kind, userId, _secret, knownServer);

  @override
  String toString() =>
      'AuthDeepLink($server, ${kind.name}, known: $isKnownServer)';
}

/// Rodzaj pokoju w ścieżce linku (`channel`, `group`, `direct`, `live`).
enum RoomLinkKind { channel, group, direct, live }

/// Pokój, wiadomość albo wątek: `rocketchat://room?host=…&path=channel/nazwa[/thread/tmid]`
/// `&rid=…&messageId=…` albo adres serwera `…/channel/nazwa[?msg=id]`.
final class RoomDeepLink extends DeepLink {
  const RoomDeepLink({
    required super.server,
    this.kind,
    this.name,
    this.rid,
    this.messageId,
    this.threadId,
    super.knownServer,
  }) : assert(name != null || rid != null, 'pokój po nazwie albo po rid');

  /// Null, gdy link podaje tylko [rid].
  final RoomLinkKind? kind;

  /// Nazwa pokoju z ścieżki; w rozmowach bezpośrednich bywa nazwą użytkownika albo `rid`.
  final String? name;
  final String? rid;
  final String? messageId;
  final String? threadId;

  @override
  DeepLinkAction get action => DeepLinkAction.room;

  @override
  bool operator ==(Object other) =>
      other is RoomDeepLink &&
      other.server == server &&
      other.kind == kind &&
      other.name == name &&
      other.rid == rid &&
      other.messageId == messageId &&
      other.threadId == threadId &&
      other.knownServer == knownServer;

  @override
  int get hashCode =>
      Object.hash(server, kind, name, rid, messageId, threadId, knownServer);

  @override
  String toString() =>
      'RoomDeepLink($server, ${kind?.name}/${name ?? rid}'
      '${messageId == null ? '' : ' msg: $messageId'}'
      '${threadId == null ? '' : ' thread: $threadId'})';
}

/// Zaproszenie; szczegóły daje istniejący [InviteLink] (`parseInviteLink`).
final class InviteDeepLink extends DeepLink {
  InviteDeepLink(this.invite) : super(server: invite.server, knownServer: null);

  InviteDeepLink._known(this.invite, KnownServer known)
    : super(server: invite.server, knownServer: known);

  final InviteLink invite;

  @override
  DeepLinkAction get action => DeepLinkAction.invite;

  @override
  bool operator ==(Object other) =>
      other is InviteDeepLink &&
      other.invite == invite &&
      other.knownServer == knownServer;

  @override
  int get hashCode => Object.hash(invite, knownServer);

  @override
  String toString() => 'InviteDeepLink($invite)';
}

/// Wideokonferencja: `rocketchat://conference?host=…&path=conference/<id>`. Oryginał (desktop)
/// otwiera `<serwer>/conference/<id>` w oknie konferencji; tu adres do otwarcia daje [url].
final class ConferenceDeepLink extends DeepLink {
  const ConferenceDeepLink({
    required super.server,
    required this.callId,
    super.knownServer,
  });

  final String callId;

  /// Strona konferencji na serwerze docelowym.
  Uri get url => target.replace(
    pathSegments: [
      ...target.pathSegments.where((s) => s.isNotEmpty),
      'conference',
      callId,
    ],
  );

  @override
  DeepLinkAction get action => DeepLinkAction.conference;

  @override
  bool operator ==(Object other) =>
      other is ConferenceDeepLink &&
      other.server == server &&
      other.callId == callId &&
      other.knownServer == knownServer;

  @override
  int get hashCode => Object.hash(server, callId, knownServer);

  @override
  String toString() => 'ConferenceDeepLink($server, $callId)';
}

/// Najdłuższy przyjmowany link (znaki). Dłuższy to raczej próba nadużycia niż prawdziwy link.
const maxDeepLinkLength = 4096;

/// Adres skracacza linków Rocket.Chat (`DeepLink_Url`).
const deepLinkShortener = 'go.rocket.chat';

/// Schemat linków aplikacji Rocket.Chat (zaszyty w serwerze: tak wraca logowanie).
const deepLinkScheme = 'rocketchat';

final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
final _secret = RegExp(r'^[A-Za-z0-9_\-.~+/=]{8,512}$');
final _name = RegExp(r'^[^\s/\\?#\x00-\x1f\x7f]{1,256}$');

/// Rozpoznaje link systemowy i zwraca akcję; null dla nieznanych, niepełnych i podejrzanych.
///
/// Rozpoznawane postacie (jak w oficjalnych klientach: mobile `parseDeepLinking`, desktop
/// `deepLinks/main.ts`):
/// * `rocketchat://<akcja>?…` i `https://go.rocket.chat/<akcja>?…` z akcją `auth`, `room`,
///   `invite`, `conference`; parametr `host` to nazwa serwera (`secure=no`: http) albo pełny
///   początek adresu;
/// * adres serwera: `…/invite/TOKEN` (przez `parseInviteLink`) oraz `…/channel|group|direct|live/
///   nazwa[?msg=id]` (przez [MessageLinks]; dla znanego serwera z jego `Site_Url`).
///
/// `shareextension` (udostępnianie na telefonie) i dawny `auth?type=oauth&credentialSecret`
/// (usunięty w Rocket.Chat 9.0) dają null. Parametry nie mogą się powtarzać: inny czytnik
/// linku mógłby odczytać inną wartość niż my.
DeepLink? parseDeepLink(
  String input, {
  Iterable<KnownServer> knownServers = const [],
}) {
  final text = input.trim();
  if (text.isEmpty || text.length > maxDeepLinkLength) return null;
  // `Uri.parse` przepuszcza `%ff`, a rzuca dopiero odkodowanie parametrów i segmentów
  // (`queryParameters`, `pathSegments`), więc łapiemy błąd z całego rozpoznawania.
  try {
    return _parse(Uri.parse(text), text, knownServers);
  } on FormatException {
    return null;
  }
}

DeepLink? _parse(Uri uri, String text, Iterable<KnownServer> knownServers) {
  final scheme = uri.scheme.toLowerCase();
  if (scheme == deepLinkScheme) {
    return _action(uri.host.toLowerCase(), uri, text, knownServers);
  }
  if (scheme != 'http' && scheme != 'https') return null;
  if (uri.host.toLowerCase() == deepLinkShortener) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (scheme != 'https' || segments.length != 1 || uri.userInfo.isNotEmpty) {
      return null;
    }
    return _action(segments.single.toLowerCase(), uri, text, knownServers);
  }
  return _serverUrl(uri, text, knownServers);
}

DeepLink? _action(
  String action,
  Uri uri,
  String text,
  Iterable<KnownServer> known,
) {
  final all = uri.queryParametersAll;
  if (all.values.any((values) => values.length > 1)) return null;
  final params = uri.queryParameters;
  return switch (action) {
    'auth' => _auth(params, known),
    'room' => _room(params, known),
    'invite' => _invite(text, known),
    'conference' => _conference(params, known),
    _ => null,
  };
}

Uri? _hostParam(Map<String, String> params) {
  final host = params['host'];
  if (host == null) return null;
  return linkServer(host, insecure: params['secure'] == 'no');
}

DeepLink? _auth(Map<String, String> params, Iterable<KnownServer> known) {
  final server = _hostParam(params);
  if (server == null) return null;
  // Token idzie pod [DeepLink.target]: tylko adres konta, nie `Site_Url` (patrz findKnownServer).
  final match = findKnownServer(server, known, siteUrl: false);
  final type = params['type'];
  if (type == 'saml') {
    final token = params['credentialToken'];
    if (token == null || !_secret.hasMatch(token)) return null;
    return AuthDeepLink(
      server: server,
      kind: AuthLinkKind.saml,
      secret: token,
      knownServer: match,
    );
  }
  if (type != null && type != 'oauth') return null;
  final token = params['token'];
  final userId = params['userId'];
  if (token == null ||
      userId == null ||
      !_secret.hasMatch(token) ||
      !_id.hasMatch(userId)) {
    return null;
  }
  return AuthDeepLink(
    server: server,
    kind: AuthLinkKind.resume,
    secret: token,
    userId: userId,
    knownServer: match,
  );
}

const _roomKinds = {
  'channel': RoomLinkKind.channel,
  'group': RoomLinkKind.group,
  'direct': RoomLinkKind.direct,
  'live': RoomLinkKind.live,
  // Desktop przyjmuje dawną nazwę omnichannel.
  'livechat': RoomLinkKind.live,
};

DeepLink? _room(Map<String, String> params, Iterable<KnownServer> known) {
  final server = _hostParam(params);
  if (server == null) return null;
  final rid = params['rid'];
  final messageId = params['messageId'];
  if ((rid != null && !_id.hasMatch(rid)) ||
      (messageId != null && !_id.hasMatch(messageId))) {
    return null;
  }
  RoomLinkKind? kind;
  String? name;
  String? threadId;
  final path = params['path'];
  if (path != null) {
    // `typ/nazwa[/thread/tmid]` jak w kliencie mobilnym.
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length < 2 || segments.length > 4 || segments.length == 3) {
      return null;
    }
    kind = _roomKinds[segments[0]];
    name = segments[1];
    if (kind == null || !_name.hasMatch(name) || name == '.' || name == '..') {
      return null;
    }
    if (segments.length == 4) {
      if (segments[2] != 'thread' || !_id.hasMatch(segments[3])) return null;
      threadId = segments[3];
    }
  }
  if (name == null && rid == null) return null;
  return RoomDeepLink(
    server: server,
    kind: kind,
    name: name,
    rid: rid,
    messageId: messageId,
    threadId: threadId,
    knownServer: findKnownServer(server, known),
  );
}

DeepLink? _invite(String text, Iterable<KnownServer> known) {
  final invite = parseInviteLink(
    text,
    knownServers: [for (final server in known) ...server.addresses],
  );
  if (invite == null) return null;
  final match = findKnownServer(invite.target, known);
  return match == null
      ? InviteDeepLink(invite)
      : InviteDeepLink._known(invite, match);
}

DeepLink? _conference(Map<String, String> params, Iterable<KnownServer> known) {
  final server = _hostParam(params);
  final path = params['path'];
  if (server == null || path == null) return null;
  final segments = path.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.length != 2 ||
      segments.first != 'conference' ||
      !_id.hasMatch(segments.last)) {
    return null;
  }
  return ConferenceDeepLink(
    server: server,
    callId: segments.last,
    knownServer: findKnownServer(server, known),
  );
}

/// Zastępczy `msg` dla linku do pokoju bez wiadomości: [MessageLinks.parse] rozpoznaje tylko
/// linki z `msg`, a chcemy jego zasad (host `Site_Url` albo adresu serwera, podścieżka).
const _noMessage = '-';

DeepLink? _serverUrl(Uri uri, String text, Iterable<KnownServer> known) {
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  final invite = _invite(text, known);
  if (invite != null) return invite;

  final all = uri.queryParametersAll;
  if ((all['msg']?.length ?? 0) > 1) return null;
  final messageId = uri.queryParameters['msg'];
  if (messageId != null && !_id.hasMatch(messageId)) return null;
  final probeText = Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: {'msg': messageId ?? _noMessage},
  ).toString();

  // Znany serwer: najpierw adresy kont wszystkich serwerów, potem `Site_Url` (serwer może
  // podać cudzy adres jako `Site_Url`; patrz findKnownServer).
  for (final withSiteUrl in [false, true]) {
    for (final server in known) {
      final MessageLink? link;
      try {
        link = MessageLinks(
          siteUrl: withSiteUrl ? server.siteUrl : '',
          serverUrl: server.baseUrl,
        ).parse(probeText);
      } on FormatException {
        continue;
      }
      if (link != null) {
        return _roomFromMessageLink(link, server.baseUrl, messageId, server);
      }
    }
  }

  // Obcy serwer: adres serwera to wszystko przed `typ/nazwa`.
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length < 2) return null;
  final candidate = normalizeServer(
    Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      pathSegments: segments.sublist(0, segments.length - 2),
    ),
  );
  if (candidate == null) return null;
  final link = MessageLinks(siteUrl: '', serverUrl: candidate).parse(probeText);
  if (link == null) return null;
  return _roomFromMessageLink(link, candidate, messageId, null);
}

DeepLink? _roomFromMessageLink(
  MessageLink link,
  Uri server,
  String? messageId,
  KnownServer? known,
) {
  final kind = _roomKinds[link.roomPath];
  // Segmenty ścieżki są już odkodowane (`Uri.pathSegments`).
  final name = link.roomName;
  if (kind == null || !_name.hasMatch(name)) return null;
  final normalized = normalizeServer(server);
  if (normalized == null) return null;
  return RoomDeepLink(
    server: normalized,
    kind: kind,
    name: name,
    messageId: messageId,
    knownServer: known,
  );
}
