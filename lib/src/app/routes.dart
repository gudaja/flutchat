import 'package:flutchat/src/session/session_cubit.dart';
import 'package:rc_core/rc_core.dart';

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

  /// Szukanie wiadomości we wszystkich pokojach na urządzeniu; tekst w [searchParam].
  static const messageSearch = '/szukaj';
  static const searchParam = 'q';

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
  static const deviceHistory = '/konto/historia';

  /// „O programie”: wersja, serwer i licencje (PUB-06).
  static const about = '/konto/o-programie';

  /// Linki do pokoi jak w kliencie web (SYS-06).
  static const channelLinkPattern = '/channel/:name';
  static const groupLinkPattern = '/group/:name';
  static const directLinkPattern = '/direct/:name';

  /// Parametr z adresem, do którego wrócić po wejściu na konto.
  static const nextParam = 'dalej';

  /// Wiadomość, do której przejść w pokoju albo wątku (`?msg=` jak w oryginale).
  static const messageParam = 'msg';

  /// Konto adresu przy kilku kontach ([accountRouteId]); przy jednym koncie go nie ma.
  static const accountParam = 'konto';

  /// [messageSearch] z tekstem [text] (pusty: bez zmiany szukanego tekstu).
  static String searchMessages(String text) => Uri(
    path: messageSearch,
    queryParameters: text.isEmpty ? null : {searchParam: text},
  ).toString();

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

/// Identyfikator konta w adresie: `<userId>@<host>[:port][ścieżka]`. Bez tokenu i bez schematu,
/// stały mimo zmiany nazwy użytkownika; rozróżnia dwa konta na jednym serwerze.
String accountRouteId(Session session) {
  final url = session.baseUrl;
  final authority = url.hasPort ? '${url.host}:${url.port}' : url.host;
  final path = url.path.endsWith('/')
      ? url.path.substring(0, url.path.length - 1)
      : url.path;
  return '${session.userId}@$authority$path';
}

/// [location] z kontem [routeId] w parametrze [Routes.accountParam] (null: bez parametru).
String withAccount(String location, String? routeId) {
  final uri = Uri.parse(location);
  final query = {...uri.queryParameters}..remove(Routes.accountParam);
  if (routeId != null) query[Routes.accountParam] = routeId;
  return Uri(
    path: uri.path,
    queryParameters: query.isEmpty ? null : query,
  ).toString();
}

/// Ekran konta (w powłoce z listą pokoi): przy kilku kontach jego adres wskazuje konto.
bool isAccountPath(String path) =>
    path == Routes.rooms ||
    path == Routes.directory ||
    path == Routes.messageSearch ||
    path == Routes.roomNotFound ||
    path.startsWith('/pokoj/') ||
    path.startsWith('/konto/');

/// Decyzja o koncie adresu: przejść na inny adres i (albo) przełączyć konto.
typedef AccountRoute = ({String? redirect, String? activate});

/// Konto wskazane adresem przy zalogowaniu (KS-06).
///
/// - Przy kilku kontach ekran konta bez parametru dostaje parametr aktywnego konta (stare
///   linki i `context.go` z ekranów działają dalej).
/// - Parametr innego konta z listy przełącza na nie ((`activate`)); konto i adres
///   zmieniają się w jednym przejściu.
/// - Parametr konta, którego już nie ma (wylogowane), prowadzi do ostatniego adresu
///   aktywnego konta ([lastLocation]) albo do listy pokoi: adres poprzedniego konta nie
///   trafia do następnego.
/// - Przy jednym koncie parametru nie ma: adresy są takie jak przed KS-06.
AccountRoute accountRoute({
  required SessionState state,
  required Uri location,
  String? Function(String accountKey)? lastLocation,
}) {
  const stay = (redirect: null, activate: null);
  final path = location.path;
  if (_entryPaths.contains(path) || path == Routes.invite) return stay;
  final param = location.queryParameters[Routes.accountParam];
  final active = state.entry(state.activeKey ?? '');
  if (active == null) return stay;
  final target = param == null
      ? null
      : state.accounts
            .where((e) => accountRouteId(e.session) == param)
            .firstOrNull;
  String home() => lastLocation?.call(active.key) ?? Routes.rooms;
  if (!state.multiple) {
    if (param == null) return stay;
    // Jedno konto: parametr znika; adres innego (wylogowanego) konta prowadzi do własnego.
    final base = target == null ? home() : location.toString();
    return (redirect: withAccount(base, null), activate: null);
  }
  final activeId = accountRouteId(active.session);
  if (target == null) {
    if (param != null) {
      return (redirect: withAccount(home(), activeId), activate: null);
    }
    if (!isAccountPath(path)) return stay;
    return (
      redirect: withAccount(location.toString(), activeId),
      activate: null,
    );
  }
  if (target.key == active.key) return stay;
  return (redirect: null, activate: target.key);
}

/// [location] bez adresu innego konta niż aktywne (KS-06).
///
/// Wybranie konta z wygasłą sesją prowadzi do logowania z adresu poprzedniego konta, a jego
/// parametr [Routes.accountParam] po zalogowaniu przełączał z powrotem na tamto konto. Taki
/// adres (bieżący albo przekazany w [Routes.nextParam]) zamienia się wtedy na listę pokoi;
/// ekran wejścia zostaje, tylko bez celu.
Uri withoutForeignAccount(SessionState state, Uri location) {
  final active = state.entry(state.activeKey ?? '');
  // Tylko przy wejściu na logowanie; przy starcie adres innego konta to link do niego.
  if (state.status != SessionStatus.tokenRejected ||
      !state.multiple ||
      active == null) {
    return location;
  }
  final own = accountRouteId(active.session);
  bool foreign(Uri? uri) {
    final param = uri?.queryParameters[Routes.accountParam];
    return param != null && param != own;
  }

  final next = location.queryParameters[Routes.nextParam];
  if (!foreign(location) &&
      !foreign(next == null ? null : Uri.tryParse(next))) {
    return location;
  }
  return Uri(
    path: _entryPaths.contains(location.path) ? location.path : Routes.rooms,
  );
}

/// Przekierowanie zależne od sesji i wybranego serwera. Null: zostań.
///
/// Przed wejściem na konto adres docelowy jest zapamiętywany w parametrze [Routes.nextParam],
/// więc link do pokoju działa także po przywróceniu sesji albo zalogowaniu.
///
/// Przy dodawaniu kolejnego konta ([adding]) ekrany wyboru serwera i logowania działają jak
/// bez konta, choć aktywne konto jest zalogowane.
String? sessionRedirect({
  required SessionStatus status,
  required bool serverReady,
  required Uri location,
  bool adding = false,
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
      if (adding && path != Routes.start && _entryPaths.contains(path)) {
        return _entryRedirect(path, serverReady: serverReady, next: null);
      }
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
      return _entryRedirect(path, serverReady: serverReady, next: next);
  }
}

/// Ekrany wejścia: rejestracja i reset hasła wymagają serwera; poza nimi logowanie albo wybór
/// serwera.
String? _entryRedirect(
  String path, {
  required bool serverReady,
  required String? next,
}) {
  if (path == Routes.register || path == Routes.passwordReset) {
    return serverReady ? null : _with(Routes.server, next);
  }
  final target = serverReady ? Routes.login : Routes.server;
  return path == target ? null : _with(target, next);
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
