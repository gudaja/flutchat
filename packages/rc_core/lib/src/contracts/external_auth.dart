import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/session.dart';

// Zadanie f7-linki-logowanie-nagrania: logowanie zewnętrzne (KS-10, KS-11) i obsługiwane
// wersje serwera (KS-12). Osobny kontrakt zamiast nowych metod w [RcServerApi], żeby nie
// ruszać jego implementacji i atrap.

/// Co serwer mówi o usługach zewnętrznych konta (`GET me`).
///
/// - `external`: `isOAuthUser`, czyli czy konto ma jakąkolwiek usługę zewnętrzną (OAuth, SAML,
///   CAS, LDAP…); null, gdy serwer tego nie podaje. Udane logowanie przez usługę zawsze ją
///   kontu dopisuje, więc `false` znaczy, że konto przez żadną usługę się nie logowało.
/// - `named`: usługi widoczne w `services` z nazwy (Rocket.Chat 9.1 pokazuje tylko `github`
///   i `gitlab`, `getUserInfo.ts`); null, gdy serwer nie podał `services`.
typedef AccountExternalServices = ({bool? external, Set<String>? named});

/// Operacje logowania przez usługi zewnętrzne (OAuth, SAML, CAS, token z linku) i surowe
/// informacje o serwerze.
///
/// Wszystkie metody rzucają wyłącznie `RcException`.
abstract interface class RcExternalAuthApi {
  /// Pełna odpowiedź `GET /api/info` (bez logowania), m.in. `version` i
  /// `supportedVersions.signed` (JWT RS256 z listą wspieranych wersji).
  Future<Json> serverInfo(Uri baseUrl);

  /// Skonfigurowane usługi logowania (`GET /api/v1/settings.oauth`, bez logowania), surowe
  /// rekordy: wbudowane OAuth mają `name`, własne OAuth, SAML i CAS mają `service`.
  Future<List<Json>> loginServices(Uri baseUrl);

  /// Logowanie danymi z usługi zewnętrznej (`POST /api/v1/login`), np. `{resume: token}`,
  /// `{saml: true, credentialToken: …}` albo `{cas: {credentialToken: …}}`.
  ///
  /// Przy `RcTwoFactorRequiredException` powtórz z [twoFactorCode]. Konto bez nazwy
  /// użytkownika (pierwsze logowanie przez OAuth) daje sesję z pustym `me.username`.
  Future<Session> loginWithCredential(
    Uri baseUrl,
    Json credential, {
    String? twoFactorCode,
  });

  /// Propozycja nazwy użytkownika dla konta bez nazwy (`users.getUsernameSuggestion`);
  /// null, gdy serwer nic nie zaproponował.
  Future<String?> usernameSuggestion(Session session);

  /// Usługi zewnętrzne konta zalogowanego sesją [session] (`GET me`), do sprawdzenia, czy
  /// token z okna logowania należy do konta, które ma wybraną usługę.
  Future<AccountExternalServices> accountServices(Session session);
}
