import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Obrazy awatarów z serwera konta.
///
/// Token idzie w zapytaniu (`rc_uid`, `rc_token`): przy blokadzie dostępu bez logowania
/// serwer ignoruje nagłówki i oddaje SVG z inicjałami. Klucz pamięci podręcznej jest bez
/// tokenu, żeby nowe logowanie nie unieważniało obrazów. Bez etagu adres się nie zmienia,
/// więc nowy obraz wymaga etagu z serwera.
final class RoomListAvatars {
  const RoomListAvatars(this._session);

  final Session _session;

  /// Awatar użytkownika [username]; [size] w pikselach fizycznych.
  ImageProvider user(String username, {required int size, String? etag}) =>
      _image(['avatar', username], size, etag);

  /// Awatar pokoju; serwer ma go tylko z własnym obrazem (z etagiem).
  ImageProvider room(String rid, {required int size, String? etag}) =>
      _image(['avatar', 'room', rid], size, etag);

  ImageProvider _image(List<String> path, int size, String? etag) {
    final base = _session.baseUrl;
    final query = {'format': 'png', 'size': '$size', 'etag': ?etag};
    final url = base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        ...path,
      ],
      queryParameters: query,
    );
    final withToken = url.replace(
      queryParameters: {
        ...query,
        'rc_uid': _session.userId,
        'rc_token': _session.authToken,
      },
    );
    return CachedNetworkImageProvider(
      withToken.toString(),
      cacheKey: url.toString(),
    );
  }
}
