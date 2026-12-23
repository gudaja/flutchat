#!/usr/bin/env bash
# Sprawdzenie na żywo (web): nagranie przez record_web w Chrome bez okna ze sztucznym
# mikrofonem, odczyt adresu blob: (voice_files_web.dart) i jego zwolnienie.
#
#   flutter build web -t test/helpers/web_voice_app.dart -o build/web_voice
#   test/helpers/web_voice_check.sh
#
# Wymaga google-chrome (albo CHROME=…) i python3. Strona idzie z 127.0.0.1 (bezpieczny
# kontekst, więc getUserMedia działa bez https).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
site="$root/build/web_voice"
chrome=${CHROME:-google-chrome}
[[ -f "$site/index.html" ]] || { echo "brak $site (zbuduj aplikację testową)"; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/f7-webvoice.XXXXXX")
port=$((20000 + RANDOM % 20000))

python3 -I -m http.server "$port" --bind 127.0.0.1 --directory "$site" >"$work/http.log" 2>&1 &
server=$!
cleanup() {
  kill "$server" 2>/dev/null
  if [[ -n ${browser:-} ]]; then kill "$browser" 2>/dev/null; wait "$browser" 2>/dev/null; fi
  rm -rf "$work"
}
trap cleanup EXIT
sleep 1

"$chrome" --headless=new --no-first-run --no-default-browser-check \
  --user-data-dir="$work/profile" --use-fake-device-for-media-stream \
  --use-fake-ui-for-media-stream --autoplay-policy=no-user-gesture-required \
  "http://127.0.0.1:$port/" >"$work/chrome.log" 2>&1 &
browser=$!

end=$((SECONDS + 90))
until grep -q 'GET /result' "$work/http.log"; do
  ((SECONDS < end)) || { echo "BŁĄD brak wyniku"; tail -5 "$work/chrome.log"; exit 1; }
  sleep 0.5
done
line=$(grep -o 'GET /result?[^ ]*' "$work/http.log" | head -1)
query=${line#GET /result?}
echo "wynik: $query"
fail=0
check() { if [[ "&$query&" == *"&$1&"* ]]; then echo "OK   $2"; else echo "BŁĄD $2"; fail=1; fi; }
check "step=recording" "nagrywanie ruszyło (zgoda sztucznego mikrofonu)"
check "problemAfterStop=null" "zatrzymanie bez problemu"
check "mime=audio%2Fwebm" "format webm/opus"
check "head=1a45dfa3" "nagłówek EBML (plik webm)"
check "blobUrls=1" "jeden adres blob: z nagrania"
check "blobRevoked=true" "adres blob: zwolniony po odczycie"
check "afterCancel=idle" "przerwanie wraca do początku"
bytes=$(sed -n 's/.*bytes=\([0-9]*\).*/\1/p' <<<"$query")
if [[ -n "$bytes" ]] && ((bytes > 1000)); then echo "OK   rozmiar $bytes B"; else echo "BŁĄD rozmiar: ${bytes:-brak}"; fail=1; fi
exit $fail
