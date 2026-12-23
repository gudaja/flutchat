#!/usr/bin/env bash
# Zlecanie zadań agentom na drugim komputerze (SSH). Host: AGENT_HOST albo plik lokalne.env.
#   zlec.sh start <nazwa> [gałąź-bazowa=bieżąca] [model=opus] [max-tur=120]   treść: zlecenia/<nazwa>.md
#   zlec.sh wznow <nazwa> [model=opus] [max-tur=80]   ta sama sesja i worktree (po braku sieci albo tur)
#   zlec.sh stan                 co działa i ostatnie linie logów
#   zlec.sh log <nazwa>          cały log
#   zlec.sh pobierz <nazwa>      gałąź pc2/<nazwa> do lokalnego repo (przez SSH)
# Gałąź bazowa musi być wypchnięta na origin. Agent sam nic nie wypycha.
set -euo pipefail
cd "$(dirname "$0")"
[ -n "${AGENT_HOST:-}" ] || [ ! -f lokalne.env ] || . ./lokalne.env
H=${AGENT_HOST:?ustaw AGENT_HOST albo utwórz tool/agents/lokalne.env}; R=flutchat-agents
S() { ssh -o BatchMode=yes "$H" "$@"; }
N=${2:-}
[ -z "$N" ] || [[ $N =~ ^[a-z0-9-]+$ ]] || { echo "Nazwa: tylko a-z, 0-9 i -" >&2; exit 2; }
case "${1:-}" in
  start)
    B=${3:-$(git branch --show-current)} M=${4:-opus} T=${5:-120}
    [ -f "zlecenia/$N.md" ] || { echo "Brak zlecenia zlecenia/$N.md" >&2; exit 1; }
    git fetch -q origin "$B"
    SHA=$(git rev-parse FETCH_HEAD)
    git merge-base --is-ancestor "$B" "$SHA" || { echo "Gałąź $B ma commity spoza origin/$B: najpierw push" >&2; exit 1; }
    S "mkdir -p $R/{bin,wt,logi,zlecenia}; [ -d $R/repo ] || GIT_TERMINAL_PROMPT=0 git clone -q $(git remote get-url origin) $R/repo"
    rsync -a przebieg.sh ustawienia.json "$H:$R/bin/"
    { cat zlecenia/wspolne.md; printf '\nWorktree: ~/%s/wt/%s, gałąź pc2/%s, nazwa zadania: %s.\n\n' "$R" "$N" "$N" "$N"; cat "zlecenia/$N.md"; } | S "cat > $R/zlecenia/$N.md"
    S "set -e; cd $R/repo; git fetch -q origin; git worktree add -q -b pc2/$N ../wt/$N $SHA; : > ../logi/$N.log
       tmux new-session -d -s flutchat-$N \"\$HOME/$R/bin/przebieg.sh $N $M $T $SHA\""
    echo "Uruchomiono $N na $H ($M, do $T tur, baza $B ${SHA:0:7})" ;;
  wznow)
    M=${3:-opus} T=${4:-80}
    rsync -a przebieg.sh ustawienia.json "$H:$R/bin/"
    S "tmux new-session -d -s flutchat-$N \"\$HOME/$R/bin/przebieg.sh $N $M $T wznow\""
    echo "Wznowiono $N na $H ($M, do $T tur)" ;;
  stan) S "tmux ls 2>/dev/null | grep ^flutchat- || echo 'żaden agent nie działa'; cd $R/logi && for l in *.log; do echo \"[\$l] \$(tail -1 \$l | cut -c1-160)\"; done" ;;
  log) S "cat $R/logi/$N.log" ;;
  pobierz) git fetch "$H:$R/repo" "pc2/$N:pc2/$N"; git log --oneline "HEAD..pc2/$N" ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
