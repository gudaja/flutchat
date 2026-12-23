@Tags(['golden'])
library;

import 'package:flutchat/src/directory/new_chat_dialog.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/golden_frames.dart';
import 'new_chat_harness.dart';

/// Konto z listą pokoi i odpowiedzią serwera na `spotlight`.
Account _account(Future<Spotlight> Function(String query) spotlight) {
  final api = MockRestApi();
  when(() => api.session).thenReturn(testSession(username: 'ja'));
  when(() => api.spotlight(any())).thenAnswer(
    (invocation) => spotlight(invocation.positionalArguments.single as String),
  );
  final rooms = FakeRoomRepository()..current = [general, devTeam, dmEwa];
  return testAccount(
    api: api,
    realtime: MockRealtime(),
    data: FakeAccountRepository(rooms: rooms),
  );
}

/// Ekran z oknem otwartym w jego własnym nawigatorze.
class _Opened extends StatefulWidget {
  const _Opened(this.account);

  final Account account;

  @override
  State<_Opened> createState() => _OpenedState();
}

class _OpenedState extends State<_Opened> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => showRcModal<String>(
        context: context,
        useRootNavigator: false,
        builder: (_) => NewChatDialog(account: widget.account),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: RcColors.of(context).surfaceRoom);
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('nowa rozmowa: $id, ${profile.name}', (tester) async {
        // Wyniki z wybraną osobą i limit; obok brak sieci z lokalnymi trafieniami.
        final found = _account(
          (query) async => query.startsWith('@')
              ? (users: [bob, ewa, ola], rooms: const <Room>[])
              : (users: [bob], rooms: [otherChannel]),
        );
        final offline = _account(
          (_) async => throw const RcNetworkException('offline'),
        );
        final fields = find.descendant(
          of: find.byType(RcSearchField),
          matching: find.byType(TextField),
        );

        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [_Opened(found), _Opened(offline)],
          file: 'goldens/nowa_rozmowa/${id}_${profile.name}.png',
          prepare: () async {
            await tester.enterText(fields.at(0), 'e');
            await tester.enterText(fields.at(1), 'e');
            await tester.pump(const Duration(milliseconds: 300));
            await tester.pump();
            final ola = find.textContaining('Ola Nowak');
            await tester.ensureVisible(ola);
            await tester.pumpAndSettle();
            await tester.tap(ola);
            await tester.pumpAndSettle();
          },
        );
      });
    }
  }
}
