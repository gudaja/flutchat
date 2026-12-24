#!/usr/bin/env python3
"""Generator tablic stron kodowych DXF: lib/src/preview/drawing/dxf_codepages.g.dart.

    tool/gen_dxf_codepages.py          zapisuje plik
    tool/gen_dxf_codepages.py --check  tylko porównuje; kod 1 przy różnicy

Pliki DXF sprzed AutoCAD 2007 zapisują teksty w stronie kodowej z `$DWGCODEPAGE`
(np. `ANSI_1250`, `dos852`). Tablice górnej połowy (0x80-0xFF) pochodzą z kodeków Pythona;
bajt bez znaku w stronie kodowej to U+FFFD. Strony wielobajtowe (932, 936, 949, 950) nie są
obsługiwane.
"""
import pathlib
import sys

OUT = pathlib.Path('lib/src/preview/drawing/dxf_codepages.g.dart')

# Nazwa z $DWGCODEPAGE (małymi literami) -> kodek Pythona.
PAGES = {
    'ansi_874': 'cp874',
    'ansi_1250': 'cp1250',
    'ansi_1251': 'cp1251',
    'ansi_1252': 'cp1252',
    'ansi_1253': 'cp1253',
    'ansi_1254': 'cp1254',
    'ansi_1255': 'cp1255',
    'ansi_1256': 'cp1256',
    'ansi_1257': 'cp1257',
    'ansi_1258': 'cp1258',
    'dos437': 'cp437',
    'dos850': 'cp850',
    'dos852': 'cp852',
    'dos855': 'cp855',
    'dos857': 'cp857',
    'dos860': 'cp860',
    'dos861': 'cp861',
    'dos863': 'cp863',
    'dos864': 'cp864',
    'dos865': 'cp865',
    'dos866': 'cp866',
    'dos869': 'cp869',
    'iso8859-1': 'latin_1',
    'iso8859-2': 'iso8859_2',
    'iso8859-5': 'iso8859_5',
    'iso8859-7': 'iso8859_7',
    'iso8859-9': 'iso8859_9',
}


def table(codec):
    out = []
    for b in range(0x80, 0x100):
        try:
            ch = bytes([b]).decode(codec)
        except UnicodeDecodeError:
            ch = '�'
        assert len(ch) == 1
        out.append(ord(ch))
    return out


def render():
    lines = [
        '// Plik generowany przez tool/gen_dxf_codepages.py. Nie edytować ręcznie.',
        '',
        '/// Górna połowa (bajty 0x80-0xFF) jednobajtowych stron kodowych DXF, po nazwie',
        '/// z `\\$DWGCODEPAGE` małymi literami. 0xFFFD: bajt bez znaku.',
        'const dxfCodepages = <String, List<int>>{',
    ]
    for name, codec in PAGES.items():
        values = table(codec)
        lines.append(f"  '{name}': [")
        for i in range(0, 128, 8):
            lines.append('    ' + ', '.join(f'0x{v:04X}' for v in values[i:i + 8]) + ',')
        lines.append('  ],')
    lines.append('};')
    return '\n'.join(lines) + '\n'


def main():
    text = render()
    if '--check' in sys.argv[1:]:
        if not OUT.exists() or OUT.read_text(encoding='utf-8') != text:
            print(f'{OUT}: różni się od generatora', file=sys.stderr)
            return 1
        return 0
    OUT.write_text(text, encoding='utf-8')
    return 0


if __name__ == '__main__':
    sys.exit(main())
