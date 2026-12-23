#!/usr/bin/env python3
"""Losowy korpus do sprawdzania zgodności parsera markdown z serwerem.

  python3 -I tool/md_fuzz.py [ziarno] [liczba] [zwykly|gesty] > /tmp/fuzz_inputs.json
  RC_URL=... RC_TEST_PASSWORD=... \
    python3 -I tool/md_corpus.py record /tmp/fuzz_inputs.json /tmp/fuzz_pairs.json
  dart run tool/md_compare.dart /tmp/fuzz_pairs.json

Generator składa teksty z losowych kawałków: znaczników (domkniętych i nie), wzmianek, adresów,
e-maili, telefonów, emoji, emotikonów, polskich znaków, tekstu RTL, list, cytatów, nagłówków,
tabel, bloków kodu, znaczników czasu, KaTeX i ucieczek. Tryb `gesty` składa krótkie teksty
prawie z samych znaków specjalnych gramatyki, żeby trafiać w przypadki brzegowe. Ziarno jest stałe, więc ten sam wywołanie
daje te same teksty. Nagranych par nie trzymamy w repo: do danych testowych trafiają tylko
przypadki, które wykryły błąd.
"""

import json
import random
import sys

WORDS = [
    'zażółć', 'gęślą', 'jaźń', 'Łódź', 'źdźbło', 'ŻÓŁW', 'chrząszcz', 'hello', 'world', 'foo',
    'bar', 'test', 'a', 'b', 'x1', 'ok', 'Kraków', 'Ąę', 'ñandú', 'straße', 'naïve',
    'שלום', 'עולם', 'مرحبا', 'بالعالم', 'русский', 'ελληνικά', '中文', '日本語', '한국어',
    '‮odwr‬', '‏', '‎', 'á', 'ę',
]
EMOJI = [
    '😀', '👍', '👍🏽', '❤️', '❤', '☺️', '👨‍👩‍👧‍👦', '🏳️‍🌈', '🇵🇱', '1️⃣', '#️⃣', '©', '™️',
    '🏴󠁧󠁢󠁳󠁣󠁴󠁿', '👩🏽‍💻', '🧑‍🤝‍🧑', '✅', '⭐', '🔥', '🙂', '\U0001FAE0',
]
SHORTCODES = [':smile:', ':+1:', ':-1:', ':flag_pl:', ':heart:', ':nie_ma_takiego:', ':a:', '::',
              ':smile', 'smile:', ':ok_hand_tone3:', ':100:', ':1234:']
EMOTICONS = [':)', ':(', ';)', ':D', '<3', '</3', ':P', ':-)', 'B)', '8)', 'O:)', '-_-', '(y)',
             ':\'(', ':o', ':*', '>:(', 'D:', 'XD', ':/']
USERS = ['alice', 'bob', 'rocket.cat', 'all', 'here', 'jan.kowalski', 'user_1', 'ąę', 'user-x',
         'a', 'user:server.org', 'x.y.z', 'u__', 'Ola']
CHANNELS = ['general', 'random', 'kanał', 'dev-team', 'a_b', 'x.y', '123', 'ąę-ść']
TLDS = ['com', 'pl', 'org', 'chat', 'io', 'co.uk', 'xyz', 'notatld', 'local', 'onion', 'museum',
        'com.pl', 'gov.pl', 'dev', 'app', 'рф', 'xn--p1ai']
HOSTS = ['rocket', 'example', 'chat.example', 'sub.domain.example', 'zażółć', 'a-b', 'x',
         'localhost', '127.0.0.1', 'www.example', 'xn--zaw-1qa', 'gооgle']
SCHEMES = ['https://', 'http://', 'ftp://', '', '', 'www.', 'HTTPS://', 'javascript:', 'mailto:',
           'data:text/html,', 'tel:', 'rocketchat://', 'file:///']
PATHS = ['', '/', '/path', '/a/b/c', '/wiki/Foo_(bar)', '/ścieżka', '/x?q=1&b=2', '/#frag',
         '/a.png', '?q=ą', '/~user', '/a_b_c_', '/a*b*', '/(x)', '/[x]', '/a%20b', ':8080/x',
         ':3000', '/a,b', '/a;b=c']
TRAIL = ['', '', '', '.', ',', '!', '?', ')', ';', ':', '...', '"', "'", '>']
CODE_LANGS = ['', 'js', 'python', 'dart', ' ', 'c++', 'ąę', 'json x']


def word(r):
    return r.choice(WORDS)


def url(r):
    scheme = r.choice(SCHEMES)
    host = r.choice(HOSTS)
    if '.' not in host or r.random() < 0.5:
        host = host + '.' + r.choice(TLDS)
    if r.random() < 0.1:
        host = 'user:pass@' + host
    return scheme + host + r.choice(PATHS) + r.choice(TRAIL)


def email(r):
    local = r.choice(['jan', 'a.b', 'x+tag', 'józef', 'u_1', 'first.last', '-x', 'a..b'])
    return local + '@' + r.choice(HOSTS) + '.' + r.choice(TLDS)


def phone(r):
    return r.choice(['+48 123 456 789', '+48123456789', '+1-800-555-0100', '+(48)123',
                     '+4', '+48 12', '+0123456', '+48123456789012345678'])


def timestamp(r):
    unix = str(r.choice([1630360800, 0, 9999999999, 1, 2000000000, 123]))
    iso = r.choice(['2025-07-22T10:00:00.000+02:00', '2025-07-22T10:00:00+00:00',
                    '2025-07-22T10:00:00Z', '2025-07-22T10:00:00', '2025-02-30T10:00:00+00:00',
                    '10:00', '10:00:00', '25:00', '2025-07-22', '2025-07-22T10:00:00-05:30'])
    value = r.choice([unix, unix, iso])
    fmt = r.choice(['', '', ':t', ':T', ':d', ':D', ':f', ':F', ':R', ':x', ':'])
    end = r.choice(['>', '>', '>', '', ' >'])
    return '<t:' + value + fmt + end


def katex(r):
    body = r.choice(['x^2', 'a+b', '\\frac{1}{2}', '', ' ', 'x$y', 'a\\)b', '\\sum_{i=0}^n i',
                     'ąę', '*b*'])
    return r.choice(['\\[' + body + '\\]', '\\(' + body + '\\)', '$' + body + '$',
                     '$$' + body + '$$', '\\(' + body, '$' + body, '\\[' + body])


def color(r):
    return 'color:#' + ''.join(r.choice('0123456789abcdefABCDEFgz') for _ in range(r.choice(
        [3, 4, 6, 8, 5, 7, 2, 9])))


def mention(r):
    return r.choice(['@', '@', '#', '#', '@@', '\\@']) + r.choice(USERS + CHANNELS)


def link(r):
    label = inline(r, 2) if r.random() < 0.7 else ''
    target = url(r)
    kind = r.random()
    if kind < 0.5:
        return '[' + label + '](' + target + r.choice([')', ')', ')', '', ' )', ' "t")'])
    if kind < 0.7:
        return '![' + label + '](' + target + r.choice([')', ')', ''])
    if kind < 0.9:
        return '<' + target + r.choice(['|' + label + '>', '>', '|' + label, '|>'])
    return '[' + label + r.choice([']', '] (x)', '][x]', ']()'])


MARKS = ['*', '**', '_', '__', '~', '~~', '`', '``', '||', '***', '___', '*_', '_*', '**_']


def wrapped(r, depth):
    mark = r.choice(MARKS)
    inner = inline(r, depth - 1)
    close = mark
    roll = r.random()
    if roll < 0.15:
        close = ''
    elif roll < 0.25:
        close = r.choice(MARKS)
    pad_l = r.choice(['', '', '', ' '])
    pad_r = r.choice(['', '', '', ' '])
    return mark + pad_l + inner + pad_r + close


def atom(r, depth):
    roll = r.random()
    if roll < 0.25:
        return word(r)
    if depth > 0 and roll < 0.42:
        return wrapped(r, depth)
    if roll < 0.48:
        return r.choice(EMOJI)
    if roll < 0.52:
        return r.choice(SHORTCODES)
    if roll < 0.56:
        return r.choice(EMOTICONS)
    if roll < 0.62:
        return mention(r)
    if roll < 0.70:
        return url(r)
    if depth > 0 and roll < 0.76:
        return link(r)
    if roll < 0.78:
        return email(r)
    if roll < 0.80:
        return phone(r)
    if roll < 0.83:
        return timestamp(r)
    if roll < 0.86:
        return katex(r)
    if roll < 0.88:
        return color(r)
    if roll < 0.92:
        return r.choice(['\\*', '\\_', '\\~', '\\`', '\\\\', '\\#', '\\[', '\\>', '\\|', '\\'])
    if roll < 0.96:
        return r.choice(['*', '_', '~', '`', '|', '[', ']', '(', ')', '<', '>', '#', '!', '$',
                         '\\', ':', '@', '&', '%', '^', '{', '}', '"', "'", '+', '='])
    return r.choice(['123', '3.14', '1.', '-', '--', '...', '2+2=4', 'a-b', 'x_y_z', 'a*b*c'])


def inline(r, depth=3):
    n = r.choice([1, 1, 2, 3, 4, 5, 7])
    seps = [' ', ' ', ' ', '', '\t', ' ', '  ']
    out = []
    for i in range(n):
        if i:
            out.append(r.choice(seps))
        out.append(atom(r, depth))
    return ''.join(out)


def block(r):
    roll = r.random()
    if roll < 0.35:
        return inline(r)
    if roll < 0.45:
        return r.choice(['> ', '>', '> > ', '>> ', ' > ']) + inline(r)
    if roll < 0.55:
        marker = r.choice(['- ', '* ', '+ ', '1. ', '2) ', '- [ ] ', '- [x] ', '-', '10. ',
                           '  - ', '\t- '])
        items = r.choice([1, 2, 3])
        return '\n'.join(marker + inline(r) for _ in range(items))
    if roll < 0.62:
        return r.choice(['# ', '## ', '### ', '#### ', '##### ', '###### ', '#']) + inline(r)
    if roll < 0.72:
        fence = r.choice(['```', '```', '````', '~~~', '``'])
        body = '\n'.join(inline(r, 1) for _ in range(r.choice([0, 1, 2])))
        close = r.choice([fence, fence, '', '```'])
        return fence + r.choice(CODE_LANGS) + '\n' + body + ('\n' + close if close else '')
    if roll < 0.77:
        cols = r.choice([1, 2, 3])
        row = lambda: '| ' + ' | '.join(inline(r, 1) for _ in range(cols)) + ' |'
        sep = '|' + '|'.join(r.choice(['---', ':--', '--:', ':-:', '-']) for _ in range(cols)) + '|'
        return '\n'.join([row(), sep] + [row() for _ in range(r.choice([0, 1, 2]))])
    if roll < 0.80:
        return r.choice(['---', '***', '___', ' --- ', '- - -', '----'])
    if roll < 0.85:
        return ''
    if roll < 0.90:
        return ' '.join(r.choice(EMOJI + SHORTCODES) for _ in range(r.choice([1, 2, 3, 4])))
    if roll < 0.95:
        return katex(r)
    return r.choice([url(r), timestamp(r), mention(r), email(r)])


def text(r):
    blocks = [block(r) for _ in range(r.choice([1, 1, 1, 2, 2, 3, 4]))]
    nl = r.choice(['\n', '\n', '\n\n', '\r\n'])
    t = nl.join(blocks)
    if r.random() < 0.1:
        t = r.choice([' ', '\n', '\t']) + t
    if r.random() < 0.1:
        t = t + r.choice([' ', '\n', '  '])
    return t


DENSE = ['*', '*', '**', '_', '_', '__', '~', '~~', '`', '```', '|', '||', '[', ']', '(', ')',
         '<', '>', '#', '@', '\\', ':', '!', '$', '-', '.', ',', '\n', '\n', ' ', ' ', ' ', 'a',
         'b', 'ą', 'Ż', '😀', '❤️', 'http://a.com', 'a.com', 'x@a.pl', '1.', '> ', '- ', '<t:',
         '0', '\t', '{', '}', '+', '=', '^', '"', "'", '?', '&', '%', ':)', ':smile:', '\\(',
         '\\)', '\\[', '\\]', '\r\n', '\u00a0', 'www.', '/', '#a', '@a', 't:1>', '10:00',
         'color:#', 'fff', '+48', '123456789', '- [ ] ', '| ', ' |', '---']


def dense(r):
    return ''.join(r.choice(DENSE) for _ in range(r.randint(2, 40)))


def main():
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 20261223
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 1200
    make = dense if len(sys.argv) > 3 and sys.argv[3] == 'gesty' else text
    r = random.Random(seed)
    seen = set()
    out = []
    while len(out) < count:
        t = make(r)
        if not t.strip() or t in seen or len(t) > 4000:
            continue
        seen.add(t)
        out.append(t)
    json.dump(out, sys.stdout, ensure_ascii=False, indent=1)
    print('teksty: %d (ziarno %d)' % (len(out), seed), file=sys.stderr)


if __name__ == '__main__':
    main()
