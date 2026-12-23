# f16-dokonczenia: uprawnienia na żywo, szyfrowanie bez sieci, brakujące bloki aplikacji

Pozycje z sekcji „Do naprawy” w `docs/BACKLOG.md`; tło w raportach `f13-przeglad-e2ee.md` i `f14-aplikacje.md` (`docs/raporty`).
Każdą najpierw odtwórz, znajdź przyczynę, popraw najprościej, jak się da, i zapisz osobnym commitem z testem, który bez poprawki nie przechodzi.

- **NAP-30** (najważniejsze): po zmianie uprawnień roli na serwerze aplikacja ma od razu pokazać albo schować akcje (`permissions-changed` w `stream-notify-logged`), także po zmianie ról w pokoju
  i po powrocie sieci, gdy zdarzenie przepadło. Sprawdź w kodzie 9.1.2, co dokładnie przychodzi i komu; bez pobierania całości przy każdym zdarzeniu.
- **NAP-24:** start bez sieci z kluczami zapisanymi lokalnie: szyfrowanie jest gotowe od razu, bez banera błędu, a zgodność kluczy z serwerem sprawdza się po powrocie sieci
  (zmienione hasło, reset z innego urządzenia, usunięte klucze). Uszkodzony magazyn dalej kończy się prośbą o hasło, nigdy nadpisaniem kluczy na serwerze.
- **NAP-25:** rotacja klucza pokoju z aplikacji jak „Reset E2E key” w oryginale (uprawnienia, okno, `e2e.resetRoomKey`, rozdanie członkom), sprawdzona z klientem web; po resecie własnych kluczy jasny
  komunikat zamiast „Sesja wygasła”.
- **NAP-27:** wymiary obrazu z obrotem EXIF w zaszyfrowanym i zwykłym załączniku; tylko tam, gdzie liczy je aplikacja.
- **NAP-31 / UIK-01:** `time_picker`, `linear_scale`, `callout`, `conditional`, data w formacie języka i serwera, rozmiar obrazka i szerokość bloków w wiadomości, „Pokaż więcej” w `actions`, nagłówek okna
  aplikacji. Wzór: ui-kit 9.1.2 i klient web. Emulator aplikacji: `docs/raporty/f14-aplikacje/emu/` (opis w raporcie). Goldeny w 5 motywach, komputer i dotyk, 320 px, tekst 200%, klawiatura.
- **UIK-02, czego nie sprawdzono:** zmiana pokoju i zamknięcie konta w trakcie czekania na aplikację, obsługa okien samą klawiaturą, błąd pola znikający przy poprawieniu.

Serwery: `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`) i `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`). Zmienne czytaj, nie wypisuj. Zmienione uprawnienia
i ustawienia od razu przywracaj, bo z 3200 korzysta też zadanie o wielu serwerach. Kontenerów nie zatrzymuj ani nie usuwaj. Serwera 3000 nie ruszaj poza `tool/check.sh --live`.

Zakres plików: `lib/src/{permissions,e2ee,uikit}/**`, `packages/{rc_e2ee,rc_realtime,rc_rest}/**`, `packages/rc_core` i `packages/rc_data` (tylko to, czego wymagają pozycje), `packages/rc_ui/lib/src/uikit/**`,
ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany. Równolegle inni pracują nad: wieloma kontami (`session`, `app`, `notifications`, `desktop`), polem wiadomości, listą pokoi, osią rozmowy.
Bez nowych zależności. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f16-dokonczenia.md`: przyczyna, poprawka i dowód dla każdej pozycji, co sprawdzono na żywo i z kim po drugiej stronie, czego nie zrobiono.
