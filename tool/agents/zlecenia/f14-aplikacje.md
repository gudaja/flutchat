# f14-aplikacje: bloki, okna aplikacji i wideorozmowy na żywo z prawdziwą aplikacją

Interfejs aplikacji (UiKit), ich okna, przyciski i wideorozmowy mają kod i testy, ale na serwerze nigdy nie było aplikacji, więc nikt nie widział ich w działaniu
(`lib/src/{uikit,video_conf}/**`, zmiany opisuje commit scalający „Okna, panele i banery aplikacji, przyciski akcji i wideorozmowy”). Postaw prawdziwą aplikację i to sprawdź.

Jednorazowy serwer: `http://127.0.0.1:3200` (nie `localhost`: rozwiązuje się na IPv6), poczta `http://127.0.0.1:8225`, dane w `~/flutchat-agents/serwer-f11/.env` (czytaj zmienne, nie wypisuj).
Wolno na nim instalować aplikacje i zmieniać ustawienia. Kontenerów nie zatrzymuj ani nie usuwaj. Serwerów 3000 i 3100 nie ruszaj.

1. **Aplikacja testowa** (Apps-Engine, TypeScript) w osobnym katalogu poza repo: komenda slash, wiadomości ze wszystkimi blokami i elementami z ui-kit 9.1.2, `modal.open/update/close/push/clear`
   i `errors`, panel boczny, baner, efemeryczne z blokami, przyciski akcji we wszystkich miejscach (menu wiadomości, pokoju, pole wiadomości, menu użytkownika) z warunkami ról i typu pokoju,
   `onlyIn`/`when`, oraz dostawca wideorozmów (IVideoConfProvider) z prostą stroną zamiast rozmowy. Narzędzia npm instaluj tylko w tym katalogu, z `--ignore-scripts`.
   Jeśli serwer nie przyjmie aplikacji prywatnej bez licencji, opisz to dokładnie i nie obchodź licencji; zrób wtedy, co się da, webhookami i REST.
2. **UIK-01…UIK-04:** każdy blok, element i widok w działającej aplikacji obok oryginalnego klienta web: wygląd, wartości trafiające do aplikacji (porównaj ładunek z tym od web),
   błędy pól, aplikacja odpowiadająca wolno (ponad 3 s), wcale albo błędem, dwa okna na sobie, zamknięcie konta i zmiana pokoju w trakcie, klawiatura, 320 px, tekst 200%.
3. **CALL-01:** start, dołączenie z drugiego konta, odrzucenie, brak odpowiedzi, anulowanie, zakończenie; dzwonienie w rozmowie bezpośredniej; blok rozmowy w wiadomości zmienia się na żywo;
   link otwiera się w przeglądarce systemowej tylko po http/https. Rozmowa grupowa i pokój bez uprawnienia.
4. **ADM-07:** przywrócenie pokoju z archiwum w interfejsie, z konta administratora tego serwera. **ADM-06:** zablokowanie i `/unban`.
5. **Zespoły:** po `teams.convertToChannel` inni członkowie widzą stary stan do ponownego pobrania pokoju (`docs/raporty/f13-przeglad-zespoly.md`). Zareaguj na wiadomość systemową
   `user-converted-to-channel` tym samym mechanizmem, którym `rc_data` odświeża pokój przy innych zdarzeniach; sprawdź też zamianę kanału w zespół.
   Filtr „Wszystkie” w panelu kanałów przy 320 px nie może być ucięty, ani pozycja „Zamień w kanał” w menu.

Zakres plików: `lib/src/{uikit,video_conf,teams}/**`, `lib/src/room/panels/team_channels_panel.dart`, `packages/rc_core` i `packages/rc_rest` (tylko UiKit i rozmowy), `packages/rc_data` (tylko punkt 5),
ich testy, `lib/l10n/app_*.arb`; gdzie indziej tylko najmniejsze zmiany potrzebne do naprawy. Równolegle inni pracują nad: szyfrowaniem, polem wiadomości, listą pokoi, osią rozmowy
i załącznikami (w tym obrazami SVG), profilem, webem i pulpitem.
Bez nowych zależności w pubspec. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f14-aplikacje.md`: znalezione, poprawione, odrzucone; tabela UIK-01…UIK-04, CALL-01, ADM-06, ADM-07: co potwierdzono na żywo i jak, czego nie; jak odtworzyć aplikację testową.
