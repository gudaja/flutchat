#!/bin/bash
# użycie: rc.sh [user|admin] METODA ścieżka [json]
set -a; . "${RC_ENV:?plik .env serwera testowego}"; set +a
B=http://127.0.0.1:3200
who=$1; shift
tokf=${F14_TOKDIR:-.}/.tok-$who
if [ ! -s "$tokf" ]; then
  if [ "$who" = admin ]; then u=$RC_ADMIN_USER; p=$RC_ADMIN_PASSWORD; else u=$who; p=$RC_TEST_PASSWORD; fi
  curl -s $B/api/v1/login -H 'content-type: application/json' -d "{\"user\":\"$u\",\"password\":\"$p\"}" | python3 -c 'import sys,json;d=json.load(sys.stdin)["data"];print(d["userId"],d["authToken"])' > $tokf
  chmod 600 $tokf
fi
read uid tok < $tokf
m=$1; p=$2; shift 2
if [ -n "$1" ]; then curl -s -X $m "$B$p" -H "X-User-Id: $uid" -H "X-Auth-Token: $tok" -H 'content-type: application/json' -d "$1"
else curl -s -X $m "$B$p" -H "X-User-Id: $uid" -H "X-Auth-Token: $tok"; fi
