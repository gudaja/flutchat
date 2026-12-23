/// Aplikacja do sprawdzenia powrotu logowania na Linuksie (test/helpers/linux_web_auth_check.sh):
/// lokalny serwer HTTP udaje stronę logowania, która przekierowuje do `rocketchat://auth`
/// (wartości atrapy, bez prawdziwych tokenów). [FlutterWebAuthenticator] otwiera okno WebKitGTK;
/// wynik albo błąd trafia do pliku `FLUTCHAT_WEBAUTH_OUT`.
///
///   flutter build linux --debug -t test/helpers/linux_web_auth_app.dart
library;

import 'dart:io';

import 'package:flutchat/src/external_login/login_flow.dart';
import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final out = File(Platform.environment['FLUTCHAT_WEBAUTH_OUT']!);
  void write(String line) =>
      out.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final base = Uri.parse('http://127.0.0.1:${server.port}');
  server.listen((request) async {
    write('http ${request.uri.path}');
    if (request.uri.path == '/home') {
      // Jak strona serwera po logowaniu: klient web RC trzyma token sesji w localStorage
      // (`Meteor.loginToken`) i ciasteczku `rc_token`, potem przekierowuje skryptem do
      // aplikacji tym samym tokenem.
      request.response
        ..headers.contentType = ContentType.html
        ..write(
          '<script> '
          'localStorage.setItem("Meteor.loginToken","atrapa-tokenu"); '
          'document.cookie="rc_token=atrapa-tokenu; max-age=86400; path=/"; '
          'location.href="rocketchat://auth?host=${base.host}%3A'
          '${base.port}&token=atrapa-tokenu&userId=uAtrapa";</script>',
        );
    } else {
      request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  });

  const authenticator = FlutterWebAuthenticator();
  write('supported ${authenticator.isSupported}');
  try {
    final callback = await authenticator.authenticate(
      base.replace(path: '/home', queryParameters: {'loginClient': 'desktop'}),
    );
    final link = parseLoginCallback(callback, server: base);
    final credential = credentialFor(link);
    write(
      'callback ${link.action.name} ${link.userId} ${credential.keys.join(',')}',
    );
  } on Object catch (error) {
    write('error ${error.runtimeType}');
  }
  // WebKit czyści dane stron asynchronicznie, a FlutterWebAuthenticator robi to drugi raz po 3 s
  // (pamięć podręczna HTTP); skrypt sprawdzenia zabija aplikację zaraz po „done”.
  await Future<void>.delayed(const Duration(seconds: 4));
  await server.close(force: true);
  write('done');
}
