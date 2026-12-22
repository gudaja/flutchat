import 'package:flutchat/src/session/account.dart';
import 'package:rc_core/rc_core.dart';

// Zaślepki do czasu połączenia pakietów w fali 2: wtedy `main` dostanie `DioServerApi`
// i fabrykę z `SyncedAccount`, `DioRestApi` i `DdpRealtime`.

const _message = 'Klient REST nie jest jeszcze podłączony do aplikacji';

/// Serwer, który zawsze odmawia: aplikacja startuje, ale nie da się zalogować.
final class UnwiredServerApi implements RcServerApi {
  const UnwiredServerApi();

  @override
  Future<ServerInfo> discover(String address) =>
      Future.error(const RcApiException(_message, code: 'not-wired'));

  @override
  Future<ServerSettings> publicSettings(Uri baseUrl) =>
      Future.error(const RcApiException(_message, code: 'not-wired'));

  @override
  Future<Session> login(
    Uri baseUrl, {
    required String user,
    required String password,
    String? twoFactorCode,
  }) => Future.error(const RcApiException(_message, code: 'not-wired'));

  @override
  Future<void> sendTwoFactorEmail(Uri baseUrl, {required String user}) =>
      Future.error(const RcApiException(_message, code: 'not-wired'));
}

/// Fabryka, która nie otwiera konta; zapamiętana sesja kończy się komunikatem o błędzie.
Future<Account> unwiredAccountFactory(
  Session session, {
  required void Function() onTokenRejected,
}) => Future.error(const RcApiException(_message, code: 'not-wired'));
