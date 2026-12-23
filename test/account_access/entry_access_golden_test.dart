@Tags(['golden'])
library;

import 'package:flutchat/src/account_access/password_reset_cubit.dart';
import 'package:flutchat/src/account_access/password_reset_page.dart';
import 'package:flutchat/src/account_access/registration_cubit.dart';
import 'package:flutchat/src/account_access/registration_page.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/golden_frames.dart';

/// Rejestracja z zasadami hasła, powodem i polami własnymi.
const _settings = ServerSettings({
  'Accounts_RegistrationForm': 'Public',
  'Accounts_ManuallyApproveNewUsers': true,
  'Accounts_Password_Policy_Enabled': true,
  'Accounts_Password_Policy_MinLength': 8,
  'Accounts_Password_Policy_AtLeastOneNumber': true,
  'Accounts_CustomFields':
      '{"dzial": {"type": "select", "options": ["IT", "HR"], '
      '"required": true}}',
});

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('rejestracja i reset hasła: $id, ${profile.name}', (
        tester,
      ) async {
        final api = MockServerApi();
        when(() => api.forgotPassword(any(), any())).thenAnswer((_) async {});
        final session = SessionCubit(
          store: MemorySessionStore(),
          accountFactory: FakeAccounts().call,
        );
        final registration = RegistrationCubit(
          api: api,
          baseUrl: testServerUrl,
          onSession: (_) async {},
          settings: _settings,
        );
        final reset = PasswordResetCubit(api: api, baseUrl: testServerUrl);
        final sent = PasswordResetCubit(
          api: api,
          baseUrl: testServerUrl,
          email: 'anna@example.com',
        );
        await sent.send();

        Widget screen<C extends Cubit<Object?>>(C cubit, Widget child) =>
            MultiBlocProvider(
              providers: [
                BlocProvider.value(value: session),
                BlocProvider<C>.value(value: cubit),
              ],
              child: child,
            );

        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            screen<RegistrationCubit>(
              registration,
              RegistrationView(
                server: testServer,
                onBack: () {},
                onSignIn: (_) {},
              ),
            ),
            screen<PasswordResetCubit>(
              reset,
              PasswordResetView(server: testServer, onBack: () {}),
            ),
            screen<PasswordResetCubit>(
              sent,
              PasswordResetView(server: testServer, onBack: () {}),
            ),
          ],
          file: 'goldens/rejestracja-reset/${id}_${profile.name}.png',
          prepare: () async {
            // Hasło spełnia jedną zasadę z dwóch.
            await tester.enterText(
              find.descendant(
                of: find.byType(RcPasswordField).first,
                matching: find.byType(EditableText),
              ),
              'haslo1',
            );
            await tester.pumpAndSettle();
          },
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        await registration.close();
        await reset.close();
        await sent.close();
        await session.close();
      });
    }
  }
}
