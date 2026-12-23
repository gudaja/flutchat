# f17-przeglad-dokonczen: próby na żywo ostatnich zmian i błąd 403 przy pliku

Kod napisał inny agent (`docs/raporty/f16-dokonczenia.md`); sprawdził go głównie testami, bez uruchomionego okna aplikacji. Nie zakładaj, że raport ma rację: sprawdzaj kod, źródła 9.1.2 i żywy serwer.
Serwery: `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`). Zmienne czytaj, nie wypisuj. Zmienione uprawnienia
i ustawienia od razu przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Serwera 3000 nie ruszaj poza `tool/check.sh --live`.

1. **403 przy pobraniu pliku** (najważniejsze): `test/e2ee/live_e2e_test.dart` „plik w pokoju szyfrowanym przez konto aplikacji” nie przechodzi na 3100 (drugi członek pokoju dostaje 403), choć kilka godzin wcześniej
   przechodził. Znajdź przyczynę: kod aplikacji (nagłówki, ciasteczka, token, adres, zmiana w wysyłce), wyścig z członkostwem, ustawienia `FileUpload_*` albo stan serwera. Porównaj z klientem web.
   Jeśli to błąd aplikacji, popraw; jeśli serwera albo testu, udowodnij to i napraw test bez osłabiania.
2. **W działającej aplikacji (Linux, z oryginalnym klientem web obok):**
   - uprawnienia: administrator zabiera i przywraca uprawnienie roli oraz rolę w pokoju, a akcje w menu wiadomości, nagłówku, panelach i polu wiadomości zmieniają się od razu, także w otwartym menu i oknie;
     to samo po zerwaniu i powrocie sieci;
   - szyfrowanie bez sieci: start z pośrednikiem zrywającym połączenia, czytanie, pisanie do kolejki, powrót sieci; hasło zmienione i klucze zresetowane z web w czasie, gdy aplikacja była bez sieci;
   - reset klucza pokoju z obu stron i dla trzeciej osoby, komunikat po resecie własnych kluczy;
   - bloki `time_picker`, `linear_scale`, `callout`, `conditional`, data, „Pokaż więcej”, przypięty nagłówek okna obok web na emulatorze z `docs/raporty/f14-aplikacje/emu/`.
3. `RcButton` małego rozmiaru ucina napis przy tekście 200%: popraw w komponencie, bez zmiany wyglądu przy 100% (goldeny).
4. **NAP-22:** panel członków odświeża się po dodaniu, usunięciu i zmianie roli osoby przez kogoś innego. **NAP-23:** akcje w nagłówku podglądu pokoju (informacje, członkowie) jak w web, zgodnie z uprawnieniami.
   **NAP-34:** na web prawy przycisk na wiadomości i pokoju nie pokazuje menu przeglądarki, ale na polach tekstowych i linkach menu przeglądarki zostaje.
   **NAP-32:** przyciski aplikacji `roomSideBarAction` w menu pokoju na liście.

Zakres plików: `lib/src/{permissions,e2ee,uikit}/**`, `lib/src/room/panels/**`, `lib/src/room_create/room_preview*`, `lib/src/rooms/room_menu*` (tylko NAP-32), `packages/**` w miejscach błędów, ich testy, `lib/l10n/app_*.arb`;
gdzie indziej tylko najmniejsze zmiany. Równolegle inni pracują nad: wieloma kontami (`session`, `app`, `notifications`, `desktop`, `links`), polem wiadomości i szkicami.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą.
W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f17-przeglad-dokonczen.md`: znalezione, poprawione, odrzucone; tabela NAP-22…NAP-34 i UIK-01: co potwierdzono na żywo i z kim, czego nie.
