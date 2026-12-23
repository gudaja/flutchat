# f8-e2ee-synchronizacja: szyfrowanie w synchronizacji, bazie i koncie (bez wyglądu)

Pakiet `rc_e2ee` jest gotowy i po przeglądzie (`docs/raporty/f6-e2ee.md`: „Plan podłączenia”; `docs/raporty/f6-e2ee-przeglad.md`: zmiany API i ryzyka, przeczytaj
oba w całości). Podłącz go tak, żeby zaszyfrowany pokój działał w `rc_data` jak zwykły. Zakres plików: `packages/rc_data/**`, `packages/rc_realtime/**`,
`packages/rc_core/**` i `packages/rc_rest/**` w potrzebnej części, nowe `lib/src/e2ee/**` (magazyn kluczy na `flutter_secure_storage`, cubit stanu E2EE), składanie konta
w `lib/src/session/**` najmniejszą zmianą. Nie ruszaj ekranów (`lib/src/room*`, `lib/src/preferences`, `lib/src/settings`, `lib/src/app`), `lib/l10n`, `packages/rc_ui`, `lib/src/links`,
`lib/src/voice`, `lib/src/external_login`: robią je inni. Potrzebne napisy pl/en i sposób podłączenia ekranów opisz w raporcie. Bez nowych zależności.

1. **Zdarzenia:** `e2ekeyRequest` w obie strony; surowe pola E2EE pokoi i subskrypcji z REST i DDP; kolejność pokój/subskrypcja bez znaczenia; po ponownym połączeniu
   stan odtworzony z serwera.
2. **Baza:** migracja z poprzedniej wersji schematu (test na bazie sprzed zmiany, z danymi); szyfrogram zostaje do ponowienia, powód nieodszyfrowania, brak
   klucza prywatnego i hasła w bazie. Odszyfrowana treść w lokalnej bazie jest jawna, tak jak zwykłe wiadomości: opisz to jako ryzyko (F-09).
3. **Odczyt:** historia, strumień, delta, wątki, okno skoku, listy (przypięte, gwiazdki, wzmianki, pliki), `lastMessage` listy pokoi, cytaty; ponowienie po otrzymaniu
   klucza bez skoku osi; edycje i usunięcia. Zwykłe pokoje nie mogą zwolnić (test liczby poleceń bazy i pomiar 1000 wiadomości przed i po).
4. **Wysyłka:** tekst, wątek, „wyślij też na kanał”, edycja, cytat, ponowienie po błędzie i kolejka offline (F-08): do serwera i logów nigdy jawna treść, także po
   restarcie aplikacji i gdy pokój zmieni stan szyfrowania, gdy wiadomość czeka w kolejce; blokady `E2eSendBlocked` jako osobne stany dostarczenia z powodem;
   `allowPlaintext`. Komendy `/` nie idą przez wysyłkę wiadomości. Bez podglądów linków z odszyfrowanego tekstu na serwerze.
5. **Pliki:** wysyłka przez istniejącą kolejkę wysyłek (`UploadsCubit`/`upload_manager` w `lib/src/media`: tam wolno najmniejszą zmianę) i odczyt przez `MediaLoader` i pobieranie;
   w pamięci podręcznej na dysku tylko szyfrogram; plik pokazany dopiero po sprawdzeniu skrótu; nazwa oczyszczona; duży plik bez trzymania w pamięci.
6. **Konto:** start po zalogowaniu i po restarcie, wylogowanie (klucze usunięte, także przy wylogowaniu przez serwer), wiele kont, brak secure context na webie, serwer
   z wyłączonym E2EE (żadnych zapytań `e2e.*`), powiadomienia lokalne (treść odszyfrowana tylko zgodnie z ustawieniem podglądu).

Serwer z E2EE: `http://localhost:3100`, dane w `~/flutchat-agents/serwer-e2e/.env` (czytaj zmienne, nie wypisuj; instancja jednorazowa, kontenerów nie zatrzymuj).
Testy `live-e2e` w `rc_data`: dwa konta przez całe `SyncedAccount` w obie strony, wejście nowego członka, rotacja, restart z bazą na dysku, zerwanie sieci z wiadomością
w kolejce, przechwycenie ruchu bez jawnej treści. Testy losowe synchronizacji (`RC_SEEDS`) muszą dalej przechodzić.
`tool/check.sh --live` z `RC_E2E_*` przechodzi. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f8-e2ee-synchronizacja.md` z opisem klas i stanów dla autora ekranów.
