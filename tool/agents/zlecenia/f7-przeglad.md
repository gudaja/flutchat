# f7-przeglad: niezależny przegląd linków, logowania zewnętrznego, wersji serwera i nagrań

Kod napisał inny agent (opis: `docs/raporty/f7-linki-logowanie-nagrania.md`; zmiany: commit scalający „Linki systemowe, logowanie zewnętrzne, wersja serwera
i nagrania głosowe (logika)”, jego `^1...^2`). Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła Rocket.Chat 9.1.2 i oficjalnej aplikacji mobilnej
(publiczne repozytoria), kod użytych wtyczek w pamięci podręcznej pub i żywy serwer testowy (dane z pliku `.env`: czytaj zmienne, nie wypisuj).

Szukaj prawdziwych błędów, nie stylu. Myśl jak autor złośliwej strony, która może otworzyć dowolny link, i jak złośliwy serwer:
- **Logowanie z linku (`rocketchat://auth`):** czy strona może zalogować ofiarę na konto atakującego albo podsunąć odpowiedź w trakcie trwającego logowania
  (także na innym serwerze, po anulowaniu, przy dwóch próbach naraz); czy zgoda mówi prawdę o hoście (punycode, port, `user@host`, ukośniki, wielkość liter,
  adres z podkatalogiem, `Site_Url` podany przez złośliwy serwer). Czy twierdzenie „serwer sam pilnuje state” wystarcza po stronie aplikacji.
- **Wyciek:** token, `credentialToken` i kod 2FA w logach, wyjątkach, `toString`, stanie, historii przeglądarki, argumentach procesu, D-Bus, wyjściu wtyczek;
  token wysłany pod inny adres (przekierowania, http zamiast https, host z linku).
- **Parser linków:** 20 000 losowych i złośliwych linków: nigdy wyjątku, nigdy obcego serwera uznanego za znany; limity długości i kolejki; dwukrotne
  dekodowanie; linki do pokoi z ukośnikiem, `%2F`, polskimi znakami; zgodność form z oryginałem (`go.rocket.chat`, `room`, `invite`, `conference`).
- **Konta i wyścigi:** zmiana konta lub serwera w trakcie wymiany tokenu, zamknięcie cubitu, wylogowanie, wynik przychodzący po anulowaniu, zimny start z linkiem
  przed wczytaniem sesji, wygaśnięcie linku czekającego na logowanie; rezygnacja przy wyborze nazwy użytkownika.
- **Wersja serwera:** podpis (inny `alg`, brak podpisu, wygasła lista, lista innego serwera), zegar urządzenia przestawiony, dane z niepodpisanych pól użyte
  w komunikacie, link z serwera (`javascript:`, http).
- **Nagrania:** plik tymczasowy zawsze usunięty (także zabity proces i błąd zapisu), `sweepVoiceTemp` nie usuwa cudzych plików ani nagrania drugiej kopii,
  dowiązania symboliczne, zatrzymanie w trakcie pytania o zgodę, podwójny start/stop, limit czasu w trakcie kończenia, puste nagranie, mikrofon zwolniony
  po każdym zakończeniu; na Linuksie brak `parecord` ma dać czytelny stan `unavailable` (sprawdź uruchomieniem z PATH bez tego programu).
- **Pliki platform:** poprawność manifestów, `Info.plist`, uprawnień (entitlements macOS dla mikrofonu i sieci), `CallbackActivity` (eksport, filtr schematu),
  runnera Linuksa i Windows; porównaj z instrukcjami w README użytych wersji wtyczek. Web: nagranie z adresu blob sprawdź w przeglądarce bez okna, jeśli jest
  dostępna (sztuczny mikrofon: `--use-fake-device-for-media-stream --use-fake-ui-for-media-stream`).
- **Testy:** czy atrapy zachowują się jak prawdziwe wtyczki i serwer; dopisz brakujące scenariusze.

Zakres plików: `lib/src/links/**`, `lib/src/external_login/**`, `lib/src/server_support/**`, `lib/src/voice/**`, ich testy i pomocniki w `test/helpers`, bloki
external_auth w `packages/rc_core` i `packages/rc_rest`, pliki platform zmienione w tamtym scaleniu. Nic poza tym (ekrany, `lib/l10n`, `rc_ui`, `rc_data`,
`rc_e2ee` robią inni). Bez nowych zależności. Nie zmieniaj ustawień, haseł ani danych serwera testowego. Pomiary i losowe testy mają trwać do około minuty.
Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` przechodzi.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f7-przeglad.md`: znalezione, poprawione, odrzucone i dlaczego, zmiany w klasach dla autora ekranów oraz czego nie sprawdzono.
