#!/usr/bin/env bash
# Próby na żywo aplikacji na Androidzie (f28): własny AVD w katalogu tymczasowym, własny port
# emulatora i własny serwer adb, więc nic nie dotyka AVD ani adb użytkownika.
#
#   test/helpers/android_live_session.sh POLECENIE [ARGUMENTY]
#
# Środowisko i ustawienia:
#   create                  tworzy AVD (obraz android-34 google_apis x86_64, bez pobierania)
#   start                   uruchamia emulator bez okna, czeka na koniec rozruchu, wyłącza animacje
#   install [APK]           instaluje APK (domyślnie build/app/outputs/flutter-apk/app-release.apk)
#   reverse [PORT...]       adb reverse dla portów serwerów (domyślnie 3000 3100 3200)
#   stop                    zamyka emulator (adb emu kill, potem PID) i serwer adb
#   delete                  stop i usunięcie całego katalogu sesji (AVD, logi)
# Aplikacja:
#   launch [URI]            zimny start aktywności, z URI przez VIEW (np. rocketchat://room?...)
#   force-stop | kill       am force-stop | kill -9 procesu (jak system, gdy brakuje pamięci)
#   pid | log [ARG...]      PID aplikacji | logcat tylko procesu aplikacji (ARG idą do logcat)
#   clear-data              pm clear: usuwa dane aplikacji (konta, bazę, ustawienia)
# Ekran:
#   shot PLIK               zrzut ekranu PNG
#   tree [PLIK]             uiautomator dump; bez PLIKU wypisuje węzły: tekst|opis|zaznaczenie|granice
#   find NAPIS              środek pierwszego węzła, którego tekst lub opis zawiera NAPIS
#   wait NAPIS [SEKUNDY]    czeka (domyślnie 120 s), aż na ekranie będzie węzeł z NAPISEM
#   gone NAPIS [SEKUNDY]    czeka, aż węzła z NAPISEM nie będzie
#   tap X Y | tap-text NAPIS [N]   dotyk w punkt | w N-ty (od 1) węzeł z NAPISEM
#   long X Y | long-text NAPIS     długie przytrzymanie
#   swipe X1 Y1 X2 Y2 [MS]  przeciągnięcie
#   text TEKST              wpisanie tekstu (ASCII; spacje zamieniane na %s)
#   key KOD                 klawisz (np. ENTER, DEL, TAB, HOME, APP_SWITCH)
#   back                    przycisk wstecz
#   back-gesture            gest wstecz od lewej krawędzi (nawigacja gestami)
#   rotate 0|1|2|3          obrót (0 pion, 1 poziom); auto przywraca czujnik
#   size [WxH|reset]        rozmiar ekranu (np. symulacja podziału ekranu)
# Inne:
#   sh POLECENIE...         adb shell
#   adb ARG...              adb z właściwym serwerem i urządzeniem
#
# Zmienne: SESSION_DIR (katalog sesji, domyślnie ${TMPDIR:-/tmp}/flutchat-android), EMU_PORT
# (parzysty port konsoli emulatora, domyślnie 5670), ANDROID_ADB_SERVER_PORT (domyślnie 5047),
# ANDROID_SDK (domyślnie $ANDROID_HOME albo ~/Android/Sdk), EMU_MEMORY (MB, domyślnie 3072).
# Obciążony komputer: polecenia czekają na stan ekranu (wait/gone), nie na zegar.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
sdk=${ANDROID_SDK:-${ANDROID_HOME:-$HOME/Android/Sdk}}
dir=$(realpath -m "${SESSION_DIR:-${TMPDIR:-/tmp}/flutchat-android}")
port=${EMU_PORT:-5670}
export ANDROID_ADB_SERVER_PORT=${ANDROID_ADB_SERVER_PORT:-5047}
# Własne katalogi Androida: AVD, ustawienia emulatora i adb nie trafiają do ~/.android.
export ANDROID_AVD_HOME=$dir/avd ANDROID_USER_HOME=$dir/user ANDROID_EMULATOR_HOME=$dir/user
export ANDROID_SDK_ROOT=$sdk ANDROID_HOME=$sdk
avd=flutchat-live
image='system-images;android-34;google_apis;x86_64'
package=io.github.gudaja.flutchat
serial=emulator-$port
adb_bin=$sdk/platform-tools/adb

die() { echo "android_live_session: $*" >&2; exit 1; }
adbc() { "$adb_bin" -s "$serial" "$@"; }

usage() { sed -n '2,42p' "$0" | sed 's/^# \{0,1\}//'; }

# Węzły drzewa jako wiersze: tekst|opis|zaznaczenie|x1,y1,x2,y2.
nodes() {
  python3 -I -c '
import sys, re, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception as e:
    sys.exit("złe drzewo: %s" % e)
for n in root.iter("node"):
    t, d = n.get("text", ""), n.get("content-desc", "")
    if not (t or d or n.get("clickable") == "true"):
        continue
    b = re.findall(r"\d+", n.get("bounds", ""))
    flags = "".join(k[0] for k in ("checked", "focused", "selected") if n.get(k) == "true")
    print("%s|%s|%s|%s" % (t.replace("\n", "⏎"), d.replace("\n", "⏎"), flags, ",".join(b)))
' "$1"
}

dump() {
  local out=$1 i
  # Flutter rzadko jest „bezczynny” dla uiautomatora (migający kursor, animacje), stąd ponowienia.
  for i in 1 2 3 4 5; do
    if adbc shell uiautomator dump /sdcard/flutchat-ui.xml >/dev/null 2>&1 &&
      adbc exec-out cat /sdcard/flutchat-ui.xml >"$out" 2>/dev/null && [[ -s "$out" ]]; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

# find NAPIS [N]: "x y" środka N-tego węzła z NAPISEM w tekście lub opisie.
find_node() {
  local needle=$1 nth=${2:-1} tmp
  tmp=$(mktemp)
  dump "$tmp" || { rm -f "$tmp"; return 2; }
  nodes "$tmp" | python3 -I -c '
import sys
needle, nth, hits = sys.argv[1], int(sys.argv[2]), []
for line in sys.stdin:
    t, d, f, b = line.rstrip("\n").split("|")
    if needle in t or needle in d:
        x1, y1, x2, y2 = map(int, b.split(","))
        hits.append("%d %d" % ((x1 + x2) // 2, (y1 + y2) // 2))
if len(hits) < nth:
    sys.exit(1)
print(hits[nth - 1])
' "$needle" "$nth"
  local rc=$?
  rm -f "$tmp"
  return $rc
}

app_pid() { adbc shell pidof "$package" 2>/dev/null | tr -d '\r'; }

cmd=${1:-}
[[ -n "$cmd" ]] || { usage; exit 2; }
shift
case "$cmd" in
  -h | --help) usage ;;
  create)
    mkdir -p "$dir/avd" "$dir/user"
    chmod 700 "$dir"
    echo no | "$sdk/cmdline-tools/latest/bin/avdmanager" -s create avd -n "$avd" -k "$image" \
      -d pixel_6 -p "$dir/avd/$avd.avd" --force >"$dir/avdmanager.log" 2>&1 ||
      { cat "$dir/avdmanager.log" >&2; die "nie utworzono AVD"; }
    # Klawiatura sprzętowa wyłączona: wtedy pokazuje się klawiatura ekranowa (próba zasłaniania pola).
    cat >>"$dir/avd/$avd.avd/config.ini" <<'EOF'
hw.keyboard=no
hw.ramSize=3072
disk.dataPartition.size=6G
EOF
    echo "AVD $avd w $dir/avd"
    ;;
  start)
    [[ -d "$dir/avd/$avd.avd" ]] || die "brak AVD, najpierw create"
    if [[ -f "$dir/emu.pid" ]] && kill -0 "$(cat "$dir/emu.pid")" 2>/dev/null; then
      die "emulator już działa (PID $(cat "$dir/emu.pid"))"
    fi
    "$sdk/emulator/emulator" -avd "$avd" -port "$port" -no-window -no-audio -no-boot-anim \
      -gpu swiftshader_indirect -no-snapshot -memory "${EMU_MEMORY:-3072}" -cores 4 \
      >"$dir/emulator.log" 2>&1 &
    echo $! >"$dir/emu.pid"
    echo "emulator PID $(cat "$dir/emu.pid"), port $port, adb $ANDROID_ADB_SERVER_PORT"
    "$adb_bin" start-server >/dev/null 2>&1
    until [[ "$(adbc shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; do
      kill -0 "$(cat "$dir/emu.pid")" 2>/dev/null || { tail -20 "$dir/emulator.log" >&2; die "emulator padł"; }
      sleep 3
    done
    # Root od razu (obraz google_apis jest userdebug): późniejsze `adb root` restartuje adbd
    # i kasuje przekierowania portów (`reverse`).
    adbc root >/dev/null 2>&1
    sleep 2
    adbc wait-for-device
    for s in window_animation_scale transition_animation_scale animator_duration_scale; do
      adbc shell settings put global "$s" 0
    done
    adbc shell settings put system screen_off_timeout 1800000
    adbc shell svc power stayon true
    adbc shell input keyevent WAKEUP
    adbc shell wm dismiss-keyguard 2>/dev/null
    echo "rozruch zakończony"
    ;;
  install)
    apk=${1:-$root/build/app/outputs/flutter-apk/app-release.apk}
    [[ -f "$apk" ]] || die "brak $apk"
    # Bez -g: uprawnienia wykonawcze (mikrofon, powiadomienia) aplikacja ma prosić sama.
    adbc install -r "$apk"
    ;;
  reverse)
    (($#)) || set -- 3000 3100 3200
    for p in "$@"; do adbc reverse "tcp:$p" "tcp:$p"; done
    ;;
  stop)
    if [[ -f "$dir/emu.pid" ]]; then
      pid=$(cat "$dir/emu.pid")
      adbc emu kill >/dev/null 2>&1
      for _ in $(seq 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
      kill "$pid" 2>/dev/null && sleep 3
      kill -9 "$pid" 2>/dev/null
      rm -f "$dir/emu.pid"
    fi
    "$adb_bin" kill-server >/dev/null 2>&1
    echo "zatrzymano"
    ;;
  delete)
    "$0" stop
    [[ "$dir" == / || "$dir" == "$HOME" ]] && die "zły katalog $dir"
    rm -rf "$dir"
    echo "usunięto $dir"
    ;;
  launch)
    if (($#)); then
      adbc shell am start -W -a android.intent.action.VIEW -d "'$1'" "$package"
    else
      adbc shell am start -W -n "$package/.MainActivity"
    fi
    ;;
  force-stop) adbc shell am force-stop "$package" ;;
  kill)
    pid=$(app_pid)
    [[ -n "$pid" ]] || die "aplikacja nie działa"
    adbc shell kill -9 "$pid"
    ;;
  pid) app_pid ;;
  log)
    pid=$(app_pid)
    [[ -n "$pid" ]] || die "aplikacja nie działa"
    adbc logcat -d --pid="$pid" "$@"
    ;;
  clear-data) adbc shell pm clear "$package" ;;
  shot) adbc exec-out screencap -p >"${1:?plik}" ;;
  tree)
    tmp=$(mktemp)
    dump "$tmp" || { rm -f "$tmp"; die "uiautomator dump nie powiódł się"; }
    if (($#)); then mv "$tmp" "$1"; else nodes "$tmp"; rm -f "$tmp"; fi
    ;;
  find) find_node "${1:?napis}" "${2:-1}" ;;
  wait | gone)
    needle=${1:?napis}
    end=$((SECONDS + ${2:-120}))
    while :; do
      find_node "$needle" >/dev/null
      rc=$?
      if [[ "$cmd" == wait && $rc == 0 ]] || [[ "$cmd" == gone && $rc == 1 ]]; then break; fi
      ((SECONDS < end)) || die "$cmd: przekroczono czas dla „$needle”"
      sleep 1
    done
    ;;
  tap) adbc shell input tap "${1:?x}" "${2:?y}" ;;
  tap-text | long-text)
    xy=$(find_node "${1:?napis}" "${2:-1}") || die "brak węzła „$1”"
    # shellcheck disable=SC2086
    set -- $xy
    if [[ "$cmd" == tap-text ]]; then
      adbc shell input tap "$1" "$2"
    else
      adbc shell input swipe "$1" "$2" "$1" "$2" 900
    fi
    ;;
  long) adbc shell input swipe "${1:?x}" "${2:?y}" "$1" "$2" 900 ;;
  swipe) adbc shell input swipe "${1:?}" "${2:?}" "${3:?}" "${4:?}" "${5:-300}" ;;
  text)
    t=${1?tekst}
    t=${t// /%s}
    adbc shell input text "'${t//\'/\'\\\'\'}'"
    ;;
  key) adbc shell input keyevent "KEYCODE_${1#KEYCODE_}" ;;
  back) adbc shell input keyevent KEYCODE_BACK ;;
  back-gesture)
    read -r w h < <(adbc shell wm size | tail -1 | sed 's/.*: //; s/x/ /' | tr -d '\r')
    adbc shell input swipe 1 $((h / 2)) $((w / 3)) $((h / 2)) 250
    ;;
  rotate)
    case "${1:?0|1|2|3|auto}" in
      auto) adbc shell settings put system accelerometer_rotation 1 ;;
      *)
        adbc shell settings put system accelerometer_rotation 0
        adbc shell settings put system user_rotation "$1"
        ;;
    esac
    ;;
  size)
    case "${1:-}" in
      '') adbc shell wm size ;;
      reset) adbc shell wm size reset ;;
      *) adbc shell wm size "$1" ;;
    esac
    ;;
  sh) adbc shell "$@" ;;
  adb) adbc "$@" ;;
  *) usage >&2; exit 2 ;;
esac
