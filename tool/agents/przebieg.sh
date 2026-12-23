#!/usr/bin/env bash
# Działa na komputerze agentów w tmux (uruchamia go zlec.sh): agent -> ewentualne wznowienie -> testy -> jedna naprawa -> testy.
# przebieg.sh <nazwa> <model> <max-tur> <commit-bazowy|wznow>   wznow: ostatnia sesja zadania, ten sam worktree
set -u
N=$1 M=$2 T=$3 BASE=$4
A=~/flutchat-agents W=$A/wt/$N L=$A/logi/$N.log SID=
export PATH=$HOME/.local/bin:$HOME/fvm/versions/3.50.3/bin:$PATH
cd "$W" || exit 1
if [ "$BASE" = wznow ]; then
  BASE=$(git merge-base HEAD origin/rozwoj) || exit 1
  SID=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["session_id"])' "$(find "$A/logi" -name "$N.*.json" -size +0 -printf '%T@ %p\n' | sort -rn | head -n 1 | cut -d' ' -f2-)") || exit 1
  sed -i 's/^KONIEC/(wcześniej) KONIEC/' "$L"
fi

# Po ostatniej turze `claude -p` czeka na polecenia zostawione w tle (np. uruchomioną aplikację), czasem bez końca.
# Gdy sesja nic nie zapisała od 20 minut (pojedyncze polecenie trwa najwyżej 10), kończymy tylko jej procesy potomne.
potomne() { local p; for p in $(pgrep -P "$1"); do potomne "$p"; echo "$p"; done; }
pilnuj() {
  local pid=$1 sesje=$HOME/.claude/projects/$(pwd | tr -c 'a-zA-Z0-9\n' -)
  while kill -0 "$pid" 2>/dev/null; do
    sleep 10
    [ -n "$(find "$sesje" -name '*.jsonl' -mmin -20 2>/dev/null | head -1)" ] && continue
    [ -d "$sesje" ] || continue
    # Bez procesów potomnych zawisło zapytanie do modelu: kończymy sesję, `wznow` ją podejmie.
    local p; p=$(potomne "$pid")
    echo "(sesja bez postępu od 20 minut: kończę ${p:+procesy w tle }$(echo ${p:-$pid}))" >>"$L"
    kill ${p:-$pid} 2>/dev/null; sleep 60
  done
  wait "$pid"
}

krok() { # krok <etykieta> <tury> <plik promptu>
  local j=$A/logi/$N.$1.json args=()
  [ -n "$SID" ] && args=(--resume "$SID")
  echo "== $(date +%T) $1 (do $2 tur)" >>"$L"
  claude -p "${args[@]}" --model "$M" --max-turns "$2" --permission-mode acceptEdits \
    --settings "$A/bin/ustawienia.json" --output-format json <"$3" >"$j" 2>>"$L" &
  pilnuj $!
  SID=$(python3 - "$j" "$L" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    open(sys.argv[2], "a").write(f"(brak wyniku JSON: {e})\n"); sys.exit()
with open(sys.argv[2], "a") as log:
    log.write(f"{d.get('result') or ''}\n-- {d.get('subtype')}, tur {d.get('num_turns')}\n")
print(d.get("session_id", ""))
PY
)
}
zakonczone() { git log "$BASE..HEAD" --format=%s | grep -qE "^(NIE )?GOTOWE $N"; }
testy() {
  if [ -x tool/check.sh ]; then tool/check.sh >"$A/logi/$N.testy.txt" 2>&1
  else { flutter pub get && flutter analyze && flutter test; } >"$A/logi/$N.testy.txt" 2>&1; fi
  local e=$?; echo "== $(date +%T) testy: kod $e" >>"$L"; return $e
}

W2=60
if [ -n "$SID" ]; then W2=$T; else krok realizacja "$T" "$A/zlecenia/$N.md"; fi
if ! zakonczone && [ -n "$SID" ]; then
  echo "Kontynuuj $N od miejsca przerwania. Dokończ najważniejsze, zapisz raport i zrób commit GOTOWE $N albo NIE GOTOWE $N: powód." >"$A/zlecenia/$N.dalej.md"
  krok wznowienie "$W2" "$A/zlecenia/$N.dalej.md"
fi
testy; TE=$?
if [ $TE -ne 0 ] && [ -n "$SID" ]; then
  { echo "Testy po Twoim wyjściu nie przechodzą. Usuń przyczynę (bez osłabiania testów i lintów), uruchom je ponownie i zrób commit 'POPRAWKI $N'. Koniec wyniku:"
    tail -60 "$A/logi/$N.testy.txt"; } >"$A/zlecenia/$N.napraw.md"
  krok naprawa 40 "$A/zlecenia/$N.napraw.md"
  testy; TE=$?
fi
zakonczone && Z=tak || Z=nie
[ -z "$(git status --porcelain)" ] && C=tak || C=nie
echo "KONIEC $(date +%T) testy=$TE commit_koncowy=$Z czyste_drzewo=$C" >>"$L"
