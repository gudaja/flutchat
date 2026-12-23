@Tags(['golden'])
library;

import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutchat/src/login/login_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import 'entry_harness.dart';
import 'golden_frames.dart';

/// Serwer z rejestracją publiczną i resetem hasła.
const _settings = ServerSettings({
  'Accounts_RegistrationForm': 'Public',
  'Accounts_PasswordReset': true,
});

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  Future<EntryDeps> deps() async {
    final deps = EntryDeps(settings: _settings);
    when(() => deps.rest.usernameAvailable(any()))
        .thenAnswer((_) async => false);
    deps.externalApi.services = const [
      {'service': 'github', 'name': 'github'},
      {'service': 'firma', 'custom': true, 'buttonLabelText': 'Konto firmowe'},
    ];
    await deps.loadSettings();
    await deps.external.loadServices();
    return deps;
  }

  Widget login(EntryDeps deps) => entryProviders(
    deps,
    LoginView(server: testServer, onRegister: () {}, onResetPassword: () {}),
  );

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('logowanie zewnętrzne: $id, ${profile.name}', (tester) async {
        // Karta z usługami, linkami i informacją o przerwanym logowaniu.
        final choose = await deps();
        final start = choose.external.start(
          choose.external.state.services.first,
        );
        choose.authenticator.fail(const WebAuthCancelled());
        await start;

        // Okno przeglądarki otwarte.
        final browser = await deps();
        browser.external.start(browser.external.state.services.first).ignore();

        // Wybór nazwy: zajęta.
        final name = await deps();
        name.externalApi
          ..suggestion = 'jan.nowak'
          ..responses.add(fakeSession(testServerUrl, username: ''));
        final named = name.external.start(name.external.state.services.last);
        name.authenticator.returnTo(
          'rocketchat://auth?host=chat.example.com&token=tok-1234567890&userId=u1',
        );
        await named;
        await name.external.submitUsername('jan.nowak');

        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            login(choose),
            // Kręciołek bez animacji, żeby obraz był stały.
            TickerMode(enabled: false, child: login(browser)),
            login(name),
          ],
          file: 'goldens/logowanie-zewnetrzne/${id}_${profile.name}.png',
        );
        for (final d in [choose, browser, name]) {
          await d.close();
        }
        // Opóźnione zadania pól tekstowych po zamknięciu ekranów.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
}
