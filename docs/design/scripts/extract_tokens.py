#!/usr/bin/env python3
"""Generuje tokeny projektowe Rocket.Chat ze źródeł (bez ręcznego przepisywania).

Wejście:
  --server  katalog repo RocketChat/Rocket.Chat (np. tag 9.1.2)
  --mobile  katalog repo RocketChat/Rocket.Chat.ReactNative
  --out     katalog wyjściowy (docs/design)
  --bundle  opcjonalnie: katalog z pobranymi plikami JS klienta web z żywego
            serwera (/bundle/*.js); wtedy wartości są porównywane z tym, co
            serwer faktycznie wysyła przeglądarce.

Wyjście:
  tokens.json                 tokeny web (fuselage) + paleta sidebara + polityka motywów
  tokens-mobile.json          kolory klienta mobilnego (light/dark/black)
  mapping-web-mobile.json     mapowanie nazw web -> mobile z różnicami wartości

Uruchomienie: python3 -I extract_tokens.py --server ... --mobile ... --out ...
Skrypt używa tylko biblioteki standardowej. Wynik jest deterministyczny
(brak znaczników czasu), więc diff w git pokazuje tylko realne zmiany źródeł.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections import OrderedDict

THEMES = ["light", "dark", "high-contrast"]
COLOR_CATEGORIES = ["surface", "stroke", "font", "status", "statusBullet", "badge", "shadow", "button"]


# ---------------------------------------------------------------- utils

def die(msg: str) -> None:
    print(f"BŁĄD: {msg}", file=sys.stderr)
    sys.exit(1)


def read_json(path: str):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh, object_pairs_hook=OrderedDict)


def read_text(path: str) -> str:
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def git_rev(path: str) -> str | None:
    try:
        out = subprocess.run(["git", "-C", path, "describe", "--tags", "--always"],
                             capture_output=True, text=True, timeout=10)
        rev = subprocess.run(["git", "-C", path, "rev-parse", "HEAD"],
                             capture_output=True, text=True, timeout=10)
        if rev.returncode == 0:
            return f"{out.stdout.strip()} ({rev.stdout.strip()})"
    except Exception:  # noqa: BLE001
        pass
    return None


def kebab(name: str) -> str:
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1-\2", name)
    s = re.sub(r"([A-Za-z])([0-9])", r"\1-\2", s)
    return s.lower()


RGBA_RE = re.compile(r"^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+%?)\s*)?\)$")


def to_hex(value: str) -> str:
    """Normalizacja jak transform `color/hex` w style-dictionary 5:
    #rrggbb małymi literami, kolor z kanałem alfa -> #rrggbbaa."""
    v = value.strip()
    if v.startswith("#"):
        h = v[1:].lower()
        if len(h) == 3:
            h = "".join(c * 2 for c in h)
        if h.endswith("ff") and len(h) == 8:
            h = h[:6]
        return "#" + h
    m = RGBA_RE.match(v)
    if not m:
        die(f"nieznany format koloru: {value!r}")
    r, g, b, a = m.groups()
    out = "#%02x%02x%02x" % (int(r), int(g), int(b))
    if a is not None:
        alpha = float(a[:-1]) / 100 if a.endswith("%") else float(a)
        if alpha < 1:
            # Math.round z JS (połówki w górę), nie bankierskie round() Pythona
            out += "%02x" % int(alpha * 255 + 0.5)
    return out


def hex_to_argb(hexv: str) -> str:
    h = hexv[1:]
    if len(h) == 6:
        return "0xFF" + h.upper()
    return "0x" + (h[6:8] + h[:6]).upper()


# --------------------------------------------- style-dictionary (podzbiór)

def flatten_tokens(node, path=()):
    """Zwraca listę (ścieżka, token) dla liści z kluczem `value`."""
    out = []
    if isinstance(node, dict) and "value" in node:
        out.append((path, node))
        return out
    if isinstance(node, dict):
        for k, v in node.items():
            out.extend(flatten_tokens(v, path + (k,)))
    return out


REF_RE = re.compile(r"^\{([^}]+)\}$")


def resolve(value, index, depth=0):
    if depth > 10:
        die("cykl referencji")
    if isinstance(value, str):
        m = REF_RE.match(value)
        if m:
            ref = tuple(m.group(1).split("."))
            if ref not in index:
                die(f"brak referencji {m.group(1)}")
            return resolve(index[ref]["value"], index, depth + 1)
    return value


def load_fuselage_tokens(tokens_dir: str):
    src = os.path.join(tokens_dir, "src")
    files = []
    for root, _dirs, names in os.walk(src):
        for n in sorted(names):
            if n.endswith(".json"):
                files.append(os.path.join(root, n))
    tree = OrderedDict()
    leaf_count_by_file = OrderedDict()
    index = {}
    for f in sorted(files):
        data = read_json(f)
        leaves = flatten_tokens(data)
        leaf_count_by_file[os.path.relpath(f, tokens_dir)] = len(leaves)
        for p, tok in leaves:
            index[p] = tok
        for k, v in data.items():
            tree[k] = v
    return tree, index, leaf_count_by_file


def resolved_tree(node, index):
    if isinstance(node, dict) and "value" in node:
        return resolve(node["value"], index)
    return OrderedDict((k, resolved_tree(v, index)) for k, v in node.items())


# ------------------------------------------ paleta (getThemePalette, TS)

PALETTE_ITEM_RE = re.compile(
    r"name:\s*'([^']+)'\s*,\s*color:\s*(\w+)(?:\.(\w+)|\['([^']+)'\])", re.S)


def parse_get_theme_palette(path: str):
    """Czyta helpers/getPalette.ts i zwraca listę (nazwa CSS, kategoria, klucz)."""
    text = read_text(path)
    items = []
    for name, cat, key_dot, key_br in PALETTE_ITEM_RE.findall(text):
        items.append((name, cat, key_dot or key_br))
    return items


# ------------------------------------------------- SCSS sidebar variables

SIDEBAR_VAR_RE = re.compile(r"\$([\w-]+):\s*theme\('([\w-]+)',\s*colors\.([\w-]+)\(([\w-]+)\)\);")
COLOR_FN_PREFIX = {
    "surface": "surface-",
    "font": "font-",
    "stroke": "stroke-",
    "status-background": "status-background-",
    "status-font": "status-font-",
}


def parse_sidebar_vars(paths):
    out = OrderedDict()
    for p in paths:
        for _scss, var, fn, arg in SIDEBAR_VAR_RE.findall(read_text(p)):
            prefix = COLOR_FN_PREFIX.get(fn)
            if prefix is None:
                die(f"nieznana funkcja colors.{fn} w {p}")
            out[var] = {
                "cssVariable": f"--rcx-{var}",
                "fallbackPaletteToken": prefix + arg,
                "source": os.path.basename(p),
            }
    return out


# ---------------------------------------------------------- code block

def parse_code_block(path: str):
    text = read_text(path)
    m = re.search(r"`(.*)`", text, re.S)
    css = m.group(1) if m else ""
    rules = OrderedDict()
    for sel, body in re.findall(r"([^{}]+)\{([^{}]*)\}", css):
        decls = OrderedDict()
        for prop, val in re.findall(r"([\w-]+)\s*:\s*([^;]+);", body):
            decls[prop.strip()] = val.strip()
        rules[" ".join(sel.split())] = decls
    return rules


# --------------------------------------------------------------- mobile

TS_BLOCK_RE = re.compile(r"const (\w+) = \{(.*?)\n\};", re.S)
TS_PAIR_RE = re.compile(r"^\s*(\w+):\s*'([^']+)'\s*,?\s*$", re.M)
TS_SPREAD_RE = re.compile(r"^\s*\.\.\.(\w+),?\s*$", re.M)
TS_CONST_RE = re.compile(r"^const (\w+) = '([^']+)';", re.M)


def parse_mobile_colors(path: str):
    text = read_text(path)
    consts = dict(TS_CONST_RE.findall(text))
    blocks = OrderedDict()
    raw_counts = OrderedDict()
    for name, body in TS_BLOCK_RE.findall(text):
        values = OrderedDict()
        for spread in TS_SPREAD_RE.findall(body):
            values.update(blocks[spread])
        pairs = TS_PAIR_RE.findall(body)
        raw_counts[name] = len(pairs)
        for k, v in pairs:
            values[k] = v
        blocks[name] = values
    # eksport `colors` dokleja stałe i wartości liczbowe
    exp = re.search(r"export const colors = \{(.*?)\n\};", text, re.S)
    extras = OrderedDict()
    if exp:
        for theme, body in re.findall(r"(\w+): \{(.*?)\n\t\}", exp.group(1), re.S):
            e = OrderedDict()
            for line in body.splitlines():
                line = line.strip().rstrip(",")
                if not line or line.startswith("..."):
                    continue
                if ":" in line:
                    k, v = [x.strip() for x in line.split(":", 1)]
                    e[k] = float(v) if re.match(r"^[\d.]+$", v) else None
                elif line in consts:
                    e[line] = consts[line]
            extras[theme] = e
    return consts, blocks, raw_counts, extras


MOBILE_RULES = [
    (re.compile(r"^surfaceHeader$"), None),
    (re.compile(r"^surface(\w+)$"), lambda m: "surface-" + kebab(m.group(1))),
    (re.compile(r"^stroke(\w+)$"), lambda m: "stroke-" + kebab(m.group(1))),
    (re.compile(r"^statusBackgroundService$"), lambda m: "status-background-service-1"),
    (re.compile(r"^statusBackgroundService2$"), lambda m: "status-background-service-2"),
    (re.compile(r"^statusBackground(\w+)$"), lambda m: "status-background-" + kebab(m.group(1))),
    (re.compile(r"^statusFontService$"), lambda m: "status-font-on-service-1"),
    (re.compile(r"^statusFontService2$"), lambda m: "status-font-on-service-2"),
    (re.compile(r"^statusFont(\w+)$"), lambda m: "status-font-on-" + kebab(m.group(1))),
    (re.compile(r"^font(\w+)$"), lambda m: "font-" + kebab(m.group(1))),
    (re.compile(r"^badgeBackgroundLevel(\d)$"), lambda m: "badge-background-level-" + m.group(1)),
    (re.compile(r"^userPresence(\w+)$"), lambda m: "status-bullet-" + kebab(m.group(1))),
    (re.compile(r"^buttonBackground(\w+?)(Default|Hover|Press|Focus|Keyfocus|Disabled)$"),
     lambda m: f"button-background-{kebab(m.group(1))}-{m.group(2).lower()}"),
    (re.compile(r"^buttonFont(\w+)$"), lambda m: "button-font-on-" + kebab(m.group(1))),
    (re.compile(r"^button(\w+)Disabled$"), lambda m: f"button-font-on-{kebab(m.group(1))}-disabled"),
]


def map_mobile_key(key: str):
    for rx, fn in MOBILE_RULES:
        m = rx.match(key)
        if m:
            return fn(m) if fn else None
    return None


# --------------------------------------------- weryfikacja z bundlem web

JS_OBJ_RE = re.compile(r"\{((?:\"?[\w-]+\"?:`[^`]*`,?)+)\}")
JS_PAIR_RE = re.compile(r"\"?([\w-]+)\"?:`([^`]*)`")


def bundle_objects(bundle_dir: str):
    objs = []
    for n in sorted(os.listdir(bundle_dir)):
        if not n.endswith(".js"):
            continue
        text = read_text(os.path.join(bundle_dir, n))
        for m in JS_OBJ_RE.finditer(text):
            objs.append(OrderedDict(JS_PAIR_RE.findall(m.group(1))))
    return objs


def verify_against_bundle(bundle_dir, raw_by_theme, primitives, typography, spacing, border):
    objs = bundle_objects(bundle_dir)
    report = OrderedDict(checked=0, matched=0, mismatches=[], notFound=[])

    def check(label, expected):
        report["checked"] += 1
        exp = OrderedDict((k, v.lower()) for k, v in expected.items())
        cands = [o for o in objs if set(o.keys()) == set(exp.keys())]
        if any(all(o[k].lower() == exp[k] for k in exp) for o in cands):
            report["matched"] += 1
        elif cands:
            best = min(cands, key=lambda o: sum(o[k].lower() != exp[k] for k in exp))
            diff = {k: [exp[k], best[k]] for k in exp if best[k].lower() != exp[k]}
            report["mismatches"].append({"object": label, "diff_expected_vs_bundle": diff})
        else:
            report["notFound"].append(label)

    # prymitywy: minifikator rozbija obiekt na stałe (ts=`#ffffff`,…) i {white:ts,…}
    report["checked"] += 1
    found_prims = False
    keys_pat = r"\{" + ",".join(re.escape(k) + r":([\w$]+)" for k in primitives) + r"\}"
    for n in sorted(os.listdir(bundle_dir)):
        if not n.endswith(".js"):
            continue
        text = read_text(os.path.join(bundle_dir, n))
        mm = re.search(keys_pat, text)
        if not mm:
            continue
        found_prims = True
        diff = {}
        for k, ident in zip(primitives.keys(), mm.groups()):
            av = re.search(r"(?<![\w$.])" + re.escape(ident) + r"=`(#[0-9a-fA-F]+)`", text)
            got = av.group(1).lower() if av else None
            if got != primitives[k]:
                diff[k] = [primitives[k], got]
        if diff:
            report["mismatches"].append({"object": "colors", "diff_expected_vs_bundle": diff})
        else:
            report["matched"] += 1
        break
    if not found_prims:
        report["notFound"].append("colors")
    for cat in COLOR_CATEGORIES:
        for theme in THEMES:
            check(f"{cat}.{theme}", raw_by_theme[theme][cat])
    # liczby: szukamy dosłownych fragmentów
    texts = "".join(read_text(os.path.join(bundle_dir, n)) for n in os.listdir(bundle_dir) if n.endswith(".js"))
    for name, s in typography["fontScale"].items():
        frag = f"{name}:{{fontSize:{s['fontSize']},fontWeight:{s['fontWeight']},letterSpacing:{s['letterSpacing']},lineHeight:{s['lineHeight']}}}"
        report["checked"] += 1
        if frag in texts:
            report["matched"] += 1
        else:
            report["notFound"].append(f"typography.fontScale.{name}")
    frag = ",".join(f"{k}:{v}" for k, v in spacing.items())
    report["checked"] += 1
    if frag in texts:
        report["matched"] += 1
    else:
        report["notFound"].append("spacing")
    frag = ",".join((f'"{k}"' if "-" in k else k) + f":{v}" for k, v in border["radius"].items())
    report["checked"] += 1
    if frag in texts:
        report["matched"] += 1
    else:
        report["notFound"].append("border.radius")
    return report


# ------------------------------------------------------------------ main

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--server", required=True)
    ap.add_argument("--mobile", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--bundle")
    ap.add_argument("--bundle-origin", default="żywy serwer testowy (ROOT_URL z docker/rocketchat/.env)")
    args = ap.parse_args()

    S = args.server
    tokens_dir = os.path.join(S, "packages/fuselage-tokens")
    fus = os.path.join(S, "packages/fuselage/src")
    pkg_tokens = read_json(os.path.join(tokens_dir, "package.json"))
    pkg_fus = read_json(os.path.join(S, "packages/fuselage/package.json"))
    pkg_icons = read_json(os.path.join(S, "packages/icons/package.json"))
    pkg_meteor = read_json(os.path.join(S, "apps/meteor/package.json"))

    tree, index, leaf_counts = load_fuselage_tokens(tokens_dir)
    res = resolved_tree(tree, index)

    primitives = OrderedDict((k, to_hex(v)) for k, v in res["colors"].items())

    raw_by_theme = OrderedDict()
    for theme in THEMES:
        raw_by_theme[theme] = OrderedDict(
            (cat, OrderedDict((k, to_hex(v)) for k, v in res[cat][theme].items())) for cat in COLOR_CATEGORIES)

    # paleta CSS (--rcx-color-*) dokładnie wg getThemePalette
    pal_items = parse_get_theme_palette(os.path.join(fus, "components/PaletteStyleTag/helpers/getPalette.ts"))
    palette_quirks = []
    palette_by_theme = OrderedDict()
    for theme in THEMES:
        flat = OrderedDict()
        for name, cat, key in pal_items:
            clean = name.strip()
            if clean != name and theme == "light":
                palette_quirks.append(
                    f"getPalette.ts: nazwa '{name}' ma spację na końcu, więc w CSS powstaje "
                    f"'--rcx-color-{name}: …' (zmienna nieużywalna); fallback SCSS ma poprawną wartość. "
                    f"Tu zapisano pod nazwą '{clean}'.")
            flat[clean] = raw_by_theme[theme][cat][key]
        palette_by_theme[theme] = flat
    # kolejna osobliwość: secondary-danger-disabled bierze wartość z danger
    for name, cat, key in pal_items:
        if name == "button-background-secondary-danger-disabled" and key != "backgroundSecondaryDangerDisabled":
            palette_quirks.append(
                "getPalette.ts: 'button-background-secondary-danger-disabled' bierze button."
                f"{key}, a nie backgroundSecondaryDangerDisabled (wartość z sekcji danger, np. light "
                f"{raw_by_theme['light']['button'][key]} zamiast "
                f"{raw_by_theme['light']['button']['backgroundSecondaryDangerDisabled']}).")
    used_keys = {(c, k) for _n, c, k in pal_items}
    unused = sorted(f"{c}.{k}" for c in COLOR_CATEGORIES for k in raw_by_theme["light"][c] if (c, k) not in used_keys)

    # osobliwości źródeł: duplikaty prymitywów
    dup = OrderedDict()
    for k, v in primitives.items():
        dup.setdefault(v, []).append(k)
    dup_prims = {v: ks for v, ks in dup.items() if len(ks) > 1}

    # typografia
    typ = res["typography"]
    font_scale = OrderedDict()
    for name, s in typ["fontScale"].items():
        font_scale[name] = OrderedDict(
            fontSize=s["fontSize"], fontWeight=s["fontWeight"], lineHeight=s["lineHeight"],
            letterSpacing=s["letterSpacing"], lineHeightRatio=round(s["lineHeight"] / s["fontSize"], 4),
            fontSizeRem=s["fontSize"] / 16, lineHeightRem=s["lineHeight"] / 16)
    typography = OrderedDict(
        unit="px (logiczne; w CSS fuselage przelicza na rem przy 1rem = 16px, więc skaluje się z preferencją fontSize)",
        fontFamily=OrderedDict(typ["fontFamily"]),
        bundledFont=OrderedDict(
            family="Inter", file="packages/fuselage/src/fonts/InterVariable.woff2",
            weights="100-900 (variable)", license="SIL Open Font License 1.1",
            licenseFile="packages/fuselage/src/fonts/LICENSE-Inter.txt"),
        fontScale=font_scale)

    spacing = OrderedDict(res["spacing"])
    border = OrderedDict(radius=OrderedDict(res["border"]["radius"]), width=OrderedDict(res["border"]["width"]))
    breakpoints = OrderedDict(res["breakpoints"])
    z_index = OrderedDict(res["zIndex"])

    # cienie: kompozycja z mixins/elevation.scss + focus z mixins/shadows.scss
    elev_scss = read_text(os.path.join(fus, "styles/mixins/elevation.scss"))
    shadows_scss = read_text(os.path.join(fus, "styles/mixins/shadows.scss"))
    shadow_defs = OrderedDict()
    for lvl, body in re.findall(r"\$level == (\d)\s*\{(.*?)\}", elev_scss, re.S):
        layers = []
        for x, y, blur, spread, tok in re.findall(r"(\d+)(?:px)? (\d+)(?:px)? (\d+)(?:px)? (\d+)(?:px)? colors\.shadow\(([\w-]+)\)", body):
            layers.append(OrderedDict(x=int(x), y=int(y), blur=int(blur), spread=int(spread), colorToken=f"shadow-{tok}"))
        shadow_defs[f"elevation-{lvl}"] = OrderedDict(
            layers=layers, border=OrderedDict(width=1, colorToken="shadow-elevation-border"),
            source="packages/fuselage/src/styles/mixins/elevation.scss")
    if "use-focus-shadow" in shadows_scss:
        shadow_defs["focus-ring"] = OrderedDict(
            layers=[OrderedDict(x=0, y=0, blur=0, spread=border["width"]["medium"], colorToken="parametr (np. shadow-highlight lub shadow-danger)")],
            source="packages/fuselage/src/styles/mixins/shadows.scss")

    # sidebar
    sidebar_vars = parse_sidebar_vars([
        os.path.join(fus, "components/Sidebar/variables.scss"),
        os.path.join(fus, "components/Sidebar/Sidebar.styles.scss"),
        os.path.join(fus, "components/Sidebar/SidebarItem/SidebarItem.styles.scss"),
    ])
    layout_tags = read_text(os.path.join(S, "apps/meteor/client/views/root/MainLayout/MainLayoutStyleTags.tsx"))
    m = re.search(r"<PaletteStyleTag theme='(\w+)' selector='([^']+)' tagId='sidebar-palette'", layout_tags)
    if not m:
        die("nie znaleziono sidebar-palette w MainLayoutStyleTags.tsx")
    sidebar_theme, sidebar_selector = m.group(1), m.group(2)
    sidebar_resolved = OrderedDict()
    for app_theme in THEMES:
        pal = palette_by_theme[sidebar_theme]
        sidebar_resolved[app_theme] = OrderedDict(
            (var, pal[d["fallbackPaletteToken"]]) for var, d in sidebar_vars.items())
    view_modes = re.findall(r"key: '(\w+)'", re.search(
        r"Accounts_Default_User_Preferences_sidebarViewMode', '(\w+)', \{.*?values: \[(.*?)\]",
        read_text(os.path.join(S, "apps/meteor/server/settings/accounts.ts")), re.S).group(2))
    view_default = re.search(r"Accounts_Default_User_Preferences_sidebarViewMode', '(\w+)'",
                             read_text(os.path.join(S, "apps/meteor/server/settings/accounts.ts"))).group(1)

    sidebar = OrderedDict(
        paletteTheme=sidebar_theme,
        appliesToSelectors=[s.strip() for s in sidebar_selector.split(",")],
        rule=(f"Pasek boczny, rail, sidepanel i navbar zawsze dostają paletę '{sidebar_theme}', "
              "niezależnie od motywu treści (light/dark/high-contrast). Treść (.rcx-content--main) dostaje motyw użytkownika."),
        source="apps/meteor/client/views/root/MainLayout/MainLayoutStyleTags.tsx",
        palette=palette_by_theme[sidebar_theme],
        componentVariables=sidebar_vars,
        componentVariablesResolved=sidebar_resolved,
        surfaceSidebarPerTheme=OrderedDict((t, palette_by_theme[t]["surface-sidebar"]) for t in THEMES),
        viewModes=OrderedDict(values=view_modes, default=view_default,
                              preference="sidebarViewMode",
                              source="apps/meteor/server/settings/accounts.ts"),
        note=("componentVariables to zmienne CSS --rcx-sidebar-* z fallbackiem na token palety; "
              "nadpisanie ich w theme-custom-css jest jedynym 'wariantem' sidebara w 9.1.2."))

    # code block (dark)
    code_block = OrderedDict(
        appliesWhen="motyw dark (MainLayoutStyleTags.tsx: theme === 'dark')",
        source="apps/meteor/client/views/root/lib/codeBlockStyles.ts",
        rules=parse_code_block(os.path.join(S, "apps/meteor/client/views/root/lib/codeBlockStyles.ts")))

    # preferencje motywu i fontu (wyciągane ze źródeł)
    themes_ts = read_text(os.path.join(S, "packages/core-typings/src/themes.ts"))
    theme_values = re.findall(r"'([\w-]+)'", themes_ts)
    font_sizes_ts = read_text(os.path.join(S, "packages/ui-account/src/accessibility/views/fontSizes.ts"))
    fs_opts = []
    for expr, label in re.findall(r"\[(`[^`]+`|'[^']+'),\s*t\('(\w+)'\)\]", font_sizes_ts):
        if expr.startswith("`"):
            mm = re.match(r"`\$\{\((\d+) / (\d+)\) \* 100\}%`", expr)
            val = f"{int(mm.group(1)) / int(mm.group(2)) * 100:g}%"
        else:
            val = expr.strip("'")
        fs_opts.append(OrderedDict(value=val, i18n=label, rootPx=float(val[:-1]) / 100 * 16))
    rest_fs = re.search(r"export type FontSize = ([^;]+);", read_text(os.path.join(
        S, "packages/rest-typings/src/v1/users/UsersSetPreferenceParamsPOST.ts"))).group(1)
    acc_settings = read_text(os.path.join(S, "apps/meteor/server/settings/accounts.ts"))
    m = re.search(r"Accounts_Default_User_Preferences_themeAppearence', '(\w+)', \{.*?values: \[(.*?)\]", acc_settings, re.S)
    admin_default, admin_values = m.group(1), re.findall(r"key: '([\w-]+)'", m.group(2))

    theming = OrderedDict(
        preference=OrderedDict(
            name="themeAppearence",
            note="Pisownia oryginału: 'Appearence' (bez 'a'). Trzeba jej użyć dokładnie tak w API.",
            values=list(OrderedDict.fromkeys(theme_values + ["auto"])),
            default="auto",
            sources=["packages/core-typings/src/themes.ts", "packages/ui-client/src/hooks/useThemeMode.ts"]),
        resolution=[
            "preferencja = podgląd z ekranu Dostępność ?? users.preferences.themeAppearence ?? 'auto'",
            "jeśli systemowy tryb ciemny (prefers-color-scheme) przy 'auto' albo wybrano 'dark' -> 'dark'",
            "w przeciwnym razie 'high-contrast', jeśli wybrano; inaczej 'light'",
            "uwaga: przy 'high-contrast' system nie przełącza na dark (useDarkMode(false))"],
        read="GET /api/v1/me -> settings.preferences.themeAppearence (z domyślnymi wartościami serwera); "
             "GET /api/v1/users.getPreferences zwraca tylko wartości zapisane przez użytkownika (pomiar: {} dla alice)",
        write="POST /api/v1/users.setPreferences {\"data\": {\"themeAppearence\": \"dark\"}} "
              "(serwer nie waliduje enumu; null jest odrzucany: error-invalid-param)",
        adminDefaultSetting=OrderedDict(
            id="Accounts_Default_User_Preferences_themeAppearence", default=admin_default,
            values=admin_values, public=True,
            note="Ustawienie admina nie oferuje 'high-contrast'; użytkownik może je wybrać w Dostępności."),
        fontSize=OrderedDict(
            preference="fontSize",
            uiOptions=fs_opts,
            restTypingsFontSize=rest_fs.strip(),
            mechanism="html { font-size: <wartość>; } (packages/ui-client/src/hooks/useCreateFontStyleElement.ts); "
                      "wszystkie rozmiary fuselage są w rem, więc skaluje się cały interfejs, nie tylko tekst",
            note="Typ REST (14px/18px…) różni się od wartości wysyłanych przez UI (87.5%/112.5%…); serwer zapisuje dowolny string. "
                 "Klient Flutter powinien czytać oba formaty i mapować na TextScaler (procent/100 lub px/16).",
            missingMeans="brak preferencji = 100%"),
        otherAccessibilityPrefs=["mentionsWithSymbol", "clockMode (0 auto,1 12h,2 24h)", "hideUsernames", "hideRoles"],
        mobileClient=OrderedDict(
            storage="lokalnie (UserPreferences, klucz THEME_PREFERENCES_KEY), nie synchronizuje z serwerem",
            modes=["automatic", "light", "dark"], darkLevel=["black", "dark"], defaultDarkLevel="black",
            sources=["app/definitions/ITheme.ts", "app/lib/methods/helpers/theme.ts"]),
        serverCustomization=OrderedDict(
            customCss=OrderedDict(
                setting="theme-custom-css", group="Layout > Custom CSS", public=True, enterprise=False,
                servedAt="/theme.css (Content-Type text/css, ETag sha1)",
                source="apps/meteor/server/settings/layout.ts, apps/meteor/server/settings/theme/server.ts",
                note="Jedyny mechanizm własnej palety po stronie serwera w 9.x: admin nadpisuje zmienne --rcx-color-* / --rcx-sidebar-*. "
                     "Dawne ustawienia theme-color-* i theme-font-* są usuwane (removeLegacyThemeSettings)."),
            paid=("Nie. theme-custom-css jest w rdzeniu (enterprise:false w settings.public na żywym serwerze). "
                  "Motywy light/dark/high-contrast nie są bramkowane licencją w AccessibilityView 9.1.2. "
                  "Moduł licencji 'accessibility-certification' dotyczy certyfikacji WCAG/BITV (upsell), nie samych motywów."),
            flutterHint="Klient Flutter może opcjonalnie pobrać /theme.css i sparsować deklaracje --rcx-color-*, aby odwzorować paletę admina.")
    )

    # licencje i znaki towarowe
    legal = OrderedDict(
        packages=OrderedDict(
            (p["name"], OrderedDict(version=p["version"], license=p["license"]))
            for p in (pkg_tokens, pkg_fus, pkg_icons, read_json(os.path.join(S, "packages/layout/package.json")),
                      read_json(os.path.join(S, "packages/logo/package.json")))),
        repoLicense="Rocket.Chat: MIT poza katalogami ee/ i apps/meteor/ee/ (licencja EE). Mobile i desktop: MIT.",
        inter="SIL OFL 1.1: wolno osadzać i rozpowszechniać z aplikacją; nie sprzedawać samego fontu; dołączyć plik licencji.",
        icons=("@rocket.chat/icons (MIT): SVG i font ikon wolno użyć z zachowaniem informacji o prawach autorskich. "
               "Wyjątek praktyczny: ikona 'rocket' (src/rocket.svg) to element marki, nie używać jako logo aplikacji."),
        trademarks=OrderedDict(
            doNotCopy=["nazwa 'Rocket.Chat' jako nazwa aplikacji lub w ikonie/tytule okna",
                       "logo i znak słowny (packages/logo: RocketChatLogo, TaggedRocketChatLogo) oraz symbol rakiety",
                       "ikony aplikacji i ekrany powitalne oryginalnych klientów",
                       "sugerowanie oficjalnego statusu lub poparcia Rocket.Chat"],
            allowed=["nominatywne odniesienie: 'klient dla serwerów Rocket.Chat' w opisie",
                     "kolory, odstępy i typografia z tokenów MIT (to nie znak towarowy)"],
            basis=["Press Kit RocketChat: 'The word Rocket.Chat is a registered trademark'; grafika logo na CC BY-NC-SA 4.0, "
                   "które wprost nie licencjonuje praw do znaków towarowych",
                   "MIT pakietu @rocket.chat/logo obejmuje kod komponentu, nie prawo do znaku",
                   "docs.rocket.chat/docs/brand-and-visual-guidelines: pytania o zgodę do brand team"]),
    )

    key_counts = OrderedDict(
        sourceLeafTokensByFile=leaf_counts,
        sourceLeafTokensTotal=sum(leaf_counts.values()),
        output=OrderedDict(
            primitives=len(primitives),
            rawPerTheme={t: {c: len(raw_by_theme[t][c]) for c in COLOR_CATEGORIES} for t in THEMES},
            palettePerTheme={t: len(palette_by_theme[t]) for t in THEMES},
            getThemePaletteItems=len(pal_items),
            typographyScale=len(font_scale), typographyFamilies=len(typography["fontFamily"]),
            spacing=len(spacing), radius=len(border["radius"]), borderWidth=len(border["width"]),
            breakpointsLeaves=sum(len(v) for v in breakpoints.values()), zIndex=len(z_index)))
    out_total = (key_counts["output"]["primitives"]
                 + sum(len(raw_by_theme[t][c]) for t in THEMES for c in COLOR_CATEGORIES)
                 + sum(len(v) for v in res["typography"]["fontScale"].values())
                 + len(typography["fontFamily"]) + len(spacing) + len(border["radius"]) + len(border["width"])
                 + key_counts["output"]["breakpointsLeaves"] + len(z_index))
    key_counts["outputLeafTokensTotal"] = out_total
    if out_total != key_counts["sourceLeafTokensTotal"]:
        die(f"liczba tokenów różni się: źródło {key_counts['sourceLeafTokensTotal']} vs wynik {out_total}")
    key_counts["paletteVsSource"] = (
        f"{len(pal_items)} nazw w getThemePalette; {len(unused)} kluczy surowych nie trafia do palety CSS: {unused}")

    verification = None
    if args.bundle:
        verification = verify_against_bundle(args.bundle, raw_by_theme, primitives, res["typography"], spacing, border)
        verification["origin"] = args.bundle_origin

    tokens = OrderedDict()
    tokens["$meta"] = OrderedDict(
        description="Tokeny projektowe oryginalnego klienta web Rocket.Chat (fuselage) do odwzorowania we Flutterze.",
        generator="docs/design/scripts/extract_tokens.py",
        sources=OrderedDict(
            server=git_rev(S) or pkg_meteor["version"],
            rocketChatVersion=pkg_meteor["version"],
            fuselageTokens=pkg_tokens["version"], fuselage=pkg_fus["version"], icons=pkg_icons["version"],
            files=["packages/fuselage-tokens/src/**/*.json",
                   "packages/fuselage/src/components/PaletteStyleTag/helpers/getPalette.ts",
                   "packages/fuselage/src/styles/mixins/{elevation,shadows}.scss",
                   "packages/fuselage/src/components/Sidebar/**/*.scss",
                   "apps/meteor/client/views/root/MainLayout/MainLayoutStyleTags.tsx"]),
        colorFormat="#rrggbb lub #rrggbbaa (małe litery, jak style-dictionary color/hex w dist); 'argb' = literał dla Color(0xAARRGGBB) we Fluttera",
        themes=THEMES,
        keyCounts=key_counts,
        verificationAgainstLiveBundle=verification,
        quirks=palette_quirks + [
            f"base.json: zdublowane wartości prymitywów {dup_prims}",
            "high-contrast vs light: kategorie identyczne "
            + str([c for c in COLOR_CATEGORIES if raw_by_theme['light'][c] == raw_by_theme['high-contrast'][c]])
            + ", liczba różnych kluczy w pozostałych "
            + str({c: sum(raw_by_theme['light'][c][k] != raw_by_theme['high-contrast'][c][k] for k in raw_by_theme['light'][c])
                   for c in COLOR_CATEGORIES if raw_by_theme['light'][c] != raw_by_theme['high-contrast'][c]}),
            "shadow.dark: klucze o tej samej wartości co w light "
            + str([k for k in raw_by_theme['dark']['shadow'] if raw_by_theme['dark']['shadow'][k] == raw_by_theme['light']['shadow'][k]])])
    tokens["primitives"] = OrderedDict(colors=primitives)
    tokens["themes"] = OrderedDict()
    for t in THEMES:
        tokens["themes"][t] = OrderedDict(
            palette=palette_by_theme[t],
            paletteArgb=OrderedDict((k, hex_to_argb(v)) for k, v in palette_by_theme[t].items()),
            raw=raw_by_theme[t])
    tokens["sidebar"] = sidebar
    tokens["typography"] = typography
    tokens["spacing"] = OrderedDict(unit="px", scale=spacing,
                                    note="fuselage dopuszcza też dowolne 'xN' = N px (styleTokens.ts spacing())")
    tokens["border"] = OrderedDict(unit="px", **border)
    tokens["shadows"] = shadow_defs
    tokens["breakpoints"] = OrderedDict(unit="px (minViewportWidth; w CSS min-width w em)", values=breakpoints,
                                        source="packages/fuselage-tokens/src/breakpoints.json, styles/mixins/breakpoints.scss")
    tokens["zIndex"] = z_index
    tokens["codeBlockDark"] = code_block
    tokens["theming"] = theming
    tokens["legal"] = legal

    # ---------------- mobile
    M = args.mobile
    colors_ts = os.path.join(M, "app/lib/constants/colors.ts")
    consts, blocks, raw_counts, extras = parse_mobile_colors(colors_ts)
    pkg_mobile = read_json(os.path.join(M, "package.json"))
    mobile_themes = OrderedDict()
    for t in ("light", "dark", "black"):
        vals = OrderedDict((k, v) for k, v in blocks[t].items())
        mobile_themes[t] = OrderedDict(
            colors=OrderedDict((k, to_hex(v)) for k, v in vals.items()),
            extras=extras.get(t, {}))
    # liczenie kluczy: light/dark wprost, black = spread dark + nadpisania
    mobile_counts = OrderedDict(
        sourcePairsPerBlock=raw_counts,
        outputPerTheme={t: len(mobile_themes[t]["colors"]) for t in mobile_themes})
    if mobile_counts["outputPerTheme"]["light"] != raw_counts["light"] or \
       mobile_counts["outputPerTheme"]["dark"] != raw_counts["dark"]:
        die("liczba kluczy mobile się nie zgadza")
    black_overrides = [k for k in blocks["black"] if blocks["black"][k] != blocks["dark"].get(k)]
    mobile = OrderedDict()
    mobile["$meta"] = OrderedDict(
        description="Kolory klienta Rocket.Chat.ReactNative (app/lib/constants/colors.ts).",
        generator="docs/design/scripts/extract_tokens.py",
        source=OrderedDict(repo=git_rev(M), version=pkg_mobile["version"], file="app/lib/constants/colors.ts",
                           license="MIT"),
        themes=list(mobile_themes.keys()),
        blackTheme=f"black = {{...dark}} z nadpisaniem {len(black_overrides)} kluczy: {black_overrides}",
        keyCounts=mobile_counts,
        colorFormat="#rrggbb / #rrggbbaa")
    mobile["themes"] = mobile_themes

    # ---------------- mapping
    entries = []
    mapped_web = set()
    pairs = (("light", "light"), ("dark", "dark"), ("black", "dark"))
    for key in blocks["light"].keys():
        web = map_mobile_key(key)
        e = OrderedDict(mobile=key, web=web)
        if web is None:
            e["status"] = "tylko-mobile"
        elif web not in palette_by_theme["light"]:
            e["status"] = "brak-w-web"
        else:
            mapped_web.add(web)
            diffs = OrderedDict()
            for mt, wt in pairs:
                mv = mobile_themes[mt]["colors"][key]
                wv = palette_by_theme[wt][web]
                if mv != wv:
                    diffs[f"{mt}~{wt}"] = OrderedDict(mobile=mv, web=wv)
            e["status"] = "zgodne" if not diffs else "różnice"
            if diffs:
                e["diffs"] = diffs
        entries.append(e)
    web_only = [k for k in palette_by_theme["light"] if k not in mapped_web]
    summary = OrderedDict(
        mobileKeys=len(entries),
        same=sum(1 for e in entries if e["status"] == "zgodne"),
        different=sum(1 for e in entries if e["status"] == "różnice"),
        mobileOnly=[e["mobile"] for e in entries if e["status"] in ("tylko-mobile", "brak-w-web")],
        webOnly=web_only,
        diffsLight=sum(1 for e in entries if "light~light" in e.get("diffs", {})),
        diffsDark=sum(1 for e in entries if "dark~dark" in e.get("diffs", {})),
        diffsBlackVsWebDark=sum(1 for e in entries if "black~dark" in e.get("diffs", {})))
    mapping = OrderedDict()
    mapping["$meta"] = OrderedDict(
        description="Mapowanie nazw kolorów mobile (camelCase) na zmienne palety web (--rcx-color-*), z różnicami wartości.",
        generator="docs/design/scripts/extract_tokens.py",
        comparedPairs="mobile light ~ web light, mobile dark ~ web dark, mobile black ~ web dark",
        rules=["surfaceX -> surface-x; strokeX -> stroke-x; fontX -> font-x",
               "statusBackgroundService -> status-background-service-1, Service2 -> service-2",
               "statusFontX -> status-font-on-x",
               "badgeBackgroundLevelN -> badge-background-level-N",
               "userPresenceX -> status-bullet-x",
               "buttonBackground<Variant><State> -> button-background-<variant>-<state>",
               "buttonFont<Variant> -> button-font-on-<variant>; button<Variant>Disabled -> button-font-on-<variant>-disabled",
               "surfaceHeader: tylko mobile (light = surface-neutral, dark = surface-neutral dark)"],
        summary=summary)
    mapping["entries"] = entries

    os.makedirs(args.out, exist_ok=True)
    for name, obj in (("tokens.json", tokens), ("tokens-mobile.json", mobile), ("mapping-web-mobile.json", mapping)):
        with open(os.path.join(args.out, name), "w", encoding="utf-8") as fh:
            json.dump(obj, fh, ensure_ascii=False, indent=2)
            fh.write("\n")

    print(json.dumps(OrderedDict(
        sourceLeafTokens=key_counts["sourceLeafTokensTotal"], outputLeafTokens=out_total,
        palettePerTheme=key_counts["output"]["palettePerTheme"], mobile=mobile_counts,
        mappingSummary=summary,
        verification=None if not verification else {k: verification[k] for k in ("checked", "matched", "mismatches", "notFound")},
        quirks=palette_quirks), ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
