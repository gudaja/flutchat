#!/bin/bash
# app.sh start NAZWA EKRAN [ROZMIAR] | stop NAZWA | shot NAZWA PLIK | x NAZWA polecenie-xdotool...
# Instancja flutchat na własnym Xvfb, z własnym HOME i XDG_RUNTIME_DIR i własną szyną sesji.
set -u
D=${F14_WORK:-$(cd "$(dirname "$0")" && pwd)}  # katalog roboczy (home-*, shots/)
ROOT=${FLUTCHAT_ROOT:-$(git -C "$(dirname "$0")" rev-parse --show-toplevel)}
cmd=$1; name=$2; shift 2
st=$D/run-$name
case $cmd in
start)
  disp=$1; size=${2:-1280x720}
  mkdir -p "$st" "$D/home-$name"
  # Atrapa przeglądarki: link otwarty przez aplikację trafia do opened.log zamiast do
  # prawdziwej przeglądarki na Xvfb. GIO bierze program z mimeapps.list w HOME, nie z PATH.
  mkdir -p "$D/fakebin" "$D/home-$name/.config" "$D/home-$name/.local/share/applications"
  printf '#!/bin/sh\necho "$(date +%%T) $*" >> "%s/opened.log"\n' "$D" > "$D/fakebin/xdg-open"
  chmod +x "$D/fakebin/xdg-open"
  printf '[Desktop Entry]\nType=Application\nName=f14-open\nExec=%s/fakebin/xdg-open %%u\nNoDisplay=true\nMimeType=x-scheme-handler/http;x-scheme-handler/https;\n' "$D" \
    > "$D/home-$name/.local/share/applications/f14-open.desktop"
  printf '[Default Applications]\nx-scheme-handler/http=f14-open.desktop\nx-scheme-handler/https=f14-open.desktop\n' \
    > "$D/home-$name/.config/mimeapps.list"
  if [ "${KEEPX:-0}" = 1 ] && [ -f "$st/xvfb.pid" ] && kill -0 "$(cat "$st/xvfb.pid")" 2>/dev/null; then :; else
  Xvfb "$disp" -screen 0 "${size}x24" -nolisten tcp > "$st/xvfb.log" 2>&1 &
  echo $! > "$st/xvfb.pid"; fi
  echo "$disp" > "$st/display"
  sleep 1
  rt=$(mktemp -d); echo "$rt" > "$st/runtime"
  env -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS GDK_BACKEND=x11 DISPLAY=$disp HOME="$D/home-$name" \
    XDG_RUNTIME_DIR="$rt" FLUTTER_ENGINE_SWITCHES=1 FLUTTER_ENGINE_SWITCH_1=enable-impeller=false \
    PATH="$D/fakebin:$PATH" setsid dbus-run-session --config-file="$ROOT/test/helpers/linux_session_bus.conf" \
    "$(dirname "$0")/inner.sh" "$st" "$ROOT/build/linux/x64/debug/bundle/flutchat" > "$st/app.log" 2>&1 &
  echo $! > "$st/app.pid"
  ;;
stop)
  [ -f "$st/keyring.pid" ] && kill "$(cat "$st/keyring.pid")" 2>/dev/null
  [ -f "$st/app.pid" ] && { pid=$(cat "$st/app.pid"); kill -- -"$pid" 2>/dev/null || kill "$pid" 2>/dev/null; }
  sleep 0.5
  [ -f "$st/xvfb.pid" ] && kill "$(cat "$st/xvfb.pid")" 2>/dev/null
  [ -f "$st/runtime" ] && rm -rf "$(cat "$st/runtime")"
  rm -f "$st"/*.pid
  ;;
appstop)
  [ -f "$st/keyring.pid" ] && kill "$(cat "$st/keyring.pid")" 2>/dev/null
  [ -f "$st/app.pid" ] && { pid=$(cat "$st/app.pid"); kill -- -"$pid" 2>/dev/null || kill "$pid" 2>/dev/null; }
  [ -f "$st/runtime" ] && rm -rf "$(cat "$st/runtime")"
  rm -f "$st/app.pid" "$st/keyring.pid"
  ;;
shot)
  DISPLAY=$(cat "$st/display") import -window root "$1"
  ;;
x)
  DISPLAY=$(cat "$st/display") xdotool "$@"
  ;;
pass)
  # wpisuje hasło testowe z .env serwera, bez wypisywania
  pw=$(set -a; . "${RC_ENV:?plik .env serwera testowego}"; if [ "${1:-}" = admin ]; then echo "$RC_ADMIN_PASSWORD"; else echo "$RC_TEST_PASSWORD"; fi)
  DISPLAY=$(cat "$st/display") xdotool type --delay 30 -- "$pw"
  ;;
typef)
  # wpisuje zawartość pliku (np. hasło E2EE) bez wypisywania
  DISPLAY=$(cat "$st/display") xdotool type --delay 30 -- "$(cat "$1")"
  ;;
login)
  # login UŻYTKOWNIK [admin]: adres emulatora, nazwa, hasło (okno 1280x720)
  X() { DISPLAY=$(cat "$st/display") xdotool "$@"; }
  sleep 1; X mousemove 640 413 click 1; sleep 0.3; X type "${URL:-http://127.0.0.1:3299}"; sleep 1; X mousemove 396 523 click 1; sleep 4
  X mousemove 640 406 click 1; sleep 0.3; X type "${1:-$name}"; X mousemove 600 490 click 1; sleep 0.5
  "$0" pass "$name" ${2:-}; X key Return; sleep 7
  ;;
esac
