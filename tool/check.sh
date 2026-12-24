#!/usr/bin/env bash
# Bramka jakości flutchat: jedna dla ludzi, agentów i CI.
#
#   tool/check.sh [--live] [--golden] [-h]
#
# Kolejno: pub get, potem równolegle: format (tylko sprawdzenie), analyze
# (ostrzeżenia i infa są błędem) i testy każdego pakietu (pakiet główny oraz
# członkowie pub workspace z sekcji `workspace:` w głównym pubspec.yaml).
# Pakiety Fluttera testuje `flutter test`, czysto dartowe `dart test`.
# Testy z tagami `live`, `live-e2e` i `golden` są domyślnie pomijane. Testy `live-e2e`
# (serwer z E2EE) same się pomijają bez zmiennej RC_E2E_URL.
#
# Wynik: tabela krok/wynik/czas, pełny log tylko kroków z błędem.
# Kod wyjścia: 0 gdy wszystko OK, 1 gdy którykolwiek krok zawiódł, 2 przy złych
# argumentach. Kroki równoległe nie przerywają się nawzajem.
#
# Zmienne środowiskowe:
#   FLUTTER, DART  polecenia SDK (domyślnie wersja z .fvmrc, patrz tool/sdk.sh)

set -uo pipefail

usage() {
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
}

live=0
golden=0
for arg in "$@"; do
  case "$arg" in
    --live) live=1 ;;
    --golden) golden=1 ;;
    -h | --help) usage; exit 0 ;;
    *) echo "check.sh: nieznany argument: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

# shellcheck source=tool/sdk.sh
source "$(dirname "${BASH_SOURCE[0]}")/sdk.sh"
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root" || exit 2

# Wzorce plików generowanych, których format nie sprawdzamy.
generated=('*.g.dart' '*.freezed.dart')

logdir=$(mktemp -d "${TMPDIR:-/tmp}/flutchat-check.XXXXXX")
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

# run_step ID KOMENDA... : uruchamia krok, zapisuje log, kod wyjścia i czas.
# Krok może zapisać uwagę do "$logdir/ID.note".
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
  local id=$1 note=$2
  echo skip >"$logdir/$id.rc"
  echo 0 >"$logdir/$id.time"
  echo "$note" >"$logdir/$id.note"
}

step_ids=()
step_labels=()
add_step() { step_ids+=("$1"); step_labels+=("$2"); }

# --- Pakiety -----------------------------------------------------------------

is_flutter_pkg() { grep -Eq '^[[:space:]]+sdk:[[:space:]]*flutter[[:space:]]*$' "$1/pubspec.yaml"; }

pkg_name() { sed -n 's/^name:[[:space:]]*\([A-Za-z0-9_]*\).*/\1/p' "$1/pubspec.yaml" | head -n1; }

# Członkowie workspace z głównego pubspec.yaml (ścieżki względne, wzorce glob).
workspace_members() {
  awk '
    /^workspace:/ { in_ws = 1; next }
    in_ws && /^[^[:space:]#]/ { in_ws = 0 }
    in_ws && /^[[:space:]]*-[[:space:]]*/ {
      line = $0
      sub(/^[[:space:]]*-[[:space:]]*/, "", line)
      sub(/[[:space:]]+#.*$/, "", line)
      gsub(/["\047]/, "", line)
      sub(/\/+$/, "", line)
      if (line != "") print line
    }
  ' pubspec.yaml
}

packages=(.)
shopt -s nullglob
while IFS= read -r pattern; do
  # Celowo bez cudzysłowów: rozwinięcie wzorca typu packages/*.
  # shellcheck disable=SC2206
  matches=($pattern)
  for dir in "${matches[@]}"; do
    [[ -f "$dir/pubspec.yaml" ]] && packages+=("$dir")
  done
done < <(workspace_members)
shopt -u nullglob

any_flutter=0
for pkg in "${packages[@]}"; do
  is_flutter_pkg "$pkg" && any_flutter=1
done
if ((any_flutter)); then pub=("$FLUTTER"); else pub=("$DART"); fi

# --- Kroki -------------------------------------------------------------------

do_pub_get() { "${pub[@]}" pub get; }

do_format() {
  local name_args=() pattern
  for pattern in "${generated[@]}"; do name_args+=(! -name "$pattern"); done
  local files=()
  while IFS= read -r -d '' f; do files+=("$f"); done < <(
    find . \( -name .dart_tool -o -name .claude -o -name .git -o -name .fvm -o -name .pub-cache \
      -o -path ./build -o -path './packages/*/build' \) -prune \
      -o -type f -name '*.dart' "${name_args[@]}" -print0 | sort -z
  )
  if ((${#files[@]} == 0)); then
    echo "Brak plików .dart." >"$logdir/format.note"
    return 0
  fi
  "$DART" format --output=none --set-exit-if-changed "${files[@]}"
}

do_analyze() {
  if ((any_flutter)); then
    "$FLUTTER" analyze --no-pub --fatal-infos --fatal-warnings
  else
    "$DART" analyze --fatal-infos --fatal-warnings
  fi
}

exclude_tags=()
((live)) || exclude_tags+=(live live-e2e)
((golden)) || exclude_tags+=(golden)

do_test() {
  local id=$1 pkg=$2
  cd "$pkg" || return 1
  local args=(--reporter expanded)
  if ((${#exclude_tags[@]})); then
    args+=(--exclude-tags "$(IFS=,; echo "${exclude_tags[*]}")")
  fi
  # Testy na żywo pakietów Darta używają tych samych kont, a serwer liczy limity żądań
  # i subskrypcji na użytkownika i adres: równoległe pliki zabierają je sobie nawzajem.
  if ((live)) && ! is_flutter_pkg .; then args+=(--concurrency 1); fi
  local rc flutter_done=0
  if is_flutter_pkg .; then
    "$FLUTTER" test --no-pub "${args[@]}"
    rc=$?
    # Telefony i macOS rysują Impellerem, a testy domyślnie Skią: różnice (np. linie
    # o szerokości 0) widać tylko tak. Goldeny są ze Skii.
    if ((rc == 0)) && [[ "$pkg" == . ]]; then
      "$FLUTTER" test --no-pub --enable-impeller --exclude-tags golden,live,live-e2e test/preview
      rc=$?
    fi
    flutter_done=1
  elif command -v flock >/dev/null; then
    # Testy dartowe pakietów workspace dzielą plik .dart_tool/native_assets.yaml (mapowanie
    # bibliotek z hooków, np. sqlite3 w rc_data i boring w rc_e2ee). Równoległe `dart test`
    # nadpisują go sobie nawzajem, więc idą po kolei (czas kroku obejmuje czekanie).
    flock "$logdir/dart-test.lock" "$DART" test "${args[@]}"
  else
    "$DART" test "${args[@]}"
  fi
  ((flutter_done)) || rc=$?
  # 79: żaden test nie pasuje do filtrów (np. wszystkie mają tag live).
  if ((rc == 79)); then
    echo "brak testów po filtrach tagów" >"$logdir/$id.note"
    return 0
  fi
  return "$rc"
}

add_step pub "pub get (${pub[0]##*/})"
add_step format "format"
add_step analyze "analyze"
test_ids=()
for i in "${!packages[@]}"; do
  pkg=${packages[$i]}
  if is_flutter_pkg "$pkg"; then kind=flutter; else kind=dart; fi
  label="test $(pkg_name "$pkg")"
  [[ "$pkg" != . ]] && label+=" ($pkg)"
  add_step "test$i" "$label [$kind]"
  test_ids+=("test$i")
done

echo "flutchat check: ${#packages[@]} pakiet(y), pomijane tagi: ${exclude_tags[*]:-brak}"

run_step pub do_pub_get
pub_rc=$?

run_step format do_format &
pids+=($!)
if ((pub_rc == 0)); then
  run_step analyze do_analyze &
  pids+=($!)
  for i in "${!packages[@]}"; do
    pkg=${packages[$i]}
    if [[ -d "$pkg/test" ]]; then
      run_step "test$i" do_test "test$i" "$pkg" &
      pids+=($!)
    else
      skip_step "test$i" "brak katalogu test/"
    fi
  done
else
  skip_step analyze "pub get nie powiódł się"
  for id in "${test_ids[@]}"; do skip_step "$id" "pub get nie powiódł się"; done
fi
for p in "${pids[@]}"; do wait "$p"; done
pids=()

# --- Podsumowanie ------------------------------------------------------------

fmt_time() {
  local us=$1
  printf '%d.%d s' $((us / 1000000)) $((us / 100000 % 10))
}

failed=()
width=4
for label in "${step_labels[@]}"; do ((${#label} > width)) && width=${#label}; done
echo
printf "%-${width}s  %-6s  %8s  %s\n" krok wynik czas uwagi
for i in "${!step_ids[@]}"; do
  id=${step_ids[$i]}
  rc=$(cat "$logdir/$id.rc" 2>/dev/null || echo brak)
  case "$rc" in
    0) result=OK ;;
    skip) result=POMIN. ;;
    *) result=BŁĄD; failed+=("$i") ;;
  esac
  note=""
  [[ -f "$logdir/$id.note" ]] && note=$(<"$logdir/$id.note")
  [[ "$rc" != 0 && "$rc" != skip ]] && note="kod $rc${note:+; $note}"
  # printf liczy bajty, więc „BŁĄD” (6 bajtów) wyrównujemy ręcznie.
  printf "%-${width}s  %s%*s  %8s  %s\n" "${step_labels[$i]}" "$result" \
    $((6 - ${#result})) "" "$(fmt_time "$(cat "$logdir/$id.time" 2>/dev/null || echo 0)")" "$note"
done

for i in "${failed[@]}"; do
  echo
  echo "===== ${step_labels[$i]}: pełny log ====="
  cat "$logdir/${step_ids[$i]}.log"
done

if ((${#failed[@]})); then
  echo
  echo "BŁĄD: nieudane kroki: $(for i in "${failed[@]}"; do printf '%s; ' "${step_labels[$i]}"; done)"
  exit 1
fi
# Krok pominięty z powodu awarii innego kroku jest już policzony jako błąd.
echo
echo "OK: wszystkie kroki przeszły."
exit 0
