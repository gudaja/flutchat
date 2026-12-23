import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/session.dart';

// Zadanie f7-linki-logowanie-nagrania: logowanie zewnętrzne (KS-10, KS-11) i obsługiwane
// wersje serwera (KS-12). Osobny kontrakt zamiast nowych metod w [RcServerApi], żeby nie
// ruszać jego implementacji i atrap.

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
}
