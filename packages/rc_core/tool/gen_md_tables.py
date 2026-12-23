#!/usr/bin/env python3
"""Generuje tabele dla parsera markdown (lib/src/md/markdown_tables.g.dart).

Użycie (z katalogu pakietu rc_core):
  python3 -I tool/gen_md_tables.py <grammar.pegjs> <tldts/src/data/trie.ts> > lib/src/md/markdown_tables.g.dart

Źródła:
- `packages/message-parser/src/grammar.pegjs` z Rocket.Chat 9.1.2: klasy znaków AlphaChar,
  DecimalNumberChar, EmojiChar i MarkChar (jednostki UTF-16, jak w peggy);
- `tldts` 6.1.86 (`src/data/trie.ts`, lista Public Suffix List), z którego korzysta
  message-parser przy autolinkach: domeny najwyższego poziomu z regułą oraz drugie poziomy
  domen, które mają tylko reguły głębsze (np. `*.ck`, `co.za`).
"""
import json
import re
import sys


def parse_class(body):
    """Klasa znaków peggy -> lista przedziałów (jednostki UTF-16)."""
    chars = []
    i = 0
    while i < len(body):
        c = body[i]
        if c == '\\':
            n = body[i + 1]
            if n == 'u':
                chars.append(int(body[i + 2:i + 6], 16))
                i += 6
            elif n == 'x':
                chars.append(int(body[i + 2:i + 4], 16))
                i += 4
            else:
                chars.append({'n': 10, 'r': 13, 't': 9}.get(n, ord(n)))
                i += 2
        else:
            code = ord(c)
            if code > 0xFFFF:
                code -= 0x10000
                chars.append(0xD800 + (code >> 10))
                chars.append(0xDC00 + (code & 0x3FF))
                i += 1
                continue
            chars.append(code)
            i += 1
        chars.append(None)  # granica znaku
    # Zamiana na przedziały: wzorzec znak '-' znak to zakres.
    items = [c for c in chars if c is not None]
    ranges = []
    j = 0
    while j < len(items):
        if j + 2 < len(items) and items[j + 1] == ord('-'):
            ranges.append((items[j], items[j + 2]))
            j += 3
        else:
            ranges.append((items[j], items[j]))
            j += 1
    ranges.sort()
    merged = []
    for lo, hi in ranges:
        if merged and lo <= merged[-1][1] + 1:
            merged[-1] = (merged[-1][0], max(merged[-1][1], hi))
        else:
            merged.append((lo, hi))
    return merged


def rule_class(grammar, name):
    m = re.search(r'^%s = \[(.*)\]\s*$' % name, grammar, re.M)
    return parse_class(m.group(1))


def load_trie(src, name):
    m = re.search(r'export const %s: ITrie = \(function\(\) \{\n(.*?)\n  return %s;\n\}\)\(\);'
                  % (name, name), src, re.S)
    body = m.group(1).replace(': ITrie = ', ' = ')
    body = re.sub(r'^\s*const ', '', body, flags=re.M)
    body = re.sub(r',(_\d+) = ', r'\n\1 = ', body)
    body = body.replace(';', '\n')
    ns = {}
    exec(body, ns)  # dane w postaci literałów list i słowników
    return ns[name]


def dart_ranges(name, ranges):
    flat = []
    for lo, hi in ranges:
        flat += [lo, hi]
    lines = []
    for k in range(0, len(flat), 8):
        lines.append('  ' + ', '.join('0x%04X' % v for v in flat[k:k + 8]) + ',')
    return 'const %s = <int>[\n%s\n];\n' % (name, '\n'.join(lines))


def dart_string(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"


def main():
    grammar = open(sys.argv[1], encoding='utf-8').read()
    trie_src = open(sys.argv[2], encoding='utf-8').read()
    out = ['// GENEROWANE przez tool/gen_md_tables.py. Nie edytować ręcznie.',
           '// Klasy znaków z grammar.pegjs (@rocket.chat/message-parser 0.33.1, Rocket.Chat 9.1.2)',
           '// i domeny z Public Suffix List w wersji z tldts 6.1.86.',
           '',
           '// Przedziały [od, do] jednostek UTF-16, posortowane, bez nakładania.']
    for rule, dart in [('AlphaChar', 'alphaCharRanges'), ('DecimalNumberChar', 'decimalNumberRanges'),
                       ('EmojiChar', 'emojiCharRanges'), ('MarkChar', 'markCharRanges')]:
        out.append(dart_ranges(dart, rule_class(grammar, rule)))
    rules = load_trie(trie_src, 'rules')
    root = rules[1]
    tlds = sorted(k for k, v in root.items() if v[0] != 0)
    deeper = {k: sorted(s for s, n in v[1].items() if n[0] != 0) for k, v in root.items() if v[0] == 0}
    out.append('/// Domeny najwyższego poziomu, które same są regułą PSL (ICANN albo prywatną).')
    out.append('const pslTopLevel = <String>{')
    for k in range(0, len(tlds), 6):
        out.append('  ' + ', '.join(dart_string(t) for t in tlds[k:k + 6]) + ',')
    out.append('};\n')
    out.append('/// Domeny najwyższego poziomu bez własnej reguły: reguły drugiego poziomu (`*` to dowolny).')
    out.append('const pslSecondLevel = <String, Set<String>>{')
    for k in sorted(deeper):
        out.append('  %s: {%s},' % (dart_string(k), ', '.join(dart_string(s) for s in deeper[k])))
    out.append('};')
    print('\n'.join(out))


main()
