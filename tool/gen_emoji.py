#!/usr/bin/env python3
"""Generator tabeli emoji: paczka npm emojibase-data -> Dart.

    tool/gen_emoji.py <rozpakowana paczka emojibase-data>          zapisuje plik i licencję
    tool/gen_emoji.py <rozpakowana paczka emojibase-data> --check  tylko porównuje; kod 1 przy różnicy

Paczka: https://registry.npmjs.org/emojibase-data/-/emojibase-data-<wersja>.tgz (katalog `package`).
Kody bierzemy z zestawu `joypixels`: to te same, które zna serwer i oryginalny klient. Zestaw
`github` dokłada kody spotykane w innych narzędziach; przy konflikcie wygrywa `joypixels`.
"""
import json
import pathlib
import sys

VERSION = '18.0.0'
OUT = pathlib.Path('packages/rc_core/lib/src/emoji/emoji_data.g.dart')
LICENSE = pathlib.Path('packages/rc_core/lib/src/emoji/LICENSE-emojibase.txt')
TONES = ['1F3FB', '1F3FC', '1F3FD', '1F3FE', '1F3FF']


def codes_of(value):
    return [] if value is None else [value] if isinstance(value, str) else list(value)


def main():
    package = pathlib.Path(sys.argv[1])
    version = json.loads((package / 'package.json').read_text())['version']
    if version != VERSION:
        sys.exit(f'Oczekiwana wersja {VERSION}, jest {version}')
    emojis = json.loads((package / 'en/compact.json').read_text())
    joypixels = json.loads((package / 'en/shortcodes/joypixels.json').read_text())
    github = json.loads((package / 'en/shortcodes/github.json').read_text())
    known = {c for value in joypixels.values() for c in codes_of(value)}

    # Kod z `github` należy do pierwszego emoji, które go podaje, i nie przesłania `joypixels`.
    extra = {}
    for hexcode, value in github.items():
        for code in codes_of(value):
            if code not in known:
                known.add(code)
                extra.setdefault(hexcode, []).append(code)

    def codes(hexcode):
        return codes_of(joypixels.get(hexcode)) + extra.get(hexcode, [])

    rows = []
    emojis.sort(key=lambda e: e.get('order', 1 << 30))
    for emoji in emojis:
        names = codes(emoji['hexcode'])
        if not names:
            continue
        rows.append(f"{emoji.get('group', '')}|{emoji['unicode']}|{' '.join(names)}")
        for skin in emoji.get('skins', []):
            variant = codes(skin['hexcode'])
            if not variant:
                continue
            tone = next((i + 1 for i, t in enumerate(TONES) if skin['hexcode'].endswith(t)), 0)
            # Wariant o kodach `<kod>_tone<n>` skracamy do numeru; większość ma taką postać. Aplikacja
            # zna wtedy też `<kod z github>_tone<n>`, czego serwer nie używa i co nic nie przesłania.
            regular = [f'{n}_tone{tone}' for n in names]
            short = str(tone) if tone and variant[0] == regular[0] and set(variant) <= set(regular) else ' '.join(variant)
            rows.append(f"-|{skin['unicode']}|{short}")

    assert not any(c in row for row in rows for c in "'\\$\n")
    text = (
        '// GENEROWANE przez tool/gen_emoji.py z emojibase-data '
        f'{VERSION} (MIT, LICENSE-emojibase.txt).\n'
        '// Nie edytować ręcznie.\n\n'
        '/// Wiersz: `grupa|znak|kody`. `-` w miejscu grupy to wariant koloru skóry emoji z wiersza\n'
        '/// wyżej; sama cyfra n w miejscu kodów znaczy `<każdy jego kod>_tone<n>`.\n'
        "const emojiData = '''\n" + '\n'.join(rows) + "''';\n"
    )
    files = {OUT: text, LICENSE: (package / 'LICENSE').read_text()}
    if '--check' in sys.argv:
        stale = [str(p) for p, t in files.items() if not p.exists() or p.read_text() != t]
        sys.exit(f"Nieaktualne: {', '.join(stale)}" if stale else 0)
    for path, content in files.items():
        path.write_text(content)
    print(f'{len(rows)} wierszy, {len(known)} kodów, {len(text.encode()) // 1024} kB')


main()
