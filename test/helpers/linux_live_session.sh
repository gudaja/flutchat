#!/usr/bin/env bash
# Sesja do prób na żywo aplikacji linuksowej (f18): własny Xvfb, własna szyna sesji D-Bus
# (test/helpers/linux_session_bus.conf), własny XDG_RUNTIME_DIR i HOME, gnome-keyring na
# tymczasowym pęku. Katalog KATALOG przetrwa sesję, więc zalogowane konta zostają na kolejną.
#
#   test/helpers/linux_live_session.sh NUMER_EKRANU KATALOG [MAKS_SEKUND]
#
# Sterowanie przez KATALOG/ctl (FIFO), po jednym poleceniu w linii:
#   start [ZMIENNA=wartość ...]   uruchamia aplikację (log: KATALOG/app.N.log, PID: KATALOG/app.pid)
#   stop                          zamyka aplikację (SIGTERM, po 5 s SIGKILL)
#   quit                          zamyka aplikację, pęk kluczy, szynę i Xvfb
#   sound-stop / sound-cont       SIGSTOP / SIGCONT własnego PipeWire (SOUND_SERVER=pipewire)
# Atrapa usług pulpitu (powiadomienia, zasobnik): test/helpers/fake_desktop_bus.py, log
# KATALOG/bus.jsonl; NO_DESKTOP_BUS=1 ją wyłącza. TEXT_SCALE=2 dodaje portal ustawień
# z powiększeniem tekstu (jak „Duży tekst” w ustawieniach pulpitu).
# Po MAKS_SEKUND (domyślnie 900) sesja kończy się sama. Aplikacja startuje z biblioteką
# KATALOG/../bin/ptracer.so, jeśli istnieje (prctl PR_SET_PTRACER_ANY), żeby gdb mógł się
# podłączyć dopiero po zamrożeniu mimo kernel.yama.ptrace_scope=1.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
display=":${1:?numer ekranu}"
dir=$(realpath -m "${2:?katalog}")
max=${3:-900}
bundle=${FLUTCHAT_BUNDLE:-$root/build/linux/x64/debug/bundle/flutchat}
mkdir -p "$dir"/{home,run,data,cache,config}
chmod 700 "$dir" "$dir/run"
[[ -f "$dir/keyring.pass" ]] || (umask 077; head -c 18 /dev/urandom | base64 >"$dir/keyring.pass")
rm -f "$dir/ctl"; mkfifo -m 600 "$dir/ctl"

# Zajęty ekran należy do kogoś innego: aplikacja na nim dostawałaby cudze klawisze.
if [[ -e /tmp/.X${display#:}-lock || -e /tmp/.X11-unix/X${display#:} ]]; then
  echo "ekran $display zajęty" >&2; exit 2
fi
Xvfb "$display" -screen 0 ${XVFB_SIZE:-1400x900}x24 -nolisten tcp >"$dir/xvfb.log" 2>&1 &
xvfb=$!
echo $xvfb >"$dir/xvfb.pid"
trap 'kill $xvfb 2>/dev/null; rm -f "$dir/ctl" "$dir/xvfb.pid"' EXIT
sleep 1
kill -0 $xvfb 2>/dev/null || { echo "Xvfb $display nie wystartował" >&2; exit 2; }

export dir bundle root max
env -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS GDK_BACKEND=x11 DISPLAY="$display" \
  XDG_RUNTIME_DIR="$dir/run" HOME="$dir/home" XDG_DATA_HOME="$dir/data" \
  XDG_CACHE_HOME="$dir/cache" XDG_CONFIG_HOME="$dir/config" NO_AT_BRIDGE=1 \
  dbus-run-session --config-file="$root/test/helpers/linux_session_bus.conf" -- bash -c '
set -uo pipefail
eval "$(gnome-keyring-daemon --unlock --components=secrets <"$dir/keyring.pass")"
# Tylko nasz demon: ten z naszym XDG_RUNTIME_DIR, nigdy pęk kluczy pulpitu.
keyring=""
for p in $(pgrep -u "$(id -u)" gnome-keyring-d); do
  grep -qz "^XDG_RUNTIME_DIR=$dir/run\$" "/proc/$p/environ" 2>/dev/null && keyring=$p
done
for _ in $(seq 50); do
  dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.NameHasOwner \
    string:org.freedesktop.secrets 2>/dev/null | grep -q true && break
  sleep 0.1
done
# Własny serwer dźwięku (SOUND_SERVER=pipewire): PipeWire z zerowym wyjściem i WirePlumber bez
# monitorów sprzętu, więc nic nie sięga po kartę dźwiękową pulpitu. Polecenia `sound-stop` i
# `sound-cont` zatrzymują go (SIGSTOP) i wznawiają: „martwy” serwer, który nie odpowiada.
pw=""; wp=""
if [[ ${SOUND_SERVER:-} == pipewire ]]; then
  mkdir -p "$XDG_CONFIG_HOME/pipewire/pipewire.conf.d" "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d"
  cat >"$XDG_CONFIG_HOME/pipewire/pipewire.conf.d/f18-null-sink.conf" <<EOF
context.objects = [
  { factory = adapter
    args = { factory.name = support.null-audio-sink node.name = "f18-null" node.description = "f18 null"
             media.class = Audio/Sink audio.position = [ FL FR ] } }
]
EOF
  cat >"$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/f18-no-hardware.conf" <<EOF
wireplumber.profiles = {
  main = {
    monitor.alsa = disabled
    monitor.alsa-midi = disabled
    monitor.bluez = disabled
    monitor.bluez-midi = disabled
    monitor.v4l2 = disabled
    monitor.libcamera = disabled
    support.logind = disabled
    support.reserve-device = disabled
  }
}
EOF
  pipewire >"$dir/pipewire.log" 2>&1 & pw=$!
  sleep 0.5
  wireplumber >"$dir/wireplumber.log" 2>&1 & wp=$!
  sleep 1
fi
desk=""
if [[ ${NO_DESKTOP_BUS:-0} != 1 ]]; then
  python3 "$root/test/helpers/fake_desktop_bus.py" "$dir/bus.jsonl" \
    ${TEXT_SCALE:+--text-scale "$TEXT_SCALE"} >"$dir/bus.log" 2>&1 &
  desk=$!
fi
echo "keyring=$keyring desk=$desk pipewire=$pw wireplumber=$wp" >"$dir/session.env"
preload=""
[[ -f "$dir/../bin/ptracer.so" ]] && preload=$(realpath "$dir/../bin/ptracer.so")
app=""
n=0
stop_app() {
  [[ -n $app ]] || return
  kill "$app" 2>/dev/null
  for _ in $(seq 50); do kill -0 "$app" 2>/dev/null || break; sleep 0.1; done
  kill -9 "$app" 2>/dev/null
  wait "$app" 2>/dev/null
  app=""; rm -f "$dir/app.pid"
}
exec 3<>"$dir/ctl"
end=$((SECONDS + max))
echo ready >"$dir/state"
while ((SECONDS < end)); do
  read -r -t 2 -u 3 cmd args || continue
  case $cmd in
    start)
      stop_app; n=$((n + 1))
      env LD_PRELOAD="$preload" $args "$bundle" >"$dir/app.$n.log" 2>&1 &
      app=$!; echo "$app" >"$dir/app.pid"; echo "$n" >"$dir/app.n" ;;
    stop) stop_app ;;
    sound-stop) [[ -n $pw ]] && kill -STOP "$pw" ;;
    sound-cont) [[ -n $pw ]] && kill -CONT "$pw" ;;
    quit) break ;;
  esac
done
stop_app
[[ -n $keyring ]] && kill "$keyring" 2>/dev/null
[[ -n $desk ]] && kill "$desk" 2>/dev/null
[[ -n $wp ]] && kill "$wp" 2>/dev/null
[[ -n $pw ]] && { kill -CONT "$pw"; kill "$pw"; } 2>/dev/null
echo done >"$dir/state"
'
