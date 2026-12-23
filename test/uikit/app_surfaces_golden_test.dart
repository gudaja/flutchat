@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/uikit/uikit_view_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../helpers/fakes.dart';
import '../login/golden_frames.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import '../video_conf/calls_fakes.dart';

Json _plain(String text) => {'type': 'plain_text', 'text': text};

/// Pokój serwera z dostawcą rozmów: trwająca rozmowa w osi, przycisk w nagłówku.
RoomPageDeps _room() {
  final api = FakeCallsApi();
  api.info['c1'] = call('c1', users: ['anna', 'ewa']);
  return RoomPageDeps(
      restApi: api,
      messages: [
        ...conversation(2),
        videoConfMessage(message('v', after: const Duration(minutes: 3)), 'c1'),
      ],
      session: Session(
        baseUrl: testServerUrl,
        userId: meId,
        authToken: 'tajny-token',
        me: const Me(id: meId, username: 'anna', roles: ['user']),
      ),
    )
    ..permissions = {
      'call-management': {'user'},
    }
    ..uiKit = FakeUiKitApi();
}

/// Odpowiedź aplikacji na działanie użytkownika (ważny `triggerId`).
void _reply(RoomPageDeps deps, String type, Json fields) {
  deps.account.uiKitViews;
  final triggers = deps.account.uiKitTriggers;
  triggers.handle(
    UiKitServerInteraction.fromJson({
      'type': type,
      'triggerId': triggers.create('app-1'),
      'appId': 'app-1',
      ...fields,
    })!,
  );
}

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('okna aplikacji i rozmowa: $id, ${profile.name}', (
        tester,
      ) async {
        final panel = _room();
        final modal = _room();
        await panel.start();
        await modal.start();
        late BuildContext frame;
        _reply(panel, 'contextual_bar.open', {
          'view': {
            'id': 'p1',
            'title': _plain('Zadania'),
            'submit': {
              'type': 'button',
              'actionId': 'save',
              'text': _plain('Zapisz'),
            },
            'blocks': [
              {'type': 'section', 'text': _plain('Trzy otwarte zadania')},
            ],
          },
        });
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            panel.page(
              panel: RoomPanelIds.app,
              panelParam: 'p1',
              panels: roomPanels,
            ),
            // Jak w liście pokoi: baner pod paskiem, w Scaffold.
            Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiKitBannerRegion(
                    account: modal.account,
                    views: modal.account.uiKitViews!,
                  ),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        frame = context;
                        return modal.page();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
          file: 'goldens/okna_aplikacji/${id}_${profile.name}.png',
          prepare: () async {
            _reply(modal, 'banner.open', {
              'viewId': 'b1',
              'variant': 'warning',
              'title': _plain('Przerwa techniczna'),
              'blocks': [
                {
                  'type': 'section',
                  'text': _plain('Serwer będzie niedostępny o 22:00.'),
                },
              ],
            });
            _reply(modal, 'modal.open', {
              'view': {
                'id': 'v1',
                'title': _plain('Nowe zgłoszenie'),
                'submit': {
                  'type': 'button',
                  'actionId': 'send',
                  'style': 'primary',
                  'text': _plain('Wyślij'),
                },
                'close': {
                  'type': 'button',
                  'actionId': 'cancel',
                  'text': _plain('Anuluj'),
                },
                'blocks': [
                  {
                    'type': 'input',
                    'blockId': 'b1',
                    'label': _plain('Tytuł'),
                    'element': {
                      'type': 'plain_text_input',
                      'actionId': 'title',
                      'initialValue': 'Awaria',
                    },
                  },
                ],
              },
            });
            _reply(modal, 'errors', {
              'viewId': 'v1',
              'errors': {'title': 'Tytuł jest za krótki'},
            });
            // `AppSurfaces` otwiera okno w nawigatorze głównym, poza kadrem: tu w kadrze.
            unawaited(
              showRcModal<void>(
                context: frame,
                useRootNavigator: false,
                builder: (_) => UiKitModalView(
                  account: modal.account,
                  views: modal.account.uiKitViews!,
                  viewId: 'v1',
                ),
              ),
            );
            await tester.pumpAndSettle();
          },
        );
      });
    }
  }
}
