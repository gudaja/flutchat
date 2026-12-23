import 'package:flutchat/src/session/session_cubit.dart';

/// Ścieżki aplikacji.
abstract final class Routes {
  static const start = '/start';
  static const server = '/serwer';
  static const login = '/logowanie';

  /// Ekrany przed wejściem na konto (f9-ekrany-wejscia).
  static const register = '/rejestracja';
  static const passwordReset = '/reset-hasla';

  /// Przyjęcie zaproszenia: dostępne z kontem i bez.
  static const invite = '/zaproszenie';

  /// Login do wpisania na ekranie logowania (np. po założeniu konta).
  static const userParam = 'login';

  static const rooms = '/pokoje';

  /// Katalog kanałów, użytkowników i zespołów.
  static const directory = '/katalog';

  /// Link do pokoju, którego nie ma albo do którego nie mam dostępu.
  static const roomNotFound = '/pokoj-nieznany';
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
  // Po wylogowaniu bieżący pokój należy do poprzedniego konta: następne nie powinno do niego
  // trafiać (ani poznawać jego `rid`). Zostaje tylko cel przekazany z ekranów wejścia, np.
  // link z zimnego startu. Po odrzuconym tokenie wraca zwykle to samo konto, więc pokój zostaje.
  final next = status == SessionStatus.loggedOut && !_entryPaths.contains(path)
      ? null
      : _next(location);
  switch (status) {
    case SessionStatus.restoring:
      return path == Routes.start ? null : _with(Routes.start, next);
    case SessionStatus.loggedIn:
      if (_entryPaths.contains(path)) return next ?? Routes.rooms;
      return null;
    case SessionStatus.loggedOut:
    case SessionStatus.tokenRejected:
      // Zaproszenie obsługuje logowanie i rejestrację samo.
      if (path == Routes.invite) return null;
      // Po przywróceniu sesji bez konta zaproszenie z zimnego startu wraca od razu.
      if (path == Routes.start &&
          next != null &&
          Uri.tryParse(next)?.path == Routes.invite) {
        return next;
      }
      if (path == Routes.register || path == Routes.passwordReset) {
        return serverReady ? null : _with(Routes.server, next);
      }
      final target = serverReady ? Routes.login : Routes.server;
      return path == target ? null : _with(target, next);
  }
}

const _entryPaths = {
  Routes.start,
  Routes.server,
  Routes.login,
  Routes.register,
  Routes.passwordReset,
};

/// Adres docelowy: bieżący, jeśli jest miejscem w aplikacji, albo przekazany dalej.
String? _next(Uri location) {
  if (!_entryPaths.contains(location.path)) {
    return location.path == '/' ? null : location.toString();
  }
  final next = location.queryParameters[Routes.nextParam];
  // Tylko ścieżki wewnątrz aplikacji; `//host` byłby adresem innej strony, a przeglądarka
  // czyta `\` jak `/` (`/\host` to `//host`). Znaki sterujące i odstępy odrzucamy w całości.
  if (next == null ||
      !next.startsWith('/') ||
      next.startsWith('//') ||
      next.contains(_unsafeNext)) {
    return null;
  }
  final nextPath = Uri.tryParse(next)?.path;
  return nextPath == null || _entryPaths.contains(nextPath) ? null : next;
}

final _unsafeNext = RegExp(r'[\\\s\x00-\x1f\x7f]');

String _with(String path, String? next) => next == null
    ? path
    : Uri(path: path, queryParameters: {Routes.nextParam: next}).toString();
