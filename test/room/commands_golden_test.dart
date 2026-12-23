@Tags(['golden'])
library;

import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/command_fakes.dart';
import '../login/golden_frames.dart';
import 'fakes.dart';
import 'room_page_harness.dart';

Map<String, Object?> _plain(String text) => {
  'type': 'plain_text',
  'text': text,
};

const _giphy = SlashCommand(
  command: 'giphy',
  params: 'szukane słowa',
  description: 'Gif z serwisu Giphy',
  providesPreview: true,
  appId: 'giphy-app',
);

/// Pokój z wiadomością z blokami UiKit, dźwiękiem i filmem.
RoomPageDeps _room() {
  final deps = RoomPageDeps(
    messages: [
      message('a', text: 'Głosujemy?').copyWith(
        blocks: [
          {
            'type': 'section',
            'appId': 'poll',
            'text': {'type': 'mrkdwn', 'text': '*Termin spotkania*'},
            'accessory': {
              'type': 'button',
              'actionId': 'vote',
              'text': _plain('Głosuj'),
            },
          },
          {
            'type': 'context',
            'elements': [_plain('Ankieta aplikacji')],
          },
          {
            'type': 'actions',
            'appId': 'poll',
            'elements': [
              {
                'type': 'button',
                'actionId': 'yes',
                'style': 'primary',
                'text': _plain('Wtorek'),
              },
              {
                'type': 'static_select',
                'actionId': 'pick',
                'placeholder': _plain('Inny dzień'),
                'options': [
                  {'text': _plain('Środa'), 'value': 'sr'},
                ],
              },
            ],
          },
        ],
      ),
      message('b', after: const Duration(minutes: 2), text: '').copyWith(
        attachments: const [
          Attachment(
            type: 'file',
            title: 'notatka.ogg',
            titleLink: '/file-upload/A1/notatka.ogg',
            audioUrl: '/file-upload/A1/notatka.ogg',
            audioType: 'audio/ogg',
          ),
        ],
      ),
    ],
  );
  deps
    ..commands = FakeCommandsApi(serverCommands: const [_giphy])
    ..uiKit = FakeUiKitApi();
  return deps;
}

Message _ephemeral() => Message(
  id: 'e1',
  rid: 'r1',
  text: 'Brak komendy `/nieznana`',
  ts: t0.add(const Duration(minutes: 5)),
  author: const UserRef(id: 'rocket.cat', username: 'rocket.cat'),
);

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });
  setUp(
    () =>
        mediaPlaybackFactory = ({required video}) => throw UnimplementedError(),
  );
  tearDown(() => mediaPlaybackFactory = null);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('komendy i bloki: $id, ${profile.name}', (tester) async {
        final list = _room();
        final preview = _room();
        await list.start();
        await preview.start();
        final field = find.descendant(
          of: find.byType(RcComposer),
          matching: find.byType(TextField),
        );
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [preview.page(), list.page()],
          file: 'goldens/komendy/${id}_${profile.name}.png',
          prepare: () async {
            // Podgląd wyników w pierwszym kadrze, w drugim komunikat efemeryczny i bloki.
            list.realtime.emit(EphemeralMessageReceived(_ephemeral()));
            await tester.enterText(field.first, '/giphy kot');
            preview.clock.advance(const Duration(milliseconds: 400));
            await tester.pump();
            final api = preview.commands! as FakeCommandsApi;
            api.previewReplies.last.complete(
              const CommandPreview(
                i18nTitle: 'Wyniki Giphy',
                items: [
                  CommandPreviewItem(
                    id: '1',
                    type: CommandPreviewType.text,
                    value: 'Kot w pudełku',
                  ),
                  CommandPreviewItem(
                    id: '2',
                    type: CommandPreviewType.text,
                    value: 'Kot na klawiaturze',
                  ),
                  CommandPreviewItem(
                    id: '3',
                    type: CommandPreviewType.text,
                    value: 'Śpiący kot',
                  ),
                ],
              ),
            );
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pumpAndSettle();
          },
        );
      });

      testWidgets('lista komend: $id, ${profile.name}', (tester) async {
        final list = _room();
        await list.start();
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [list.page()],
          file: 'goldens/komendy/lista_${id}_${profile.name}.png',
          prepare: () async {
            list.realtime.emit(EphemeralMessageReceived(_ephemeral()));
            await tester.enterText(
              find.descendant(
                of: find.byType(RcComposer),
                matching: find.byType(TextField),
              ),
              '/',
            );
            await tester.pumpAndSettle();
          },
        );
      });
    }
  }
}
