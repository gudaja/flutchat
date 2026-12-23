# f24-dostepnosc-i-rtl: czytnik ekranu, kontrast i interfejs od prawej do lewej

Serwery: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych), `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy,
`~/flutchat-agents/serwer-f11/.env`). Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń.
Narzędzia prób: `test/helpers/linux_live_session.sh` (także `TEXT_SCALE`), `rc_fixture.py`, `docs/raporty/f20-proby-na-zywo/`. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer. Oryginalny klient web 9.1.2 jest wzorem zachowania.

1. **A11Y-01, komplet.** Przejdź wszystkie ekrany (wejście, lista pokoi, rozmowa, wątek, panele, okna, preferencje, konto, katalog, szukanie, wiele kont) i sprawdź drzewo semantyki: nazwa, rola, stan i kolejność czytania; brak elementów bez nazwy
   i podwójnego czytania; nowe wiadomości, błędy i postęp ogłaszane raz i nie za często. Napisz test, który przechodzi po ekranach i zatrzymuje przyciski bez etykiety. Na żywo sprawdź przez AT-SPI na Linuksie (własna szyna sesji) i drzewo dostępności Chrome.
2. **A11Y-05.** Kontrast według WCAG 2.2 AA liczony testem z tokenów każdego z motywów (tekst 4,5:1, duży tekst i elementy sterujące 3:1, pierścień fokusu 3:1). Wartości palety oryginału zmieniaj tylko w motywie wysokiego kontrastu; w pozostałych
   odstępstwa oryginału wypisz w raporcie. `disableAnimations` wyłącza przejścia, migotanie i przewijanie z animacją. Cele dotykowe co najmniej 24×24, na dotyku 48×48, chyba że oryginał ma mniejsze: wtedy powiększ obszar trafienia, nie wygląd.
3. **I18N-03.** Interfejs od prawej do lewej: `EdgeInsetsDirectional`, `AlignmentDirectional`, `start`/`end`, ikony kierunkowe odbite tylko tam, gdzie trzeba (strzałki, odpowiedz, wyślij; nie: odtwarzanie, logo, zegar), szuflada i panele po właściwej
   stronie, gesty, strzałki na klawiaturze, paski i pasek serwerów. Kierunek każdego akapitu wiadomości z pierwszego silnego znaku (jak `dir="auto"` w oryginale), kod i adresy zawsze od lewej, poprawne wstawki LTR w nazwach. Test architektury ma
   zatrzymywać nowe `EdgeInsets.only(left/right)`, `Alignment.centerLeft` i podobne poza wyjątkami z uzasadnieniem. Tłumaczeń nie dodawaj: kierunek ustaw w testach i ukrytym przełączniku trybu debug. Goldeny RTL głównych ekranów w motywie jasnym i ciemnym.
4. **NAP-41.** Pasek hasła szyfrowania przy 320 px i tekście 200% da się zwinąć i nie zabiera trzeciej części okna; okno wylogowania przy kilku kontach podaje, które konto.

Zakres plików: `packages/rc_ui/**`, `lib/src/**` (zmiany kierunku i semantyki, bez zmian logiki), testy, `lib/l10n/app_*.arb`. Równolegle inni pracują nad archiwum i szukaniem (`packages/rc_data`, `lib/src/local_search`, `lib/src/media`, menu konta)
oraz drobnymi naprawami (`lib/src/room`, `lib/src/voice`): w tych plikach rób małe, miejscowe zmiany, nie przenoś i nie formatuj kodu, którego nie zmieniasz.
Wygląd od lewej do prawej ma się nie zmienić: istniejące goldeny zostają takie same poza miejscami, które opiszesz.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f24-dostepnosc-i-rtl.md`: tabela ekranów z wynikiem, znalezione i poprawione błędy, tabela kontrastu z odstępstwami oryginału, zrzuty opisane słowami, co można odhaczyć, czego nie sprawdzono.
