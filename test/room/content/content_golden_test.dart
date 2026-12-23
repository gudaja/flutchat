@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import '../../login/golden_frames.dart';
import 'harness.dart';

/// Czas daleko w przeszłości: podpis daty nie zależy od dnia uruchomienia testu.
final _past = DateTime(2020, 3, 4, 14, 30);

/// Treść, kod, obraz, plik, reakcje i wątek.
List<Message> _first() => [
  fixtureMessage('md-mentions'),
  fixtureMessage('md-code-block'),
  _squareImage(fixtureMessage('att-image')),
  fixtureMessage('att-file'),
  message(
    text: 'Reakcje i wątek',
    reactions: const {
      ':tada:': Reaction(usernames: ['anna', 'bob']),
      ':thumbsup:': Reaction(usernames: ['bob']),
    },
    threadCount: 3,
    threadLastReplyAt: _past,
    threadParticipants: ['uAnna'],
  ),
];

/// Obraz testowy jest kwadratem; wymiary z serwera muszą się z nim zgadzać.
Message _squareImage(Message m) => m.copyWith(
  attachments: [
    for (final a in m.attachments)
      a.copyWith(
        imageDimensions: const ImageDimensions(width: 180, height: 180),
      ),
  ],
);

/// Cytat i karta integracji.
List<Message> _second() {
  final quote = fixtureMessage('quote-permalink');
  return [
    quote.copyWith(
      attachments: [
        for (final a in quote.attachments)
          a.copyWith(
            ts: _past,
            attachments: [
              Attachment(
                authorName: 'Ewa',
                messageLink: 'https://chat.example.com/channel/x?msg=a',
                ts: _past,
                text: 'Zagnieżdżony cytat',
              ),
            ],
          ),
      ],
    ),
    fixtureMessage('att-legacy-fields-actions'),
  ];
}

/// Podgląd linku i dyskusja.
List<Message> _third() => [
  fixtureMessage('url-preview'),
  _pastQuotes(
    fixtureMessage('sys-discussion-created')
        .copyWith(discussionLastMessageAt: _past),
  ),
];

/// Cytaty z czasem [_past] zamiast czasu nagrania fixture.
Message _pastQuotes(Message m) => m.copyWith(
  attachments: [for (final a in m.attachments) a.copyWith(ts: _past)],
);

/// Jak w kafelku wiadomości: tło pokoju i styl tekstu treści.
Widget _screen(ContentHarness h, List<Message> messages) => Builder(
  builder: (context) => ColoredBox(
    color: RcColors.of(context).surfaceRoom,
    child: DefaultTextStyle(
      style: RcTypography.of(context).p2
          .copyWith(color: RcColors.of(context).fontDefault),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [for (final m in messages) h.parts(m)],
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(loadGoldenFonts);

  // Prawdziwy obraz zamiast piksela: widać dopasowanie do zarezerwowanego miejsca.
  final photo = File(
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png',
  ).readAsBytesSync();

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('treść wiadomości: $id, ${profile.name}', (tester) async {
        final h = ContentHarness();
        addTearDown(h.close);
        for (final m in [..._first(), ..._second(), ..._third()]) {
          for (final a in m.attachments) {
            for (final link in [?a.imageUrl, ?a.authorIcon]) {
              h.media.serve(
                Uri.parse('https://chat.example.com').resolve(link),
                FakeMedia(photo),
              );
            }
          }
          for (final u in m.urls) {
            if (u.meta['ogImage'] case final String image) {
              h.media.serve(Uri.parse(image), FakeMedia(photo));
            }
          }
        }

        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            for (final messages in [_first(), _second(), _third()])
              _screen(h, messages),
          ],
          file: 'goldens/tresc/${id}_${profile.name}.png',
          prepare: () => loadImages(tester),
        );
      });

      testWidgets('podgląd obrazu: $id, ${profile.name}', (tester) async {
        final h = ContentHarness();
        addTearDown(h.close);
        final images = [
          imageAttachment(name: 'pierwszy.png', width: 180, height: 180),
          imageAttachment(name: 'drugi.png', width: 180, height: 180),
        ];
        for (final a in images) {
          h.media.serve(
            Uri.parse('https://chat.example.com').resolve(a.titleLink!),
            FakeMedia(photo),
          );
        }
        final frame = goldenFrame(profile);
        await h.pump(
          tester,
          message(attachments: images),
          width: frame.width,
          height: frame.height,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile)),
        );

        await tester.tap(find.byType(AttachmentImageBox).last);
        await tester.pumpAndSettle();
        await loadImages(tester);

        await expectLater(
          find.byType(ImageViewer),
          matchesGoldenFile('goldens/podglad/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
