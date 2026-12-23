import 'package:flutchat/src/session/session_cubit.dart';

/// Ścieżki aplikacji.
abstract final class Routes {
  static const start = '/start';
  static const server = '/serwer';
  static const login = '/logowanie';
  static const rooms = '/pokoje';

  /// Katalog kanałów, użytkowników i zespołów.
  static const directory = '/katalog';
  static const roomPattern = '/pokoj/:rid';

  /// Pokój z otwartym panelem bocznym (`RoomPanel.id`), np. `/pokoj/abc/watki`.
  static const roomPanelPattern = '/pokoj/:rid/:panel';

  /// Panel z parametrem, np. wątek: `/pokoj/abc/watek/<id wiadomości>`.
  static const roomPanelParamPattern = '/pokoj/:rid/:panel/:param';

  /// Strony konta: profil, preferencje, bezpieczeństwo.
  static const profile = '/konto/profil';
  static const preferences = '/konto/preferencje';
  static const security = '/konto/bezpieczenstwo';

  /// Linki do pokoi jak w kliencie web (SYS-06).
  static const channelLinkPattern = '/channel/:name';
  static const groupLinkPattern = '/group/:name';
  static const directLinkPattern = '/direct/:name';

  /// Parametr z adresem, do którego wrócić po wejściu na konto.
  static const nextParam = 'dalej';

  /// Wiadomość, do której przejść w pokoju albo wątku (`?msg=` jak w oryginale).
  static const messageParam = 'msg';

  static String room(String rid) => '/pokoj/${Uri.encodeComponent(rid)}';

  /// [location] (pokój albo pokój z panelem) z przejściem do wiadomości [messageId].
  static String withMessage(String location, String messageId) =>
      '$location?$messageParam=${Uri.encodeQueryComponent(messageId)}';

  static String roomPanel(String rid, String panel, [String? param]) => [
    room(rid),
    Uri.encodeComponent(panel),
    if (param != null) Uri.encodeComponent(param),
  ].join('/');
}

/// Przekierowanie zależne od sesji i wybranego serwera. Null: zostań.
///
/// Przed wejściem na konto adres docelowy jest zapamiętywany w parametrze [Routes.nextParam],
/// więc link do pokoju działa także po przywróceniu sesji albo zalogowaniu.
String? sessionRedirect({
  required SessionStatus status,
  required bool serverReady,
  required Uri location,
}) {
  final path = location.path;
  final next = _next(location);
  switch (status) {
    case SessionStatus.restoring:
      return path == Routes.start ? null : _with(Routes.start, next);
    case SessionStatus.loggedIn:
      if (path == Routes.start ||
          path == Routes.server ||
          path == Routes.login) {
        return next ?? Routes.rooms;
      }
      return null;
    case SessionStatus.loggedOut:
    case SessionStatus.tokenRejected:
      final target = serverReady ? Routes.login : Routes.server;
      return path == target ? null : _with(target, next);
  }
}

const _entryPaths = {Routes.start, Routes.server, Routes.login};

/// Adres docelowy: bieżący, jeśli jest miejscem w aplikacji, albo przekazany dalej.
String? _next(Uri location) {
  if (!_entryPaths.contains(location.path)) {
    return location.path == '/' ? null : location.toString();
  }
  final next = location.queryParameters[Routes.nextParam];
  // Tylko ścieżki wewnątrz aplikacji; `//host` byłby adresem innej strony.
  if (next == null || !next.startsWith('/') || next.startsWith('//')) {
    return null;
  }
  final nextPath = Uri.tryParse(next)?.path;
  return nextPath == null || _entryPaths.contains(nextPath) ? null : next;
}

String _with(String path, String? next) => next == null
    ? path
    : Uri(path: path, queryParameters: {Routes.nextParam: next}).toString();
