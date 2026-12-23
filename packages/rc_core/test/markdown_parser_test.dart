import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_core/src/md/markdown_parser.dart' show parseMarkdownDetailed;
import 'package:test/test.dart';

Map<String, Object?> _plain(String value) => {
  'type': 'PLAIN_TEXT',
  'value': value,
};

Map<String, Object?> _paragraph(List<Object?> value) => {
  'type': 'PARAGRAPH',
  'value': value,
};

Map<String, Object?> _link(String src, String label) => {
  'type': 'LINK',
  'value': {
    'src': _plain(src),
    'label': [_plain(label)],
  },
};

Message _message(String text) => Message(
  id: 'm1',
  rid: 'r1',
  text: text,
  ts: DateTime.utc(2025),
  author: const UserRef(id: 'u1', username: 'jan'),
);

void main() {
  group('markdownToMd', () {
    test('pusty tekst daje pustą listę', () {
      expect(markdownToMd(''), isEmpty);
    });

    test('wyróżnienia, wzmianki i link jak na serwerze', () {
      expect(markdownToMd('**a** _b_ ~c~ @jan #ogólny https://rocket.chat'), [
        _paragraph([
          {
            'type': 'BOLD',
            'value': [_plain('a')],
          },
          _plain(' '),
          {
            'type': 'ITALIC',
            'value': [_plain('b')],
          },
          _plain(' '),
          {
            'type': 'STRIKE',
            'value': [_plain('c')],
          },
          _plain(' '),
          {'type': 'MENTION_USER', 'value': _plain('jan')},
          _plain(' '),
          {'type': 'MENTION_CHANNEL', 'value': _plain('ogólny')},
          _plain(' '),
          _link('https://rocket.chat', 'https://rocket.chat'),
        ]),
      ]);
    });

    test('kolory tylko z włączoną opcją', () {
      final color = {
        'type': 'COLOR',
        'value': {'r': 0xcc, 'g': 0xcc, 'b': 0xcc, 'a': 0xcc},
      };
      expect(markdownToMd('color:#cccc'), [
        _paragraph([color]),
      ]);
      expect(markdownToMd('color:#cccc', options: _noColors), [
        _paragraph([_plain('color:#cccc')]),
      ]);
      expect(markdownToMd('color:#c7c7c7c7c7'), [
        _paragraph([_plain('color:#c7c7c7c7c7')]),
      ]);
    });

    test('emotikony tylko z włączoną opcją', () {
      expect(markdownToMd('a :) b'), [
        _paragraph([
          _plain('a '),
          {'type': 'EMOJI', 'value': _plain(':)'), 'shortCode': 'slight_smile'},
          _plain(' b'),
        ]),
      ]);
      expect(markdownToMd('a :) b', options: _noEmoticons), [
        _paragraph([_plain('a :) b')]),
      ]);
    });

    test('KaTeX według składni włączonych na serwerze', () {
      expect(markdownToMd(r'Easy as \(E = mc^2\), right?'), [
        _paragraph([
          _plain('Easy as '),
          {'type': 'INLINE_KATEX', 'value': 'E = mc^2'},
          _plain(', right?'),
        ]),
      ]);
      expect(markdownToMd(r'$$E = mc^2$$'), [
        _paragraph([_plain(r'$$E = mc^2$$')]),
      ]);
      expect(markdownToMd(r'$$E = mc^2$$', options: _dollar), [
        {'type': 'KATEX', 'value': 'E = mc^2'},
      ]);
      expect(markdownToMd(r'$a$ text', options: _dollar), [
        _paragraph([
          {'type': 'INLINE_KATEX', 'value': 'a'},
          _plain(' text'),
        ]),
      ]);
      expect(markdownToMd(r'\(E\)', options: _noKatex), [
        _paragraph([_plain(r'\(E\)')]),
      ]);
    });

    test('własne domeny z Message_CustomDomain_AutoLink', () {
      expect(markdownToMd('gitlab.local'), [
        _paragraph([_plain('gitlab.local')]),
      ]);
      expect(markdownToMd('gitlab.local', options: _custom), [
        _paragraph([_link('//gitlab.local', 'gitlab.local')]),
      ]);
      expect(markdownToMd('http://gitlab.local', options: _custom), [
        _paragraph([_link('http://gitlab.local', 'http://gitlab.local')]),
      ]);
      expect(markdownToMd('https://internaltool.testt', options: _custom), [
        _paragraph([_plain('https://internaltool.testt')]),
      ]);
    });

    test('godzina ze strefą liczona od bieżącej daty UTC', () {
      final now = DateTime.utc(2025, 7, 22, 15);
      expect(markdownToMd('<t:10:30+02:00:R>', now: () => now), [
        _paragraph([
          {
            'type': 'TIMESTAMP',
            'value': {
              'timestamp':
                  '${DateTime.utc(2025, 7, 22, 8, 30).millisecondsSinceEpoch ~/ 1000}',
              'format': 'R',
            },
            'fallback': [0, 17],
          },
        ]),
      ]);
    });

    test('godzina bez strefy daje 0 jak na serwerze 9.1.2', () {
      final now = DateTime.utc(2025, 7, 22, 15);
      for (final (text, format) in [
        ('<t:10:30:R>', 'R'),
        ('<t:10:30>', 't'),
        ('<t:10:30:05:F>', 'F'),
      ]) {
        for (final utc in [true, false]) {
          expect(markdownToMd(text, now: () => now, localTimeIsUtc: utc), [
            _paragraph([
              {
                'type': 'TIMESTAMP',
                'value': {'timestamp': '0', 'format': format},
                'fallback': [0, text.length],
              },
            ]),
          ], reason: text);
        }
      }
    });

    test('tekst ponad limit długości zostaje zwykłym tekstem', () {
      final text = '**a**\n\n${'b' * 10000}';
      expect(markdownToMd(text), [
        _paragraph([_plain('**a**')]),
        {'type': 'LINE_BREAK'},
        _paragraph([_plain('b' * 10000)]),
      ]);
    });
  });

  group('bezpieczeństwo', () {
    final malicious = <String, String>{
      'gwiazdki': '*' * 100000,
      'nawiasy': '[' * 100000,
      'cytaty': '>' * 100000,
      'gwiazdka-litera': '*a' * 50000,
      'otwarte linki': '[a](' * 25000,
      'mieszane': '**_~' * 25000,
      'podkreślenia': '_a' * 50000,
      'tyldy': '~' * 100000,
      'grawisy': '`' * 100000,
      'kreski': '|' * 100000,
      'małpy': 'a@' * 50000,
      'czas': '<t:' * 33000,
      'katex': r'\(' * 50000,
      'cytaty w liniach': '> ' * 10 + ('x\n> ' * 20000),
      'zagnieżdżona lista': '- a\n${'  - b\n' * 20000}',
      'kursywa w pogrubieniu': '${'*_' * 25000}x${'_*' * 25000}',
      'tytuły linków': '[] [' * 25000,
      'nawias z gwiazdką': '[*' * 50000,
      'emoji ZWJ': '😀‍' * 33000,
      'adres z nawiasami': '[a](http://a.com/${'(' * 50000}',
    };

    test(
      '100 kB złośliwego tekstu w limicie domyślnym: od razu zwykły tekst',
      () {
        for (final MapEntry(:key, :value) in malicious.entries) {
          final watch = Stopwatch()..start();
          final md = markdownToMd(value);
          expect(md, isNotEmpty, reason: key);
          expect(watch.elapsedMilliseconds, lessThan(500), reason: key);
        }
      },
    );

    test('100 kB bez limitu długości: budżet kroków, bez wyjątków', () {
      const unlimited = MarkdownOptions(
        maxLength: null,
        katexDollarSyntax: true,
      );
      for (final MapEntry(:key, :value) in malicious.entries) {
        final watch = Stopwatch()..start();
        final result = parseMarkdownDetailed(value, options: unlimited);
        expect(result.md, isNotEmpty, reason: key);
        // Licznik może przekroczyć budżet tylko o krok, który go wyczerpał.
        expect(
          result.steps,
          lessThanOrEqualTo(markdownStepBudget(value.length) + value.length),
          reason: key,
        );
        // Przed zawieszeniem chroni budżet kroków; zegar jest luźny, bo testy pakietów
        // idą równolegle, a serwer CI jest kilka razy wolniejszy.
        expect(watch.elapsed, lessThan(const Duration(seconds: 60)));
      }
    });

    test('10 000 znaków najgorszego przypadku mieści się w sekundzie', () {
      const limit = Duration(seconds: 1);
      for (final text in ['[] [' * 2500, '[*' * 5000, '*a' * 5000]) {
        // Najlepszy z kilku pomiarów: pierwszy obejmuje kompilację JIT, a pojedynczy trafia
        // na procesy testów idące obok.
        var best = const Duration(days: 1);
        for (var i = 0; i < 5 && best >= limit; i++) {
          final watch = Stopwatch()..start();
          final result = parseMarkdownDetailed(text);
          final elapsed = watch.elapsed;
          expect(result.exhausted, isTrue);
          if (elapsed < best) best = elapsed;
        }
        expect(best, lessThan(limit));
      }
    });

    test(
      'po wyczerpaniu budżetu reszta tekstu to akapity ze zwykłym tekstem',
      () {
        final text = '# Nagłówek\n${'*a' * 3000}\nkoniec';
        final result = parseMarkdownDetailed(text);
        expect(result.exhausted, isTrue);
        expect(result.md.first['type'], 'HEADING');
        expect(result.md.sublist(1), [
          _paragraph([_plain('*a' * 3000)]),
          _paragraph([_plain('koniec')]),
        ]);
      },
    );

    test('nieparzyste surogaty i znaki sterujące nie psują rozkładu', () {
      for (final text in [
        '\uD83D',
        '\uDE00**a**',
        'a\u0000b',
        '\u202e**odwrotnie**',
        '\r\r\n\n',
      ]) {
        expect(() => markdownToMd(text), returnsNormally, reason: text);
      }
    });
  });

  group('messageBlocks i markdownBlocks', () {
    test('wiadomość bez md rozkłada parser', () {
      final message = _message('**pogrubienie** i https://rocket.chat');
      expect(messageBlocks(message), [
        const MdParagraph([
          MdBold([MdText('pogrubienie')]),
          MdText(' i '),
          MdLink('https://rocket.chat', [MdText('https://rocket.chat')]),
        ]),
      ]);
    });

    test('opcje serwera trafiają do parsera', () {
      final message = _message('a :) b');
      expect(messageBlocks(message, options: _noEmoticons), [
        const MdParagraph([MdText('a :) b')]),
      ]);
    });

    test('komunikat systemowy zostaje zwykłym tekstem', () {
      final message = _message('**nie** pogrubiaj')
          .copyWith(systemType: 'room_changed_topic');
      expect(messageBlocks(message), [
        const MdParagraph([MdText('**nie** pogrubiaj')]),
      ]);
    });

    test('niedomknięty blok kodu domykany jak na serwerze', () {
      expect(closeUnclosedCodeBlock('```\nkod'), '```\nkod\n```');
      expect(closeUnclosedCodeBlock('```\nkod\n```'), '```\nkod\n```');
      expect(markdownBlocks('```dart\nvar a;'), [
        const MdCode([MdCodeLine('var a;')], language: 'dart'),
      ]);
    });

    test('contentBlocks: md serwera, a bez niego parser', () {
      expect(
        contentBlocks(const [
          {
            'type': 'PARAGRAPH',
            'value': [
              {'type': 'PLAIN_TEXT', 'value': 'z serwera'},
            ],
          },
        ], '_inny tekst_'),
        [
          const MdParagraph([MdText('z serwera')]),
        ],
      );
      expect(contentBlocks(null, '_opis_'), [
        const MdParagraph([
          MdItalic([MdText('opis')]),
        ]),
      ]);
      expect(contentBlocks(null, null), isEmpty);
    });

    test('tekst ponad limit: zwykły tekst z linkami', () {
      final long = 'https://rocket.chat ${'x' * 10000}';
      expect(markdownBlocks(long), textBlocks(long));
    });
  });

  group('MarkdownOptions.fromSettings', () {
    test('ustawienia serwera', () {
      const settings = ServerSettings({
        'HexColorPreview_Enabled': false,
        'Katex_Enabled': true,
        'Katex_Dollar_Syntax': true,
        'Katex_Parenthesis_Syntax': false,
        'Message_CustomDomain_AutoLink': ' local, intranet ,',
      });
      expect(
        MarkdownOptions.fromSettings(settings),
        const MarkdownOptions(
          colors: false,
          katexDollarSyntax: true,
          katexParenthesisSyntax: false,
          customDomains: ['local', 'intranet'],
        ),
      );
    });

    test('wyłączony KaTeX wyłącza obie składnie', () {
      const settings = ServerSettings({
        'Katex_Enabled': false,
        'Katex_Dollar_Syntax': true,
      });
      expect(
        MarkdownOptions.fromSettings(settings),
        const MarkdownOptions(katexParenthesisSyntax: false),
      );
    });

    test('brak ustawień to domyślne wartości 9.1.2', () {
      expect(
        MarkdownOptions.fromSettings(const ServerSettings({})),
        const MarkdownOptions(),
      );
    });
  });
}

const _noColors = MarkdownOptions(colors: false);
const _noEmoticons = MarkdownOptions(emoticons: false);
const _dollar = MarkdownOptions(katexDollarSyntax: true);
const _noKatex = MarkdownOptions(katexParenthesisSyntax: false);
const _custom = MarkdownOptions(customDomains: ['local', 'intranet']);
