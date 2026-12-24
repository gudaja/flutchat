import 'dart:math';

import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Wartość `loginClient`: strona serwera po zalogowaniu przekazuje sesję linkiem
/// `rocketchat://auth` zamiast logować samą siebie. Obie wartości dają ten sam link; serwer
/// rozróżnia je tylko w statystykach.
enum LoginClient { mobile, desktop }

/// Klient dla platformy: telefon albo komputer (web nie obsługuje logowania zewnętrznego).
LoginClient loginClientFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android || TargetPlatform.iOS => LoginClient.mobile,
  _ => LoginClient.desktop,
};

const _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Losowy napis z liter i cyfr z bezpiecznego generatora (domyślnie `Random.secure`).
String randomToken(int length, {Random? random}) {
  final source = random ?? Random.secure();
  return String.fromCharCodes(
    List.generate(
      length,
      (_) => _alphabet.codeUnitAt(source.nextInt(_alphabet.length)),
    ),
  );
}

/// Rozpoczęte logowanie zewnętrzne: adres do otwarcia w przeglądarce.
@immutable
final class ExternalLoginAttempt {
  const ExternalLoginAttempt({
    required this.server,
    required this.service,
    required this.url,
    required this.state,
  });

  final Uri server;
  final LoginService service;

  /// Strona do otwarcia (na serwerze; dalej serwer przekierowuje do dostawcy).
  final Uri url;

  /// Losowy znacznik próby. W SAML to `credentialToken` w ścieżce `/_saml/authorize`;
  /// w OAuth serwer sam pilnuje `state` i PKCE z dostawcą (Passport), a wynik przyjmujemy
  /// tylko z wywołania przeglądarki tej próby i tylko z hostem serwera.
  final String state;

  @override
  String toString() => 'ExternalLoginAttempt($server, $service)';
}

/// Długość losowego `credentialToken` (jak `random(17)` klienta mobilnego, z zapasem).
const loginStateLength = 32;

/// Adres logowania dla [service] na [server] (Rocket.Chat 9.x):
/// * OAuth: `<serwer>/oauth/<nazwa>?loginClient=…` (serwer → dostawca → `/_oauth/<nazwa>` →
///   `/home?loginCode=…`; strona serwera wymienia kod i otwiera `rocketchat://auth?host&token&userId`;
///   przy 2FA serwer najpierw pokazuje własny formularz kodu);
/// * SAML: `<serwer>/_saml/authorize/<dostawca>/<state>?loginClient=…` (powrót
///   `rocketchat://auth?type=saml&host&credentialToken`);
/// * strona serwera: `<serwer>/home?loginClient=…` (po zalogowaniu strona przekazuje bieżącą
///   sesję tym samym linkiem);
/// * CAS: brak ([startsInApp]), [ArgumentError].
ExternalLoginAttempt createLoginAttempt({
  required Uri server,
  required LoginService service,
  required LoginClient client,
  Random? random,
}) {
  final state = randomToken(loginStateLength, random: random);
  final base = server.pathSegments.where((s) => s.isNotEmpty).toList();
  final query = {'loginClient': client.name};
  final segments = switch (service.kind) {
    LoginServiceKind.oauth => ['oauth', service.name],
    LoginServiceKind.saml => ['_saml', 'authorize', service.name, state],
    LoginServiceKind.browser => ['home'],
    LoginServiceKind.cas => throw ArgumentError.value(
      service,
      'service',
      'CAS nie wraca do okna logowania aplikacji',
    ),
  };
  return ExternalLoginAttempt(
    server: server,
    service: service,
    url: server.replace(
      pathSegments: [...base, ...segments],
      queryParameters: query,
    ),
    state: state,
  );
}

/// Dlaczego powrót z przeglądarki odrzucono.
enum LoginCallbackError {
  /// To nie jest link `rocketchat://auth` z kompletem poprawnych parametrów.
  invalid,

  /// `host` w linku nie jest tym serwerem (ani jego `Site_Url`).
  hostMismatch,
}

final class LoginCallbackException implements Exception {
  const LoginCallbackException(this.error);

  final LoginCallbackError error;

  @override
  String toString() => 'LoginCallbackException(${error.name})';
}

/// Sprawdza powrót z przeglądarki (`rocketchat://auth?…`) dla serwera [server] i zwraca
/// dane logowania. Host z linku musi być hostem [server] albo `Site_Url` ([siteUrl]): inaczej
/// token pochodzi z innego serwera. Token idzie potem zawsze do [server], nigdy pod adres z linku.
AuthDeepLink parseLoginCallback(
  Uri callback, {
  required Uri server,
  String siteUrl = '',
}) {
  final link = parseDeepLink(callback.toString());
  if (link is! AuthDeepLink) {
    throw const LoginCallbackException(LoginCallbackError.invalid);
  }
  if (!matchesServer(link.server, server: server, siteUrl: siteUrl)) {
    throw const LoginCallbackException(LoginCallbackError.hostMismatch);
  }
  return link;
}

/// Czy [host] (z linku `auth`) to [server] albo jego `Site_Url`: ten sam host i port
/// (schemat bez znaczenia, bo serwer za pośrednikiem bywa widziany jako `http` i `https`).
bool matchesServer(Uri host, {required Uri server, String siteUrl = ''}) {
  final site = Uri.tryParse(siteUrl.trim());
  return [
    server,
    if (site != null && site.host.isNotEmpty) site,
  ].any((candidate) => _sameHost(host, candidate));
}

bool _sameHost(Uri a, Uri b) {
  if (a.host.toLowerCase() != b.host.toLowerCase()) return false;
  if (!a.hasPort && !b.hasPort) return true;
  return _effectivePort(a) == _effectivePort(b);
}

int _effectivePort(Uri uri) => uri.hasPort
    ? uri.port
    : switch (uri.scheme.toLowerCase()) {
        'https' => 443,
        'http' => 80,
        _ => 0,
      };

/// Dane logowania dla `POST /api/v1/login` z linku `auth`.
Json credentialFor(AuthDeepLink link) => switch (link.kind) {
  AuthLinkKind.resume => {'resume': link.secret},
  AuthLinkKind.saml => {'saml': true, 'credentialToken': link.secret},
};
