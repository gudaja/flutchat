// Strona przeglądarki: treść wiadomości, reakcje, podgląd linku i wątek.
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

const _me = UserRef(id: 'u1', username: 'alice', name: 'Alice');
const _bob = UserRef(id: 'u2', username: 'bob', name: 'Bob');

final _demoBlocks = <MdBlock>[
  const MdHeading(3, [MdText('Release 1.2')]),
  const MdParagraph([
    MdText('Hej, '),
    MdBold([MdText('pogrubienie')]),
    MdText(', '),
    MdItalic([MdText('kursywa')]),
    MdText(', '),
    MdStrike([MdText('skreślenie')]),
    MdText(' i '),
    MdInlineCode('kod'),
  ]),
  const MdQuote([
    MdParagraph([MdText('cytat')]),
  ]),
  const MdUnorderedList([
    MdListItem([MdText('lista')]),
    MdListItem([
      MdLink('https://flutter.dev', []),
      MdText(' '),
      MdUserMention('alice', user: _me),
      MdText(' '),
      MdUserMention('bob', user: _bob),
      MdText(' '),
      MdUserMention('all'),
      MdText(' '),
      MdChannelMention(
        'general',
        channel: ChannelRef(id: 'c1', name: 'general'),
      ),
      MdText(' '),
      MdEmoji(unicode: '🚀'),
      MdEmoji(shortCode: 'parrot', source: ':parrot:'),
    ]),
  ]),
  const MdTasks([
    MdTask([MdText('zrobione')], done: true),
    MdTask([MdText('do zrobienia')], done: false),
  ]),
  const MdCode([
    MdCodeLine('void main() {'),
    MdCodeLine("  print('blok kodu');"),
    MdCodeLine('}'),
  ], language: 'dart'),
  const MdTable(
    header: [
      MdTableCell([MdText('Kol A')]),
      MdTableCell([MdText('Kol B')], align: MdTableAlign.center),
      MdTableCell([MdText('Kol C')], align: MdTableAlign.right),
    ],
    rows: [
      MdTableRow([
        MdTableCell([MdText('a1')]),
        MdTableCell([
          MdItalic([MdText('b1')]),
        ]),
        MdTableCell([MdText('c1')]),
      ]),
    ],
  ),
  MdParagraph([
    const MdText('Spoiler: '),
    const MdSpoiler([MdText('Bruce Willis nie żyje')]),
    const MdText(', kolor '),
    const MdColor(21, 111, 245),
    const MdText(', czas '),
    MdTimestamp(
      DateTime.utc(2026, 12, 22, 20, 39),
      MdTimestampFormat.shortDateTime,
    ),
    const MdText(' i wzór '),
    const MdInlineKatex(r'x^2 + y^2'),
  ]),
  const MdSpoilerBlock([
    MdParagraph([MdText('ukryty akapit')]),
  ]),
  const MdBigEmoji([MdEmoji(unicode: '👍'), MdEmoji(unicode: '🎉')]),
];

/// Treść wiadomości z wszystkimi rodzajami węzłów i elementy pod nią.
class MessageDemo extends StatefulWidget {
  const MessageDemo({super.key});

  @override
  State<MessageDemo> createState() => _MessageDemoState();
}

class _MessageDemoState extends State<MessageDemo> {
  String _last = '—';
  bool _mine = true;
  bool _following = true;

  void _log(String event) => setState(() => _last = event);

  late final _options = RcMessageBodyOptions(
    labels: const RcMessageBodyLabels(
      copyCode: 'Kopiuj kod',
      spoiler: 'Spoiler, naciśnij, żeby odsłonić',
    ),
    myUsername: 'alice',
    onLinkTap: (url, _) => _log('link: $url'),
    onUserMentionTap: (m) => _log('wzmianka: @${m.username}'),
    onChannelMentionTap: (m) => _log('kanał: #${m.name}'),
    onCodeCopied: (_) => _log('skopiowano kod'),
    emojiResolver: RcEmojiResolver(
      (code) => switch (code) {
        'thumbsup' => const RcUnicodeEmoji('👍'),
        'tada' => const RcUnicodeEmoji('🎉'),
        _ => null,
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = SizedBox(height: m.spacing(8));
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: m.spacing(640)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RcMessageBody(blocks: _demoBlocks, options: _options),
          gap,
          RcReactionBar(
            reactions: [
              RcReaction(
                shortCode: ':thumbsup:',
                count: _mine ? 2 : 1,
                label: _mine ? 'Ty i bob' : 'bob',
                mine: _mine,
              ),
              const RcReaction(
                shortCode: ':tada:',
                count: 5,
                label: 'carol i 4 inne',
              ),
            ],
            emojiResolver: _options.emojiResolver,
            onToggle: (r) {
              if (r.shortCode == ':thumbsup:') setState(() => _mine = !_mine);
            },
            onAdd: () => _log('dodaj reakcję'),
            addLabel: 'Dodaj reakcję',
          ),
          gap,
          Align(
            alignment: Alignment.centerLeft,
            child: RcLinkPreviewCard(
              url: 'https://flutter.dev',
              title: 'Flutter - Build apps for any screen',
              description:
                  'Flutter transforms the entire app development process.',
              onTap: () => _log('podgląd: https://flutter.dev'),
            ),
          ),
          gap,
          RcThreadSummaryRow(
            openLabel: 'View thread',
            onOpen: () => _log('otwórz wątek'),
            repliesLabel: '1 replies, 9:39 PM',
            following: _following,
            onToggleFollow: () => setState(() => _following = !_following),
            followLabel: _following ? 'Przestań obserwować' : 'Obserwuj',
            unread: RcThreadUnread.mention,
            unreadLabel: 'Nieprzeczytana wzmianka',
          ),
          gap,
          Text(
            'Ostatnia akcja: $_last',
            style: t.c1.copyWith(color: c.fontSecondaryInfo),
          ),
        ],
      ),
    );
  }
}
