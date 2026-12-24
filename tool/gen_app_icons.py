#!/usr/bin/env python3
"""Ikony aplikacji na wszystkie platformy z jednego znaku: assets/logo/znak.svg (PUB-07).

Uruchomienie z katalogu repozytorium: python3 tool/gen_app_icons.py
Wymaga Chrome (rysuje SVG) i ImageMagick (rozmiary, plik .ico). Wynik jest w repozytorium,
więc skrypt jest potrzebny tylko po zmianie znaku albo kolorów.
"""
import json
import os
import pathlib
import re
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MARK = re.search(r'\bd="([^"]+)"', (ROOT / 'assets/logo/znak.svg').read_text())[1]
TOP, BOTTOM = '#00B8B4', '#00868F'
# Prostokąt znaku w układzie 1024 × 1024 (środek w 512, 512).
MARK_WIDTH = 752
CHROME = next(filter(None, map(shutil.which, ('google-chrome', 'chromium', 'chrome'))))


def number(value):
    return f'{value:.4f}'.rstrip('0').rstrip('.')


def svg(shape, scale=1.0):
    """Tło [shape] (prostokąt SVG) i znak powiększony [scale] razy wokół środka."""
    move = number(512 * (1 - scale))
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
        '<defs><linearGradient id="t" x1="0" y1="0" x2="1" y2="1">'
        f'<stop offset="0" stop-color="{TOP}"/><stop offset="1" stop-color="{BOTTOM}"/>'
        f'</linearGradient></defs><rect {shape} fill="url(#t)"/>'
        f'<path transform="translate({move} {move}) scale({number(scale)})" fill="#fff" d="{MARK}"/>'
        '</svg>\n'
    )


SQUARE = 'width="1024" height="1024"'
ROUNDED = 'width="1024" height="1024" rx="230"'
# Siatka ikon macOS: 824 z 1024 px i zapas na cień.
MAC = 'x="100" y="100" width="824" height="824" rx="185"'


def write(path, text):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)

        def draw(name, source):
            (tmp / f'{name}.svg').write_text(source)
            subprocess.run(
                [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars',
                 '--default-background-color=00000000', f'--user-data-dir={tmp}/chrome',
                 '--window-size=1024,1024', f'--screenshot={tmp}/{name}.png',
                 f'file://{tmp}/{name}.svg'],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return tmp / f'{name}.png'

        square = draw('kwadrat', svg(SQUARE))
        maskable = draw('maska', svg(SQUARE, 0.84))
        rounded = draw('zaokraglona', svg(ROUNDED))
        # Małe ikony: większy znak i mniejsze zaokrąglenie, żeby pióra się nie zlewały.
        small = draw('mala', svg('width="1024" height="1024" rx="180"', 1.2))
        mac = draw('mac', svg(MAC, 0.8))
        mac_small = draw('mac-mala', svg('x="50" y="50" width="924" height="924" rx="200"', 1.05))

        def png(source, size, target, *extra):
            target = ROOT / target
            target.parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(
                ['convert', source, '-filter', 'Lanczos', '-resize', f'{size}x{size}', *extra,
                 '-strip', '-define', 'png:exclude-chunks=date,time', target], check=True)

        def pick(size):
            return small if size <= 32 else rounded

        for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
            png(rounded, size, f'android/app/src/main/res/mipmap-{density}/ic_launcher.png')

        # App Store odrzuca ikony z kanałem alfa; zaokrąglenie dodaje system.
        icons = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
        for image in json.loads((icons / 'Contents.json').read_text())['images']:
            size = round(float(image['size'].split('x')[0]) * float(image['scale'][0]))
            png(square, size, icons / image['filename'], '-alpha', 'off')

        for size in (16, 32, 64, 128, 256, 512, 1024):
            png(mac_small if size <= 32 else mac, size,
                f'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png')

        png(small, 32, 'web/favicon.png')
        for size in (192, 512):
            png(rounded, size, f'web/icons/Icon-{size}.png')
            png(maskable, size, f'web/icons/Icon-maskable-{size}.png', '-alpha', 'off')

        ico = []
        for size in (256, 128, 64, 48, 32, 24, 20, 16):
            png(pick(size), size, tmp / f'ico-{size}.png')
            ico.append(tmp / f'ico-{size}.png')
        subprocess.run(['convert', *ico, ROOT / 'windows/runner/resources/app_icon.ico'], check=True)

        png(rounded, 512, 'linux/packaging/icons/io.github.gudaja.flutchat.png')
    write('linux/packaging/icons/io.github.gudaja.flutchat.svg', svg(ROUNDED))

    def vector(size, width, color):
        scale = width / MARK_WIDTH
        move = number(size / 2 - 512 * scale)
        return (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<!-- Wygenerowane przez tool/gen_app_icons.py ze znaku assets/logo/znak.svg. -->\n'
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{size}dp"\n    android:height="{size}dp"\n'
            f'    android:viewportWidth="{size}"\n    android:viewportHeight="{size}">\n'
            f'    <group\n        android:scaleX="{scale:.6f}"\n        android:scaleY="{scale:.6f}"\n'
            f'        android:translateX="{move}"\n        android:translateY="{move}">\n'
            f'        <path\n            android:fillColor="{color}"\n            android:pathData="{MARK}" />\n'
            '    </group>\n</vector>\n'
        )

    res = 'android/app/src/main/res'
    # Znak mieści się w kole 66 dp, którego nie przycina żaden kształt ikony.
    write(f'{res}/drawable/ic_launcher_foreground.xml', vector(108, 60, '#FFFFFFFF'))
    write(f'{res}/drawable/ic_stat_flutchat.xml', vector(24, 23, '#FFFFFFFF'))
    write(f'{res}/drawable/ic_launcher_background.xml', (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<!-- Wygenerowane przez tool/gen_app_icons.py. -->\n'
        '<shape xmlns:android="http://schemas.android.com/apk/res/android">\n'
        # 315°: od lewego górnego rogu do prawego dolnego.
        f'    <gradient\n        android:angle="315"\n        android:endColor="{BOTTOM}"\n'
        f'        android:startColor="{TOP}" />\n</shape>\n'))
    write(f'{res}/mipmap-anydpi-v26/ic_launcher.xml', (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<!-- Wygenerowane przez tool/gen_app_icons.py. -->\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@drawable/ic_launcher_background" />\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@drawable/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n'))

    write('lib/src/branding/app_mark.g.dart', dart_path())
    subprocess.run([os.environ.get('DART', 'dart'), 'format', ROOT / 'lib/src/branding/app_mark.g.dart'],
                   check=True, stdout=subprocess.DEVNULL)


def dart_path():
    """Znak jako Path (ikona zasobnika). Ścieżka w SVG używa tylko M, C, L, H, V i Z."""
    x = y = 0.0
    lines = []
    for command, rest in re.findall(r'([MCLHVZ])([^MCLHVZ]*)', MARK):
        n = [float(v) for v in re.findall(r'-?[\d.]+', rest)]
        if command == 'Z':
            lines.append('..close()')
        elif command == 'H':
            x = n[0]
            lines.append(f'..lineTo({number(x)}, {number(y)})')
        elif command == 'V':
            y = n[0]
            lines.append(f'..lineTo({number(x)}, {number(y)})')
        else:
            size, call = {'M': (2, 'moveTo'), 'L': (2, 'lineTo'), 'C': (6, 'cubicTo')}[command]
            for i in range(0, len(n), size):
                lines.append(f'..{call}({", ".join(map(number, n[i:i + size]))})')
                x, y = n[i + size - 2:i + size]
    return (
        '// Wygenerowane przez tool/gen_app_icons.py ze znaku assets/logo/znak.svg.\n'
        "import 'dart:ui';\n\n"
        '/// Znak aplikacji (dymek ze skrzydłem) w układzie 1024 × 1024, ze środkiem w (512, 512).\n'
        'Path appMarkPath() => Path()' + ''.join(lines) + ';\n')


if __name__ == '__main__':
    main()
