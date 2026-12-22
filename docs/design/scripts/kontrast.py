#!/usr/bin/env python3
"""Kontrast WCAG 2.x par kolorów z tokenów oryginału (docs/design/tokens.json, tokens-mobile.json).

Użycie: python3 -I docs/design/scripts/kontrast.py --design docs/design [--out docs/design/kontrast.json] [--md]

Pary opisują realne użycie w komponentach fuselage 2.0.0 / RC 9.1.2 (ścieżka SCSS w polu "src").
Próg: tekst 4.5 (AA), duży tekst >=18.66 px bold lub >=24 px: 3.0, elementy UI i grafika (1.4.11): 3.0.
Kolory z kanałem alfa są najpierw nakładane na tło (alpha compositing w sRGB, jak w przeglądarce).
Tylko biblioteka standardowa.
"""
import argparse
import json
import os
from collections import OrderedDict

# (id, pierwszy plan, tło, rodzaj, opis, źródło)
# rodzaj: text (4.5), large (3.0), ui (3.0)
WEB_PAIRS = [
    ("body-on-room", "font-default", "surface-room", "text", "Treść wiadomości", "Messages.styles.scss (.rcx-message-body)"),
    ("title-on-room", "font-titles-labels", "surface-room", "text", "Autor, tytuły", "Messages.styles.scss (__name)"),
    ("time-on-room", "font-secondary-info", "surface-room", "text", "Godzina wiadomości", "Messages.styles.scss (header__time)"),
    ("time-on-hover", "font-secondary-info", "surface-hover", "text", "Godzina na podświetlonym wierszu (oryginał zmienia wtedy kolor na font-default)", "Messages.styles.scss:66"),
    ("hint-on-room", "font-hint", "surface-room", "text", "Podpowiedzi, placeholder, licznik reakcji", "MessageReactions.styles.scss:34"),
    ("hint-on-hover", "font-hint", "surface-hover", "text", "Licznik w dymku reakcji (tło surface-hover)", "MessageReactions.styles.scss:34-36"),
    ("annotation-on-room", "font-annotation", "surface-room", "text", "Adnotacje (np. ikony pomocnicze, opisy)", "font.annotation"),
    ("info-on-room", "font-info", "surface-room", "text", "Link", "colors.font(info)"),
    ("danger-on-room", "font-danger", "surface-room", "text", "Etykieta 'unread messages', błędy", "MessageDivider.styles.scss:9"),
    ("mention-me-on-room", "status-font-on-danger", "surface-room", "text", "Wzmianka o mnie (critical)", "Messages.styles.scss:19"),
    ("mention-other-on-room", "status-font-on-warning", "surface-room", "text", "Wzmianka o innej osobie (other)", "Messages.styles.scss:23"),
    ("mention-all-on-room", "status-font-on-service-1", "surface-room", "text", "@all/@here (relevant)", "Messages.styles.scss:21"),
    ("mention-channel-on-room", "status-font-on-info", "surface-room", "text", "#kanał (link)", "Messages.styles.scss:25"),
    ("body-on-tint", "font-default", "surface-tint", "text", "Cytat", "Messages.styles.scss:175"),
    ("body-on-neutral", "font-default", "surface-neutral", "text", "Kod inline", "pomiar DOM kod_inline"),
    ("body-on-light", "font-default", "surface-light", "text", "Kompozytor, modal, menu", "surface-light"),
    ("tag-on-secondary", "button-font-on-secondary", "button-background-secondary-default", "text", "Tag roli, dymek separatora dnia, przycisk secondary", "Tag.styles.scss, Bubble"),
    ("on-primary", "button-font-on-primary", "button-background-primary-default", "text", "Przycisk primary", "button.json"),
    ("on-primary-hover", "button-font-on-primary", "button-background-primary-hover", "text", "Przycisk primary, hover", "button.json"),
    ("on-danger", "button-font-on-danger", "button-background-danger-default", "text", "Przycisk danger", "button.json"),
    ("on-success", "button-font-on-success", "button-background-success-default", "text", "Przycisk success", "button.json"),
    ("on-secondary-danger", "button-font-on-secondary-danger", "button-background-secondary-danger-default", "text", "Przycisk secondary-danger", "button.json"),
    ("badge-1", "font-pure-white", "badge-background-level-1", "text", "Badge secondary (zwykłe nieprzeczytane)", "Badge.styles.scss"),
    ("badge-2", "font-pure-white", "badge-background-level-2", "text", "Badge primary (wątek, grupa)", "Badge.styles.scss"),
    ("badge-3", "font-pure-white", "badge-background-level-3", "text", "Badge warning (wzmianka grupowa)", "Badge.styles.scss"),
    ("badge-4", "font-pure-white", "badge-background-level-4", "text", "Badge danger (wzmianka, DM)", "Badge.styles.scss"),
    ("tag-secondary-info", "status-font-on-info", "button-background-secondary-default", "text", "Tag secondary-info", "Tag.styles.scss"),
    ("tag-secondary-warning", "status-font-on-warning", "button-background-secondary-default", "text", "Tag secondary-warning", "Tag.styles.scss"),
    ("tag-secondary-danger", "button-font-on-secondary-danger", "button-background-secondary-default", "text", "Tag secondary-danger", "Tag.styles.scss"),
    ("input-text", "font-titles-labels", "surface-light", "text", "Tekst w polu", "variables/input-colors.scss:8"),
    ("input-placeholder", "font-hint", "surface-light", "text", "Placeholder w polu", "variables/input-colors.scss:10"),
    ("status-warning-2", "status-font-on-warning-2", "status-background-warning-2", "text", "Edytowana wiadomość", "Messages.styles.scss:16-17"),
    ("input-border", "stroke-light", "surface-light", "ui", "Ramka pola tekstowego w spoczynku (1.4.11)", "variables/input-colors.scss:6"),
    ("input-border-hover", "stroke-dark", "surface-light", "ui", "Ramka pola pod kursorem", "variables/input-colors.scss:12"),
    ("focus-border", "stroke-highlight", "surface-light", "ui", "Ramka fokusu", "variables/input-colors.scss:13"),
    ("bullet-online", "status-bullet-online", "surface-room", "ui", "Kropka statusu online", "statusBullet.json"),
    ("bullet-away", "status-bullet-away", "surface-room", "ui", "Kropka statusu away", "statusBullet.json"),
    ("bullet-busy", "status-bullet-busy", "surface-room", "ui", "Kropka statusu busy", "statusBullet.json"),
    ("bullet-offline", "status-bullet-offline", "surface-room", "ui", "Kropka statusu offline", "statusBullet.json"),
    ("reaction-mine-border", "stroke-dark", "surface-room", "ui", "Ramka mojej reakcji", "MessageReactions.styles.scss:13"),
]
# Pasek boczny i navbar: zawsze paleta 'dark' (MainLayoutStyleTags.tsx), tło surface-sidebar
SIDEBAR_PAIRS = [
    ("sb-item", "font-default", "surface-sidebar", "text", "Nazwa pokoju", "SidebarItem"),
    ("sb-item-unread", "font-titles-labels", "surface-sidebar", "text", "Nazwa pokoju z nieprzeczytanymi", "SidebarItem"),
    ("sb-group", "font-hint", "surface-sidebar", "text", "Nagłówek grupy ('Channels')", "SidebarCollapseGroup"),
    ("sb-item-selected", "font-titles-labels", "surface-selected", "text", "Zaznaczony pokój", "SidebarItem.styles.scss"),
    ("sb-item-hover", "font-default", "surface-hover", "text", "Pokój pod kursorem", "SidebarItem.styles.scss"),
    ("sb-badge-4", "font-pure-white", "badge-background-level-4", "text", "Badge wzmianki w sidebarze", "Badge.styles.scss"),
    ("sb-badge-2", "font-pure-white", "badge-background-level-2", "text", "Badge wątku w sidebarze", "Badge.styles.scss"),
    ("sb-badge-1", "font-pure-white", "badge-background-level-1", "text", "Badge zwykły w sidebarze", "Badge.styles.scss"),
    ("sb-banner-info", "status-font-on-info", "status-background-info", "text", "SidebarBanner info", "Sidebar/variables.scss:17-18"),
    ("sb-banner-success", "status-font-on-success", "status-background-success", "text", "SidebarBanner success", "Sidebar/variables.scss:20-21"),
    ("sb-banner-warning", "status-font-on-warning", "status-background-warning", "text", "SidebarBanner warning", "Sidebar/variables.scss:23-24"),
    ("sb-banner-danger", "status-font-on-danger", "status-background-danger", "text", "SidebarBanner danger", "Sidebar/variables.scss:26-27"),
    ("sb-bullet-online", "status-bullet-online", "surface-sidebar", "ui", "Status online w sidebarze", "statusBullet.json"),
    ("sb-bullet-away", "status-bullet-away", "surface-sidebar", "ui", "Status away w sidebarze", "statusBullet.json"),
    ("sb-bullet-busy", "status-bullet-busy", "surface-sidebar", "ui", "Status busy w sidebarze", "statusBullet.json"),
    ("sb-bullet-offline", "status-bullet-offline", "surface-sidebar", "ui", "Status offline w sidebarze", "statusBullet.json"),
]
MOBILE_PAIRS = [
    ("m-body", "fontDefault", "surfaceRoom", "text", "Treść wiadomości"),
    ("m-title", "fontTitlesLabels", "surfaceRoom", "text", "Autor, tytuł"),
    ("m-secondary", "fontSecondaryInfo", "surfaceRoom", "text", "Godzina, ostatnia wiadomość"),
    ("m-hint", "fontHint", "surfaceRoom", "text", "Podpowiedź"),
    ("m-annotation", "fontAnnotation", "surfaceRoom", "text", "Adnotacja"),
    ("m-info", "fontInfo", "surfaceRoom", "text", "Link"),
    ("m-danger", "fontDanger", "surfaceRoom", "text", "Błąd"),
    ("m-header", "fontTitlesLabels", "surfaceHeader", "text", "Tytuł w nagłówku"),
    ("m-primary", "buttonFontPrimary", "buttonBackgroundPrimaryDefault", "text", "Przycisk primary"),
    ("m-secondary-btn", "buttonFontSecondary", "buttonBackgroundSecondaryDefault", "text", "Przycisk secondary"),
    ("m-danger-btn", "buttonFontDanger", "buttonBackgroundDangerDefault", "text", "Przycisk danger"),
    ("m-badge-1", "fontWhite", "badgeBackgroundLevel1", "text", "Badge level 1"),
    ("m-badge-2", "fontWhite", "badgeBackgroundLevel2", "text", "Badge level 2"),
    ("m-badge-3", "fontWhite", "badgeBackgroundLevel3", "text", "Badge level 3"),
    ("m-badge-4", "fontWhite", "badgeBackgroundLevel4", "text", "Badge level 4"),
    ("m-online", "userPresenceOnline", "surfaceRoom", "ui", "Status online"),
    ("m-offline", "userPresenceOffline", "surfaceRoom", "ui", "Status offline"),
]
THRESH = {"text": 4.5, "large": 3.0, "ui": 3.0}


def parse(c):
    c = c.lstrip("#")
    if len(c) == 3:
        c = "".join(ch * 2 for ch in c)
    r, g, b = (int(c[i:i + 2], 16) for i in (0, 2, 4))
    a = int(c[6:8], 16) / 255 if len(c) == 8 else 1.0
    return r, g, b, a


def over(fg, bg):
    r, g, b, a = fg
    R, G, B, _ = bg
    return (round(r * a + R * (1 - a)), round(g * a + G * (1 - a)), round(b * a + B * (1 - a)), 1.0)


def lum(c):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(c[0]) + 0.7152 * ch(c[1]) + 0.0722 * ch(c[2])


def ratio(fg_hex, bg_hex):
    bg = parse(bg_hex)
    fg = over(parse(fg_hex), bg) if parse(fg_hex)[3] < 1 else parse(fg_hex)
    l1, l2 = sorted((lum(fg), lum(bg)), reverse=True)
    return round((l1 + 0.05) / (l2 + 0.05), 2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--design", required=True)
    ap.add_argument("--out")
    ap.add_argument("--md", action="store_true")
    a = ap.parse_args()
    web = json.load(open(os.path.join(a.design, "tokens.json"), encoding="utf-8"))
    mob = json.load(open(os.path.join(a.design, "tokens-mobile.json"), encoding="utf-8"))
    rows = []
    for th in ("light", "dark", "high-contrast"):
        pal = web["themes"][th]["palette"]
        for pid, f, b, kind, desc, src in WEB_PAIRS:
            r = ratio(pal[f], pal[b])
            rows.append(OrderedDict(set="web", theme=th, id=pid, fg=f, bg=b, fgHex=pal[f], bgHex=pal[b], kind=kind,
                                    ratio=r, min=THRESH[kind], passAA=r >= THRESH[kind], desc=desc, src=src))
    sb = web["sidebar"]["palette"]
    for pid, f, b, kind, desc, src in SIDEBAR_PAIRS:
        r = ratio(sb[f], sb[b])
        rows.append(OrderedDict(set="web", theme="sidebar(dark)", id=pid, fg=f, bg=b, fgHex=sb[f], bgHex=sb[b], kind=kind,
                                ratio=r, min=THRESH[kind], passAA=r >= THRESH[kind], desc=desc, src=src))
    code = web["codeBlockDark"]["rules"]
    cbg = code[".hljs"]["background"]
    for sel, decl in code.items():
        if "color" in decl and sel != ".hljs span::selection, .hljs::selection":
            r = ratio(decl["color"], cbg)
            rows.append(OrderedDict(set="web", theme="dark", id="hljs:" + sel.split(",")[0].strip(), fg=sel, bg=".hljs background",
                                    fgHex=decl["color"], bgHex=cbg, kind="text", ratio=r, min=4.5, passAA=r >= 4.5,
                                    desc="Kolorowanie składni w bloku kodu (motyw dark)", src="codeBlockStyles.ts"))
    for th in ("light", "dark", "black"):
        pal = mob["themes"][th]["colors"]
        for pid, f, b, kind, desc in MOBILE_PAIRS:
            r = ratio(pal[f], pal[b])
            rows.append(OrderedDict(set="mobile", theme=th, id=pid, fg=f, bg=b, fgHex=pal[f], bgHex=pal[b], kind=kind,
                                    ratio=r, min=THRESH[kind], passAA=r >= THRESH[kind], desc=desc, src="mobile colors.ts"))
    out = OrderedDict(description="Kontrast WCAG 2.x par tokenów oryginału; passAA=false oznacza parę poniżej progu AA.",
                      generator="docs/design/scripts/kontrast.py", thresholds=THRESH,
                      summary=OrderedDict(total=len(rows), failing=sum(not r["passAA"] for r in rows)), pairs=rows)
    if a.out:
        with open(a.out, "w", encoding="utf-8") as fh:
            json.dump(out, fh, ensure_ascii=False, indent=1)
            fh.write("\n")
    if a.md:
        print("| Zestaw | Motyw | Para (tekst / tło) | Hex | Kontrast | Próg | Użycie |")
        print("|---|---|---|---|---|---|---|")
        for r in rows:
            if not r["passAA"]:
                print(f"| {r['set']} | {r['theme']} | `{r['fg']}` / `{r['bg']}` | {r['fgHex']} / {r['bgHex']} | "
                      f"{r['ratio']:.2f} | {r['min']} | {r['desc']} |")
    print(f"pary: {len(rows)}, poniżej AA: {out['summary']['failing']}")


if __name__ == "__main__":
    main()
