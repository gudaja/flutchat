# f25-zaproszenia-i-zespoly: zaproszenia do pokoju, moje zespoły, wersje serwera, odnośniki

Serwery: `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł i danych startowych), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`: tu wolno zmieniać ustawienia).
Zmienne czytaj, nie wypisuj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń. Licencji serwera nie obchodź: funkcje płatne zrób według źródeł i typów, a w raporcie napisz, że nie były sprawdzone na żywo.
Narzędzia prób: `test/helpers/linux_live_session.sh`, `rc_fixture.py`, `docs/raporty/f20-proby-na-zywo/`. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer. Oryginalny klient web 9.1.2 jest wzorem wyglądu i zachowania.

1. **RL-15 zaproszenia do pokoju.** Subskrypcja ze statusem `INVITED` i polem `inviter`: grupa zaproszeń na górze listy pokoi jak w oryginale, ekran zaproszenia zamiast rozmowy (kto zaprasza, przyjmij, odrzuć z potwierdzeniem), brak pobierania historii
   i wysyłania przed przyjęciem, plakietka, powiadomienie, zmiana na innym urządzeniu przez strumień, zachowanie bez sieci. Endpoint `rooms.invite` (sprawdź nazwę i dostępność w źródłach serwera). Nieznany status nie może wywrócić listy.
2. **TEAM-06 moje zespoły.** Lista zespołów użytkownika (`teams.list`) w katalogu albo w miejscu, w którym pokazuje je oryginał; wejście do zespołu, liczba kanałów i członków, stan pusty i błąd.
3. **NAP-18.** Panel edycji pokoju otwiera się sam ponownie, gdy użytkownik straci i odzyska rolę. Ma zostać zamknięty.
4. **KS-12, tylko ostrzeżenie.** „Supported versions”: serwer podaje listę w `/api/info` (podpisany JWT) i chmura Rocket.Chat. Korzystaj tylko z danych serwera, nie pytaj chmury. Ostrzeżenie dla administratora i użytkownika według treści z serwera,
   raz na dobę, bez blokowania pracy. Podpis: jeśli weryfikacja wymaga nowej biblioteki, opisz to i nie pokazuj treści niezweryfikowanej jako pewnej.
5. **SYS-04, reszta odnośników.** Sprawdź, co już działa z `rocketchat://` i `https://go.rocket.chat/`: `auth`, `room`, `invite`, `conference`. Uzupełnij braki: odnośnik do innego serwera niż bieżący (przełączenie konta albo pytanie o dodanie), pokój, do którego
   użytkownik nie należy, zimny start. Token z odnośnika `auth` wymaga potwierdzenia użytkownika z adresem serwera i nigdy nie trafia do dziennika.

Zakres plików: `lib/src/rooms`, `lib/src/room` (ekran zaproszenia, panel edycji), `lib/src/directory`, `lib/src/links` i miejsca obsługi odnośników, `lib/src/session` (tylko p. 4 i 5), odpowiadające pakiety `rc_core`, `rc_rest`, `rc_realtime`, `rc_data`, testy, `lib/l10n/app_*.arb`.
Równolegle inni pracują nad archiwum (`packages/rc_data/lib/src/archive.dart`, `search/`, `db/`, `lib/src/local_search`, `lib/src/media`, menu konta) oraz nad dostępnością i kierunkiem pisma (całe `packages/rc_ui` i drobne zmiany w `lib/src/**`).
Schematu bazy nie zmieniaj: jeśli czegoś brakuje, użyj istniejącego `server_cache`. W nowych widżetach od razu `EdgeInsetsDirectional`, `start`/`end` i etykiety semantyczne. Nie przenoś i nie formatuj kodu, którego nie zmieniasz.
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów. Zrzutów nie zapisuj w repozytorium.
Raport: `docs/raporty/f25-zaproszenia-i-zespoly.md`: co zrobiono, co sprawdzono na żywo, a co tylko testami, decyzje, co można odhaczyć w backlogu.
