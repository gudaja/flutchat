import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutchat/src/external_login/web_authenticator.dart';

/// Atrapa logowania SAML na lokalnych portach, tylko do testów. Odtwarza odpowiedzi
/// Rocket.Chat 9.1.2 (`ee/server/lib/saml/listener.ts`, `lib/SAML.ts`, `lib/Utils.ts`,
/// `loginHandler.ts`, `client/views/root/SAMLLoginRoute.tsx`, `client/lib/buildAuthDeeplinkURL.ts`):
///
/// * bez modułu `saml-enterprise` ([licensed] = false, jak serwer testowy bez licencji):
///   `/_saml/…` daje 404 bez treści, `settings.oauth` nie ma usługi `saml`, a `POST login`
///   z `{saml: true, …}` daje 401 `Unauthorized` (żaden handler nie przyjmuje żądania);
/// * z modułem: `GET /_saml/authorize/<dostawca>/<credentialToken>?loginClient=desktop` → 302 do
///   dostawcy z `SAMLRequest` (DEFLATE + base64, `ID` = `credentialToken` z adresu) i
///   `RelayState=provider=<dostawca>&loginClient=desktop` → dostawca odsyła formularz POST na
///   `/_saml/validate/<dostawca>` → serwer zapisuje profil pod NOWYM losowym tokenem (`Random.id()`)
///   i przekierowuje na `<Site_Url>/saml/<token>?saml_idp_credentialToken=<token>&loginClient=desktop`
///   → strona klienta web otwiera `rocketchat://auth?type=saml&host=<origin>&credentialToken=<token>`
///   (atrapa od razu przekierowaniem 302) → `POST /api/v1/login {saml: true, credentialToken}`
///   (token jednorazowy).
///
/// Dostawca (IdP) to druga atrapa: `GET /sso` oddaje stronę z formularzem wysyłanym na adres ACS
/// z żądania. Podpisu atrapa serwera nie sprawdza; prawdziwego dostawcę z podpisem daje
/// `test/helpers/fake_saml_cas_idp.py`.
class FakeSamlServers {
  FakeSamlServers._(this._rc, this._idp, this.licensed);

  static Future<FakeSamlServers> start({bool licensed = true}) async {
    final rc = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final idp = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final servers = FakeSamlServers._(rc, idp, licensed);
    rc.listen(servers._handleRc);
    idp.listen(servers._handleIdp);
    return servers;
  }

  final HttpServer _rc;
  final HttpServer _idp;

  /// Czy serwer ma moduł licencji `saml-enterprise`.
  final bool licensed;

  static const provider = 'firma';
  static const userId = 'uSaml1';

  final _random = Random.secure();

  /// Tokeny SAML zapisane po `/_saml/validate` (jednorazowe), z nazwą użytkownika.
  final _credentials = <String, String>{};

  /// Wydane tokeny sesji.
  final _sessions = <String>{};

  /// Ścieżki „serwera” w kolejności żądań.
  final rcPaths = <String>[];

  /// `credentialToken` z adresu `/_saml/authorize` i `ID` żądania SAML u dostawcy.
  String? authorizeToken;
  String? requestId;
  String? relayState;

  /// Token zapisany po `/_saml/validate` (inny niż [authorizeToken]).
  String? issuedCredential;

  /// Dane logowania z `POST /api/v1/login`.
  final logins = <Map<String, Object?>>[];

  Uri get rcUrl => Uri.parse('http://127.0.0.1:${_rc.port}');
  Uri get idpUrl => Uri.parse('http://127.0.0.1:${_idp.port}');

  Future<void> close() async {
    await _rc.close(force: true);
    await _idp.close(force: true);
  }

  /// Jak `Random.id()` z Meteor: 17 znaków bez mylących liter.
  String _randomId() {
    const chars = '23456789ABCDEFGHJKLMNPQRSTWXYZabcdefghijkmnopqrstuvwxyz';
    return String.fromCharCodes(
      List.generate(17, (_) => chars.codeUnitAt(_random.nextInt(chars.length))),
    );
  }

  Future<void> _handleRc(HttpRequest request) async {
    final path = request.uri.path;
    rcPaths.add(path);
    final segments = request.uri.pathSegments;
    try {
      if (path.startsWith('/api/')) {
        await _api(request);
      } else if (segments.isNotEmpty && segments.first == '_saml') {
        if (!licensed) {
          // Bez modułu listener przepuszcza żądanie dalej, a RoutePolicy `network` daje 404.
          request.response.statusCode = HttpStatus.notFound;
        } else if (segments.length == 4 && segments[1] == 'authorize') {
          _authorize(request, segments[2], segments[3]);
        } else if (segments.length == 3 && segments[1] == 'validate') {
          await _validate(request, segments[2]);
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
      } else if (segments.length == 2 && segments.first == 'saml') {
        _samlRoute(request, segments[1]);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
    } on Object catch (error) {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.write('$error');
    }
    await request.response.close();
  }

  void _authorize(HttpRequest request, String service, String token) {
    if (service != provider) {
      // Nieznany dostawca: błąd łapie middleware i przekierowuje na stronę główną.
      _redirect(request, rcUrl.replace(path: '/home'));
      return;
    }
    authorizeToken = token;
    final loginClient = request.uri.queryParameters['loginClient'];
    final acs = rcUrl.replace(path: '/_saml/validate/$provider');
    final issued = DateTime.now().toUtc().toIso8601String();
    final authn = [
      '<samlp:AuthnRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" ',
      'ID="$token" Version="2.0" IssueInstant="$issued" ',
      'ProtocolBinding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST" ',
      'AssertionConsumerServiceURL="$acs" ',
      'Destination="${idpUrl.replace(path: '/sso')}">',
      '<saml:Issuer xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion">',
      '${rcUrl.replace(path: '/_saml/metadata/$provider')}</saml:Issuer>',
      '</samlp:AuthnRequest>',
    ].join();
    final encoded = base64.encode(
      ZLibEncoder(raw: true).convert(utf8.encode(authn)),
    );
    final relay = loginClient == 'desktop' || loginClient == 'mobile'
        ? Uri(
            queryParameters: {'provider': provider, 'loginClient': loginClient},
          ).query
        : provider;
    _redirect(
      request,
      idpUrl.replace(
        path: '/sso',
        queryParameters: {'SAMLRequest': encoded, 'RelayState': relay},
      ),
    );
  }

  Future<void> _validate(HttpRequest request, String service) async {
    final form = Uri.splitQueryString(await utf8.decodeStream(request));
    final response = utf8.decode(base64.decode(form['SAMLResponse'] ?? ''));
    final relay = Uri.splitQueryString(form['RelayState'] ?? '');
    final inResponseTo = RegExp('InResponseTo="([^"]+)"')
        .firstMatch(response)
        ?.group(1);
    final user = RegExp('<saml:AttributeValue>([^<]+)</saml:AttributeValue>')
        .firstMatch(response)
        ?.group(1);
    if (service != provider || inResponseTo != authorizeToken || user == null) {
      _redirect(request, rcUrl.replace(path: '/'));
      return;
    }
    final token = issuedCredential = _randomId();
    _credentials[token] = user;
    final loginClient = relay['loginClient'];
    final query = 'saml_idp_credentialToken=$token';
    _redirect(
      request,
      Uri.parse(
        '$rcUrl/saml/$token?$query'
        '${loginClient == 'desktop' || loginClient == 'mobile' ? '&loginClient=$loginClient' : ''}',
      ),
    );
  }

  void _samlRoute(HttpRequest request, String token) {
    final loginClient = request.uri.queryParameters['loginClient'];
    if (loginClient != 'desktop' && loginClient != 'mobile') {
      // Bez loginClient strona loguje sam klient web; aplikacja tu nie trafia.
      request.response.statusCode = HttpStatus.ok;
      return;
    }
    final params = Uri(
      queryParameters: {
        'type': 'saml',
        'host': rcUrl.toString(),
        'credentialToken': token,
      },
    ).query;
    _redirect(request, Uri.parse('rocketchat://auth?$params'));
  }

  Future<void> _api(HttpRequest request) async {
    final path = request.uri.path;
    final text = await utf8.decodeStream(request);
    final body = text.isEmpty ? null : jsonDecode(text);
    final authed =
        request.headers.value('x-user-id') == userId &&
        _sessions.contains(request.headers.value('x-auth-token'));
    Object? reply;
    var status = HttpStatus.ok;
    switch (path) {
      case '/api/v1/settings.oauth':
        reply = {
          'services': [
            if (licensed)
              {
                '_id': 'saml1',
                'service': 'saml',
                'buttonLabelText': 'Konto firmowe',
                'clientConfig': {'provider': provider},
              },
          ],
          'success': true,
        };
      case '/api/v1/login':
        final json = body is Map<String, Object?> ? body : <String, Object?>{};
        logins.add(json);
        final token = json['credentialToken'];
        final user = licensed && json['saml'] == true && token is String
            ? _credentials.remove(token)
            : null;
        if (user == null) {
          status = HttpStatus.unauthorized;
          reply = {
            'success': false,
            'error': 'Unauthorized',
            'message': 'Unauthorized',
          };
        } else {
          final session = 'sesja-${_randomId()}';
          _sessions.add(session);
          reply = {
            'status': 'success',
            'data': {
              'userId': userId,
              'authToken': session,
              'me': {'_id': userId, 'name': 'Test $user', 'username': user},
            },
          };
        }
      case '/api/v1/me' when authed:
        reply = {
          '_id': userId,
          'username': 'jan',
          'isOAuthUser': true,
          'services': {'saml': <String, Object?>{}},
          'success': true,
        };
      case '/api/v1/logout' when authed:
        _sessions.remove(request.headers.value('x-auth-token'));
        reply = {'status': 'success'};
      default:
        status = HttpStatus.unauthorized;
        reply = {'status': 'error', 'message': 'You must be logged in.'};
    }
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(reply));
  }

  Future<void> _handleIdp(HttpRequest request) async {
    try {
      if (request.uri.path == '/sso') {
        final query = request.uri.queryParameters;
        final authn = utf8.decode(
          ZLibDecoder(raw: true).convert(base64.decode(query['SAMLRequest']!)),
        );
        requestId = RegExp(' ID="([^"]+)"').firstMatch(authn)!.group(1);
        relayState = query['RelayState'];
        final acs = RegExp('AssertionConsumerServiceURL="([^"]+)"')
            .firstMatch(authn)!
            .group(1)!;
        final response = base64.encode(
          utf8.encode(
            [
              '<samlp:Response ',
              'xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" ',
              'InResponseTo="$requestId"><saml:Assertion ',
              'xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion">',
              '<saml:AttributeStatement><saml:Attribute Name="username">',
              '<saml:AttributeValue>jan</saml:AttributeValue></saml:Attribute>',
              '</saml:AttributeStatement></saml:Assertion></samlp:Response>',
            ].join(),
          ),
        );
        request.response
          ..headers.contentType = ContentType.html
          ..write(
            [
              '<html><body>',
              '<form method="post" action="${htmlEscape.convert(acs)}">',
              '<input type="hidden" name="SAMLResponse" value="$response">',
              '<input type="hidden" name="RelayState" ',
              'value="${htmlEscape.convert(relayState ?? '')}">',
              '</form><script>document.forms[0].submit()</script></body></html>',
            ].join(),
          );
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
    } on Object catch (error) {
      request.response.statusCode = HttpStatus.internalServerError;
      request.response.write('$error');
    }
    await request.response.close();
  }

  void _redirect(HttpRequest request, Uri location) {
    request.response
      ..statusCode = HttpStatus.found
      ..headers.set(HttpHeaders.locationHeader, location.toString());
  }
}

/// „Przeglądarka” do testów: idzie za przekierowaniami i wysyła formularze, które strona
/// wysyła sama (`document.forms[0].submit()`, jak dostawca SAML z HTTP-POST). Kończy się na
/// adresie ze schematem powrotu; strona bez przekierowania i bez formularza zostaje otwarta,
/// więc jak zamknięcie okna przez użytkownika: [WebAuthCancelled].
class FormPostingAuthenticator implements WebAuthenticator {
  final visited = <String>[];

  @override
  bool get isSupported => true;

  @override
  Future<void> cancel() async {}

  static final _form = RegExp(
    r'<form method="post" action="([^"]+)">(.*?)</form>',
    dotAll: true,
  );
  static final _input = RegExp(
    r'<input type="hidden" name="([^"]+)" value="([^"]*)">',
  );

  @override
  Future<Uri> authenticate(Uri url, {required String callbackScheme}) async {
    final client = HttpClient();
    var current = url;
    String? postBody;
    try {
      for (var hop = 0; hop < 20; hop++) {
        visited.add('${postBody == null ? 'GET' : 'POST'} $current');
        final request = postBody == null
            ? await client.getUrl(current)
            : await client.postUrl(current);
        request.followRedirects = false;
        if (postBody != null) {
          request.headers.contentType = ContentType(
            'application',
            'x-www-form-urlencoded',
          );
          request.write(postBody);
        }
        final response = await request.close();
        final text = await utf8.decodeStream(response);
        final location = response.headers.value('location');
        postBody = null;
        // `isRedirect` liczy przy POST tylko 303; przeglądarka idzie też za 302 po formularzu.
        if (const {301, 302, 303, 307, 308}.contains(response.statusCode) &&
            location != null) {
          final next = current.resolve(location);
          if (next.scheme == callbackScheme) return next;
          current = next;
          continue;
        }
        final form = _form.firstMatch(text);
        if (form == null || !text.contains('document.forms[0].submit()')) {
          throw const WebAuthCancelled();
        }
        const unescape = HtmlUnescape.convert;
        current = current.resolve(unescape(form.group(1)!));
        postBody = Uri(
          queryParameters: {
            for (final input in _input.allMatches(form.group(2)!))
              input.group(1)!: unescape(input.group(2)!),
          },
        ).query;
      }
      throw const WebAuthUnavailable('za dużo przekierowań');
    } finally {
      client.close(force: true);
    }
  }
}

/// Odwrotność `htmlEscape` dla znaków, które ona zmienia.
abstract final class HtmlUnescape {
  static String convert(String text) => text
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&#47;', '/')
      .replaceAll('&#x2F;', '/')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}
