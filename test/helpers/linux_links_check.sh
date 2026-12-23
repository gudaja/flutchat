#!/usr/bin/env bash
# Sprawdzenie na żywo (Linux, własny Xvfb i własna sesja D-Bus): linki rocketchat://
#   1. zimny start z linkiem w argumencie: link trafia do kolejki;
#   2. druga kopia z linkiem przekazuje go pierwszej i kończy się kodem 0.
#
#   flutter build linux --debug -t test/helpers/linux_links_app.dart
#   test/helpers/linux_links_check.sh [DISPLAY_NUM]
#
# Wymaga Xvfb i dbus-run-session.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
bundle="$root/build/linux/x64/debug/bundle/flutchat"
display=":${1:-96}"
work=$(mktemp -d "${TMPDIR:-/tmp}/f7-linki.XXXXXX")
[[ -x "$bundle" ]] || { echo "brak $bundle (zbuduj aplikację testową)"; exit 2; }

Xvfb "$display" -screen 0 1280x800x24 -nolisten tcp >/dev/null 2>&1 &
xvfb=$!
trap 'kill $xvfb 2>/dev/null; rm -rf --one-file-system "$work"' EXIT
sleep 1

export work bundle
mkdir -m 700 "$work/run"
env -u WAYLAND_DISPLAY GDK_BACKEND=x11 DISPLAY="$display" XDG_RUNTIME_DIR="$work/run" \
  dbus-run-session --config-file="$root/test/helpers/linux_session_bus.conf" -- bash -c '
set -uo pipefail
export FLUTCHAT_SINGLE_INSTANCE=1 FLUTCHAT_LINKS_OUT="$work/links.txt" XDG_DATA_HOME="$work/data"
fail=0
ok() { echo "OK   $1"; }
bad() { echo "BŁĄD $1"; fail=1; }
wait_for() { local end=$((SECONDS + $1)); shift; until "$@"; do ((SECONDS < end)) || return 1; sleep 0.2; done; }
has() { grep -qx "$1" "$work/links.txt" 2>/dev/null; }

"$bundle" "rocketchat://room?host=chat.firma.pl&path=channel/zimny" >"$work/a.out" 2>&1 &
a=$!
wait_for 30 has started || bad "pierwsza kopia nie wystartowała: $(cat "$work/a.out")"
wait_for 10 has "room waitingForLogin" && ok "zimny start: link w kolejce (czeka na logowanie)" || bad "zimny start: $(cat "$work/links.txt")"

timeout 20 "$bundle" "rocketchat://invite?host=obcy.example.com&path=invite/TOK2" >"$work/b.out" 2>&1
code=$?
[[ $code == 0 ]] && ok "druga kopia kończy się kodem 0" || bad "druga kopia: kod $code"
wait_for 10 has "invite confirmServer" && ok "link drugiej kopii dotarł do pierwszej (obcy serwer: pytanie)" || bad "link nie dotarł: $(cat "$work/links.txt")"
[[ $(grep -c started "$work/links.txt") == 1 ]] && ok "jedna uruchomiona kopia" || bad "druga kopia uruchomiła aplikację"

timeout 20 "$bundle" >"$work/c.out" 2>&1
[[ $? == 0 ]] && ok "druga kopia bez linku też kończy się kodem 0" || bad "druga kopia bez linku"
kill $a; wait $a 2>/dev/null
exit $fail
'
