import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:go_router/go_router.dart';

/// Przełączanie kont w nawigacji (KS-06): ostatni adres każdego konta, przejście na konto,
/// otwarcie celu (powiadomienie, link) na właściwym koncie i dodawanie konta.
///
/// Samo przełączenie robi przekierowanie routera (`accountRoute`): adres z parametrem konta
/// zmienia aktywne konto w tym samym przejściu, w którym zmienia się ekran.
class AccountSwitcher {
  AccountSwitcher({
    required this._session,
    required this._server,
    this._store,
  });

  final SessionCubit _session;
  final ServerCubit _server;
  final SettingsStore? _store;
  final _locations = <String, String>{};
  GoRouter? _router;

  /// Ostatni adres ekranu konta [accountKey] (bez parametru konta); null: jeszcze żaden.
  String? lastLocation(String accountKey) =>
      _locations[accountKey] ?? _store?.lastLocation(accountKey);

  /// Zaczyna zapamiętywać adresy kont w [router].
  void attach(GoRouter router) {
    _router = router;
    router.routerDelegate.addListener(_record);
  }

  void detach() => _router?.routerDelegate.removeListener(_record);

  void _record() {
    final router = _router;
    if (router == null) return;
    final uri = router.routerDelegate.currentConfiguration.uri;
    final state = _session.state;
    final key = state.activeKey;
    if (state.status != SessionStatus.loggedIn || key == null) return;
    if (!isAccountPath(uri.path)) return;
    // Ekran konta po dodawaniu (np. powrót przyciskiem przeglądarki): koniec dodawania.
    if (state.adding) _session.cancelAdding();
    final active = state.entry(key)!;
    final param = uri.queryParameters[Routes.accountParam];
    // Adres innego konta jeszcze w drodze (przekierowanie zaraz przełączy).
    if (param != null && param != accountRouteId(active.session)) return;
    final location = withAccount(uri.toString(), null);
    if (_locations[key] == location) return;
    _locations[key] = location;
    unawaited(_store?.setLastLocation(key, location));
  }

  /// Adres [location] (domyślnie ostatni adres konta) na koncie [accountKey].
  String locationFor(String accountKey, [String? location]) {
    final state = _session.state;
    final entry = state.entry(accountKey);
    final target = location ?? lastLocation(accountKey) ?? Routes.rooms;
    if (entry == null || !state.multiple) return withAccount(target, null);
    return withAccount(target, accountRouteId(entry.session));
  }

  /// Przechodzi na konto [accountKey] i jego ostatnio otwarty ekran.
  void switchTo(String accountKey) => open(accountKey);

  /// Otwiera [location] na koncie [accountKey] (domyślnie ostatni ekran konta). Konto z
  /// odrzuconym tokenem prowadzi do ponownego logowania.
  void open(String accountKey, [String? location]) {
    final entry = _session.state.entry(accountKey);
    final router = _router;
    if (entry == null || router == null) return;
    if (entry.status == AccountEntryStatus.opening) return;
    if (entry.status == AccountEntryStatus.rejected) {
      _session.activate(accountKey);
      return;
    }
    router.go(locationFor(accountKey, location));
  }

  /// Dodawanie konta: wybór serwera (adres poprzedniego zostaje do poprawienia).
  void startAdding() {
    _session.startAdding();
    _server.change();
    _router?.go(Routes.server);
  }

  /// Powrót z dodawania konta albo z ponownego logowania do otwartego konta.
  void cancelAdding() {
    _session.cancelAdding();
    final key = _session.state.activeKey;
    if (key != null && _session.state.status == SessionStatus.loggedIn) {
      _router?.go(locationFor(key));
    }
  }

  /// Zapomina ostatni adres wylogowanego konta.
  void forget(String accountKey) {
    _locations.remove(accountKey);
    unawaited(_store?.setLastLocation(accountKey, null));
  }
}
