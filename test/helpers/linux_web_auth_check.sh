#!/usr/bin/env bash
# Sprawdzenie na żywo (Linux, własny Xvfb i własna sesja D-Bus): flutter_web_auth_2 otwiera
# okno WebKitGTK, strona przekierowuje do rocketchat://auth, a aplikacja dostaje ten adres
# (FlutterWebAuthenticator + parseLoginCallback). Serwer HTTP i token to atrapy.
#
#   flutter build linux --debug -t test/helpers/linux_web_auth_app.dart
#   test/helpers/linux_web_auth_check.sh [DISPLAY_NUM]
#
# Wymaga Xvfb, dbus-run-session i libwebkit2gtk-4.1.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
bundle="$root/build/linux/x64/debug/bundle/flutchat"
display=":${1:-94}"
work=$(mktemp -d "${TMPDIR:-/tmp}/f7-webauth.XXXXXX")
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
export FLUTCHAT_WEBAUTH_OUT="$work/out.txt" XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
fail=0
ok() { echo "OK   $1"; }
bad() { echo "BŁĄD $1"; fail=1; }
wait_for() { local end=$((SECONDS + $1)); shift; until "$@"; do ((SECONDS < end)) || return 1; sleep 0.2; done; }
has() { grep -q "$1" "$work/out.txt" 2>/dev/null; }

"$bundle" >"$work/app.out" 2>&1 &
app=$!
wait_for 30 has "^done" || bad "brak wyniku: $(cat "$work/out.txt" 2>/dev/null) $(tail -5 "$work/app.out")"
has "^http /home" && ok "okno logowania otworzyło stronę" || bad "strona nie została otwarta"
has "^callback auth uAtrapa resume" && ok "powrót rocketchat://auth przechwycony, dane logowania {resume}" \
  || bad "zły wynik: $(cat "$work/out.txt" 2>/dev/null)"
grep -q atrapa-tokenu "$work/app.out" && bad "token w wyjściu aplikacji" || ok "token nie trafił do wyjścia aplikacji"
kill $app 2>/dev/null; wait $app 2>/dev/null
# Profil WebKitGTK okna logowania jest trwały (katalog danych aplikacji), a strona serwera
# trzyma w localStorage token sesji. FlutterWebAuthenticator czyści dane stron po powrocie;
# token nie może zostać na dysku po zamknięciu aplikacji.
# localStorage WebKit to SQLite z wartościami w UTF-16LE, więc szukamy w obu kodowaniach.
utf16=$(printf %s atrapa-tokenu | sed "s/./&\\\\x00/g")
stored=$( (grep -rlaF atrapa-tokenu "$work/data" "$work/cache"; grep -rlaP "$utf16" "$work/data" "$work/cache") 2>/dev/null | sort -u)
[[ -z "$stored" ]] && ok "token strony serwera nie zostaje w profilu WebKit" \
  || bad "token strony serwera w profilu WebKit: ${stored//$work/…}"
exit $fail
'
