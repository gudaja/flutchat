#!/usr/bin/env python3
"""Generator ikon: paczka npm @rocket.chat/icons -> font bez znaków firmowych i stałe Dart.

    tool/gen_icons.py <rozpakowana paczka @rocket.chat/icons>          zapisuje pliki
    tool/gen_icons.py <rozpakowana paczka @rocket.chat/icons> --check  tylko porównuje; kod 1 przy różnicy

Paczka: https://registry.npmjs.org/@rocket.chat/icons/-/icons-<wersja>.tgz (katalog `package`).
Wymaga fontTools. Licencja MIT nie daje praw do znaków towarowych, dlatego logo i maskotka
Rocket.Chat oraz znaki innych firm są wycinane z fontu (docs/design/wyglad-i-motywy.md §1.1).
"""
import io
import json
import pathlib
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

VERSION = '0.53.0'
FONT = pathlib.Path('packages/rc_ui/fonts/RocketChatIcons.ttf')
DART = pathlib.Path('packages/rc_ui/lib/src/theme/generated/rc_icons.g.dart')
BRANDS = {
    'rocket', 'hubot', 'adobe', 'facebook', 'file-google-drive', 'file-pdf', 'github', 'gitlab',
    'google', 'google-drive', 'linkedin', 'twitter',
}
# W paczce ma kod znaku `stacked-meatballs` i ten glif pokazuje; samego logo w foncie nie ma.
MISMATCHED = {'rocketchat'}
# Stare nazwy z literówką; te same ikony są pod `balloon-*`.
SKIPPED = re.compile('^baloon')


def camel(name):
    head, *tail = name.split('-')
    return head + ''.join(part.capitalize() for part in tail)


def main():
    package = pathlib.Path(sys.argv[1])
    version = json.loads((package / 'package.json').read_text())['version']
    if version != VERSION:
        sys.exit(f'Oczekiwana wersja {VERSION}, jest {version}')
    source = (package / 'dist/index.js').read_text().removeprefix('export default').strip().rstrip(';')
    icons = {name: ord(char) for name, char in json.loads(re.sub(r',\s*}$', '}', source)).items()}
    missing = (BRANDS | MISMATCHED) - icons.keys()
    if missing:
        sys.exit(f'Brak w paczce: {missing}')
    brand_points = {icons[name] for name in BRANDS}
    icons = {n: p for n, p in icons.items() if n not in BRANDS | MISMATCHED and not SKIPPED.match(n)}
    shared = {n for n, p in icons.items() if p in brand_points}
    if shared:
        sys.exit(f'Wspólny glif ze znakiem firmowym: {shared}')

    font = TTFont(package / 'dist/font/rocketchat.ttf', recalcTimestamp=False)
    options = subset.Options(layout_features=['*'], name_IDs=['*'], notdef_outline=True, glyph_names=False)
    subsetter = subset.Subsetter(options)
    # Zostają też odbicia lustrzane dla pisma od prawej do lewej; nie mają nazw.
    subsetter.populate(unicodes=font.getBestCmap().keys() - brand_points)
    subsetter.subset(font)
    # Źródło ma zmyślone wymiary glifów (xMin = 0) i pasujący do nich margines 0. fontTools liczy wymiary
    # z konturów, więc margines też musi z nich wynikać; inaczej ikony przesuwają się w lewo.
    for name, (advance, _) in font['hmtx'].metrics.items():
        glyph = font['glyf'][name]
        glyph.recalcBounds(font['glyf'])
        font['hmtx'][name] = (advance, getattr(glyph, 'xMin', 0))
    # Flutter dolicza odstęp między wierszami do wysokości i podnosi ikonę; przeglądarka go pomija.
    font['hhea'].lineGap = 0
    font['OS/2'].sTypoLineGap = 0
    data = io.BytesIO()
    font.save(data)

    lines = [
        f'// GENEROWANE przez tool/gen_icons.py z @rocket.chat/icons {VERSION} (MIT, fonts/LICENSE-RocketChatIcons.txt).',
        '// Nie edytować ręcznie.',
        "import 'package:flutter/widgets.dart';",
        '',
        '/// Ikony Rocket.Chat, bez znaków firmowych.',
        'abstract final class RcIcons {',
    ]
    for name, point in sorted(icons.items()):
        lines += [
            f'  /// `{name}`',
            f'  static const IconData {camel(name)} = IconData(',
            f'    0x{point:x},',
            "    fontFamily: 'RocketChatIcons',",
            "    fontPackage: 'rc_ui',",
            '  );',
            '',
        ]
    lines[-1] = '}'
    files = {FONT: data.getvalue(), DART: ('\n'.join(lines) + '\n').encode()}
    if '--check' in sys.argv:
        stale = [str(p) for p, d in files.items() if not p.exists() or p.read_bytes() != d]
        sys.exit(f"Nieaktualne: {', '.join(stale)}" if stale else 0)
    for path, content in files.items():
        path.write_bytes(content)
    print(f'{len(icons)} ikon, font {len(data.getvalue()) // 1024} kB')


main()
