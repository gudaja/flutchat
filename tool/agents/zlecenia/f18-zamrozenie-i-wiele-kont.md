# f18-zamrozenie-i-wiele-kont: zamrożenie aplikacji na Linuksie i próby na żywo wielu kont

Kod wielu kont napisał inny agent (`docs/raporty/f15-wiele-serwerow.md`). Nie zakładaj, że raport ma rację: sprawdzaj kod i działającą aplikację.
Serwery: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych), `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`),
`http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń.

1. **Zamrożenie (najważniejsze).** Dwa razy, z dwoma kontami i po wzmiance przysłanej przez REST, okno przestało reagować: 0% CPU, główny wątek na futeksie, izolat nie odpowiadał na VM service,
   gniazdo konta w tle miało nieodczytane dane. Przyczyna nieznana. Ustal ją albo pokaż, czego na pewno nie dotyczy.
   - Raport podejrzewa osobny odtwarzacz `media_kit` na konto. To nieprawda: `KitSoundPlayer._player` jest statyczny. Sprawdź za to współbieżne `play()` na jednym odtwarzaczu (dwa konta naraz: kilka `configurePlayer`,
     `setVolume` i `open` w przeplocie), wywołania zwrotne mpv do Darta, brak serwera dźwięku na Xvfb oraz inne wtyczki wołane z głównego wątku: magazyn haseł (synchroniczne libsecret), zasobnik, powiadomienia, okno.
   - Powtarzaj automatycznie: skrypt z seriami wzmianek do obu kont naraz i strażnikiem, który co sekundę pyta aplikację o odpowiedź, a po 10 s ciszy sam zapisuje stosy wszystkich wątków (`gdb -p … -batch -ex 'thread apply all bt'`
     albo `eu-stack`). gdb podłączaj dopiero po zamrożeniu, bo praca pod nim od początku zmienia czasy. Porównaj przebiegi z dźwiękiem i bez, z działającym i martwym serwerem dźwięku, z jednym i dwoma kontami.
     Narzędzi, których brakuje, nie instaluj z `sudo`; opisz, czego zabrakło.
   - Znaleziona przyczyna: najmniejsza poprawka i test, który bez niej nie przechodzi (jeśli się da), potem co najmniej tyle przebiegów co przed poprawką. Bez odtworzenia: zapisz liczbę prób i warunki, nie pisz „naprawione”.
     Przeplot dźwięków na jednym odtwarzaczu popraw także wtedy, gdy nie jest przyczyną, o ile jest prawdziwym błędem.
2. **Próby na żywo, których f15 nie zrobił:**
   - web w Chrome: dwa konta, adresy z `?konto=`, „wstecz” i „dalej” między kontami, odświeżenie strony, link do pokoju drugiego konta, wylogowanie jednego;
   - utrata sieci jednego serwera (pośrednik zrywający połączenia): znak na pasku, drugie konto działa, powrót;
   - przełączenie i wylogowanie w trakcie: wysyłki dużego pliku, nagrywania głosu, rozmowy wideo, pierwszej synchronizacji;
   - dwa konta tego samego serwera w tym samym pokoju; odrzucony token konta w tle i aktywnego, także po resecie kluczy E2EE (komunikat o resecie, nie o wygaśnięciu);
   - motyw osobny dla serwera: przełączanie, restart, web;
   - okno 320 px, tekst 200%, obsługa samą klawiaturą.

Zakres plików: `lib/src/{session,app,notifications,desktop,links}/**`, `packages/rc_ui` tylko pasek serwerów, ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany.
Równolegle inni pracują nad: uprawnieniami, E2EE, panelami pokoju, menu pokoju (f17) oraz polem wiadomości i szkicami.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f18-zamrozenie-i-wiele-kont.md`: przyczyna zamrożenia albo wykluczenia z liczbą prób, tabela prób na żywo z wynikiem, znalezione i poprawione błędy, czego nie sprawdzono.
