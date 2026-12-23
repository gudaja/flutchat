# f9-ekrany-wejscia: ekrany przed wejściem na konto i linki systemowe

Logika jest gotowa i sprawdzona, brakuje ekranów. Najpierw przeczytaj: `docs/raporty/f7-linki-logowanie-nagrania.md` (klasy, teksty, plan podłączenia),
`docs/raporty/f7-przeglad.md` (zmiany w klasach, obowiązują zamiast f7), `docs/raporty/f5-profil.md` i `f5-profil-przeglad.md` (rejestracja, reset, zaproszenia),
`docs/design/ekrany.md`, a jako wzór stylu i testów `lib/src/login/**` i `test/login/**`. Wygląd jak w oryginalnym Rocket.Chat 9.1.2 (karta logowania, układ, odstępy).

Do zrobienia:
1. **KS-10/KS-11** na ekranie logowania: przyciski usług (ikona z `RcIcons`, etykieta), „inna metoda w przeglądarce”, stan oczekiwania z przerwaniem, 2FA tym samym
   polem co dziś, wybór nazwy użytkownika, wszystkie `ExternalLoginProblem`. Na web przyciski ukryte. Po zalogowaniu widać, na kogo zalogowano.
2. **KS-07 rejestracja** (wszystkie tryby serwera, pola własne, zasady hasła, wyniki `outcome`), **KS-08 reset hasła**; linki z karty logowania tylko wtedy, gdy
   serwer na to pozwala.
3. **KS-09 zaproszenia:** ekran przyjęcia zaproszenia (obcy serwer: pytanie z adresem; potem ważność, logowanie lub rejestracja z tokenem, dołączenie, przejście
   do pokoju, `banned`, `failed`). Tworzenie zaproszeń robi panel pokoju w innym zadaniu.
4. **SYS-04 linki:** `LinkQueueCubit` podłączony od zimnego startu w `main.dart`, `serversChanged`/`sessionChanged`, okna zgody dla bieżącego `state.prompt`
   (host z portem i podścieżką, punycode bez zamiany), przejście do pokoju, wiadomości i wątku, zaproszenie, logowanie linkiem, konferencja w przeglądarce, zły link.
   Link do pokoju na innym serwerze niż bieżący: dziś aplikacja ma jedno konto naraz, więc jasny komunikat zamiast cichego pominięcia.
5. **KS-12** baner wersji serwera (`ending`, `unsupported`, zamykany, tekst serwera z podpisanej listy, link tylko http/https) nad listą pokoi, jako osobny widżet.
6. **Pierwsza synchronizacja:** nowe konto, któremu nie uda się pierwsze pobranie danych, pokazuje dziś kręciołek bez końca. Ma być błąd z „Spróbuj ponownie”
   i „Wyloguj”.

Zasady: teksty tylko przez l10n (pl i en, grupy kluczy oddzielone pustą linią, metadane w jednej linii, po zmianie `flutter gen-l10n`); kolory, rozmiary i ikony tylko
z motywu; obsługa klawiatury (Tab, Enter, Esc), etykiety dla czytników, tekst powiększony 200%, szerokości od 320 px. Testy widżetów dla każdego stanu i goldeny jak
w `test/login` (5 motywów, komputer i dotyk). Sprawdź na żywo na Xvfb z serwerem testowym: rejestrację, reset, zaproszenie, link do pokoju z zimnego startu i z drugiej kopii
(ustawień serwera nie zmieniaj; założone konta testowe mają mieć nazwę `f9-…`). Zrzutów ekranu nie zapisuj w repo.

Zakres plików: `lib/src/login/**`, `lib/src/links/**`, `lib/src/external_login/**`, `lib/src/account_access/**`, `lib/src/server_support/**`, nowe katalogi ekranów,
ich testy, `lib/l10n/app_*.arb`. W `lib/main.dart`, `lib/src/app/{app,router,routes}.dart`, `lib/src/rooms/rooms_shell.dart` tylko najmniejsze wstawki: równolegle
zmieniają je inni i zostaną z nimi scalone. Nie ruszaj `lib/src/room/**`, `preferences`, `notifications`, pakietów `rc_data`, `rc_e2ee`. Bez nowych zależności.
Commituj po każdym punkcie. `tool/check.sh --live` przechodzi. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f9-ekrany-wejscia.md`: co działa i jak sprawdzono, wstawki we wspólnych plikach, czego nie zrobiono.
