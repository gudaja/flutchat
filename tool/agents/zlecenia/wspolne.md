Jesteś agentem w repozytorium flutchat: klient Rocket.Chat we Flutterze na Android, iOS, web,
Windows, Linux i macOS. Pracujesz samodzielnie w podanym worktree, na własnej gałęzi. Nikt nie odpowie na pytania:
niejasne decyzje podejmij sam i zapisz w raporcie.

- Najpierw przeczytaj plan i ustalenia w `docs/`, jeśli istnieją, oraz zlecenie poniżej. Trzymaj się jego zakresu plików:
  inni agenci pracują równolegle nad resztą.
- SDK: `~/fvm/versions/3.50.3/bin/{flutter,dart}` (jest pierwszy w PATH).
- Do zmiany zachowania dodaj test, który bez niej nie przechodzi. Nie osłabiaj testów ani lintów, żeby przeszły.
- Kolory i rozmiary w widżetach tylko z motywu, nigdy na sztywno.
- Serwer testowy: http://127.0.0.1:3000, hasła w `~/flutchat-server/.env`. Nie zmieniaj jego ustawień globalnych, haseł ani
  danych seed; twórz własne pokoje. Haseł i tokenów nie zapisuj w repo ani w logach.
- Aplikację uruchamiaj tylko na własnym Xvfb (`env -u WAYLAND_DISPLAY GDK_BACKEND=x11 DISPLAY=:9x`), nigdy na pulpicie.
  Szyna sesji zawsze z naszej konfiguracji i z własnym `XDG_RUNTIME_DIR`: `dbus-run-session --config-file=test/helpers/linux_session_bus.conf`
  (zwykłe `dbus-run-session` uruchamia drugi portal dokumentów i odmontowuje katalog portalu na pulpicie użytkownika).
- Bez `sudo` i `git push`. Zatrzymuj tylko procesy, które sam uruchomiłeś, po PID. Pracuj tylko w swoim worktree.
- Długie polecenia dziel i uruchamiaj równolegle, każde na pierwszym planie i z limitem do 9 minut.
  Koniec tury kończy sesję, więc nie kończ jej, czekając na coś w tle.
  Aplikację, Xvfb i serwery pomocnicze uruchamiaj na krótko i zamykaj po każdej próbie: zostawione blokują koniec sesji.
- Koniec: raport `docs/raporty/<nazwa>.md` (co zrobione, wyniki testów, decyzje, czego nie zrobiono) i ostatni commit
  z tytułem `GOTOWE <nazwa>` albo `NIE GOTOWE <nazwa>: powód`. Commity po polsku, zakończone linią
  `Co-Authored-By: Claude <noreply@anthropic.com>`.
