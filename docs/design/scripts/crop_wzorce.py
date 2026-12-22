#!/usr/bin/env python3
"""Wycina wzorce komponentów ze zrzutów oryginału (docs/design/zrzuty/*_1400.png) do docs/design/wzorce/.

Użycie: python3 -I docs/design/scripts/crop_wzorce.py --design docs/design
Wymaga Pillow. Prostokąty pochodzą z pomiaru DOM (getBoundingClientRect, 1400x900, DPR 1) opisanego w ekrany.md,
z marginesem kilku px. Plik wynikowy: wzorce/<komponent>_<jasny|ciemny>.png oraz wzorce/indeks.json.
"""
import argparse
import json
import os
from collections import OrderedDict

from PIL import Image

# komponent: (ekran, (x0, y0, x1, y1), opis)
CROPS = OrderedDict([
    ("navbar", ("04-pokoj", (0, 0, 1400, 45), "Górny pasek (zawsze paleta dark)")),
    ("sidebar-lista", ("04-pokoj", (0, 45, 280, 360), "Sidebar: nagłówki grup, wiersze medium, zaznaczenie, badge")),
    ("sidebar-wiersz-zaznaczony-badge", ("05-dm", (0, 317, 280, 361), "Wiersz zaznaczony z badge danger")),
    ("naglowek-pokoju", ("04-pokoj", (280, 45, 1400, 88), "Nagłówek pokoju z akcjami")),
    ("naglowek-pokoju-dm", ("05-dm", (280, 45, 1400, 88), "Nagłówek DM ze statusem")),
    ("wiadomosc", ("05-dm", (280, 217, 1400, 269), "Wiadomość pełna (awatar 36, autor, godzina, treść)")),
    ("wiadomosc-sekwencyjna", ("04-pokoj", (280, 140, 1400, 224), "Wiadomość pełna + sekwencyjna (bez awatara)")),
    ("wiadomosc-tag-roli", ("04-pokoj", (340, 146, 500, 166), "Tag roli 'Owner'")),
    ("formatowanie-kod-inline", ("05-dm", (280, 269, 1400, 322), "Pogrubienie, kursywa, skreślenie, kod inline")),
    ("blok-kodu", ("05-dm", (280, 322, 1400, 407), "Blok kodu z kolorowaniem składni")),
    ("separator-dnia", ("05-dm", (280, 182, 1400, 218), "Separator dnia (dymek secondary)")),
    ("separator-nieprzeczytanych", ("05-dm", (280, 396, 1400, 419), "Linia 'unread messages'")),
    ("cytat-lista-link-wzmianki", ("05-dm", (280, 407, 1400, 520), "Cytat, lista, link, wzmianka, kanał, emoji")),
    ("podglad-linku", ("05-dm", (340, 515, 724, 780), "Podgląd linku 368 px")),
    ("kompozytor-fokus", ("04-pokoj", (280, 784, 1400, 900), "Kompozytor z fokusem (pierścień 2 px)")),
    ("kompozytor", ("06-watek", (280, 784, 1020, 900), "Kompozytor bez fokusu")),
    ("pasek-akcji-wiadomosci", ("10-pasek-akcji-wiadomosci", (1205, 238, 1392, 286), "Pływający pasek akcji (hover)")),
    ("menu-akcji-wiadomosci", ("09-menu-akcji", (1205, 240, 1385, 535), "Menu akcji wiadomości")),
    ("reakcja", ("06-watek", (340, 218, 400, 250), "Dymek reakcji")),
    ("metryki-watku", ("06-watek", (340, 246, 650, 282), "Wiersz metryk wątku")),
    ("panel-kontekstowy", ("06-watek", (1016, 88, 1400, 300), "Panel kontekstowy: nagłówek i wiadomości")),
    ("element-czlonka", ("07-czlonkowie", (1020, 268, 1400, 320), "Wiersz listy członków")),
    ("menu-utworz", ("14-menu-utworz", (155, 48, 320, 236), "Menu 'Create new'")),
    ("modal", ("13-tworzenie-kanalu", (370, 100, 1030, 800), "Modal z polami, toggle, przyciskami")),
    ("przyciski-primary-secondary", ("13-tworzenie-kanalu", (800, 700, 990, 760), "Przyciski secondary i primary (40 px)")),
    ("toggle", ("13-tworzenie-kanalu", (935, 522, 987, 556), "Przełącznik włączony")),
    ("pole-tekstowe-fokus", ("13-tworzenie-kanalu", (410, 205, 990, 300), "Pole tekstowe z fokusem i opisem")),
    ("emoji-picker", ("11-emoji", (300, 296, 650, 786), "Emoji picker 340x480")),
    ("logowanie-karta", ("01-logowanie", (405, 350, 995, 755), "Karta logowania (bez logo oryginału w flutchat)")),
    ("karta-home", ("02-glowna", (300, 278, 655, 470), "Karta na stronie głównej")),
])
THEMES = (("jasny", "light"), ("ciemny", "dark"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--design", required=True)
    a = ap.parse_args()
    src = os.path.join(a.design, "zrzuty")
    out = os.path.join(a.design, "wzorce")
    os.makedirs(out, exist_ok=True)
    index = OrderedDict()
    for name, (screen, box, desc) in CROPS.items():
        entry = OrderedDict(opis=desc, zrodlo=OrderedDict(), prostokat=list(box), pliki=OrderedDict())
        for pl, th in THEMES:
            f = f"{screen}_{pl}_1400.png"
            im = Image.open(os.path.join(src, f)).convert("RGB")
            crop = im.crop(box)
            target = f"{name}_{pl}.png"
            crop.save(os.path.join(out, target), optimize=True)
            entry["zrodlo"][th] = f"zrzuty/{f}"
            entry["pliki"][th] = f"wzorce/{target}"
        index[name] = entry
    with open(os.path.join(out, "indeks.json"), "w", encoding="utf-8") as fh:
        json.dump(index, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    print(f"wzorce: {len(index)} komponentów x {len(THEMES)} motywy -> {out}")


if __name__ == "__main__":
    main()
