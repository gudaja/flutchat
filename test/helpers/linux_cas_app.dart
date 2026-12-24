/// Aplikacja do próby CAS w oknie logowania na Linuksie (test/helpers/linux_cas_check.sh):
/// prawdziwy [ExternalLoginCubit], [FlutterWebAuthenticator] (okno WebKitGTK) i prawdziwy serwer
/// Rocket.Chat z CAS ustawionym na atrapę `test/helpers/fake_saml_cas_idp.py`. Wynik (lista usług,
/// kroki i problemy cubitu albo adres powrotu) trafia do pliku `FLUTCHAT_WEBAUTH_OUT`.
///
/// `FLUTCHAT_CAS_MODE`:
/// * `page`: „Zaloguj w przeglądarce” (`/home?loginClient=desktop`); przycisk CAS na stronie serwera
///   klika skrypt sprawdzenia;
/// * `direct`: okno od razu na `CAS_login_url?service=<Site_Url>/_cas/<token>`, czyli droga
///   „credentialToken w adresie `/_cas/`”, jak w dawnym kliencie mobilnym.
///
/// Po `FLUTCHAT_CAS_SECONDS` (domyślnie 45) aplikacja rezygnuje (zamyka okno) i pisze `timeout`.
///
///   flutter build linux --debug -t test/helpers/linux_cas_app.dart
library;

import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/external_login/external_login_cubit.dart';
import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/login_services.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutter/widgets.dart';
import 'package:rc_rest/rc_rest.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final env = Platform.environment;
  final out = File(env['FLUTCHAT_WEBAUTH_OUT']!);
  void write(String line) =>
      out.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
  final server = Uri.parse(env['FLUTCHAT_CAS_SERVER']!);
  final seconds = int.tryParse(env['FLUTCHAT_CAS_SECONDS'] ?? '') ?? 45;
  const authenticator = FlutterWebAuthenticator();

  try {
    if (env['FLUTCHAT_CAS_MODE'] == 'direct') {
      final site = env['FLUTCHAT_CAS_SITE'] ?? server.toString();
      final service = Uri.parse(site)
          .replace(pathSegments: ['_cas', randomToken(17)]);
      final login = Uri.parse(env['FLUTCHAT_CAS_LOGIN_URL']!)
          .replace(queryParameters: {'service': service.toString()});
      write('open direct');
      final callback = await authenticator
          .authenticate(login)
          .timeout(Duration(seconds: seconds));
      write('callback ${callback.scheme}://${callback.host}');
    } else {
      final api = DioExternalAuthApi();
      final cubit = ExternalLoginCubit(
        api: api,
        authenticator: authenticator,
        baseUrl: server,
        onSession: (session) async {
          write('session ${session.me.username}');
          return true;
        },
        restFor: DioRestApi.new,
        client: LoginClient.desktop,
      );
      final steps = cubit.stream.listen(
        (s) => write('state ${s.step.name} ${s.problem?.name ?? '-'}'),
      );
      await cubit.loadServices();
      write(
        'services ${cubit.state.services.map((s) => s.kind.name).join(',')}',
      );
      write('open page');
      final started = cubit.start(LoginService.browser);
      final finished = await started
          .then((_) => true)
          .timeout(Duration(seconds: seconds), onTimeout: () => false);
      if (!finished) {
        write('timeout');
        await cubit.cancel();
      }
      await steps.cancel();
      await cubit.close();
    }
  } on TimeoutException {
    write('timeout');
    await authenticator.cancel();
  } on Object catch (error) {
    write('error ${error.runtimeType}');
  }
  await Future<void>.delayed(const Duration(seconds: 4));
  write('done');
}
