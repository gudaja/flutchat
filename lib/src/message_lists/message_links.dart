import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Link do wiadomości (`?msg=`) jak w kliencie webowym Rocket.Chat:
/// `<Site_Url>/<channel|group|direct|live>/<nazwa albo rid>?msg=<id>`.
///
/// Serwer zamienia link na załącznik-cytat tylko, gdy host linku jest hostem `Site_Url`
/// (sprawdzone na serwerze testowym: link z adresem API bez `Site_Url` zostaje zwykłym
/// tekstem). Dlatego link budujemy z `Site_Url`, a adres serwera jest tylko zapasem.
@immutable
final class MessageLink {
  const MessageLink({
    required this.roomPath,
    required this.roomName,
    required this.messageId,
  });

  /// `channel`, `group`, `direct` albo `live`.
  final String roomPath;

  /// Nazwa pokoju z linku; w rozmowach bezpośrednich zwykle `rid`.
  final String roomName;
  final String messageId;

  @override
  bool operator ==(Object other) =>
      other is MessageLink &&
      other.roomPath == roomPath &&
      other.roomName == roomName &&
      other.messageId == messageId;

  @override
  int get hashCode => Object.hash(roomPath, roomName, messageId);

  @override
  String toString() => 'MessageLink($roomPath/$roomName?msg=$messageId)';
}

/// Budowa i rozpoznawanie linków do wiadomości oraz tekst cytatu i przekazania.
@immutable
final class MessageLinks {
  /// [siteUrl] to `Site_Url` z ustawień publicznych; pusty: [serverUrl].
  MessageLinks({required String siteUrl, required Uri serverUrl})
    : _base = _normalize(
        siteUrl.trim().isEmpty ? serverUrl : Uri.parse(siteUrl.trim()),
      ),
      _server = _normalize(serverUrl);

  factory MessageLinks.fromSettings(ServerSettings settings, Uri serverUrl) =>
      MessageLinks(siteUrl: settings.text('Site_Url'), serverUrl: serverUrl);

  final Uri _base;
  final Uri _server;

  static Uri _normalize(Uri uri) {
    final path = uri.path.endsWith('/')
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;
    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    );
  }

  static String _pathFor(RoomType type) => switch (type) {
    RoomType.channel => 'channel',
    RoomType.privateGroup => 'group',
    RoomType.direct => 'direct',
    RoomType.omnichannel => 'live',
    RoomType.unknown => 'channel',
  };

  /// Link do [message] w pokoju [room]. Rozmowa bezpośrednia, omnichannel (`/live/` jest po
  /// id, a nazwa to imię gościa) i pokój bez nazwy: `rid`.
  ///
  /// Nawiasy w nazwie są kodowane (`%28`, `%29`): `Uri` ich nie koduje, a nawias zamykający
  /// kończyłby link w cytacie `[ ](…)`. Serwer bierze z linku tylko host i `msg`.
  String permalink(Room room, Message message) {
    final name =
        room.type == RoomType.direct ||
            room.type == RoomType.omnichannel ||
            (room.name ?? '').isEmpty
        ? room.id
        : room.name!;
    final segments = [
      ..._base.pathSegments.where((s) => s.isNotEmpty),
      _pathFor(room.type),
      name,
    ];
    return _base
        .replace(pathSegments: segments, queryParameters: {'msg': message.id})
        .toString()
        .replaceAll('(', '%28')
        .replaceAll(')', '%29');
  }

  /// Link do wiadomości na tym serwerze (host `Site_Url` albo adresu serwera), inaczej null.
  MessageLink? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || !uri.hasScheme) return null;
    final id = uri.queryParameters['msg'];
    if (id == null || id.isEmpty) return null;
    if (!_sameOrigin(uri, _base) && !_sameOrigin(uri, _server)) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final prefix = _base.pathSegments.where((s) => s.isNotEmpty).length;
    final rest = _sameOrigin(uri, _base) && segments.length >= prefix + 2
        ? segments.sublist(prefix)
        : segments;
    if (rest.length < 2) return null;
    const known = {'channel', 'group', 'direct', 'live'};
    final kind = rest[rest.length - 2];
    if (!known.contains(kind)) return null;
    return MessageLink(roomPath: kind, roomName: rest.last, messageId: id);
  }

  static bool _sameOrigin(Uri a, Uri b) =>
      a.scheme == b.scheme && a.host == b.host && a.port == b.port;

  /// Wszystkie linki do wiadomości w tekście (np. cytaty `[ ](link)`).
  List<MessageLink> linksIn(String text) => [
    for (final match in _url.allMatches(text)) ?parse(match.group(0)!),
  ];

  static final _url = RegExp(r'https?://[^\s)\]>]+');

  /// Tekst wiadomości z cytatami, patrz [quoteText].
  String quote(List<String> permalinks, String text) =>
      quoteText(permalinks, text);

  /// Przekazanie wiadomości do innego pokoju: sam cytat z opcjonalnym komentarzem.
  String forward(String permalink, {String comment = ''}) =>
      quote([permalink], comment.trim());
}

/// Tekst wiadomości z cytatami jak w kliencie webowym: `[ ](link)` dla każdej cytowanej,
/// oddzielone spacją, potem nowa linia i treść. Serwer zamienia linki w załączniki
/// (do `Message_QuoteChainLimit` poziomów).
String quoteText(List<String> permalinks, String text) {
  if (permalinks.isEmpty) return text;
  final quotes = [for (final link in permalinks) '[ ]($link)'].join(' ');
  return text.isEmpty ? quotes : '$quotes\n$text';
}
