import 'package:rc_core/rc_core.dart';

/// Zalogowane konto złożone przez aplikację: klient REST i dane z synchronizacją.
final class Account {
  const Account({required this.api, required this.data});

  final RcRestApi api;
  final AccountRepository data;

  Session get session => api.session;
}

/// Składa konto dla sesji: otwiera bazę, klienta REST i połączenie na żywo.
///
/// [onTokenRejected] wywołuje się, gdy serwer odrzuci token (REST 401 albo DDP `unauthorized`).
/// Fabryka jest wstrzykiwana, bo implementacje (`SyncedAccount`, `DioRestApi`, `DdpRealtime`)
/// powstają w osobnych pakietach. Rzuca [RcException] albo błąd otwarcia bazy.
typedef AccountFactory = Future<Account> Function(
  Session session, {
  required void Function() onTokenRejected,
});
