import 'package:flutchat/src/permissions/permissions_cubit.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/presence_registry.dart';
import 'package:rc_core/rc_core.dart';

/// Zalogowane konto złożone przez aplikację: klient REST, połączenie na żywo i dane z synchronizacją.
final class Account {
  Account({
    required this.api,
    required this.realtime,
    required this.data,
    this.permissionsCache,
    this._onClose,
  });

  final RcRestApi api;

  /// Obecność, pisanie i powiadomienia. Wiadomości i pokoje aplikacja bierze z [data].
  final RcRealtime realtime;
  final AccountRepository data;

  /// Role uprawnień zapamiętane w bazie konta, dla `PermissionsCubit`. Null, gdy konto ich
  /// nie przechowuje (np. w testach).
  final PermissionsCache? permissionsCache;
  final Future<void> Function()? _onClose;

  PermissionsCubit? _permissions;

  /// Uprawnienia konta, jedne dla wszystkich ekranów. Powstają przy pierwszym użyciu:
  /// połączenie podaje nowemu słuchaczowi bieżący stan, więc nic nie umyka.
  PermissionsCubit get permissions => _permissions ??= PermissionsCubit(
    rest: api,
    realtime: realtime,
    cache: permissionsCache,
  );

  /// Wspólny zbiór śledzonej obecności (lista pokoi i rozmowy).
  late final PresenceRegistry presence = PresenceRegistry(realtime);

  /// Szkice wiadomości do końca pracy z kontem.
  final ComposerDrafts drafts = ComposerDrafts();

  Session get session => api.session;

  /// Zatrzymuje synchronizację i zwalnia bazę oraz połączenia. Konta nie można potem używać.
  Future<void> close() async {
    await _permissions?.close();
    await (_onClose?.call() ?? data.stop());
  }
}

/// Składa konto dla sesji: otwiera bazę, klienta REST i połączenie na żywo.
///
/// [onTokenRejected] wywołuje się, gdy serwer odrzuci token (REST 401 albo DDP `unauthorized`).
/// Fabryka jest wstrzykiwana, żeby testy mogły podać atrapy. Rzuca [RcException] albo błąd
/// otwarcia bazy.
typedef AccountFactory = Future<Account> Function(
  Session session, {
  required void Function() onTokenRejected,
});
