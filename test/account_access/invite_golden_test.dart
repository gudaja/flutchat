@Tags(['golden'])
library;

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/account_access/invite_page.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/golden_frames.dart';

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('zaproszenie: $id, ${profile.name}', (tester) async {
        final api = MockServerApi();
        when(() => api.validateInviteToken(any(), any()))
            .thenAnswer((_) async => true);
        final session = SessionCubit(
          store: MemorySessionStore(),
          accountFactory: FakeAccounts().call,
        );
        final server = ServerCubit(api);
        // Obcy serwer: pytanie z adresem.
        final foreign = InviteFlow(api: api)
          ..start(
            InviteLink(
              server: Uri.parse('https://xn--pple-43d.com:8443/rc'),
              token: 'tok123',
            ),
          );
        // Ważne, bez konta: logowanie albo rejestracja.
        final valid = InviteFlow(api: api)
          ..start(
            InviteLink(
              server: testServerUrl,
              token: 'tok123',
              knownServer: testServerUrl,
            ),
          );
        // Nieważne.
        when(() => api.validateInviteToken(any(), 'stary'))
            .thenAnswer((_) async => false);
        final invalid = InviteFlow(api: api)
          ..start(
            InviteLink(
              server: testServerUrl,
              token: 'stary',
              knownServer: testServerUrl,
            ),
          );

        Widget screen(InviteFlow flow) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: session),
            BlocProvider.value(value: server),
            BlocProvider.value(value: flow),
          ],
          child: InvitePage(
            onSignIn: () {},
            onRegister: (_) {},
            onJoined: (_) {},
            onClose: () {},
          ),
        );

        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [screen(foreign), screen(valid), screen(invalid)],
          file: 'goldens/zaproszenie/${id}_${profile.name}.png',
        );
        await tester.pumpWidget(const SizedBox());
        for (final flow in [foreign, valid, invalid]) {
          await flow.close();
        }
        await server.close();
        await session.close();
      });
    }
  }
}
