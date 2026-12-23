@Tags(['golden'])
library;

import 'package:flutchat/src/login/login_page.dart';
import 'package:flutchat/src/server/server_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'entry_harness.dart';
import 'golden_frames.dart';

/// Serwer z oboma ostrzeżeniami: stara wersja i połączenie bez szyfrowania.
final _server = ServerInfo(
  baseUrl: Uri.parse('http://chat.example.com'),
  version: '8.4',
  name: 'Przykład',
);

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  /// Atrapa serwera: hasło „haslo”, potem zawsze zły kod TOTP.
  void stubLogin(EntryDeps deps) {
    when(() => deps.api.discover(any()))
        .thenThrow(const RcNotAServerException('html'));
    when(
      () => deps.api.login(
        any(),
        user: any(named: 'user'),
        password: any(named: 'password'),
        twoFactorCode: any(named: 'twoFactorCode'),
      ),
    ).thenAnswer((invocation) async {
      if (invocation.namedArguments[#password] != 'haslo') {
        throw const RcUnauthorizedException('401');
      }
      throw RcTwoFactorRequiredException(
        '2fa',
        method: TwoFactorMethod.totp,
        invalidCode: invocation.namedArguments[#twoFactorCode] != null,
      );
    });
  }

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets(
        'ekrany wejścia: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          // Serwer: adres http i błąd sprawdzania.
          final server = EntryDeps();
          stubLogin(server);
          await server.server.check('http://chat.example.com');

          // Logowanie: ostrzeżenia nad kartą i złe hasło.
          final login = EntryDeps(server: _server);
          stubLogin(login);
          await login.login.submit(user: 'anna', password: 'zle');

          // Drugi składnik: zły kod.
          final code = EntryDeps(server: _server);
          stubLogin(code);
          await code.login.submit(user: 'anna', password: 'haslo');
          await code.login.submitCode('000000');

          await expectGoldenFrames(
            tester,
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
            screens: [
              entryProviders(server, const ServerPage()),
              entryProviders(login, LoginView(server: _server)),
              entryProviders(code, LoginView(server: _server)),
            ],
            file: goldenPath('wejscie', id, profile, direction: direction),
            direction: direction,
          );
          for (final deps in [server, login, code]) {
            await deps.close();
          }
        },
      );
    }
  }
}
