#!/usr/bin/env python3
"""Porównanie goldena komponentu z wycinkiem oryginału (docs/design/wyglad-i-motywy.md §4.4).

Użycie (z katalogu głównego repo):
  python3 -I tool/design/porownaj_wzorzec.py --komponent rc_button \\
      --wzorzec przyciski-primary-secondary [--golden wzorzec] [--wzorce DIR] [--min-px 20]

Golden:  packages/rc_ui/test/goldens/<komponent>/<golden>_{light,dark}.png
Wzorzec: <wzorce>/<wzorzec>_{jasny,ciemny}.png (domyślnie docs/design/wzorce; poza repo)

Piksel z tekstu i krawędzi nie da się uczciwie porównać (inna rasteryzacja), więc liczymy tylko
obszary pełne: piksel otoczony 8 identycznymi. Kolory takich obszarów (co najmniej --min-px pikseli)
sprowadzamy do nazw tokenów palety motywu z tokens.json i wymagamy takiego samego zbioru w obu
obrazach. Dodatkowo powstaje arkusz „wzorzec | golden” dla obu motywów:
build/porownanie/<komponent>.png (nie commitujemy go).

Kod wyjścia: 0 zgodne, 1 różne zbiory tokenów, 2 brak plików lub złe argumenty.
Wymaga Pillow.
"""
import argparse
import json
import os
import sys
from collections import Counter

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
THEMES = (("light", "jasny"), ("dark", "ciemny"))


def solid_colors(path, min_px):
    """Kolory obszarów pełnych: {'#rrggbb': liczba pikseli}."""
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    px = im.load()
    counts = Counter()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            p = px[x, y]
            if p[3] != 255:
                continue
            if all(px[x + dx, y + dy] == p for dy in (-1, 0, 1) for dx in (-1, 0, 1)):
                counts["#%02x%02x%02x" % p[:3]] += 1
    return {c: n for c, n in counts.items() if n >= min_px}


def palette_index(tokens, theme):
    """'#rrggbb' -> lista nazw tokenów (tylko kolory nieprzezroczyste)."""
    index = {}
    for name, value in tokens["themes"][theme]["palette"].items():
        if len(value) == 7:
            index.setdefault(value.lower(), []).append(name)
    return index


def describe(colors, index):
    named, unnamed = {}, {}
    for color, n in sorted(colors.items(), key=lambda kv: -kv[1]):
        (named if color in index else unnamed)[color] = n
    return named, unnamed


def sheet(pairs, out):
    """Arkusz: w każdym wierszu wzorzec i golden jednego motywu, powiększone 2×."""
    scale, gap, label_h = 2, 16, 18
    tiles = []
    for theme, wz, gd in pairs:
        a = Image.open(wz).convert("RGB")
        b = Image.open(gd).convert("RGB")
        a = a.resize((a.width * scale, a.height * scale), Image.NEAREST)
        b = b.resize((b.width * scale, b.height * scale), Image.NEAREST)
        tiles.append((theme, a, b))
    width = max(a.width + b.width for _, a, b in tiles) + 3 * gap
    height = sum(max(a.height, b.height) + label_h + gap for _, a, b in tiles) + gap
    canvas = Image.new("RGB", (width, height), (128, 128, 128))
    draw = ImageDraw.Draw(canvas)
    y = gap
    for theme, a, b in tiles:
        draw.text((gap, y), f"{theme}: wzorzec", fill=(0, 0, 0))
        draw.text((2 * gap + a.width, y), f"{theme}: golden", fill=(0, 0, 0))
        y += label_h
        canvas.paste(a, (gap, y))
        canvas.paste(b, (2 * gap + a.width, y))
        y += max(a.height, b.height) + gap
    os.makedirs(os.path.dirname(out), exist_ok=True)
    canvas.save(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--komponent", required=True, help="katalog goldenów, np. rc_button")
    ap.add_argument("--wzorzec", required=True, help="nazwa wycinka z wzorce/indeks.json")
    ap.add_argument("--golden", default="wzorzec", help="przedrostek pliku goldena (domyślnie: wzorzec)")
    ap.add_argument("--wzorce", default=os.path.join(ROOT, "docs", "design", "wzorce"))
    ap.add_argument("--min-px", type=int, default=20, help="najmniejszy obszar koloru w pikselach")
    ap.add_argument("--out", default=None, help="arkusz (domyślnie build/porownanie/<komponent>.png)")
    a = ap.parse_args()

    with open(os.path.join(ROOT, "docs", "design", "tokens.json"), encoding="utf-8") as fh:
        tokens = json.load(fh)
    goldens = os.path.join(ROOT, "packages", "rc_ui", "test", "goldens", a.komponent)

    pairs, ok = [], True
    for theme, suffix in THEMES:
        wz = os.path.join(a.wzorce, f"{a.wzorzec}_{suffix}.png")
        gd = os.path.join(goldens, f"{a.golden}_{theme}.png")
        missing = [p for p in (wz, gd) if not os.path.isfile(p)]
        if missing:
            print("brak pliku: " + ", ".join(missing), file=sys.stderr)
            return 2
        pairs.append((theme, wz, gd))
        index = palette_index(tokens, theme)
        wz_named, wz_other = describe(solid_colors(wz, a.min_px), index)
        gd_named, gd_other = describe(solid_colors(gd, a.min_px), index)
        same = set(wz_named) == set(gd_named)
        ok &= same
        print(f"== {theme}: {'ZGODNE' if same else 'RÓŻNE'}")
        for color in sorted(set(wz_named) | set(gd_named)):
            names = ", ".join(index[color])
            print(f"  {color} {names:<60} wzorzec {wz_named.get(color, 0):>6}  golden {gd_named.get(color, 0):>6}")
        for label, other in (("wzorzec", wz_other), ("golden", gd_other)):
            if other:
                extra = ", ".join(f"{c} ×{n}" for c, n in list(other.items())[:8])
                print(f"  {label}: kolory spoza palety (tekst, wygładzanie): {extra}")

    out = a.out or os.path.join(ROOT, "build", "porownanie", f"{a.komponent}.png")
    sheet(pairs, out)
    print(f"arkusz: {os.path.relpath(out, ROOT)}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
