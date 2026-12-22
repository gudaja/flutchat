#!/usr/bin/env bash
# Obsługa testowego Rocket.Chat. RC_SSH=<host> uruchamia docker na zdalnej maszynie ;
# domyślnie wartość z .env, a RC_SSH= (puste) oznacza lokalnie.
set -euo pipefail
cd "$(dirname "$0")"
[ -f .env ] || { echo "Brak .env: cp .env.example .env i uzupełnij" >&2; exit 1; }
_ssh=${RC_SSH-z-pliku}
set -a; . ./.env; set +a
[ "$_ssh" = z-pliku ] || RC_SSH=$_ssh
RC_SSH=${RC_SSH-}
REMOTE_DIR=flutchat-server

dc() {
  if [ -n "$RC_SSH" ]; then
    ssh -o BatchMode=yes "$RC_SSH" "cd $REMOTE_DIR && docker compose $(printf '%q ' "$@")"
  else
    docker compose "$@"
  fi
}
wait_ready() {
  for _ in $(seq 1 60); do
    curl -sf -m 3 "$ROOT_URL/api/info" >/dev/null && { echo "Gotowy: $ROOT_URL"; return; }
    sleep 2
  done
  echo "Serwer nie odpowiada po 120 s; zobacz: ./rc.sh logs" >&2; exit 1
}
case "${1:-}" in
  up)
    if [ -n "$RC_SSH" ]; then rsync -a compose.yml .env "$RC_SSH:$REMOTE_DIR/"; fi
    dc up -d; wait_ready ;;
  seed)   python3 seed.py ;;
  status) dc ps; curl -sf -m 5 "$ROOT_URL/api/info" | head -c 200; echo ;;
  logs)   dc logs --tail "${2:-100}" rocketchat ;;
  stop)   dc stop ;;
  reset)  # kasuje bazę testową
    [ "${2:-}" = --yes ] || { echo "To usuwa całą bazę testową. Użyj: ./rc.sh reset --yes" >&2; exit 1; }
    dc down -v ;;
  *) echo "Użycie: ./rc.sh up|seed|status|logs [n]|stop|reset --yes" >&2; exit 2 ;;
esac
