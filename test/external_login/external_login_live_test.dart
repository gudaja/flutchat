/// Logowanie zewnętrzne i wersja serwera na żywym serwerze (KS-10/KS-11/KS-12).
///
/// `RC_URL=http://127.0.0.1:3000 RC_TEST_PASSWORD=… flutter test -t live
/// test/external_login/external_login_live_test.dart`, opcjonalnie `RC_USER` (domyślnie `alice`).
///
/// Serwera testowego nie konfigurujemy (żadnych usług OAuth). Pełną drogę OAuth prowadzi lokalna
/// atrapa dostawcy i strony OAuth serwera (`test/helpers/fake_oauth_server.dart`), a jej `/api/…`
/// idzie do prawdziwego serwera: token wznowienia, który „wydaje” strona OAuth, pochodzi ze
/// zwykłego logowania hasłem, więc wymiana tokenu w `POST /api/v1/login {resume}` jest prawdziwa.
@Tags(['live'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/server_support/server_support_cubit.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

import '../helpers/fake_oauth_server.dart';

void main() {
  final env = Platform.environment;
  final url = env['RC_URL'];
  final password = env['RC_TEST_PASSWORD'];
  final user = env['RC_USER'] ?? 'alice';
  final skip = url == null || password == null
      ? 'Brak RC_URL albo RC_TEST_PASSWORD'
      : null;

  late DioServerApi serverApi;
  late DioExternalAuthApi api;
  late Uri base;

  setUp(() async {
    if (skip != null) return;
    serverApi = DioServerApi();
    api = DioExternalAuthApi();
    base = (await serverApi.discover(url!)).baseUrl;
  });

  tearDown(() {
    if (skip != null) return;
    serverApi.close();
  });

  test(
    '/api/info: podpis listy wersji sprawdzony kluczem Rocket.Chat, ocena bez blokady',
    skip: skip,
    () async {
      final info = await api.serverInfo(base);
      expect(info['version'], isA<String>());
      final support = await ServerSupportChecker(api: api).check(base);
      // Lista z serwera jest podpisana: wynik inny niż „nie wiadomo” oznacza przyjęty podpis.
      expect(support.status, isNot(VersionSupportStatus.unknown));
      expect(support.expiration, isNotNull);
    },
  );

  test(
    'settings.oauth: lista usług czytelna (na serwerze testowym pusta)',
    skip: skip,
    () async {
      final records = await api.loginServices(base);
      final services = parseLoginServices(records);
      expect(services.every((s) => s.name.isNotEmpty), isTrue);
    },
  );

  // Atrapa „wydaje” token zwykłego logowania hasłem, więc z punktu widzenia serwera to
  // dokładnie sytuacja z NAP-03: okno logowania zwraca token konta, które nie ma wybranej
  // usługi (`GET me`: `isOAuthUser: false`). Aplikacja musi go odrzucić i wylogować.
  test(
    'pełna droga OAuth przez atrapę dostawcy: token konta bez tej usługi odrzucony i wylogowany',
    skip: skip,
    () async {
      final password0 = await serverApi.login(
        base,
        user: user,
        password: password!,
      );
      final servers = await FakeOAuthServers.start(
        issueToken: () async =>
            (token: password0.authToken, userId: password0.userId),
        proxyApiTo: base,
      );
      final opened = <Session>[];
      final browser = RedirectFollowingAuthenticator();
      final cubit = ExternalLoginCubit(
        api: api,
        authenticator: browser,
        baseUrl: servers.rcUrl,
        onSession: (session) async {
          opened.add(session);
          return true;
        },
        restFor: DioRestApi.new,
        client: LoginClient.desktop,
      );
      Session? stillValid;
      try {
        await cubit.start(
          const LoginService(
            kind: LoginServiceKind.oauth,
            name: FakeOAuthServers.providerName,
          ),
        );
        // Wymiana tokenu i sprawdzenie konta poszły do prawdziwego serwera.
        expect(servers.rcPaths, containsAll(['/api/v1/login', '/api/v1/me']));
        expect(cubit.state.step, ExternalLoginStep.choosing);
        expect(cubit.state.problem, ExternalLoginProblem.otherAccount);
        expect(opened, isEmpty);
        // Token tylko w linku powrotu, nigdy w adresach stron ani w stanie.
        expect(
          browser.visited.any(
            (u) => u.toString().contains(password0.authToken),
          ),
          isFalse,
        );
        expect(cubit.state.toString(), isNot(contains(password0.authToken)));
        // Sesja wylogowana w tle (przez /api atrapy, więc atrapa musi jeszcze działać): token
        // wznowienia przestaje działać. `login {resume}` nie wydaje nowego tokenu, więc samo
        // sprawdzanie niczego nie zmienia.
        for (var i = 0; i < 50; i++) {
          try {
            stillValid = await api.loginWithCredential(base, {
              'resume': password0.authToken,
            });
          } on RcUnauthorizedException {
            stillValid = null;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      } finally {
        await cubit.close();
        await servers.close();
      }
      if (stillValid != null) await DioRestApi(stillValid).logout();
      expect(stillValid, isNull, reason: 'aplikacja nie wylogowała sesji');
    },
  );
}
