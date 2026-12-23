# f21-odtwarzacz-i-konta: odtwarzacz w rozmowie nie może zamrozić aplikacji; konta przełączane w trakcie pracy

Najpierw przeczytaj `docs/raporty/f18-zamrozenie-i-wiele-kont.md` (przyczyna zamrożenia i sposób prób).
Serwery: `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`), `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł
i danych startowych). Zmienne czytaj, nie wypisuj. Zmienione uprawnienia i ustawienia od razu przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń.
Narzędzia prób są gotowe: `test/helpers/linux_live_session.sh`, `linux_freeze_watch.py`, `rc_fixture.py`, `flaky_proxy.py` oraz `docs/raporty/f20-proby-na-zywo/`. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

1. **NAP-38 (najważniejsze).** `_KitPlayback` w `lib/src/room/content/media_player.dart` tworzy `Player` w głównym izolacie, także dla samej pierwszej klatki filmu, który mignie na osi. Na Linuksie bez serwera dźwięku albo z zawieszonym
   (SIGSTOP) synchroniczne wywołania libmpv mogą zatrzymać cały interfejs. Odtwórz to strażnikiem: przewijanie pokoju z kilkoma filmami, odtworzenie filmu i nagrania głosowego, wariant bez serwera, z zatrzymanym i z działającym,
   oraz serwer zatrzymany dopiero w trakcie odtwarzania. Potem popraw. Obraz filmu wymaga tekstury w głównym izolacie, więc sprawdź najpierw prostsze drogi: pierwsza klatka bez wyjścia dźwięku (`ao=null`/`aid=no` ustawione
   PRZED utworzeniem rdzenia albo wyjścia), wyjście dźwięku wybierane po szybkim sprawdzeniu poza głównym izolatem, czy serwer odpowiada, wywołania asynchroniczne mpv zamiast synchronicznych, izolat dla samego dźwięku.
   Wymagania: dźwięk działa przy działającym serwerze, obraz idzie bez dźwięku, gdy serwera nie ma, a okno odpowiada w każdym wariancie. Podaj liczbę przebiegów przed poprawką i po niej.
   Sprawdź też wersję release (`flutter build linux --release`) i zachowanie dwóch izolatów z media_kit (`NativeReferenceHolder`).
2. **NAP-39.** Na żywo przełączenie konta i wylogowanie w trakcie: wysyłki dużego pliku (wolny pośrednik), nagrywania głosu (źródło dźwięku z własnego PipeWire, np. puste ujście z monitorem), rozmowy wideo, pierwszej synchronizacji
   dużego konta. Nic nie trafia na niewłaściwe konto, nie ginie po cichu i nie zostaje włączony mikrofon. Do tego: droga powrotu, gdy wszystkie konta mają wygasłą sesję; komunikat o resecie kluczy także dla konta w tle.
3. Okno 320 px i tekst 200% na żywo (menedżer okien nie jest potrzebny: ustaw rozmiar przez `xdotool windowsize` albo rozmiar ekranu Xvfb).

Zakres plików: `lib/src/room/content/**`, `lib/src/{session,app,notifications,voice,media,video_conf}/**`, ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany.
Równolegle inni pracują nad: lokalnym archiwum i szukaniem (`rc_data`, `rooms`, `profile`, `local_search`, oś rozmowy) oraz drobnymi poprawkami (f22).
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f21-odtwarzacz-i-konta.md`: przyczyna i poprawka, tabela przebiegów, próby na żywo z wynikiem, czego nie sprawdzono.
