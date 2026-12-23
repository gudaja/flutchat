#!/usr/bin/env bash
# Próba CAS w oknie logowania aplikacji (Linux, WebKitGTK) na prawdziwym serwerze Rocket.Chat:
# własny Xvfb, własna szyna sesji D-Bus, atrapa CAS (test/helpers/fake_saml_cas_idp.py,
# automatyczne logowanie) i aplikacja test/helpers/linux_cas_app.dart.
#
#   flutter build linux --debug -t test/helpers/linux_cas_app.dart
#   RC=http://127.0.0.1:3200 GATEWAY=172.20.0.1 [SHOTS=katalog] \
#     test/helpers/linux_cas_check.sh page|direct [NUMER_EKRANU]
#
# Serwer musi mieć CAS ustawiony na atrapę przed próbą (ustawienia zmienia administrator):
# CAS_enabled, CAS_login_url=http://127.0.0.1:$IDP_PORT/cas/login,
# CAS_base_url=https://$GATEWAY:$IDP_TLS_PORT/cas (GATEWAY: brama sieci dockera serwera, bo
# bilet sprawdza sam serwer). `page`: przycisk CAS na stronie logowania serwera w oknie WebKitGTK
# naciska test/helpers/atspi_tree.py (akcja domyślna przez AT-SPI na własnej szynie dostępności,
# nazwa przycisku: CAS_BUTTON, domyślnie „CAS”).
# Zrzuty ekranu tylko z SHOTS (katalog poza repozytorium).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
mode=${1:?page albo direct}
display=":${2:-93}"
bundle=${FLUTCHAT_BUNDLE:-$root/build/linux/x64/debug/bundle/flutchat}
rc=${RC:-http://127.0.0.1:3200}
site=${SITE:-$rc}
gateway=${GATEWAY:?brama sieci dockera serwera}
idp_port=${IDP_PORT:-3291}
idp_tls_port=${IDP_TLS_PORT:-3292}
seconds=${CAS_SECONDS:-45}
work=$(mktemp -d "${TMPDIR:-/tmp}/f32-cas.XXXXXX")
shots=${SHOTS:-}
[[ -x "$bundle" ]] || { echo "brak $bundle (zbuduj aplikację testową)"; exit 2; }
if [[ -e /tmp/.X${display#:}-lock || -e /tmp/.X11-unix/X${display#:} ]]; then
  echo "ekran $display zajęty" >&2; exit 2
fi

Xvfb "$display" -screen 0 1400x900x24 -nolisten tcp >/dev/null 2>&1 &
xvfb=$!
python3 -I "$root/test/helpers/fake_saml_cas_idp.py" --port "$idp_port" --tls \
  --tls-port "$idp_tls_port" --also-bind "$gateway" --auto-login f32castest \
  --max-seconds $((seconds + 90)) >"$work/idp.json" 2>"$work/idp.log" &
idp=$!
trap 'kill $xvfb $idp 2>/dev/null; wait $xvfb $idp 2>/dev/null; rm -rf --one-file-system "$work"' EXIT
sleep 1.5

export work bundle rc site mode seconds shots display idp_port
mkdir -m 700 "$work/run"
launcher=""
for p in /usr/libexec/at-spi-bus-launcher /usr/lib/at-spi2-core/at-spi-bus-launcher \
  /usr/lib/at-spi-bus-launcher; do
  [[ -x $p ]] && launcher=$p && break
done
[[ -n $launcher ]] || { echo "brak at-spi-bus-launcher" >&2; exit 2; }
export launcher root
env -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u NO_AT_BRIDGE -u AT_SPI_BUS_ADDRESS \
  GDK_BACKEND=x11 DISPLAY="$display" GTK_MODULES= \
  XDG_RUNTIME_DIR="$work/run" HOME="$work/home" XDG_DATA_HOME="$work/data" \
  XDG_CACHE_HOME="$work/cache" XDG_CONFIG_HOME="$work/config" \
  dbus-run-session --config-file="$root/test/helpers/linux_session_bus.conf" -- bash -c '
set -uo pipefail
# Szyna dostępności tylko na naszej szynie sesji (jak w linux_live_session.sh).
"$launcher" --launch-immediately --a11y=1 >"$work/a11y.log" 2>&1 & a11y=$!
for _ in $(seq 50); do
  dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.NameHasOwner \
    string:org.a11y.Bus 2>/dev/null | grep -q true && break
  sleep 0.1
done
dbus-send --session --print-reply --dest=org.a11y.Bus /org/a11y/bus \
  org.freedesktop.DBus.Properties.Set string:org.a11y.Status string:IsEnabled \
  variant:boolean:true >/dev/null
export FLUTCHAT_WEBAUTH_OUT="$work/out.txt" FLUTCHAT_CAS_SERVER="$rc" FLUTCHAT_CAS_SITE="$site" \
  FLUTCHAT_CAS_MODE="$mode" FLUTCHAT_CAS_SECONDS="$seconds" \
  FLUTCHAT_CAS_LOGIN_URL="http://127.0.0.1:$idp_port/cas/login"
wait_for() { local end=$((SECONDS + $1)); shift; until "$@"; do ((SECONDS < end)) || return 1; sleep 0.3; done; }
has() { grep -q "$1" "$work/out.txt" 2>/dev/null; }
shot() { [[ -z $shots ]] || import -display "$display" -window root "$shots/$mode-$1.png" 2>/dev/null; }
"$bundle" >"$work/app.out" 2>&1 &
app=$!
wait_for 30 has "^open" || echo "BŁĄD aplikacja nie otworzyła okna: $(tail -3 "$work/app.out")"
sleep 12
shot 1
if [[ $mode == page ]]; then
  atspi() { timeout 60 python3 "$root/test/helpers/atspi_tree.py" --wait 5 "$@"; }
  echo "--- przyciski w oknie (AT-SPI)"
  atspi find --role button 2>&1 | head -20
  [[ ${TREE:-0} == 1 ]] && atspi tree 2>&1 | head -80
  atspi press --role button --name "${CAS_BUTTON:-CAS}" 2>&1 | head -5
  sleep 8
  shot 2
fi
wait_for $((seconds + 10)) has "^done"
shot 3
kill $app 2>/dev/null; wait $app 2>/dev/null
kill $a11y 2>/dev/null; wait $a11y 2>/dev/null
'
echo "--- aplikacja"
cat "$work/out.txt" 2>/dev/null
echo "--- atrapa CAS"
grep -v '"certPem"' "$work/idp.log" | sed -E 's/"t": [0-9.]+, //'
