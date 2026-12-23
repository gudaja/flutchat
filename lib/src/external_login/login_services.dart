import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Rodzaj usługi logowania zewnętrznego (KS-10).
enum LoginServiceKind {
  /// OAuth przez serwer (Passport, Rocket.Chat 9.x): wbudowani dostawcy i własne usługi.
  oauth,

  /// SAML (Premium).
  saml,

  /// CAS. Strona CAS serwera nie wraca do aplikacji linkiem, więc logowanie idzie przez
  /// stronę logowania serwera ([LoginServiceKind.browser]); patrz raport.
  cas,

  /// Strona logowania serwera w przeglądarce (`/home?loginClient=…`): dowolna metoda, jaką
  /// serwer ma na swoim ekranie logowania (także hasło z 2FA, LDAP, CAS).
  browser,
}

/// Usługa logowania z listy serwera.
@immutable
final class LoginService {
  const LoginService({
    required this.kind,
    required this.name,
    this.label = '',
    this.custom = false,
  });

  /// Strona logowania serwera; dostępna zawsze, gdy logowanie zewnętrzne działa na tej
  /// platformie.
  static const browser = LoginService(
    kind: LoginServiceKind.browser,
    name: 'browser',
  );

  final LoginServiceKind kind;

  /// Nazwa w adresie: dostawca OAuth (`github`, `google`, własna nazwa), dostawca SAML
  /// (`clientConfig.provider`) albo `cas`/`browser`.
  final String name;

  /// Tekst przycisku ustawiony na serwerze (`buttonLabelText`); pusty: ekran tworzy własny
  /// („Zaloguj przez GitHub”) z [name]. Kolory przycisków z serwera pomijamy: kolory tylko
  /// z motywu.
  final String label;

  /// Własna usługa OAuth (Premium, licencja `oauth-enterprise`).
  final bool custom;

  @override
  bool operator ==(Object other) =>
      other is LoginService &&
      other.kind == kind &&
      other.name == name &&
      other.label == label &&
      other.custom == custom;

  @override
  int get hashCode => Object.hash(kind, name, label, custom);

  @override
  String toString() => 'LoginService(${kind.name}, $name)';
}

/// Wbudowani dostawcy OAuth obsługiwani przez Rocket.Chat 9.x (`OAuthConfigs`). Usunięci
/// w 9.0 (Facebook, Twitter, LinkedIn, WordPress…) mogą zostać w bazie jako stare rekordy;
/// pomijamy ich, bo ich adres `/oauth/<nazwa>` już nie działa.
const builtInOAuthProviders = {
  'apple',
  'github',
  'gitlab',
  'google',
  'nextcloud',
};

/// Usługi, które Rocket.Chat 9.1 pokazuje w `GET me` z nazwy (`services.github`,
/// `services.gitlab`, `getUserInfo.ts`). O pozostałych mówi tylko `isOAuthUser`.
const servicesNamedInMe = {'github', 'gitlab'};

/// Czy konto [account] mogło zalogować się przez [service]. False tylko wtedy, gdy serwer mówi
/// to na pewno: konto bez żadnej usługi zewnętrznej (udane logowanie przez usługę zawsze ją
/// kontu dopisuje) albo bez usługi, którą serwer pokazuje z nazwy. Strona logowania serwera
/// ([LoginServiceKind.browser]) dopuszcza każdą metodę, więc nie ma czego sprawdzać.
bool accountMayUseService(
  AccountExternalServices account,
  LoginService service,
) {
  if (service.kind == LoginServiceKind.browser) return true;
  if (account.external == false) return false;
  final named = account.named;
  if (named != null &&
      service.kind == LoginServiceKind.oauth &&
      !service.custom &&
      servicesNamedInMe.contains(service.name)) {
    return named.contains(service.name);
  }
  return true;
}

final _safeName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$');

/// Usługi do pokazania z odpowiedzi `settings.oauth` i ustawień publicznych.
///
/// Pole `hideButtonOnMobile` pomijamy: serwer ustawia je dla starych aplikacji mobilnych,
/// które znały tylko dawny przepływ Meteor. LDAP to zwykły formularz hasła, więc go nie
/// ma na liście. CAS pojawia się także wtedy, gdy włączono go samym ustawieniem `CAS_enabled`.
List<LoginService> parseLoginServices(
  List<Json> records, {
  ServerSettings settings = const ServerSettings({}),
}) {
  final services = <LoginService>[];
  var cas = false;
  for (final record in records) {
    final label = switch (record['buttonLabelText']) {
      final String text => text.trim(),
      _ => '',
    };
    final service = switch (record['service']) {
      final String s => s,
      _ => null,
    };
    final name = switch (record['name']) {
      final String s => s,
      _ => null,
    };
    if (service == 'saml') {
      final provider = switch (record['clientConfig']) {
        {'provider': final String p} => p,
        _ => null,
      };
      if (provider != null && _safeName.hasMatch(provider)) {
        services.add(
          LoginService(
            kind: LoginServiceKind.saml,
            name: provider,
            label: label,
          ),
        );
      }
    } else if (service == 'cas') {
      cas = true;
    } else if (service == 'ldap') {
      continue;
    } else if (record['custom'] == true && service != null) {
      if (_safeName.hasMatch(service)) {
        services.add(
          LoginService(
            kind: LoginServiceKind.oauth,
            name: service,
            label: label,
            custom: true,
          ),
        );
      }
    } else {
      final provider = (name ?? service)?.toLowerCase();
      if (provider != null && builtInOAuthProviders.contains(provider)) {
        services.add(
          LoginService(
            kind: LoginServiceKind.oauth,
            name: provider,
            label: label,
          ),
        );
      }
    }
  }
  if (cas || settings.flag('CAS_enabled')) {
    services.add(const LoginService(kind: LoginServiceKind.cas, name: 'cas'));
  }
  // Ta sama usługa dwa razy (np. stary i nowy rekord) to jeden przycisk.
  final seen = <String>{};
  return [
    for (final service in services)
      if (seen.add('${service.kind.name}/${service.name}')) service,
  ];
}
