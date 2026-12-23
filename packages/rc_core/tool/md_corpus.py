#!/usr/bin/env python3
"""Korpus zgodności parsera markdown z serwerem Rocket.Chat.

  python3 -I tool/md_corpus.py extract <katalog tests message-parser> > /tmp/inputs.json
  RC_URL=... RC_USER=... RC_TEST_PASSWORD=... \
    python3 -I tool/md_corpus.py record /tmp/inputs.json test/fixtures/md_corpus.json

`extract` zbiera teksty wejściowe z testów `@rocket.chat/message-parser` (pierwszy literał
w każdej pozycji `test.each` i argumenty `parse('…')`) i dokłada własne trudne przypadki.
`record` wysyła każdy tekst do własnego, nowo utworzonego pokoju prywatnego, zapisuje pary
`msg`/`md` zwrócone przez serwer i zawsze usuwa pokój (także po błędzie). Hasło czyta tylko
ze zmiennej środowiskowej i nigdzie go nie wypisuje.
"""

import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

MAX_LENGTH = 5000


def js_string(src, i):
    """Czyta literał JS zaczynający się w src[i]; zwraca (wartość, indeks za literałem)."""
    quote = src[i]
    out = []
    i += 1
    while i < len(src):
        c = src[i]
        if c == quote:
            return ''.join(out), i + 1
        if quote == '`' and c == '$' and src.startswith('${', i):
            return None, i
        if c == '\\':
            i += 1
            e = src[i]
            simple = {'n': '\n', 't': '\t', 'r': '\r', '0': '\0', 'b': '\b', 'f': '\f', 'v': '\v'}
            if e in simple:
                out.append(simple[e])
                i += 1
            elif e == 'u':
                if src[i + 1] == '{':
                    end = src.index('}', i)
                    cp = int(src[i + 2:end], 16)
                    out.append(chr(cp))
                    i = end + 1
                else:
                    out.append(chr(int(src[i + 1:i + 5], 16)))
                    i += 5
            elif e == 'x':
                out.append(chr(int(src[i + 1:i + 3], 16)))
                i += 3
            elif e == '\n':
                i += 1
            else:
                out.append(e)
                i += 1
            continue
        if quote != '`' and c == '\n':
            return None, i
        out.append(c)
        i += 1
    return None, i


def to_utf16_safe(text):
    """Łączy pary surogatów zapisane jako \\uD83D\\uDE00 w jeden znak."""
    try:
        return text.encode('utf-16', 'surrogatepass').decode('utf-16')
    except UnicodeDecodeError:
        return None


def extract(tests_dir):
    found = []
    pattern = re.compile(r"(\[\s*|parse\(\s*)(['\"`])")
    for name in sorted(os.listdir(tests_dir)):
        if not name.endswith('.ts'):
            continue
        src = open(os.path.join(tests_dir, name), encoding='utf-8').read()
        for m in pattern.finditer(src):
            start = m.end() - 1
            value, end = js_string(src, start)
            if value is None:
                continue
            rest = src[end:end + 20].lstrip()
            if m.group(1).startswith('[') and not rest.startswith(','):
                continue
            if m.group(1).startswith('parse') and not (rest.startswith(')') or rest.startswith(',')):
                continue
            value = to_utf16_safe(value)
            if value is None:
                continue
            found.append(value)
    return found


def own_cases():
    long_word = 'zażółć' * 700
    cases = [
        # Polskie znaki i zwykły tekst
        'Zażółć gęślą jaźń',
        'ZAŻÓŁĆ GĘŚLĄ JAŹŃ **pogrubienie** _kursywa_ ~przekreślenie~',
        'Łódź, Kraków i Gdańsk: *ąę* _óź_ ~śń~',
        '@żółw cześć #kanał-główny',
        'e-mail: józef@przykład.pl i jozef@example.pl',
        'https://pl.wikipedia.org/wiki/Łódź',
        'www.gazeta.pl/świat?q=ą&b=ę#sekcja',
        # RTL
        'שלום עולם **מודגש**',
        'مرحبا _بالعالم_ @user',
        'mixed עברית and English *bold עברית*',
        '\u202eodwrócony\u202c tekst',
        # Emoji ZWJ, flagi, modyfikatory
        '👨‍👩‍👧‍👦',
        '👩🏽‍💻 pracuje',
        '🏳️‍🌈 🏴‍☠️',
        '🇵🇱🇺🇦',
        '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
        '1️⃣ #️⃣ *️⃣',
        '👍🏻👍🏼👍🏽',
        '❤️ ❤ ☺️ ©️ © ™️',
        '😀😃😄😁',
        '😀 text 😀',
        ':smile::smile:',
        ':smile: :+1: :-1: :flag_pl:',
        'a:smile:b',
        '👨‍👩‍',
        '\u200d\u200d',
        # Zagnieżdżenia
        '**bold _italic ~strike~ italic_ bold**',
        '*__bold italic__*',
        '_**italic bold**_',
        '~~**strike bold _italic_**~~',
        '***triple***',
        '**a *b* c**',
        '_a __b__ c_',
        '[**bold link**](https://rocket.chat)',
        '[_it_ and ~st~](https://rocket.chat)',
        '**[link](https://rocket.chat)**',
        '||**spoiler bold**||',
        '> **quoted bold**\n> _quoted italic_',
        '> > nested quote',
        '- **bold item**\n- _italic item_',
        '1. `code` item\n2. [link](https://a.com)',
        # Niedomknięte znaczniki
        '**unclosed bold',
        '_unclosed italic',
        '~unclosed strike',
        '`unclosed code',
        '```\nunclosed fence',
        '[unclosed link](https://rocket.chat',
        '[unclosed label',
        '||unclosed spoiler',
        '<https://rocket.chat|unclosed',
        '**a _b** c_',
        '*a ~b* c~',
        '__a **b__ c**',
        '![unclosed image](https://a.com/x.png',
        '<t:1630360800',
        'color:#ff00',
        # Kod
        '```js\nconst a = 1;\n```',
        '```\n**not bold**\n```',
        '````\n```\ninner\n```\n````',
        'text `inline **code**` text',
        '``double``',
        '```python\nprint("ą")\n```\nafter',
        # Linki, adresy, e-maile, telefony
        'https://rocket.chat/path_(with)_parens',
        '[label](https://en.wikipedia.org/wiki/Foo_(bar))',
        'http://localhost:3000/home',
        'localhost:3000',
        '127.0.0.1:3000/x',
        'ftp://files.example.com/a.txt',
        'javascript:alert(1)',
        '[x](javascript:alert(1))',
        'data:text/html,<b>x</b>',
        'rocket.chat.',
        'rocket.chat, google.com; github.com!',
        '(https://rocket.chat)',
        'example.notatld',
        'mailto:user@example.com',
        'user+tag@sub.example.co.uk',
        'a@b',
        '+48 123 456 789',
        '+48123456789',
        '+1-800-555',
        '+(48)123',
        '<https://rocket.chat|Rocket.Chat>',
        '<tel:+48123456789|zadzwoń>',
        # Wzmianki
        '@all @here @rocket.cat',
        '@user:server.org',
        '@user__',
        'mail@user',
        '#general #general-2 #ąę',
        'a#b',
        # Nagłówki, listy, zadania, tabele
        '# H1\n## H2\n### H3\n#### H4\n##### H5',
        '#nospace',
        '- [ ] task\n- [x] done\n  - [ ] nested',
        '1. one\n   1. nested\n2. two',
        '* star\n* star2',
        '- a\n\t- tab nested\n        - deeper',
        '99999999999999999999. big number',
        '| a | b |\n| :-- | --: |\n| 1 | 2 |\n| 3 |',
        '| a \\| b | c |\n|---|---|\n| **x** | `y` |',
        '---',
        '  ---  ',
        '***',
        # KaTeX
        '\\[ x^2 \\]',
        'inline \\(a+b\\) math',
        '$$x$$',
        '$a$ dollar',
        '\\(unclosed',
        # Czas
        '<t:1630360800:R>',
        '<t:2025-07-22T10:00:00.000+02:00:f>',
        '<t:2025-07-22T10:00:00+00:00>',
        '<t:2025-02-30T10:00:00+00:00>',
        '<t:2025-13-01T10:00:00+00:00>',
        '<t:2025-01-32T10:00:00+00:00>',
        '<t:2025-01-01T24:00:00+00:00>',
        '<t:2025-01-01T23:60:00+00:00>',
        '<t:2025-01-01T10:00:00+25:00>',
        '<t:2099-01-01T00:00:00+00:00>',
        '<t:1999-12-31T23:59:59.999-05:30:D>',
        '\\<t:1630360800:R>',
        '<t:12345678901>',
        # Kolory, emotikony
        'color:#fff color:#ffffff color:#ffffff80 color:#ffff',
        'color:#ggg',
        ':) :( ;) :D <3 </3 :P',
        'text :) text',
        ':):)',
        '-_- -__- -___-',
        '-_-italic',
        '(y) B) 8) O:) 0:3',
        '*\\0/* \\0/',
        # Ucieczki
        '\\*not bold\\*',
        '\\_not italic\\_',
        '\\# not heading',
        '\\\\ backslash',
        # Białe znaki, końce linii
        'line1\nline2\n\nline4',
        'a\r\nb\rc',
        '\u00a0nbsp\u00a0text\u00a0',
        'tab\there',
        '* *',
        '** **',
        '_ _',
        # Duże emoji
        '😀',
        '😀😀😀',
        '😀😀😀😀',
        ' :smile: \n :D ',
        # Długie linie
        long_word[:4900],
        ('a' * 4000) + ' **b**',
        ('https://example.com/' + 'x' * 3000),
        '*' * 4900,
        '_' * 4900,
        '[' * 4900,
        '>' * 4900,
        '`' * 4900,
        '~' * 4900,
        '|' * 4900,
        '*a' * 2400,
        '[a](' * 1200,
        '**_~' * 1200,
        ('> ' * 10 + 'x\n') * 300,
        ('- ' + 'item\n') * 800,
        (':smile:' * 600),
        ('<t:' * 1200),
        ('a@' * 2000),
        ('a.' * 2400),
        ('_a' * 2400),
    ]
    return cases


def request(base, path, token=None, uid=None, body=None, method='GET'):
    data = None if body is None else json.dumps(body).encode('utf-8')
    req = urllib.request.Request(base + '/api/v1/' + path, data=data, method=method)
    req.add_header('Content-Type', 'application/json')
    if token:
        req.add_header('X-Auth-Token', token)
        req.add_header('X-User-Id', uid)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode('utf-8')
            try:
                return json.loads(raw)
            except ValueError:
                return {'success': False, 'body': raw[:300]}
    except urllib.error.HTTPError as e:
        return {'success': False, 'status': e.code, 'body': e.read().decode('utf-8', 'replace')[:300]}


def record(inputs_path, out_path):
    base = os.environ.get('RC_URL', 'http://127.0.0.1:3000').rstrip('/')
    user = os.environ.get('RC_USER', 'alice')
    password = os.environ['RC_TEST_PASSWORD']
    texts = json.load(open(inputs_path, encoding='utf-8'))
    login = request(base, 'login', body={'user': user, 'password': password}, method='POST')
    token = login['data']['authToken']
    uid = login['data']['userId']
    name = 'f6-md-corpus-%d' % int(time.time())
    created = request(base, 'groups.create', token, uid, {'name': name}, 'POST')
    rid = created['group']['_id']
    pairs = []
    skipped = []
    try:
        for text in texts:
            sent = request(base, 'chat.sendMessage', token, uid, {'message': {'rid': rid, 'msg': text}}, 'POST')
            if not sent.get('success'):
                skipped.append({'text': text[:80], 'error': str(sent.get('body', sent.get('error')))[:200]})
                continue
            message = sent['message']
            pairs.append({
                'text': text,
                'msg': message.get('msg'),
                'ts': message.get('ts'),
                'md': message.get('md'),
            })
    finally:
        deleted = request(base, 'groups.delete', token, uid, {'roomId': rid}, 'POST')
        print('pokój usunięty: %s' % deleted.get('success'), file=sys.stderr)
        request(base, 'logout', token, uid, None, 'POST')
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(pairs, f, ensure_ascii=False, indent=1)
        f.write('\n')
    print('zapisano %d par, pominięto %d' % (len(pairs), len(skipped)), file=sys.stderr)
    for s in skipped:
        print('  pominięty: %r' % s, file=sys.stderr)


def main():
    if sys.argv[1] == 'extract':
        seen = set()
        result = []
        for text in extract(sys.argv[2]) + own_cases():
            if not text or len(text) > MAX_LENGTH or text in seen or not text.strip():
                continue
            seen.add(text)
            result.append(text)
        json.dump(result, sys.stdout, ensure_ascii=False, indent=1)
        print('teksty: %d' % len(result), file=sys.stderr)
    elif sys.argv[1] == 'record':
        record(sys.argv[2], sys.argv[3])


if __name__ == '__main__':
    main()
