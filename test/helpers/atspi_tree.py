#!/usr/bin/env python3
"""Drzewo dostępności aplikacji przez AT-SPI (A11Y-01, próby na żywo).

Uruchamiać tylko na szynie sesji z test/helpers/linux_live_session.sh (A11Y=1):

    env $(cat KATALOG/bus.env) DISPLAY=:N python3 test/helpers/atspi_tree.py tree
    ... atspi_tree.py focus                 # element z fokusem: rola, nazwa, stany
    ... atspi_tree.py events --seconds 10   # zdarzenia: ogłoszenia, fokus, zmiany nazw
    ... atspi_tree.py find --role "push button" --name "Zaloguj"
    ... atspi_tree.py press --name "Zaloguj"   # akcja domyślna elementu

Wypisuje wiersze `rola "nazwa" [stany]` z wcięciem według głębokości. Nic nie instaluje:
wymaga `gi` i Atspi z systemu.
"""

import argparse
import json
import sys
import time

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, GLib  # noqa: E402

# Stany warte uwagi czytnika; pozostałe (np. `visible`, `enabled`) tylko zaciemniają drzewo.
INTERESTING = [
    "focused",
    "focusable",
    "selected",
    "checked",
    "pressed",
    "expanded",
    "collapsed",
    "editable",
    "multi_line",
    "read_only",
    "required",
    "invalid_entry",
    "busy",
    "sensitive",
]


def app_named(name):
    desktop = Atspi.get_desktop(0)
    for i in range(desktop.get_child_count()):
        app = desktop.get_child_at_index(i)
        # Nazwa aplikacji na szynie to identyfikator GTK, np. `io.github.gudaja.flutchat`.
        if app is not None and _matches(app.get_name(), name):
            return app
    return None


def _matches(app_name, name):
    app_name = (app_name or "").lower()
    return app_name == name.lower() or app_name.endswith("." + name.lower())


def states(node):
    try:
        state_set = node.get_state_set()
    except GLib.Error:
        return []
    out = []
    for nick in INTERESTING:
        st = getattr(Atspi.StateType, nick.upper())
        if state_set.contains(st):
            out.append(nick)
    if not state_set.contains(Atspi.StateType.SHOWING):
        out.append("hidden")
    return out


def describe(node):
    try:
        role = node.get_role_name()
        name = node.get_name() or ""
        desc = node.get_description() or ""
    except GLib.Error as e:
        return {"role": "?", "name": f"<błąd: {e.message}>", "states": []}
    item = {"role": role, "name": name, "states": states(node)}
    if desc:
        item["description"] = desc
    try:
        if role in ("text", "entry", "password text"):
            count = Atspi.Text.get_character_count(node)
            item["text"] = Atspi.Text.get_text(node, 0, count)
    except (GLib.Error, AttributeError, TypeError):
        pass
    try:
        attrs = node.get_attributes() or {}
        if attrs:
            item["attributes"] = dict(attrs)
    except GLib.Error:
        pass
    return item


def walk(node, depth=0, limit=60, hidden=False):
    if node is None or depth > limit:
        return
    item = describe(node)
    if hidden or "hidden" not in item["states"] or depth == 0:
        yield depth, item
    try:
        count = node.get_child_count()
    except GLib.Error:
        return
    for i in range(count):
        try:
            child = node.get_child_at_index(i)
        except GLib.Error:
            continue
        yield from walk(child, depth + 1, limit, hidden)


def line(depth, item):
    extra = ""
    if item.get("description"):
        extra += f' opis="{item["description"]}"'
    if item.get("text"):
        extra += f' tekst="{item["text"]}"'
    if item.get("attributes"):
        live = {k: v for k, v in item["attributes"].items() if "live" in k}
        if live:
            extra += f" {live}"
    st = f' [{", ".join(item["states"])}]' if item["states"] else ""
    return f'{"  " * depth}{item["role"]} "{item["name"]}"{extra}{st}'


def focused(node):
    """Najgłębszy element z fokusem (widok Fluttera też ma stan „focused”)."""
    best, best_depth = None, -1
    for depth, item_node in _walk_nodes(node):
        try:
            if item_node.get_state_set().contains(Atspi.StateType.FOCUSED) and depth > best_depth:
                best, best_depth = item_node, depth
        except GLib.Error:
            continue
    return best


def _walk_nodes(node, depth=0):
    if node is None or depth > 60:
        return
    yield depth, node
    try:
        count = node.get_child_count()
    except GLib.Error:
        return
    for i in range(count):
        try:
            yield from _walk_nodes(node.get_child_at_index(i), depth + 1)
        except GLib.Error:
            continue


def find(app, role=None, name=None, contains=False):
    for _, node in _walk_nodes(app):
        try:
            r = node.get_role_name()
            n = node.get_name() or ""
        except GLib.Error:
            continue
        if role and r != role:
            continue
        if name is not None and (name not in n if contains else n != name):
            continue
        yield node


def wait_app(name, seconds):
    end = time.time() + seconds
    while time.time() < end:
        app = app_named(name)
        if app is not None and app.get_child_count() > 0:
            return app
        time.sleep(0.5)
    return None


def cmd_events(args):
    """Zdarzenia przez `seconds` s: ogłoszenia, fokus, nazwy i obszary na żywo."""
    loop = GLib.MainLoop()
    start = time.time()
    out = []

    def on_event(event):
        try:
            src = event.source
            app = src.get_application()
            if app is None or not _matches(app.get_name(), args.app):
                return
            item = describe(src)
        except GLib.Error:
            return
        record = {
            "t": round(time.time() - start, 2),
            "type": event.type,
            "detail1": event.detail1,
            "detail2": event.detail2,
            "role": item["role"],
            "name": item["name"],
        }
        any_data = event.any_data
        if isinstance(any_data, str):
            record["data"] = any_data
        out.append(record)
        print(json.dumps(record, ensure_ascii=False), flush=True)

    listener = Atspi.EventListener.new(on_event)
    for kind in args.kinds:
        listener.register(kind)
    GLib.timeout_add(int(args.seconds * 1000), loop.quit)
    loop.run()
    for kind in args.kinds:
        listener.deregister(kind)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", default="flutchat")
    parser.add_argument("--wait", type=float, default=20)
    sub = parser.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("tree")
    t.add_argument("--hidden", action="store_true", help="także niewidoczne")
    t.add_argument("--json", action="store_true")
    sub.add_parser("focus")
    f = sub.add_parser("find")
    f.add_argument("--role")
    f.add_argument("--name")
    f.add_argument("--contains", action="store_true")
    p = sub.add_parser("press")
    p.add_argument("--role")
    p.add_argument("--name", required=True)
    p.add_argument("--contains", action="store_true")
    e = sub.add_parser("events")
    e.add_argument("--seconds", type=float, default=10)
    e.add_argument(
        "--kinds",
        nargs="*",
        default=[
            "object:announcement",
            "object:state-changed:focused",
            "object:property-change:accessible-name",
            "object:children-changed",
            "object:text-changed",
            "object:state-changed:busy",
        ],
    )
    args = parser.parse_args()

    if args.cmd == "events":
        cmd_events(args)
        return
    app = wait_app(args.app, args.wait)
    if app is None:
        print(f"brak aplikacji {args.app} na szynie AT-SPI", file=sys.stderr)
        sys.exit(1)
    if args.cmd == "tree":
        rows = list(walk(app, hidden=args.hidden))
        if args.json:
            print(json.dumps([{"depth": d, **i} for d, i in rows], ensure_ascii=False))
        else:
            for d, i in rows:
                print(line(d, i))
    elif args.cmd == "focus":
        node = focused(app)
        print(line(0, describe(node)) if node else "brak fokusu")
    elif args.cmd == "find":
        for node in find(app, args.role, args.name, args.contains):
            print(line(0, describe(node)))
    elif args.cmd == "press":
        nodes = list(find(app, args.role, args.name, args.contains))
        if not nodes:
            print("nie znaleziono", file=sys.stderr)
            sys.exit(1)
        action = nodes[0].get_action_iface()
        if action is None or action.get_n_actions() == 0:
            print("element bez akcji", file=sys.stderr)
            sys.exit(1)
        action.do_action(0)
        print(f"wciśnięto: {line(0, describe(nodes[0]))}")


if __name__ == "__main__":
    main()
