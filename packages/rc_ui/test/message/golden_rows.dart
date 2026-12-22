// Wiersze siatek golden treści wiadomości (też dla testów kanarka).
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'support.dart';

/// Szerokość treści w siatce (jak kolumna wiadomości na wąskim desktopie).
const goldenBodyWidth = 420.0;

/// Fixture w goldenach treści: formatowanie w linii i bloki.
const goldenInlineFixtures = [
  'md-emphasis.json',
  'md-mentions.json',
  'md-links.json',
  'md-inline-code.json',
  'md-spoiler-inline.json',
  'md-katex.json',
  'md-timestamps.json',
  'md-big-emoji-3.json',
  'md-color.json',
];
const goldenBlockFixtures = [
  'md-mixed.json',
  'md-lists-nested.json',
  'md-tasks.json',
  'md-table.json',
  'md-spoiler-block.json',
  'md-code-block.json',
];

/// Emoji do goldenów: część kodów zna resolver, reszta zostaje tekstem.
final goldenEmoji = RcEmojiResolver(
  (code) => switch (code) {
    'thumbsup' => const RcUnicodeEmoji('👍'),
    'tada' => const RcUnicodeEmoji('🎉'),
    _ => null,
  },
);

/// Wiersze treści z fixture [names]. Fixture `md-color` ma kolor z treści,
/// spoza motywu, więc testy kanarka go pomijają.
List<GoldenRow> messageBodyGoldenRows(List<String> names) {
  final messages = {for (final (n, m) in loadFixtureMessages()) n: m};
  final options = testOptions(
    onLinkTap: (_) {},
    onUserMentionTap: (_) {},
    onChannelMentionTap: (_) {},
    myUsername: 'r-features-u2',
    emojiResolver: goldenEmoji,
  );
  return [
    for (final name in names)
      GoldenRow(
        name.replaceAll('.json', ''),
        (s, _) => SizedBox(
          width: goldenBodyWidth,
          child: RcMessageBody(
            blocks: messageBlocks(messages[name]!),
            options: options,
          ),
        ),
      ),
  ];
}

/// Wiersze reakcji.
final reactionGoldenRows = [
  GoldenRow(
    'domyślna',
    (s, node) => RcReactionChip(
      shortCode: ':thumbsup:',
      count: 1,
      label: 'alice',
      emojiResolver: goldenEmoji,
      focusNode: node,
      onPressed: s == GoldenState.disabled ? null : () {},
    ),
  ),
  GoldenRow(
    'moja',
    (s, node) => RcReactionChip(
      shortCode: ':tada:',
      count: 12,
      label: 'ja, bob',
      mine: true,
      emojiResolver: goldenEmoji,
      focusNode: node,
      onPressed: s == GoldenState.disabled ? null : () {},
    ),
  ),
  GoldenRow(
    'dodaj',
    (s, node) => RcAddReactionChip(
      label: 'dodaj',
      focusNode: node,
      onPressed: s == GoldenState.disabled ? null : () {},
    ),
  ),
];

/// Obraz podglądu narysowany kolorami motywu (bez sieci i bez kolorów
/// spoza motywu).
ImageProvider previewImage(RcColors c) => _SyncImage(c);

final class _SyncImage extends ImageProvider<_SyncImage> {
  const _SyncImage(this.colors);

  final RcColors colors;

  @override
  Future<_SyncImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_SyncImage key, ImageDecoderCallback decode) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const size = Size(240, 120);
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = colors.surfaceSelected)
      ..drawCircle(
        size.center(Offset.zero),
        size.height / 3,
        Paint()..color = colors.primary.background,
      );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(size.width.toInt(), size.height.toInt());
    picture.dispose();
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: image)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _SyncImage && other.colors == colors;

  @override
  int get hashCode => colors.hashCode;
}

/// Szerokość podglądu linku w siatce: cztery stany muszą zmieścić się
/// w widoku siatki, inaczej tabela ściska kolumnę fokusu do kilkudziesięciu
/// pikseli. Pełną szerokość 368 sprawdza test komponentu.
const _previewWidth = 250.0;

/// Wiersze podglądu linku.
final linkPreviewGoldenRows = [
  GoldenRow(
    'z obrazem',
    (s, node) => Builder(
      builder: (context) => SizedBox(
        width: _previewWidth,
        child: RcLinkPreviewCard(
          url: 'https://flutter.dev',
          title: 'Flutter - Build apps for any screen',
          description:
              'Flutter transforms the entire app development process. '
              'Build, test, and deploy beautiful apps.',
          image: previewImage(RcColors.of(context)),
          focusNode: node,
          onTap: s == GoldenState.disabled ? null : () {},
        ),
      ),
    ),
  ),
  GoldenRow(
    'bez obrazu',
    (s, node) => SizedBox(
      width: _previewWidth,
      child: RcLinkPreviewCard(
        url: 'https://example.com/bardzo/dlugi/adres/strony/bez/tytulu',
        focusNode: node,
        onTap: s == GoldenState.disabled ? null : () {},
      ),
    ),
  ),
];

/// Wiersze metryk wątku; szerokość jak wyżej mieści trzy stany w widoku.
final threadSummaryGoldenRows = [
  for (final (label, unread, following) in [
    ('obserwowany', RcThreadUnread.none, true),
    ('wzmianka', RcThreadUnread.mention, false),
    ('grupa', RcThreadUnread.group, true),
    ('inne', RcThreadUnread.other, true),
  ])
    GoldenRow(
      label,
      (s, node) => SizedBox(
        width: 320,
        child: RcThreadSummaryRow(
          openLabel: 'View thread',
          onOpen: s == GoldenState.disabled ? null : () {},
          repliesLabel: '1 replies, 9:39 PM',
          following: following,
          onToggleFollow: s == GoldenState.disabled ? null : () {},
          followLabel: 'obserwuj',
          unread: unread,
          unreadLabel: 'nieprzeczytane',
          focusNode: node,
          avatarsBuilder: (context) {
            final c = RcColors.of(context);
            final m = RcMetrics.of(context);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final color in [c.badgeLevel1, c.badgeLevel3])
                  Padding(
                    padding: EdgeInsets.only(right: m.spacing(4)),
                    child: ColoredBox(
                      color: color,
                      child: SizedBox.square(dimension: m.spacing(16)),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
];
