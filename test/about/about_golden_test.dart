@Tags(['golden'])
library;

import 'package:flutchat/src/about/about_page.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/golden_frames.dart';

void main() {
  setUpAll(loadGoldenFonts);

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets('o programie: $id, ${profile.name}${rtlSuffix(direction)}', (
        tester,
      ) async {
        final session = SessionCubit(
          store: MemorySessionStore([testSession()]),
          accountFactory: FakeAccounts().call,
        );
        await session.restore();
        final server = ServerCubit(MockServerApi());
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          direction: direction,
          screens: [
            MultiBlocProvider(
              providers: [
                BlocProvider.value(value: session),
                BlocProvider.value(value: server),
              ],
              child: AboutPage(version: () async => '0.1.0 (1)'),
            ),
          ],
          file: goldenPath('o-programie', id, profile, direction: direction),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await session.close();
        await server.close();
      });
    }
  }
}
