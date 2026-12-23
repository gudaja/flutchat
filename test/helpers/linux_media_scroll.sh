#!/usr/bin/env bash
# Jedna seria dla strażnika (linux_freeze_watch.py --action): otwiera pierwszy pokój z listy,
# przewija oś z filmami do góry i z powrotem (każdy film, który postoi na ekranie, tworzy
# odtwarzacz pierwszej klatki), potem odtwarza i wstrzymuje ostatni film na dole osi.
# Współrzędne dla okna 1280x720 (układ szeroki). Ekran z DISPLAY.
#
#   test/helpers/linux_media_scroll.sh [KROKI_W_GÓRĘ] [FIFO_SESJI]
#
# Z FIFO_SESJI (KATALOG/ctl z linux_live_session.sh, SOUND_SERVER=pipewire) seria zaczyna się przy
# działającym serwerze dźwięku, a zatrzymuje go (SIGSTOP) sekundę po starcie odtwarzania.
set -u
up=${1:-6}
ctl=${2:-}
[[ -n $ctl ]] && echo sound-cont >"$ctl"
X() { xdotool "$@"; }
X mousemove 100 144 click 1
sleep 2
X mousemove 780 380
for _ in $(seq "$up"); do X click --repeat 5 --delay 30 4; sleep 0.8; done
for _ in $(seq "$up"); do X click --repeat 5 --delay 30 5; sleep 0.8; done
X click --repeat 30 --delay 10 5
sleep 1.5
# Odtwórz ostatni film (przycisk pod obrazem przy dole osi), po chwili wstrzymaj.
X mousemove 367 427 click 1
if [[ -n $ctl ]]; then
  sleep 1; echo sound-stop >"$ctl"; sleep 2
else
  sleep 3
fi
X mousemove 367 427 click 1
# Jeszcze raz przewinięcie: nowe odtwarzacze pierwszej klatki przy zatrzymanym serwerze.
X click --repeat 5 --delay 30 4; sleep 1; X click --repeat 30 --delay 10 5
