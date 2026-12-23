#!/usr/bin/env bash
# Budowanie flutchat (debug, poza celem apk-release).
#
#   tool/build.sh [linux|web|wasm|apk|apk-release|all]...   (domyślnie: all)
#
# `all` = linux web wasm apk apk-release. Wszystko poza apk-release idzie równolegle.
# apk-release (arm64, klucz debug) idzie na końcu: bez --no-pub, bo tylko pełny build
# release usuwa z listy wtyczek Androida wtyczki deweloperskie (integration_test).
# Najpierw jedno wspólne
# `flutter pub get`, potem buildy z --no-pub tam, gdzie flaga istnieje, żeby
# równoległe procesy nie zapisywały jednocześnie .dart_tool/package_config.json.
# web i wasm mają osobne katalogi wyjściowe (build/web i build/web-wasm),
# bo domyślnie oba piszą do build/web i nadpisywałyby się nawzajem.
#
# Wynik: tabela cel/wynik/czas/artefakt, pełny log tylko celów z błędem.
# Kod wyjścia: 0 gdy wszystko OK, 1 gdy którykolwiek cel zawiódł, 2 przy złych
# argumentach. Cele nie przerywają się nawzajem.
#
# Zmienne środowiskowe:
#   FLUTTER  polecenie flutter (domyślnie wersja z .fvmrc, patrz tool/sdk.sh)

set -uo pipefail

usage() {
  sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'
}

all_targets=(linux web wasm apk apk-release)
targets=()
for arg in "$@"; do
  case "$arg" in
    linux | web | wasm | apk | apk-release) targets+=("$arg") ;;
    all) targets+=("${all_targets[@]}") ;;
    -h | --help) usage; exit 0 ;;
    *) echo "build.sh: nieznany cel: $arg" >&2; usage >&2; exit 2 ;;
  esac
done
((${#targets[@]})) || targets=("${all_targets[@]}")
# Bez powtórzeń, w kolejności podania.
declare -A seen=()
uniq=()
for t in "${targets[@]}"; do
  [[ -n "${seen[$t]:-}" ]] || uniq+=("$t")
  seen[$t]=1
done
targets=("${uniq[@]}")

# shellcheck source=tool/sdk.sh
source "$(dirname "${BASH_SOURCE[0]}")/sdk.sh"
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root" || exit 2

logdir=$(mktemp -d "${TMPDIR:-/tmp}/flutchat-build.XXXXXX")
pids=()
cleanup() { rm -rf "$logdir"; }
interrupt() {
  trap - INT TERM
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
  wait 2>/dev/null
  cleanup
  exit 130
}
trap cleanup EXIT
trap interrupt INT TERM

now_us() { local t=${EPOCHREALTIME/[.,]/}; echo "$t"; }

run_step() {
  local id=$1; shift
  local start rc
  start=$(now_us)
  ( "$@" ) >"$logdir/$id.log" 2>&1
  rc=$?
  echo "$rc" >"$logdir/$id.rc"
  echo $(($(now_us) - start)) >"$logdir/$id.time"
  return "$rc"
}

skip_step() {
  echo skip >"$logdir/$1.rc"
  echo 0 >"$logdir/$1.time"
}

target_artifact() {
  case "$1" in
    linux) echo "build/linux/x64/debug/bundle/" ;;
    web) echo "build/web/" ;;
    wasm) echo "build/web-wasm/" ;;
    apk) echo "build/app/outputs/flutter-apk/app-debug.apk" ;;
    apk-release) echo "build/app/outputs/flutter-apk/app-release.apk" ;;
  esac
}

# Główny plik wynikowy celu; po udanym buildzie musi istnieć. Nie sprawdzamy
# daty: build przyrostowy bez zmian zostawia stary plik i to jest poprawne.
target_main_file() {
  case "$1" in
    linux) echo "build/linux/x64/debug/bundle/flutchat" ;;
    web) echo "build/web/main.dart.js" ;;
    wasm) echo "build/web-wasm/main.dart.wasm" ;;
    apk) echo "build/app/outputs/flutter-apk/app-debug.apk" ;;
    apk-release) echo "build/app/outputs/flutter-apk/app-release.apk" ;;
  esac
}

# Gradle potrzebuje pełnego JDK (z javac). Jeśli JAVA_HOME nie jest ustawione,
# a `java` z PATH to samo JRE, wybieramy pierwszy pełny JDK z /usr/lib/jvm
# (najpierw 21, potem 17, potem dowolny). Gdy JAVA_HOME jest ustawione albo
# `flutter config --jdk-dir` wskazuje JDK, niczego nie zmieniamy.
pick_jdk() {
  [[ -n "${JAVA_HOME:-}" ]] && return
  "$FLUTTER" config --list 2>/dev/null | grep -Eq '^[[:space:]]*jdk-dir:[[:space:]]*[^[:space:](]' && return
  local java
  java=$(command -v java) || return
  [[ -x "$(dirname "$(readlink -f "$java")")/javac" ]] && return
  local jdk
  for jdk in /usr/lib/jvm/java-21-* /usr/lib/jvm/java-17-* /usr/lib/jvm/*; do
    if [[ -x "$jdk/bin/javac" ]]; then
      echo "JRE w PATH bez javac, używam JAVA_HOME=$jdk"
      export JAVA_HOME=$jdk
      return
    fi
  done
}

do_build() {
  local target=$1 cmd=()
  case "$target" in
    linux) cmd=("$FLUTTER" build linux --debug --no-pub) ;;
    web) cmd=("$FLUTTER" build web --debug --no-pub --output build/web) ;;
    wasm) cmd=("$FLUTTER" build web --debug --no-pub --wasm --output build/web-wasm) ;;
    apk) pick_jdk; cmd=("$FLUTTER" build apk --debug --no-pub) ;;
    apk-release)
      pick_jdk
      cmd=("$FLUTTER" build apk --release --target-platform android-arm64)
      ;;
  esac
  local main
  main=$(target_main_file "$target")
  echo "\$ ${cmd[*]}"
  "${cmd[@]}" || return
  if [[ ! -s "$main" ]]; then
    echo "Brak artefaktu: $main"
    return 1
  fi
}

echo "flutchat build: ${targets[*]}"

ids=(pub "${targets[@]}")
labels=("pub get" "${targets[@]}")

total_start=$(now_us)
run_step pub "$FLUTTER" pub get
pub_rc=$?
release=0
for t in "${targets[@]}"; do
  if ((pub_rc != 0)); then
    skip_step "$t"
  elif [[ "$t" == apk-release ]]; then
    release=1
  else
    run_step "$t" do_build "$t" &
    pids+=($!)
  fi
done
for p in "${pids[@]}"; do wait "$p"; done
pids=()
if ((release)); then
  run_step apk-release do_build apk-release &
  pids+=($!)
  wait "${pids[0]}"
  pids=()
fi
total=$(($(now_us) - total_start))

fmt_time() {
  local us=$1
  printf '%d.%d s' $((us / 1000000)) $((us / 100000 % 10))
}

failed=()
echo
printf '%-11s  %-6s  %8s  %s\n' cel wynik czas artefakt
for i in "${!ids[@]}"; do
  id=${ids[$i]}
  rc=$(cat "$logdir/$id.rc" 2>/dev/null || echo brak)
  case "$rc" in
    0) result=OK ;;
    skip) result=POMIN. ;;
    *) result=BŁĄD; failed+=("$i") ;;
  esac
  extra=""
  if [[ "$id" != pub ]]; then
    if [[ "$rc" == 0 ]]; then
      extra=$(target_artifact "$id")
      [[ -e "$extra" ]] && extra+=" ($(du -sh "$extra" | cut -f1))"
    elif [[ "$rc" == skip ]]; then
      extra="pub get nie powiódł się"
    fi
  fi
  [[ "$rc" != 0 && "$rc" != skip ]] && extra="kod $rc"
  printf '%-11s  %s%*s  %8s  %s\n' "${labels[$i]}" "$result" $((6 - ${#result})) "" \
    "$(fmt_time "$(cat "$logdir/$id.time" 2>/dev/null || echo 0)")" "$extra"
done
printf '%-11s  %-6s  %8s\n' razem "" "$(fmt_time "$total")"

for i in "${failed[@]}"; do
  echo
  echo "===== ${labels[$i]}: pełny log ====="
  cat "$logdir/${ids[$i]}.log"
done

if ((${#failed[@]})); then
  echo
  echo "BŁĄD: nieudane: $(for i in "${failed[@]}"; do printf '%s; ' "${labels[$i]}"; done)"
  exit 1
fi
echo
echo "OK: wszystkie cele zbudowane."
exit 0
