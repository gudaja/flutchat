# f10-ekrany-e2ee: ekrany szyfrowania end-to-end

Logika działa i jest sprawdzona z oryginalnym klientem, brakuje ekranów. Najpierw przeczytaj `docs/raporty/f8-e2ee-synchronizacja.md` (tabela stanów, teksty, API
`E2eeCubit`, `Message.e2e`, `sendBlock`), `docs/raporty/f8-przeglad.md` (zmiany po przeglądzie, obowiązują zamiast f8), `docs/raporty/f6-e2ee.md`, `docs/design/ekrany.md`.
Wzór kodu i testów: `lib/src/room_info/**`, `lib/src/room_create/**` i ich testy. Wygląd i zachowanie jak w oryginalnym Rocket.Chat 9.1.2 (kod publicznego repo, `apps/meteor/client`).

Do zrobienia (pozycje E2E-01…E2E-05 z `docs/BACKLOG.md`):
1. **Hasło szyfrowania:** baner nad listą pokoi i okna: „zapisz hasło” (pokazane raz, kopiowanie, potwierdzenie zapisania), „wpisz hasło” (błędne hasło, reset kluczy
   z ostrzeżeniem o skutkach), błąd z ponowieniem. Wszystkie stany `E2eeStatus` i `E2eeFailure`. Wejście w te okna także z menu konta albo preferencji (zmiana hasła, reset).
   Gdy magazyn kluczy nie jest trwały (brak systemowego magazynu haseł), powiedz to użytkownikowi; `E2eeCubit` trzeba o tę informację rozszerzyć.
2. **Pokój:** znak szyfrowania w nagłówku i na liście pokoi, włączanie i wyłączanie szyfrowania z oknem potwierdzenia (tylko z uprawnieniami i ustawieniami serwera),
   prośba o klucz i stan oczekiwania na klucz, nieczytelny pokój bez hasła (jak ekrany „enter password” i „waiting for keys” oryginału).
3. **Wiadomości:** treść dla każdego stanu `E2eMessageState`, ikona zaszyfrowanej wiadomości, cytaty, edycja zablokowana tam, gdzie rzuca `RcE2eBlockedException`.
   Wiadomość czekająca lub odrzucona z powodem `sendBlock`: tekst powodu, „Ponów”, „Odrzuć”. „Wyślij bez szyfrowania” wyłącznie dla `encryptionDisabled`, z potwierdzeniem.
4. **Pliki:** obrazy, audio, wideo i zwykłe pliki z szyfrowanego pokoju w wiadomości, w galerii i w panelu plików; pobranie zapisuje plik odszyfrowany.
5. **Pokoje i dyskusje:** w szyfrowanym pokoju pole pierwszej wiadomości przy tworzeniu dyskusji jest wyłączone jak w oryginale; tworzenie pokoju i rozmowy z przełącznikiem szyfrowania.
6. **Wylogowanie:** ostrzeżenie, gdy hasło szyfrowania nie jest jeszcze zapisane (`savePassword`) albo są niewysłane wiadomości (w każdym pokoju, nie tylko szyfrowanym);
   nic nie ginie bez pytania.

Zasady: teksty tylko przez l10n (pl i en, grupy kluczy oddzielone pustą linią, metadane w jednej linii, po zmianie `flutter gen-l10n`); kolory, rozmiary i ikony tylko
z motywu; klawiatura (Tab, Enter, Esc), etykiety dla czytników, tekst 200%, szerokości od 320 px. Testy widżetów dla każdego stanu, goldeny jak w sąsiednich katalogach
(5 motywów, komputer i dotyk). Hasła szyfrowania nie trafiają do logów, adresów, `toString()` ani zrzutów.

Sprawdź na żywo w działającej aplikacji na Xvfb z serwerem E2EE (osobna instancja, `http://localhost:3100`, dostęp opisuje raport f8; główny serwer testowy zostaw w spokoju):
nowe konto → hasło → szyfrowany pokój → wiadomość i plik w obie strony z oryginalnym klientem web w przeglądarce; drugie urządzenie z hasłem; reset; restart aplikacji bez sieci.
W raporcie napisz przy każdej pozycji E2E-0x, co dokładnie potwierdzono na żywo, a co tylko testem.

Zakres plików: `lib/src/e2ee/**`, nowy katalog ekranów w nim, wstawki w `lib/src/room/**`, `lib/src/rooms/**`, `lib/src/room_create/**`, `lib/src/message_lists/discussion_dialog.dart`,
menu konta, ich testy, `lib/l10n/app_*.arb`. We wspólnych plikach (`room_page.dart`, `room_timeline.dart`, `composer_bar.dart`, `rooms_shell.dart`, `session/account.dart`, `app/**`)
tylko najmniejsze wstawki, bo równolegle zmieniają je inni. Nie ruszaj `lib/src/login/**`, `lib/src/links/**`, `lib/src/profile/**`, `lib/src/uikit/**`. Bez nowych zależności.
Commituj po każdym punkcie. `tool/check.sh --live` przechodzi. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f10-ekrany-e2ee.md`: co działa i jak sprawdzono, wstawki we wspólnych plikach, czego nie zrobiono.
