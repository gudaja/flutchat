#!/usr/bin/env bash
# Sprawdzenie na żywo (Linux, własny Xvfb i własna sesja D-Bus z atrapą zasobnika):
#   1. okno schowane do zasobnika pokazuje druga kopia aplikacji, która sama kończy się kodem 0;
#   2. zamknięcie okna (WM_DELETE_WINDOW) bez zamykania do zasobnika kończy proces,
#      zamyka konta (onQuit) i zapisuje położenie okna.
#
#   flutter build linux --debug -t integration_test/linux_single_instance_app.dart
#   test/helpers/linux_single_instance_check.sh [DISPLAY_NUM]
#
# Wymaga Xvfb, xdotool, gcc i libX11 (pomocnik wysyłający WM_DELETE_WINDOW).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
bundle="$root/build/linux/x64/debug/bundle/flutchat"
display=":${1:-97}"
work=$(mktemp -d "${TMPDIR:-/tmp}/f5-jedna-kopia.XXXXXX")
[[ -x "$bundle" ]] || { echo "brak $bundle (zbuduj aplikację testową)"; exit 2; }

cat >"$work/closewin.c" <<'EOF'
#include <X11/Xlib.h>
#include <stdlib.h>
int main(int argc, char** argv) {
  if (argc < 2) return 2;
  Display* d = XOpenDisplay(NULL);
  if (!d) return 1;
  XEvent e = {0};
  e.xclient.type = ClientMessage;
  e.xclient.window = (Window)strtoul(argv[1], NULL, 0);
  e.xclient.message_type = XInternAtom(d, "WM_PROTOCOLS", False);
  e.xclient.format = 32;
  e.xclient.data.l[0] = XInternAtom(d, "WM_DELETE_WINDOW", False);
  XSendEvent(d, e.xclient.window, False, NoEventMask, &e);
  XFlush(d);
  XCloseDisplay(d);
  return 0;
}
EOF
gcc -o "$work/closewin" "$work/closewin.c" -lX11 || exit 2

Xvfb "$display" -screen 0 1600x1000x24 -nolisten tcp >/dev/null 2>&1 &
xvfb=$!
trap 'kill $xvfb 2>/dev/null; rm -rf --one-file-system "$work"' EXIT
sleep 1

export work bundle root
mkdir -m 700 "$work/run"
env -u WAYLAND_DISPLAY GDK_BACKEND=x11 DISPLAY="$display" XDG_RUNTIME_DIR="$work/run" \
  dbus-run-session --config-file="$root/test/helpers/linux_session_bus.conf" -- bash -c '
set -uo pipefail
python3 "$root/test/helpers/fake_desktop_bus.py" "$work/bus.jsonl" >/dev/null 2>&1 &
sleep 1
export XDG_DATA_HOME="$work/data" FLUTCHAT_SINGLE_INSTANCE=1 F5_APP_LOG="$work/app.log"
fail=0
ok() { echo "OK   $1"; }
bad() { echo "BŁĄD $1"; fail=1; }
wait_for() { # wait_for SEKUNDY POLECENIE...
  local end=$((SECONDS + $1)); shift
  until "$@"; do ((SECONDS < end)) || return 1; sleep 0.2; done
}
visible() { xdotool search --onlyvisible --pid "$1" >/dev/null 2>&1; }
hidden() { ! visible "$1"; }
alive() { kill -0 "$1" 2>/dev/null; }
dead() { ! alive "$1"; }
logged() { grep -q "^$1 $2" "$work/app.log" 2>/dev/null; }

# 1. Druga kopia pokazuje pierwszą, schowaną do zasobnika.
F5_CLOSE_TO_TRAY=1 "$bundle" >"$work/a.out" 2>&1 &
a=$!
wait_for 30 logged $a "started tray=true" && ok "pierwsza kopia z zasobnikiem" || bad "pierwsza kopia: $(cat "$work/app.log" 2>/dev/null)"
wait_for 10 visible $a || bad "okno pierwszej kopii niewidoczne"
win=$(xdotool search --onlyvisible --pid $a | head -n1)
"$work/closewin" "$win"
wait_for 10 hidden $a && alive $a && ok "zamknięcie chowa do zasobnika" || bad "zamknięcie nie schowało okna"
F5_CLOSE_TO_TRAY=1 timeout 20 "$bundle" >"$work/b.out" 2>&1
code=$?
[[ $code == 0 ]] && ok "druga kopia kończy się kodem 0" || bad "druga kopia: kod $code"
wait_for 10 visible $a && ok "druga kopia pokazała okno pierwszej" || bad "okno pierwszej zostało schowane"
wait_for 5 logged $a activated && ok "aktywacja dotarła do Dart" || bad "brak aktywacji w Dart"
kill $a; wait $a 2>/dev/null

# 2. Zamknięcie okna kończy proces i zapisuje położenie.
rm -f "$work/data/io.github.gudaja.flutchat/shared_preferences.json"
F5_CLOSE_TO_TRAY=0 "$bundle" >"$work/c.out" 2>&1 &
c=$!
wait_for 30 logged $c "started tray=true" || bad "trzecia kopia nie wystartowała"
wait_for 10 visible $c
win=$(xdotool search --onlyvisible --pid $c | head -n1)
xdotool windowmove "$win" 210 130
sleep 1
"$work/closewin" "$win"
wait_for 15 dead $c && ok "zamknięcie okna kończy proces mimo ikony w zasobniku" || { bad "proces działa po zamknięciu okna"; kill $c; }
logged $c quit && ok "konta zamknięte przed końcem" || bad "brak onQuit"
prefs=$(find "$work/data" -name shared_preferences.json -exec cat {} + 2>/dev/null)
grep -q "okno.polozenie" <<<"$prefs" && ok "położenie zapisane: $(grep -o "okno.polozenie[^}]*}" <<<"$prefs")" || bad "położenie niezapisane: $prefs"
exit $fail
'
