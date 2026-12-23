# f8-przeglad: niezależny przegląd szyfrowania w synchronizacji, bazie i koncie

Kod napisał inny agent (opis: `docs/raporty/f8-e2ee-synchronizacja.md`; zmiany: commit scalający „Szyfrowanie end-to-end w synchronizacji, bazie i koncie”,
jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 i żywy serwer z E2EE (`http://localhost:3100`, dane
w `~/flutchat-agents/serwer-e2e/.env`: czytaj zmienne, nie wypisuj; instancja jednorazowa, kontenerów nie zatrzymuj ani nie usuwaj).

Szukaj prawdziwych błędów, nie stylu:
- **Jawna treść na serwer:** każda droga wysyłki z pokoju szyfrowanego albo zmieniającego stan w trakcie: wiadomość, edycja, wątek, „wyślij też na kanał”,
  cytat, plik (nazwa, typ, opis, miniatura), szkic, komendy `/`, przekazanie wiadomości, dyskusja z wiadomości, odpowiedź z powiadomienia, wskaźnik pisania,
  ponowienie, kolejka po restarcie, stara baza sprzed migracji. Serwer, który kłamie `encrypted: false`, usuwa `e2eKeyId` albo odsyła inny pokój.
- **Utrata danych:** odrzucony token usuwa klucze E2E: czy pojedyncze fałszywe 401 (proxy, restart serwera, przerwa techniczna, inny punkt API, limit prób 2FA)
  potrafi skasować jedyną kopię klucza lub hasła, którego użytkownik jeszcze nie zapisał (`savePassword`)? Oceń i popraw. To samo: brak Secret Service, błąd
  zapisu magazynu, dwa uruchomienia naraz, wylogowanie z niewysłanymi wiadomościami, reset kluczy na innym urządzeniu.
- **Migracja bazy v1→v3 i v2→v3** na bazie z danymi, przerwana w połowie, na web (OPFS i IndexedDB, jeśli da się uruchomić), powrót do starszej wersji.
- **Ponowne odszyfrowanie:** wyścig z edycją, usunięciem, reakcją, nowszą wersją z serwera; brak skoku osi; 20 000 szyfrowanych wierszy bez klucza: czas,
  liczba poleceń bazy, blokowanie interfejsu, pętla przy ciągle zmieniającej się subskrypcji.
- **Zwykłe pokoje bez E2EE nie mogą zwolnić ani zmienić zachowania.** Serwer bez `E2E_Enable`: zero zapytań `e2e.*`, także po zmianie ustawień i zmianie konta.
- **Pliki:** skrót sprawdzany przed oddaniem treści, plik częściowy usuwany, pamięć podręczna nie trzyma jawnej treści na dysku, nazwa z metadanych nie wychodzi
  poza katalog, ponowienie po stanie niepewnym nie tworzy duplikatu.
- **Powiadomienia i podgląd listy pokoi:** ukryta treść zostaje ukryta, brak treści w logach i `toString`.
- **Znany błąd sprzed zmian:** testy losowe `rc_data` z `RC_SEEDS=2908-2908` padają (lokalna wiadomość, której serwer nie ma). Znajdź przyczynę i popraw albo
  udowodnij, że to błąd testu; potem puść inny zakres ziaren (do około minuty na przebieg, przebiegi rozłączne równolegle).
- **Testy:** czy atrapy zachowują się jak prawdziwy serwer i `E2eClient`; dopisz brakujące scenariusze, powtórz `live-e2e`.

Zakres plików: `packages/rc_data/**`, `packages/rc_e2ee/**`, bloki E2EE w `rc_core`, `rc_rest`, `rc_realtime`, `lib/src/e2ee/**`, `lib/src/media/**`,
`lib/src/session/open_account.dart`, `lib/src/session/account.dart` (najmniejsze zmiany, inni też je edytują) i ich testy. Nic poza tym. Bez nowych zależności.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` z `RC_E2E_*` przechodzi.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f8-przeglad.md`: znalezione, poprawione, odrzucone i dlaczego, zmiany dla autora ekranów, ryzyka dla użytkownika aplikacji.
