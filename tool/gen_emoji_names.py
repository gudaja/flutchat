#!/usr/bin/env python3
"""Generator nazw emoji: paczka npm emojibase-data -> assets/emoji/names_<język>.txt.

    tool/gen_emoji_names.py <rozpakowana paczka emojibase-data>          zapisuje pliki
    tool/gen_emoji_names.py <rozpakowana paczka emojibase-data> --check  tylko porównuje; kod 1 przy różnicy

Paczka jak dla tool/gen_emoji.py (ta sama wersja; licencja MIT w
packages/rc_core/lib/src/emoji/LICENSE-emojibase.txt). Z `<język>/compact.json` bierzemy tylko
`label` każdego emoji i jego wariantów koloru skóry.

Format: wiersz `znak<TAB>nazwa`, w kolejności z compact.json (wariant skóry zaraz po swoim emoji).
Nazwa wariantu zaczynająca się od `~` znaczy `<nazwa emoji z najbliższego wiersza bez ~>: <reszta>`
(„machająca dłoń: karnacja jasna” → `~karnacja jasna`).
"""
import json
import pathlib
import sys

VERSION = '18.0.0'
LANGUAGES = ['pl', 'en']
OUT = pathlib.Path('assets/emoji')


def rows_of(emojis):
    rows = []
    for emoji in emojis:
        base = emoji['label']
        rows.append((emoji['unicode'], base))
        prefix = base + ': '
        for skin in emoji.get('skins', []):
            label = skin['label']
            rows.append((skin['unicode'], '~' + label[len(prefix):] if label.startswith(prefix) else label))
    for char, label in rows:
        assert char and label and not label.startswith('~~'), (char, label)
        assert not any(c in char + label for c in '\t\n\r'), (char, label)
    return rows


def main():
    package = pathlib.Path(sys.argv[1])
    version = json.loads((package / 'package.json').read_text())['version']
    if version != VERSION:
        sys.exit(f'Oczekiwana wersja {VERSION}, jest {version}')
    files = {}
    for language in LANGUAGES:
        emojis = json.loads((package / language / 'compact.json').read_text(encoding='utf-8'))
        rows = rows_of(emojis)
        # Nazwa zwykłego emoji nie może zaczynać się od `~`: znaczyłaby wariant.
        assert not any(e['label'].startswith('~') for e in emojis)
        files[OUT / f'names_{language}.txt'] = ''.join(f'{c}\t{n}\n' for c, n in rows)
    if '--check' in sys.argv:
        stale = [str(p) for p, t in files.items() if not p.exists() or p.read_text(encoding='utf-8') != t]
        sys.exit(f"Nieaktualne: {', '.join(stale)}" if stale else 0)
    OUT.mkdir(parents=True, exist_ok=True)
    for path, content in files.items():
        path.write_text(content, encoding='utf-8')
        print(f'{path}: {content.count(chr(10))} wierszy, {len(content.encode())} B')


main()
