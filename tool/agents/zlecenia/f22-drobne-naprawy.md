# f22-drobne-naprawy: otwarte pozycje NAP z backlogu

Serwery: `http://127.0.0.1:3100` (E2EE, `~/flutchat-agents/serwer-e2e/.env`), `http://127.0.0.1:3200` (jednorazowy, `~/flutchat-agents/serwer-f11/.env`), `http://127.0.0.1:3000` (główny testowy: tylko zwykłe użycie, bez zmian ustawień, haseł
i danych startowych). Zmienne czytaj, nie wypisuj. Zmienione uprawnienia i ustawienia od razu przywracaj. Kontenerów nie zatrzymuj ani nie usuwaj. Konta i pokoje, które utworzysz, na koniec usuń.
Narzędzia prób są gotowe: `test/helpers/linux_live_session.sh`, `linux_freeze_watch.py`, `rc_fixture.py`, `flaky_proxy.py` oraz `docs/raporty/f20-proby-na-zywo/`. Zajęty ekran Xvfb oznacza cudzą sesję: weź inny numer.

Każdą pozycję z `docs/BACKLOG.md` najpierw odtwórz w działającej aplikacji i porównaj z oryginalnym klientem web 9.1.2, potem popraw i pokaż, że działa.
1. **NAP-40:** po powrocie sieci połączenie wraca po ok. 25 s. Ustal, ile z tego to rosnący odstęp między próbami, a ile wykrycie zerwania; próba od razu po zdarzeniu powrotu sieci, po wznowieniu aplikacji i po działaniu użytkownika,
   bez zalewania serwera próbami. Po starcie bez sieci plakietka roli („Właściciel”) przy wiadomościach nie może znikać.
2. **NAP-28:** oznaczenie „pokazane też w kanale” przy odpowiedzi z wątku; ikona grupy prywatnej wszędzie jak w oryginale; licznik nieprzeczytanych nie rośnie przy otwartym, widocznym pokoju.
3. **NAP-35:** „Przejdź do najnowszych” znika po dojechaniu kółkiem do końca.
4. **NAP-37:** szybkie reakcje bez zbędnego kodu obok znaku (nazwa zostaje dla czytnika ekranu i w dymku); `:smile:` jako znak w cytacie nad polem, na liście pokoi, w wątkach i w powiadomieniach. Część o metodzie wprowadzania GTK
   tylko opisz, chyba że znajdziesz pewne rozwiązanie.
5. **NAP-26:** `sweepVoiceTemp` wywoływane przy starcie i po wylogowaniu, bez kasowania nagrania, które właśnie trwa albo czeka na wysłanie, także przy drugiej uruchomionej kopii aplikacji.
6. **NAP-33:** zmiany pokoju zrobione bez sieci (nieprzeczytany, ulubiony, ukryj) zapisane na urządzeniu i wysłane po restarcie; ostatnia zmiana wygrywa, a nowszy stan z serwera nie jest cofany.
   W `packages/rc_data` równolegle pracuje inny agent (schemat bazy w wersji 4): NIE zmieniaj schematu, użyj istniejącej tabeli `server_cache`.
7. Niestabilny pod obciążeniem test `packages/rc_data/test/sync_test.dart` „znaczniki synchronizacji tylko z czasu serwera…”: znajdź przyczynę i usuń zależność od czasu ściany.

Zakres plików: `packages/{rc_realtime,rc_ui}/**`, `packages/rc_data/lib/src/{sync_engine,room_operations,repositories}.dart` (najmniejsze zmiany), `lib/src/room/**` poza `content/media_player.dart` i `panels/lists`, `lib/src/voice/**`, `lib/src/rooms/**` (najmniejsze zmiany),
ich testy, `lib/l10n/app_*.arb`. Równolegle inni pracują nad: lokalnym archiwum i szukaniem (`rc_data`, `rooms`, `local_search`, oś rozmowy) oraz odtwarzaczem i kontami (f21).
Bez nowych zależności. Każdy błąd: test, który bez poprawki nie przechodzi, najmniejsza poprawka, osobny commit. `tool/check.sh --live` i `--golden` przechodzą. W kodzie i raporcie bez nazw naszych komputerów, ścieżek domowych i sekretów.
Raport: `docs/raporty/f22-drobne-naprawy.md`: tabela pozycji z przyczyną, poprawką i dowodem z działającej aplikacji, co można odhaczyć, czego nie sprawdzono.
