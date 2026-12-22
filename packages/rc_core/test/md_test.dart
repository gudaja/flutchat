import 'dart:convert';
import 'dart:io';

import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

const _fixtureDir = '../../test/fixtures/md';

Json _fixture(String name) =>
    jsonDecode(File('$_fixtureDir/$name.json').readAsStringSync()) as Json;

Message _message(String name) =>
    Message.fromJson(_fixture(name)['message']! as Json);

List<MdBlock> _blocks(String name) => messageBlocks(_message(name));

/// Wszystkie węzły drzewa, bez rekurencji.
List<MdNode> _allNodes(List<MdNode> roots) {
  final out = <MdNode>[];
  final stack = [...roots.reversed];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    out.add(node);
    stack.addAll(node.childNodes.reversed);
  }
  return out;
}

List<MdFallback> _fallbacks(List<MdNode> roots) =>
    _allNodes(roots).whereType<MdFallback>().toList();

int _depth(MdNode node) {
  var max = 0;
  final stack = [(node, 1)];
  while (stack.isNotEmpty) {
    final (current, depth) = stack.removeLast();
    if (depth > max) max = depth;
    for (final child in current.childNodes) {
      stack.add((child, depth + 1));
    }
  }
  return max;
}

/// Drzewo `md` znalezione w fixture razem z treścią, z której powstało.
typedef _FoundMd = ({
  String where,
  List<Object?> md,
  String source,
  List<UserRef> mentions,
  List<ChannelRef> channels,
});

List<_FoundMd> _findMd(Object? json, String file) {
  final found = <_FoundMd>[];
  final stack = <Object?>[json];
  while (stack.isNotEmpty) {
    final item = stack.removeLast();
    if (item is List<Object?>) {
      stack.addAll(item);
    } else if (item is Json) {
      List<T> refs<T>(String key, T Function(Json) read) => [
        for (final ref in (item[key] as List<Object?>?) ?? const <Object?>[])
          read(ref! as Json),
      ];
      final mentions = refs('mentions', UserRef.fromJson);
      final channels = refs('channels', ChannelRef.fromJson);
      for (final (key, sourceKey) in [
        ('md', item.containsKey('msg') ? 'msg' : 'text'),
        ('descriptionMd', 'description'),
      ]) {
        final md = item[key];
        if (md is List<Object?>) {
          found.add((
            where: '$file:$key',
            md: md,
            source: (item[sourceKey] as String?) ?? '',
            mentions: mentions,
            channels: channels,
          ));
        }
      }
      stack.addAll(item.values);
    }
  }
  return found;
}

List<MdBlock> _parse(_FoundMd found) => parseMd(
  found.md,
  source: found.source,
  mentions: found.mentions,
  channels: found.channels,
);

Iterable<String> _words(String text) =>
    RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text).map((m) => m[0]!);

/// Tekst do porównań z treścią: z pokazanymi spoilerami i czasem w zapisie autora.
String _sourceLike(List<MdBlock> blocks) => plainText(
  blocks,
  showSpoilers: true,
  formatTimestamp: (t) => t.source ?? '',
);

List<MdBlock> _parseOne(Object? node, {String source = ''}) =>
    parseMd([node], source: source);

Json _p(List<Object?> inlines) => {'type': 'PARAGRAPH', 'value': inlines};
Json _t(String text) => {'type': 'PLAIN_TEXT', 'value': text};

void main() {
  final fixtureFiles =
      Directory(_fixtureDir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final allMd = [
    for (final file in fixtureFiles)
      ..._findMd(
        jsonDecode(file.readAsStringSync()),
        file.uri.pathSegments.last,
      ),
  ];

  group('fixtures z serwera', () {
    test('są wszystkie drzewa md, także z załączników i ramek DDP', () {
      expect(fixtureFiles.length, greaterThanOrEqualTo(80));
      expect(allMd.length, greaterThanOrEqualTo(50));
      expect(
        allMd.map((f) => f.where),
        containsAll([
          'quote-permalink.json:md',
          'att-file.json:descriptionMd',
          'ddp-stream-room-messages-new.json:md',
        ]),
      );
    });

    test('parsują się bez węzłów nieznanych i bez utraty bloków', () {
      for (final found in allMd) {
        final blocks = _parse(found);
        expect(_fallbacks(blocks), isEmpty, reason: found.where);
        expect(blocks, hasLength(found.md.length), reason: found.where);
      }
    });

    test('tekst z drzewa zgadza się z treścią', () {
      for (final found in allMd) {
        final text = _sourceLike(_parse(found));
        expect(text, isNot(contains('\n')), reason: found.where);
        // Każde słowo z drzewa występuje w treści, w tej samej kolejności.
        var position = 0;
        for (final word in _words(text)) {
          final index = found.source.indexOf(word, position);
          expect(index, isNot(-1), reason: '${found.where}: "$word"');
          position = index + word.length;
        }
        // I odwrotnie: drzewo nie gubi słów poza adresami odnośników,
        // językiem kodu, znacznikiem zadania i numerami punktów.
        var rest = found.source;
        for (final node in _allNodes(_parse(found))) {
          if (node case MdLink(:final url) || MdImage(:final url)) {
            rest = rest.replaceAll(url, ' ');
          }
        }
        const syntax = {'yaml', 'dart', 'md', 'x', '1', '2', '5'};
        final missing = _words(rest)
            .toSet()
            .difference({..._words(text), ...syntax});
        expect(missing, isEmpty, reason: found.where);
      }
    });

    test('daje czytelny podgląd typowych wiadomości', () {
      String preview(String name) => plainText(
        _blocks(name),
        formatTimestamp: (t) => '<${t.format.code}>',
      );
      expect(
        preview('md-emphasis'),
        'bold bold2 italic italic2 strike strike2 bold italic strike bold',
      );
      expect(preview('md-headings'), 'H1 H2 H3 H4 ##### H5');
      expect(
        preview('md-mixed'),
        'Release 1.2 Zmiany: poprawka #123 dla @r-features-u2 PR '
        'uwaga: wdrożenie <f> version: 2',
      );
      expect(preview('md-spoiler-inline'), 'Zakończenie: ••• koniec');
      expect(preview('md-spoiler-block'), '•••');
      expect(preview('md-table'), 'Kol A Kol B Kol C a1 b1 c|1 a2 b2 c2');
      expect(preview('md-tasks'), 'zrobione do zrobienia ważne');
      expect(preview('md-lists-nested'), 'a b c d');
      expect(preview('md-line-breaks'), 'linia 1 linia 2 linia po 2 pustych');
      expect(preview('md-big-emoji-3'), '👍 :tada: 🚀');
      expect(preview('md-emoji'), 'Hej :smile: 👍 :) <3 :nieistniejace_emoji:');
      expect(preview('md-image'), 'alt tekst');
      expect(preview('md-color'), 'Kolor color:#ff0000 i color:#00ff0080');
      // Pusty odnośnik do cytowanej wiadomości nie trafia do podglądu.
      expect(preview('quote-permalink'), 'cytuję powyższe');
      expect(preview('md-code-fence-4'), '```js x ```');
    });
  });

  group('typy węzłów', () {
    test('wzmianki rozróżniają istniejących użytkowników i pokoje', () {
      final message = _message('md-mentions');
      final nodes = _allNodes(messageBlocks(message));
      final users = {
        for (final m in nodes.whereType<MdUserMention>()) m.username: m,
      };
      final rooms = {
        for (final m in nodes.whereType<MdChannelMention>()) m.name: m,
      };
      expect(users['r-features-u2']!.user?.id, '3JdNdPc2DqvWERwt5');
      expect(users['r-features-u2']!.isResolved, isTrue);
      expect(users['all']!.isGroup, isTrue);
      expect(users['here']!.isResolved, isTrue);
      expect(users['nieistnieje']!.user, isNull);
      expect(users['nieistnieje']!.isResolved, isFalse);
      expect(rooms['r-features-md']!.channel?.id, '6b2ae109dc182f7c261753af');
      expect(rooms['r-features-md']!.isResolved, isTrue);
      expect(rooms['nieistnieje']!.isResolved, isFalse);

      final bare = parseMd(message.md);
      final bareUsers = _allNodes(bare).whereType<MdUserMention>();
      expect(bareUsers.where((m) => m.isResolved).map((m) => m.username), [
        'all',
        'here',
      ]);
    });

    test('odnośniki: goła domena dostaje https, mailto i tel są klikalne', () {
      final links = _allNodes(_blocks('md-links')).whereType<MdLink>().toList();
      expect(links.map((l) => l.url), [
        'https://flutter.dev',
        'https://dart.dev',
        'https://pub.dev/packages/http',
        'https://rocket.chat',
        'mailto:jan@example.com',
        'tel:48123456789',
      ]);
      expect(links.every((l) => l.clickable), isTrue);
      expect(links.first.label, [const MdText('Flutter')]);

      final markup = _allNodes(_blocks('md-link-label-markup'))
          .whereType<MdLink>()
          .single;
      expect(markup.label, [
        const MdBold([MdText('pogrubiony')]),
        const MdText(' link'),
      ]);
    });

    test('pojedynczy węzeł jako etykieta odnośnika', () {
      final blocks = parseMd([
        _p([
          {
            'type': 'LINK',
            'value': {'src': _t('//x.pl'), 'label': _t('x')},
          },
        ]),
      ]);
      expect(blocks, [
        const MdParagraph([
          MdLink('https://x.pl', [MdText('x')]),
        ]),
      ]);
    });

    test('czas: format, strefa UTC i zapis z offsetami UTF-16', () {
      final blocks = _blocks('md-fallback-offsets-utf16');
      final stamp = _allNodes(blocks).whereType<MdTimestamp>().single;
      expect(stamp.time, DateTime.utc(2023, 11, 14, 22, 13, 20));
      expect(stamp.time.isUtc, isTrue);
      expect(stamp.format, MdTimestampFormat.relative);
      expect(stamp.source, '<t:1700000000:R>');
      expect(blocks.last, const MdHorizontalRule());

      final formats = _allNodes(_blocks('md-timestamps'))
          .whereType<MdTimestamp>()
          .map((t) => t.format.code);
      expect(formats, ['t', 't', 'T', 'd', 'D', 'f', 'F', 'R', 'f']);
    });

    test('czas bez formatu dostaje format t, jak na serwerze', () {
      final stamp = _parseOne(
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': 0},
          },
        ]),
      );
      expect(stamp, [
        MdParagraph([
          MdTimestamp(DateTime.utc(1970), MdTimestampFormat.shortTime),
        ]),
      ]);
    });

    test('zapis czasu także z fallback PLAIN_TEXT ze starszych zapisów', () {
      final stamp = _parseOne(
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': '0', 'format': 'R'},
            'fallback': _t('<t:0:R>'),
          },
        ]),
      );
      expect(stamp, [
        MdParagraph([
          MdTimestamp(
            DateTime.utc(1970),
            MdTimestampFormat.relative,
            source: '<t:0:R>',
          ),
        ]),
      ]);
    });

    test('tabela z wyrównaniem kolumn', () {
      final table = _blocks('md-table').single as MdTable;
      expect(table.header.map((c) => c.align), [
        MdTableAlign.left,
        MdTableAlign.center,
        MdTableAlign.right,
      ]);
      expect(table.rows, hasLength(2));
      expect(table.rows.first.cells[1].children, [
        const MdBold([MdText('b1')]),
      ]);
      expect(table.rows.first.cells[2].children, [const MdText('c|1')]);
    });

    test('listy zagnieżdżone, numery i zadania', () {
      expect(_blocks('md-lists-nested'), [
        const MdUnorderedList([
          MdListItem(
            [MdText('a')],
            nested: [
              MdUnorderedList([
                MdListItem(
                  [MdText('b')],
                  nested: [
                    MdOrderedList([
                      MdListItem([MdText('c')], number: 1),
                    ]),
                  ],
                ),
              ]),
            ],
          ),
          MdListItem([MdText('d')]),
        ]),
      ]);
      final ordered = _blocks('md-lists').whereType<MdOrderedList>().single;
      expect(ordered.items.map((i) => i.number), [1, 2, 5]);
      final tasks = _blocks('md-tasks').single as MdTasks;
      expect(tasks.tasks.map((t) => t.done), [true, false]);
    });

    test('kod: język albo jego brak i linie', () {
      expect(_blocks('md-code-block-nolang').single, isA<MdCode>());
      expect(
        (_blocks('md-code-block-nolang').single as MdCode).language,
        isNull,
      );
      final code = _blocks('md-code-block').single as MdCode;
      expect(code.language, 'dart');
      expect(code.lines.map((l) => l.text), [
        'void main() {',
        "  print('hi');",
        '}',
      ]);
      expect(
        _allNodes(_blocks('md-inline-code')),
        contains(isA<MdInlineCode>()),
      );
    });

    test('emoji: znak, kod, emotikon i duże emoji', () {
      final emoji = _allNodes(_blocks('md-emoji'))
          .whereType<MdEmoji>()
          .toList();
      expect(emoji, [
        const MdEmoji(shortCode: 'smile', source: ':smile:'),
        const MdEmoji(unicode: '👍'),
        const MdEmoji(shortCode: 'slight_smile', source: ':)'),
        const MdEmoji(shortCode: 'heart', source: '<3'),
        const MdEmoji(
          shortCode: 'nieistniejace_emoji',
          source: ':nieistniejace_emoji:',
        ),
      ]);
      expect(_blocks('md-big-emoji-1'), [
        const MdBigEmoji([MdEmoji(shortCode: 'rocket', source: ':rocket:')]),
      ]);
      expect(_blocks('md-big-emoji-4').single, isA<MdParagraph>());
      expect(const MdEmoji(shortCode: 'x').text, ':x:');
    });

    test('kolor, obraz, wzory, spoilery, cytat i nagłówki', () {
      expect(
        _allNodes(_blocks('md-color')).whereType<MdColor>().single,
        const MdColor(0, 255, 0, 128),
      );
      expect(const MdColor(255, 0, 16).hex, '#ff0010');
      expect(
        _allNodes(_blocks('md-image')).whereType<MdImage>().single,
        const MdImage('https://example.com/obraz.png', alt: 'alt tekst'),
      );
      final katex = _blocks('md-katex');
      expect(katex.last, const MdKatex('\n\\int_0^1 x\\,dx\n'));
      expect(
        _allNodes(katex).whereType<MdInlineKatex>().single.tex,
        'x^2 + y^2',
      );
      expect(_blocks('md-spoiler-block').single, isA<MdSpoilerBlock>());
      expect(
        _allNodes(_blocks('md-spoiler-inline')),
        contains(isA<MdSpoiler>()),
      );
      expect(_blocks('md-quote').first, isA<MdQuote>());
      expect(
        _blocks('md-headings').whereType<MdHeading>().map((h) => h.level),
        [1, 2, 3, 4],
      );
      expect(_blocks('md-line-breaks').whereType<MdLineBreak>(), hasLength(2));
    });
  });

  group('węzły nieznane i uszkodzone', () {
    test('nieznany typ z fallback w UTF-16 daje fragment treści', () {
      const source = '👨‍👩‍👧 ż <x:nowe> koniec';
      final blocks = parseMd([
        _p([
          {
            'type': 'NOWY_TYP',
            'value': {'cokolwiek': 1},
            'fallback': [11, 19],
          },
        ]),
      ], source: source);
      expect(blocks, [
        const MdParagraph([MdFallback('<x:nowe>', type: 'NOWY_TYP')]),
      ]);
    });

    test('fallback jako PLAIN_TEXT ze starszych zapisów', () {
      expect(
        _parseOne({
          'type': 'TABLE',
          'value': 'zepsute',
          'fallback': _t('| a |'),
        }),
        [
          const MdParagraph([MdFallback('| a |', type: 'TABLE')]),
        ],
      );
    });

    test('złe offsety fallback są pomijane na rzecz tekstu z wnętrza', () {
      const source = '👍 abc';
      for (final range in [
        [0, 99],
        [-1, 2],
        [3, 1],
        [1, 3], // w środku pary surogatów
        ['0', '2'],
        [0],
      ]) {
        final blocks = parseMd([
          {
            'type': 'NOWY_BLOK',
            'value': [_t('tekst')],
            'fallback': range,
          },
        ], source: source);
        expect(blocks, [
          const MdParagraph([MdFallback('tekst', type: 'NOWY_BLOK')]),
        ], reason: '$range');
      }
    });

    test('nieznany węzeł bez fallback oddaje tekst ze środka', () {
      final blocks = _parseOne({
        'type': 'NOWY_BLOK',
        'value': [
          _p([
            _t('Ala '),
            {'type': 'MENTION_USER', 'value': _t('jan')},
            {'type': 'EMOJI', 'value': null, 'unicode': '👍'},
            {'type': 'EMOJI', 'value': _t('smile'), 'shortCode': 'smile'},
          ]),
          _p([
            {
              'type': 'LINK',
              'value': {
                'src': _t('https://x.pl'),
                'label': [_t('etykieta')],
              },
            },
            {
              'type': 'TIMESTAMP',
              'value': {'timestamp': '1700000000', 'format': 't'},
            },
          ]),
          {
            'type': 'TABLE',
            'value': {
              'header': [
                {
                  'type': 'TABLE_CELL',
                  'value': [_t('a')],
                },
              ],
              'rows': [
                {
                  'type': 'TABLE_ROW',
                  'value': [
                    {
                      'type': 'TABLE_CELL',
                      'value': [_t('b')],
                    },
                  ],
                },
              ],
            },
          },
        ],
      });
      expect(blocks, [
        const MdParagraph([
          MdFallback('Ala @jan👍:smile: etykieta a b', type: 'NOWY_BLOK'),
        ]),
      ]);
    });

    test('elementy, które nie są węzłami, nie rzucają wyjątku', () {
      expect(parseMd([null, 5, true, <Object?>[], 'luźny tekst']), [
        const MdParagraph([MdFallback('luźny tekst')]),
      ]);
      expect(
        parseMd([
          <int, Object?>{1: 'x'},
        ]),
        [
          const MdParagraph([MdFallback('x')]),
        ],
      );
      expect(parseMd(null), isEmpty);
      expect(
        parseMd([
          {'type': 'NOWY_PUSTY'},
        ]),
        isEmpty,
      );
    });

    test('znane typy z uszkodzoną treścią stają się tekstem', () {
      const source = 'ab <t:zly:R> cd';
      final cases = <Object?, List<MdBlock>>{
        {'type': 'PARAGRAPH', 'value': 'nie lista'}: [
          const MdParagraph([MdFallback('nie lista', type: 'PARAGRAPH')]),
        ],
        {
          'type': 'HEADING',
          'level': 'dwa',
          'value': [_t('H')],
        }: [
          const MdParagraph([MdFallback('H', type: 'HEADING')]),
        ],
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': 'zly', 'format': 'R'},
            'fallback': [3, 12],
          },
        ]): [
          const MdParagraph([MdFallback('<t:zly:R>', type: 'TIMESTAMP')]),
        ],
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': '99999999999999999', 'format': 'R'},
            'fallback': [3, 12],
          },
        ]): [
          const MdParagraph([MdFallback('<t:zly:R>', type: 'TIMESTAMP')]),
        ],
        // Na VM abs() najmniejszej liczby int zostaje ujemne; na webie nie.
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': '-9223372036854775808', 'format': 'R'},
            'fallback': [3, 12],
          },
        ]): [
          const MdParagraph([MdFallback('<t:zly:R>', type: 'TIMESTAMP')]),
        ],
        _p([
          {
            'type': 'TIMESTAMP',
            'value': {'timestamp': '1', 'format': 'Q'},
          },
        ]): [
          const MdParagraph([]),
        ],
        _p([
          {
            'type': 'LINK',
            'value': {
              'label': [_t('bez adresu')],
            },
          },
        ]): [
          const MdParagraph([MdFallback('bez adresu', type: 'LINK')]),
        ],
        _p([
          {
            'type': 'COLOR',
            'value': {'r': 300, 'g': 0, 'b': 0, 'a': 255},
          },
          {'type': 'EMOJI', 'value': null},
          _t('ok'),
        ]): [
          const MdParagraph([MdText('ok')]),
        ],
        _p([
          {'type': 'BOLD', 'value': _t('nie lista')},
          {
            'type': 'MENTION_USER',
            'value': {'type': 'PLAIN_TEXT', 'value': 7},
          },
        ]): [
          const MdParagraph([
            MdFallback('nie lista', type: 'BOLD'),
            // Nazwa nie jest napisem, więc zostaje sam znak wzmianki.
            MdFallback('@', type: 'MENTION_USER'),
          ]),
        ],
        {
          'type': 'BIG_EMOJI',
          'value': [
            {'type': 'EMOJI', 'value': null, 'unicode': '👍'},
            _t('x'),
          ],
        }: [
          const MdParagraph([MdEmoji(unicode: '👍'), MdText('x')]),
        ],
      };
      cases.forEach((node, expected) {
        expect(parseMd([node], source: source), expected, reason: '$node');
      });
    });

    test('blok w akapicie i węzły wewnątrzakapitowe między blokami', () {
      final blocks = parseMd([
        _t('luźny '),
        {
          'type': 'BOLD',
          'value': [_t('tekst')],
        },
        const {'type': 'LINE_BREAK'},
        _p([
          _p([_t('akapit w akapicie')]),
        ]),
      ]);
      expect(blocks, [
        const MdParagraph([
          MdText('luźny '),
          MdBold([MdText('tekst')]),
        ]),
        const MdLineBreak(),
        const MdParagraph([MdFallback('akapit w akapicie', type: 'PARAGRAPH')]),
      ]);
      // Tekst bloku za innym tekstem nie skleja się z poprzednim słowem.
      expect(
        parseMd([
          _t('a'),
          {'type': 'PARAGRAPH', 'value': 'b'},
          _p([
            _t('c'),
            _p([_t('d')]),
          ]),
        ]),
        [
          const MdParagraph([MdText('a'), MdFallback(' b', type: 'PARAGRAPH')]),
          const MdParagraph([MdText('c'), MdFallback(' d', type: 'PARAGRAPH')]),
        ],
      );
    });

    test('wartości spoza zakresu i brakujące pola mają rozsądne domyślne', () {
      expect(
        parseMd([
          {
            'type': 'HEADING',
            'level': 9,
            'value': [_t('h')],
          },
          {'type': 'CODE', 'language': '', 'value': <Object?>[]},
          _p([
            {
              'type': 'COLOR',
              'value': {'r': 1, 'g': 2, 'b': 3},
            },
            {
              'type': 'LINK',
              'value': {'src': _t('https://a.pl')},
            },
          ]),
          {
            'type': 'TABLE',
            'value': {
              'header': [
                {
                  'type': 'TABLE_CELL',
                  'align': 'justify',
                  'value': <Object?>[],
                },
              ],
              'rows': <Object?>[],
            },
          },
        ]),
        [
          const MdHeading(6, [MdText('h')]),
          const MdCode([]),
          const MdParagraph([MdColor(1, 2, 3), MdLink('https://a.pl', [])]),
          const MdTable(header: [MdTableCell([])], rows: []),
        ],
      );
    });

    test('uszkodzone elementy list, zadań, tabel i kodu zostają tekstem', () {
      final blocks = parseMd([
        {
          'type': 'UNORDERED_LIST',
          'value': [
            _t('nie punkt'),
            {
              'type': 'LIST_ITEM',
              'value': [_t('punkt')],
              'nested': [
                _p([_t('nie lista')]),
                {
                  'type': 'TASKS',
                  'value': [
                    {
                      'type': 'TASK',
                      'status': 'tak',
                      'value': [_t('z')],
                    },
                  ],
                },
              ],
            },
          ],
        },
        {
          'type': 'TABLE',
          'value': {
            'header': [_t('nagłówek')],
            'rows': [_t('wiersz')],
          },
        },
        {
          'type': 'CODE',
          'language': 'none',
          'value': [_t('luźna linia')],
        },
        {
          'type': 'LIST_ITEM',
          'value': [_t('sierota')],
        },
      ]);
      expect(blocks, [
        const MdUnorderedList([
          MdListItem([MdFallback('nie punkt', type: 'PLAIN_TEXT')]),
          MdListItem(
            [MdText('punkt'), MdFallback(' nie lista', type: 'PARAGRAPH')],
            nested: [
              MdTasks([
                MdTask([MdText('z')], done: false),
              ]),
            ],
          ),
        ]),
        const MdTable(
          header: [
            MdTableCell([MdFallback('nagłówek', type: 'PLAIN_TEXT')]),
          ],
          rows: [
            MdTableRow([
              MdTableCell([MdFallback('wiersz', type: 'PLAIN_TEXT')]),
            ]),
          ],
        ),
        const MdCode([MdCodeLine('luźna linia')]),
        const MdUnorderedList([
          MdListItem([MdText('sierota')]),
        ]),
      ]);
    });

    test('skrajne zagnieżdżenie nie przepełnia stosu i zachowuje tekst', () {
      Object? deep = _t('środek');
      for (var i = 0; i < 100000; i++) {
        deep = {
          'type': 'BOLD',
          'value': [deep],
        };
      }
      final blocks = parseMd([
        _p([deep]),
      ]);
      expect(_depth(blocks.single), lessThanOrEqualTo(mdMaxDepth + 1));
      final fallback = _fallbacks(blocks).single;
      expect(fallback.text, 'środek');
      expect(fallback.type, 'BOLD');
      expect(plainText(blocks), 'środek');

      Object? lists = <Object?>['dno'];
      for (var i = 0; i < 100000; i++) {
        lists = [lists];
      }
      expect(parseMd([lists]), [
        const MdParagraph([MdFallback('dno')]),
      ]);
    });

    test('limit głębokości dotyczy też list i można go ustawić', () {
      Json item(Object? nested) => {
        'type': 'LIST_ITEM',
        'value': [_t('p')],
        'nested': [
          {
            'type': 'UNORDERED_LIST',
            'value': [?nested],
          },
        ],
      };
      Json? tree;
      for (var i = 0; i < 50; i++) {
        tree = item(tree);
      }
      final root = {
        'type': 'UNORDERED_LIST',
        'value': [tree],
      };
      final full = parseMd([root], maxDepth: 1000);
      expect(_fallbacks(full), isEmpty);
      final limited = parseMd([root], maxDepth: 6);
      expect(_depth(limited.single), lessThanOrEqualTo(7));
      expect(_fallbacks(limited), isNotEmpty);
      expect(_words(plainText(limited)).length, _words(plainText(full)).length);
    });
  });

  group('równość wartości', () {
    test('ten sam JSON daje równe drzewa o równym hashCode', () {
      for (final found in allMd) {
        final a = _parse(found);
        final b = _parse(found);
        expect(a, b, reason: found.where);
        expect(Object.hashAll(a), Object.hashAll(b), reason: found.where);
      }
    });

    test('różne wartości dają różne węzły', () {
      expect(const MdText('a'), isNot(const MdText('b')));
      expect(const MdBold([MdText('a')]), isNot(const MdItalic([MdText('a')])));
      expect(const MdBold([MdText('a')]), const MdBold([MdText('a')]));
      expect(
        const MdUserMention(
          'x',
          user: UserRef(id: '1', username: 'x'),
        ),
        isNot(const MdUserMention('x')),
      );
      expect(
        const MdListItem([MdText('a')], number: 1),
        isNot(const MdListItem([MdText('a')], number: 2)),
      );
      expect(const MdLineBreak(), const MdLineBreak());
      expect(const MdLineBreak(), isNot(const MdHorizontalRule()));
      expect(
        MdTimestamp(DateTime.utc(2020), MdTimestampFormat.relative),
        isNot(MdTimestamp(DateTime.utc(2020), MdTimestampFormat.shortTime)),
      );
      expect(
        const MdCode([MdCodeLine('x')], language: 'dart'),
        isNot(const MdCode([MdCodeLine('x')])),
      );
    });
  });

  group('adresy', () {
    test('// dostaje https, inne adresy zostają', () {
      expect(normalizeMdUrl('//rocket.chat'), 'https://rocket.chat');
      expect(normalizeMdUrl(' https://a.pl '), 'https://a.pl');
      expect(normalizeMdUrl('mailto:a@b.pl'), 'mailto:a@b.pl');
    });

    test('klikalne tylko http, https, mailto, tel i ftp', () {
      for (final url in [
        'http://a.pl',
        'HTTPS://a.pl',
        'mailto:a@b.pl',
        'tel:123',
        'ftp://a.pl/plik',
        '//a.pl',
      ]) {
        expect(isClickableUrl(url), isTrue, reason: url);
      }
      for (final url in [
        'javascript:alert(1)',
        ' JavaScript:alert(1)',
        'java\nscript:alert(1)',
        'data:text/html,x',
        'vbscript:x',
        'file:///etc/passwd',
        'intent://x',
        'a.pl',
        '/channel/general',
        '',
      ]) {
        expect(isClickableUrl(url), isFalse, reason: url);
      }
    });

    test('odnośnik i obraz z niebezpiecznym schematem są nieklikalne', () {
      final blocks = parseMd([
        _p([
          {
            'type': 'LINK',
            'value': {
              'src': _t('javascript:alert(1)'),
              'label': [_t('kliknij')],
            },
          },
          {
            'type': 'IMAGE',
            'value': {'src': _t('data:image/png;base64,AAAA'), 'label': _t('')},
          },
        ]),
      ]);
      final nodes = _allNodes(blocks);
      expect(nodes.whereType<MdLink>().single.clickable, isFalse);
      expect(nodes.whereType<MdImage>().single.clickable, isFalse);
      expect(
        _allNodes(_blocks('md-image')).whereType<MdImage>().single.clickable,
        isTrue,
      );
    });
  });

  group('messageBlocks', () {
    test('bez md dzieli tekst jak serwer', () {
      for (final name in ['md-plain', 'md-line-breaks', 'url-preview']) {
        final message = _message(name);
        expect(
          messageBlocks(message.copyWith(md: null)),
          messageBlocks(message),
          reason: name,
        );
      }
    });

    test('pusty md też oznacza zwykły tekst', () {
      final message = _message('md-plain').copyWith(md: const []);
      expect(messageBlocks(message), [
        const MdParagraph([MdText('Zwykły tekst bez formatowania')]),
      ]);
      expect(
        messageBlocks(_message('md-plain').copyWith(md: const [null])),
        messageBlocks(message),
      );
    });

    test('wiadomość systemowa i plik bez md', () {
      expect(messageBlocks(_message('sys-uj')), [
        const MdParagraph([MdText('r-features-u2')]),
      ]);
      expect(messageBlocks(_message('att-file')), isEmpty);
    });

    test('wykrywa linki http(s) bez interpunkcji z końca zdania', () {
      expect(
        textBlocks(
          '\r\nZobacz https://a.pl/x?y=1. Albo (http://b.pl/wiki/A_(b)), '
          'ftp://c.pl i https:// nic\r\n\r\n',
        ),
        [
          const MdParagraph([
            MdText('Zobacz '),
            MdLink('https://a.pl/x?y=1', [MdText('https://a.pl/x?y=1')]),
            MdText('. Albo ('),
            MdLink('http://b.pl/wiki/A_(b)', [
              MdText('http://b.pl/wiki/A_(b)'),
            ]),
            MdText('), ftp://c.pl i https:// nic'),
          ]),
        ],
      );
      expect(textBlocks('a\n \nb'), [
        const MdParagraph([MdText('a')]),
        const MdLineBreak(),
        const MdParagraph([MdText('b')]),
      ]);
      expect(textBlocks(''), isEmpty);
    });
  });

  group('plainText', () {
    test('jedna linia, spoilery ukryte, chyba że pokazane', () {
      const blocks = [
        MdParagraph([MdText('a\tb  ')]),
        MdCode([MdCodeLine('x'), MdCodeLine('y')]),
        MdSpoilerBlock([
          MdParagraph([MdText('tajne')]),
        ]),
        MdParagraph([
          MdSpoiler([MdText('też')]),
        ]),
      ];
      expect(plainText(blocks), 'a b x y ••• •••');
      expect(plainText(blocks, showSpoilers: true), 'a b x y tajne też');
      expect(plainText(const []), '');
    });

    test('odnośnik bez etykiety, obraz bez opisu i wzmianki', () {
      expect(
        plainText(const [
          MdParagraph([
            MdLink('https://a.pl', []),
            MdText(' '),
            MdImage('https://b.pl/i.png'),
            MdText(' '),
            MdUserMention('nikt'),
            MdText(' '),
            MdChannelMention('pokój'),
            MdText(' '),
            MdInlineKatex('x^2'),
          ]),
          MdKatex('y'),
          MdHorizontalRule(),
          MdBigEmoji([MdEmoji(unicode: '🚀'), MdEmoji(shortCode: 'tada')]),
        ]),
        'https://a.pl https://b.pl/i.png @nikt #pokój x^2 y 🚀 :tada:',
      );
    });

    test('czas domyślnie w strefie lokalnej', () {
      final time = DateTime.utc(2023, 11, 14, 22, 13, 20);
      final local = time.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      final date = '${local.year}-${two(local.month)}-${two(local.day)}';
      final hm = '${two(local.hour)}:${two(local.minute)}';
      String format(MdTimestampFormat f) => plainText([
        MdParagraph([MdTimestamp(time, f)]),
      ]);
      expect(format(MdTimestampFormat.shortTime), hm);
      expect(format(MdTimestampFormat.longTime), '$hm:20');
      expect(format(MdTimestampFormat.shortDate), date);
      expect(format(MdTimestampFormat.longDate), date);
      expect(format(MdTimestampFormat.shortDateTime), '$date $hm');
      expect(format(MdTimestampFormat.relative), '$date $hm');
      expect(format(MdTimestampFormat.longDateTime), '$date $hm:20');
    });
  });
}
