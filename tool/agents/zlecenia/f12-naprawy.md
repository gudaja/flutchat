# f12-naprawy: błędy znalezione w przeglądach

Zadania NAP-01…NAP-06 z sekcji „Do naprawy” w `docs/BACKLOG.md`. Skąd się wzięły: `docs/raporty/f11-przeglad-wejscia.md` („Odrzucone i niepoprawione”, „Wyniki testów”).
Każdy błąd najpierw odtwórz (test, który bez poprawki nie przechodzi), znajdź przyczynę, popraw najprościej, jak się da, i zapisz osobnym commitem.

- **NAP-01** (najważniejsze): `updatedMessages` w `rc_rest` przy większej liczbie wiadomości o tym samym `_updatedAt` niż rozmiar strony. Sprawdź w kodzie serwera 9.1.2
  (`chat.syncMessages`, kursory `next`/`previous`), co da się zrobić; żadna wiadomość ani usunięcie nie może zginąć, a synchronizacja w `rc_data` nie może stanąć ani zapętlić się.
  Sprawdź też inne stronicowania z tym samym założeniem. Odtwórz na żywym serwerze (masowa zmiana, np. zmiana nazwy użytkownika albo archiwizacja, nadaje wielu wiadomościom ten sam czas).
- **NAP-02**: wyścig zamknięcia w `packages/rc_e2ee/lib/src/client.dart`; przejrzyj wszystkie emisje po `await` w tej klasie, nie tylko wskazaną.
- **NAP-03**: po logowaniu z okna dostawcy porównaj usługę wybraną przez użytkownika z tym, co o koncie mówi serwer. Ustal na żywo i w kodzie 9.1.2, czy odpowiedź `login`/`me` to pozwala
  sprawdzić (OAuth, SAML, CAS, 2FA). Zły wynik: wylogowanie wydanej sesji i jasny komunikat. Jeśli serwer nie daje pewnej informacji, nie zgaduj: opisz to w raporcie
  i zostaw dotychczasowe zachowanie.
- **NAP-04**: `label` w `Accounts_CustomFields` (`CustomFieldDefinition` w `rc_core`) i `reason` odrzuconego pola na ekranie rejestracji. Ekranów profilu nie ruszaj, właśnie powstają;
  zostaw im gotowe API.
- **NAP-05**: tytuł i treść `RcModal` w `rc_ui` przy 320 px i tekście 200%; długi host w oknie zgody linku łamie się w czytelnych miejscach, a ostrzeżenie o nieznanym serwerze
  jest widoczne bez przewijania albo wyraźnie widać, że jest coś niżej.
- **NAP-06**: limit uzgadniania połączenia w `rc_realtime`: działa przy opóźnieniu 5 s, a martwe połączenie nadal wykrywa w rozsądnym czasie (testy z wolnym pośrednikiem).

Serwer: jednorazowy `http://localhost:3200` (dane w `~/flutchat-agents/serwer-f11/.env`, czytaj zmienne, nie wypisuj); równolegle korzysta z niego zadanie o zespołach, więc zakładaj własne konta
i pokoje, a zmienione ustawienia od razu przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Serwerów na portach 3000 i 3100 nie ruszaj.

Zakres plików: `packages/{rc_rest,rc_data,rc_realtime,rc_e2ee,rc_core}/**` w miejscach błędów, `packages/rc_ui` tylko `RcModal`, `lib/src/{external_login,login,account_access,links}/**`, ich testy,
`lib/l10n/app_*.arb`. Nic poza tym. Bez nowych zależności. Modeli i API nie zmieniaj niezgodnie, bo używa ich kilka równoległych zadań.
`tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f12-naprawy.md`: przyczyna, poprawka i dowód dla każdej pozycji, co sprawdzono na żywo, czego nie zrobiono.
