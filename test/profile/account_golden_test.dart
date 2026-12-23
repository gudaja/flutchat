@Tags(['golden'])
library;

import 'package:flutchat/src/profile/account_dialogs.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';
import 'account_harness.dart';

/// Okno otwarte zaraz po pierwszej klatce nad tłem strony.
class _Opened extends StatefulWidget {
  const _Opened(this.open);

  final void Function(BuildContext context) open;

  @override
  State<_Opened> createState() => _OpenedState();
}

class _OpenedState extends State<_Opened> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: RcColors.of(context).surfaceRoom);
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      final theme = RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!;

      testWidgets(
        'profil i bezpieczeństwo: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          final deps = AccountDeps();
          final security = AccountDeps();
          addTearDown(deps.dispose);
          addTearDown(security.dispose);
          await expectGoldenFrames(
            tester,
            theme: theme,
            screens: [profileScreen(deps), securityScreen(security)],
            file: goldenPath('konto', id, profile, direction: direction),
            direction: direction,
            prepare: () async {
              deps.profile.setNickname('Ania');
              await security.twoFactor.startTotp();
              await tester.pumpAndSettle();
            },
          );
        },
      );

      testWidgets('panel konta: $id, ${profile.name}${rtlSuffix(direction)}', (
        tester,
      ) async {
        await expectGoldenFrames(
          tester,
          theme: theme,
          screens: [
            // Panel w miejscu listy pokoi (w palecie nawigacji), obok treść strony.
            Builder(
              builder: (context) => Material(
                type: MaterialType.transparency,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: RcMetrics.of(context).sidebarWidth,
                      child: RcNavScope(
                        child: AccountNav(
                          current: AccountPage.security,
                          settings: const ServerSettings({}),
                          theme: Theme.of(context),
                          onOpen: (_) {},
                          onClose: () {},
                        ),
                      ),
                    ),
                    Expanded(
                      child: ColoredBox(
                        color: RcColors.of(context).surfaceRoom,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          file: goldenPath(
            'konto',
            id,
            profile,
            direction: direction,
            prefix: 'panel_',
          ),
          direction: direction,
        );
      });

      testWidgets(
        'kody zapasowe: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          await expectGoldenFrames(
            tester,
            theme: theme,
            screens: [
              _Opened(
                (context) => showRcModal<void>(
                  context: context,
                  useRootNavigator: false,
                  builder: (_) => BackupCodesDialog([
                    for (var i = 0; i < 12; i++)
                      '${(i * 7919) % 100000}'.padLeft(8, '4'),
                  ]),
                ),
              ),
            ],
            file: goldenPath(
              'konto',
              id,
              profile,
              direction: direction,
              prefix: 'kody_',
            ),
            direction: direction,
          );
        },
      );

      testWidgets(
        'usunięcie konta: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          final deps = AccountDeps();
          addTearDown(deps.dispose);
          await expectGoldenFrames(
            tester,
            theme: theme,
            screens: [
              _Opened(
                (context) => showRcModal<void>(
                  context: context,
                  useRootNavigator: false,
                  builder: (_) =>
                      DeleteAccountDialog(deps.ownAccount, hasPassword: true),
                ),
              ),
            ],
            file: goldenPath(
              'konto',
              id,
              profile,
              direction: direction,
              prefix: 'usuniecie_',
            ),
            direction: direction,
          );
        },
      );
    }
  }
}
