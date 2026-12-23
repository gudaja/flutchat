@Tags(['golden'])
library;

import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_banner.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_message.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';
import 'e2ee_fakes.dart';

/// Okno na tle jak w goldenach tworzenia pokoju.
Widget _dialog(Widget Function(BuildContext context) build) => Builder(
  builder: (context) => Material(
    child: ColoredBox(
      color: RcColors.of(context).surfaceTint,
      child: Center(child: build(context)),
    ),
  ),
);

void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('hasło szyfrowania: $id, ${profile.name}', (tester) async {
        final save = FakeE2eeCubit.savePassword(keysPersistent: false);
        final enter = FakeE2eeCubit(
          const E2eeStatus(state: E2eState.enterPassword),
        );
        final reset = FakeE2eeCubit(
          const E2eeStatus(
            state: E2eState.ready,
            failure: E2eeFailure.twoFactorRequired,
            twoFactor: RcTwoFactorRequiredException(
              'totp-required',
              method: TwoFactorMethod.password,
            ),
          ),
        );
        final ready = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));
        for (final cubit in [save, enter, reset, ready]) {
          addTearDown(cubit.close);
        }
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          file: 'goldens/haslo/${id}_${profile.name}.png',
          screens: [
            _dialog((_) => SaveE2eePasswordDialog(cubit: save)),
            _dialog((_) => EnterE2eePasswordDialog(cubit: enter)),
            _dialog((_) => ResetE2eeKeysDialog(cubit: reset)),
            Builder(
              builder: (context) => Material(
                color: RcColors.of(context).surfaceRoom,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    E2eeBannerBar(
                      kind: E2eeBannerKind.info,
                      title: 'Zapisz nowe hasło szyfrowania',
                      body:
                          'Kliknij, żeby zobaczyć i zapisać nowe hasło '
                          'szyfrowania.',
                      onTap: _noop,
                    ),
                    E2eeBannerBar(
                      kind: E2eeBannerKind.danger,
                      title: 'Podaj hasło szyfrowania',
                      body:
                          'Hasło szyfrowania wygląda na złe. Kliknij, żeby '
                          'spróbować ponownie.',
                      onTap: _noop,
                    ),
                    E2eeBannerBar(
                      kind: E2eeBannerKind.danger,
                      title: 'Nie udało się uruchomić szyfrowania end-to-end.',
                      action: ('Spróbuj ponownie', _noopAsync),
                    ),
                    E2eeBannerBar(
                      kind: E2eeBannerKind.warning,
                      title:
                          'Brak systemowego magazynu haseł: klucze szyfrowania '
                          'są tylko w pamięci.',
                      onClose: _noop,
                    ),
                    Padding(
                      padding: EdgeInsets.all(16),
                      child: LogoutRisksView(
                        risks: LogoutRisks(
                          unsavedPassword: testE2eePassword,
                          unsentMessages: 3,
                          uploads: 1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _dialog((_) => ChangeE2eePasswordDialog(cubit: ready)),
          ],
          prepare: () async {
            // Złe hasło w oknie „Podaj hasło”.
            final field = find.descendant(
              of: find.byType(EnterE2eePasswordDialog),
              matching: find.byType(TextField),
            );
            await tester.enterText(field, 'zle');
            await tester.tap(
              find.descendant(
                of: find.byType(EnterE2eePasswordDialog),
                matching: find.text('Odblokuj'),
              ),
            );
            await tester.pumpAndSettle();
          },
        );
      });
    }
  }

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('szyfrowany pokój: $id, ${profile.name}', (tester) async {
        Widget room(E2eeRoomBlock block) => Builder(
          builder: (context) => Material(
            color: RcColors.of(context).surfaceRoom,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RcRoomHeader(
                  title: 'tajny',
                  icon: RcIcons.hashtagLock,
                  parent: E2eeRoomIndicator(),
                ),
                const RcRoomTile(
                  title: 'tajny',
                  icon: RcIcons.hashtagLock,
                  titleIcon: RcIcons.key,
                  selected: true,
                  onTap: _noop,
                ),
                const RcRoomTile(
                  title: 'jawny',
                  icon: RcIcons.hashtagLock,
                  onTap: _noop,
                ),
                Expanded(
                  child: E2eeRoomBlockedView(
                    block: block,
                    roomName: 'tajny',
                    onAction: _noop,
                  ),
                ),
              ],
            ),
          ),
        );
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          file: 'goldens/pokoj/${id}_${profile.name}.png',
          screens: [for (final block in E2eeRoomBlock.values) room(block)],
        );
      });
    }
  }

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('wiadomości szyfrowane: $id, ${profile.name}', (
        tester,
      ) async {
        RcMessageTile tile(
          String name,
          Widget body, {
          String? encrypted,
          bool pending = false,
          Widget? notice,
        }) => RcMessageTile(
          avatar: RcAvatar(name: name, size: 36),
          name: name,
          time: '14:05',
          body: body,
          encryptedLabel: encrypted,
          pending: pending,
          linkPreview: notice,
          semanticLabel: name,
        );
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          file: 'goldens/wiadomosci/${id}_${profile.name}.png',
          screens: [
            Builder(
              builder: (context) => Material(
                color: RcColors.of(context).surfaceRoom,
                child: ListView(
                  children: [
                    tile(
                      'ewa',
                      const Text('Odszyfrowana treść'),
                      encrypted: 'Zaszyfrowana end-to-end',
                    ),
                    for (final state in [
                      E2eMessageState.waitingForKey,
                      E2eMessageState.unknownKey,
                      E2eMessageState.corrupted,
                    ])
                      tile('bob', E2eUndecryptableBody(state: state)),
                    tile(
                      'anna',
                      const Text('Czeka na klucze'),
                      encrypted: 'Zaszyfrowana end-to-end',
                      pending: true,
                      notice: const E2eSendBlockNotice(
                        reason: E2eSendBlockReason.waitingForKey,
                        failed: false,
                        onDiscard: _noop,
                      ),
                    ),
                    tile(
                      'anna',
                      const Text('Pokój przestał szyfrować'),
                      notice: const E2eSendBlockNotice(
                        reason: E2eSendBlockReason.encryptionDisabled,
                        failed: true,
                        onRetry: _noop,
                        onDiscard: _noop,
                        onSendUnencrypted: _noop,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      });
    }
  }
}

void _noop() {}

Future<void> _noopAsync() async {}
